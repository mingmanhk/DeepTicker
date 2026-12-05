import Foundation
import Combine

/// How often the app may call a paid AI provider on its own.
nonisolated enum AIRefreshInterval: Int, CaseIterable, Identifiable, Sendable {
    case manual = 0
    case sixHours = 6
    case twelveHours = 12
    case daily = 24

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .manual: return "Only when I tap refresh"
        case .sixHours: return "Every 6 hours"
        case .twelveHours: return "Every 12 hours"
        case .daily: return "Once a day"
        }
    }
}

/// Decides whether an automatic AI request is worth paying for.
///
/// AI calls are billed to the user's own API key. Before this policy the app
/// asked the provider again on every pull-to-refresh and every five minutes
/// on the AI tab. Daily bars do not change that fast, so results are reused
/// until the chosen interval has passed. A manual refresh always runs.
@MainActor
final class AICostPolicy: ObservableObject {
    static let shared = AICostPolicy()

    @Published var interval: AIRefreshInterval {
        didSet { defaults.set(interval.rawValue, forKey: Keys.interval) }
    }
    @Published private(set) var callsToday = 0
    @Published private(set) var callsAvoidedToday = 0

    private let defaults: UserDefaults
    private var lastRun: [String: TimeInterval]

    private enum Keys {
        static let interval = "ai.cost.interval"
        static let lastRun = "ai.cost.lastRun"
        static let counterDay = "ai.cost.counterDay"
        static let calls = "ai.cost.calls"
        static let avoided = "ai.cost.avoided"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.object(forKey: Keys.interval) as? Int
        interval = stored.flatMap(AIRefreshInterval.init(rawValue:)) ?? .twelveHours
        lastRun = (defaults.dictionary(forKey: Keys.lastRun) as? [String: TimeInterval]) ?? [:]
        loadCounters(for: Date())
    }

    /// A stable key for "this set of holdings", so results are reused until the holdings change.
    nonisolated static func signature(symbols: [String]) -> String {
        symbols.map { $0.uppercased() }.sorted().joined(separator: ",")
    }

    /// True when an automatic request for `key` may run now.
    func isDue(_ key: String, now: Date = Date()) -> Bool {
        guard interval != .manual else { return false }
        guard let last = lastRun[key] else { return true }
        return now.timeIntervalSince1970 - last >= Double(interval.rawValue) * 3600
    }

    func lastRunDate(_ key: String) -> Date? {
        lastRun[key].map(Date.init(timeIntervalSince1970:))
    }

    func recordRun(_ key: String, calls: Int = 1, now: Date = Date()) {
        lastRun[key] = now.timeIntervalSince1970
        // Keys include the holdings, so they pile up as the portfolio changes; keep the newest.
        if lastRun.count > 200 {
            let keep = lastRun.sorted { $0.value > $1.value }.prefix(100)
            lastRun = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        defaults.set(lastRun, forKey: Keys.lastRun)
        loadCounters(for: now)
        callsToday += calls
        saveCounters()
    }

    func recordAvoided(calls: Int = 1, now: Date = Date()) {
        guard calls > 0 else { return }
        loadCounters(for: now)
        callsAvoidedToday += calls
        saveCounters()
    }

    private func loadCounters(for date: Date) {
        let day = PerformanceMath.dayString(date)
        if defaults.string(forKey: Keys.counterDay) == day {
            callsToday = defaults.integer(forKey: Keys.calls)
            callsAvoidedToday = defaults.integer(forKey: Keys.avoided)
        } else {
            defaults.set(day, forKey: Keys.counterDay)
            callsToday = 0
            callsAvoidedToday = 0
            saveCounters()
        }
    }

    private func saveCounters() {
        defaults.set(callsToday, forKey: Keys.calls)
        defaults.set(callsAvoidedToday, forKey: Keys.avoided)
    }
}
