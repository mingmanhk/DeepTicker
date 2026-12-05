import Foundation
import Combine
import UserNotifications

nonisolated struct MonitorSettings: Codable, Sendable, Equatable {
    var priceMoveEnabled = true
    /// Daily move, in percent, that counts as worth a look.
    var priceMoveThreshold = 5.0
    var strategyLabEnabled = true
    var drawdownEnabled = true
    /// Fall from the tracked peak, in percent.
    var drawdownThreshold = 10.0
    /// Also deliver alerts as system notifications. Off until the user turns it on.
    var notificationsEnabled = false
}

nonisolated struct MonitorAlert: Codable, Sendable, Hashable, Identifiable {
    enum Kind: String, Codable, Sendable {
        case priceMove
        case strategyLab
        case drawdown
    }

    /// Includes the day, so the same condition alerts once per day at most.
    let id: String
    let kind: Kind
    let symbol: String?
    let title: String
    let message: String
    let day: String
}

nonisolated struct HoldingQuote: Sendable, Hashable {
    let symbol: String
    /// Today's change in percent (5.0 = +5%).
    let dailyChangePct: Double?
}

/// The alert rules, kept free of side effects so they can be tested directly.
nonisolated enum MonitorRules {
    static func alerts(
        day: String,
        holdings: [HoldingQuote],
        mentions: [LabMention],
        summary: PerformanceSummary,
        settings: MonitorSettings
    ) -> [MonitorAlert] {
        var alerts: [MonitorAlert] = []

        if settings.priceMoveEnabled {
            for holding in holdings {
                guard let change = holding.dailyChangePct, abs(change) >= settings.priceMoveThreshold else { continue }
                let direction = change >= 0 ? "up" : "down"
                alerts.append(MonitorAlert(
                    id: "\(day)|move|\(holding.symbol)|\(direction)",
                    kind: .priceMove,
                    symbol: holding.symbol,
                    title: "\(holding.symbol) is \(direction) \(String(format: "%.1f", abs(change)))% today",
                    message: "That is past your \(String(format: "%g", settings.priceMoveThreshold))% alert level.",
                    day: day
                ))
            }
        }

        if settings.strategyLabEnabled {
            for mention in mentions {
                let title: String
                switch mention.kind {
                case .planned: title = "\(mention.symbol) is on \(mention.sourceName)'s order list"
                case .briefUp: title = "Market brief: \(mention.symbol) flagged as strong"
                case .briefDown: title = "Market brief: \(mention.symbol) flagged as weak"
                // Being held or picked changes slowly and would repeat daily; those stay in-app only.
                case .held, .picked: continue
                }
                alerts.append(MonitorAlert(
                    id: "\(day)|lab|\(mention.id)",
                    kind: .strategyLab,
                    symbol: mention.symbol,
                    title: title,
                    message: mention.detail ?? "From Taskin Strategy Lab. Simulation only, not advice.",
                    day: day
                ))
            }
        }

        if settings.drawdownEnabled, let drawdown = summary.currentDrawdown,
           drawdown * 100 <= -settings.drawdownThreshold {
            alerts.append(MonitorAlert(
                id: "\(day)|drawdown",
                kind: .drawdown,
                symbol: nil,
                title: "Portfolio is \(String(format: "%.1f", abs(drawdown) * 100))% below its peak",
                message: "That is past your \(String(format: "%g", settings.drawdownThreshold))% drawdown alert level.",
                day: day
            ))
        }

        return alerts
    }
}

/// Watches the portfolio after each price refresh and raises alerts once per day per condition.
@MainActor
final class PortfolioMonitor: ObservableObject {
    static let shared = PortfolioMonitor()

    @Published var settings: MonitorSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Keys.settings) }
        }
    }
    @Published private(set) var alerts: [MonitorAlert] = []

    private let defaults: UserDefaults
    private let deliversNotifications: Bool

    private enum Keys {
        static let settings = "monitor.settings"
        static let alerts = "monitor.alerts"
    }

    init(defaults: UserDefaults = .standard, deliversNotifications: Bool = true) {
        self.defaults = defaults
        self.deliversNotifications = deliversNotifications
        if let data = defaults.data(forKey: Keys.settings),
           let saved = try? JSONDecoder().decode(MonitorSettings.self, from: data) {
            settings = saved
        } else {
            settings = MonitorSettings()
        }
        if let data = defaults.data(forKey: Keys.alerts),
           let saved = try? JSONDecoder().decode([MonitorAlert].self, from: data) {
            alerts = saved
        }
    }

    var todaysAlerts: [MonitorAlert] {
        let today = PerformanceMath.dayString(Date())
        return alerts.filter { $0.day == today }
    }

    /// Runs the rules and keeps only alerts not already raised today. Returns the new ones.
    @discardableResult
    func evaluate(
        holdings: [HoldingQuote],
        mentions: [LabMention],
        summary: PerformanceSummary,
        date: Date = Date()
    ) -> [MonitorAlert] {
        let day = PerformanceMath.dayString(date)
        let candidates = MonitorRules.alerts(day: day, holdings: holdings, mentions: mentions, summary: summary, settings: settings)
        let known = Set(alerts.map(\.id))
        let fresh = candidates.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return [] }

        alerts = Array((fresh + alerts).prefix(60))
        if let data = try? JSONEncoder().encode(alerts) { defaults.set(data, forKey: Keys.alerts) }

        if settings.notificationsEnabled && deliversNotifications {
            fresh.forEach(deliver)
        }
        return fresh
    }

    func clearAlerts() {
        alerts = []
        defaults.removeObject(forKey: Keys.alerts)
    }

    /// Asks iOS for permission, then switches system notifications on if granted.
    func enableNotifications() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        settings.notificationsEnabled = granted
        return granted
    }

    private func deliver(_ alert: MonitorAlert) {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.message
        content.sound = .default
        let request = UNNotificationRequest(identifier: alert.id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
