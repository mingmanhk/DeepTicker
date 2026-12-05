import Foundation
import Combine

/// The portfolio at the end of one day's last price refresh.
nonisolated struct PortfolioSnapshot: Codable, Sendable, Hashable, Identifiable {
    /// Local calendar day, "yyyy-MM-dd". Sorts correctly as text.
    let day: String
    var value: Double
    var cost: Double
    /// SPY's close on that day, when known, for a like-for-like comparison.
    var benchmarkClose: Double?

    var id: String { day }

    /// Value per dollar invested. Using a ratio instead of the dollar value means
    /// buying more shares does not look like a gain.
    var returnIndex: Double? { cost > 0 ? value / cost : nil }
}

nonisolated struct PerformanceSummary: Sendable, Equatable {
    var daysTracked = 0
    /// Unrealised return on cost right now (0.12 = +12%).
    var gainPct: Double?
    var returnSinceStart: Double?
    var benchmarkSinceStart: Double?
    /// Deepest peak-to-trough fall over the tracked period, zero or negative.
    var maxDrawdown: Double?
    /// How far the portfolio sits below its tracked peak today, zero or negative.
    var currentDrawdown: Double?
    var change7d: Double?
    var change30d: Double?

    /// Portfolio return minus SPY's over the same days.
    var excessReturn: Double? {
        guard let returnSinceStart, let benchmarkSinceStart else { return nil }
        return returnSinceStart - benchmarkSinceStart
    }
}

nonisolated enum PerformanceMath {
    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func dayString(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func summary(_ snapshots: [PortfolioSnapshot]) -> PerformanceSummary {
        let series = snapshots.sorted { $0.day < $1.day }.filter { $0.returnIndex != nil }
        guard let first = series.first, let last = series.last,
              let firstIndex = first.returnIndex, let lastIndex = last.returnIndex else {
            return PerformanceSummary()
        }

        var summary = PerformanceSummary()
        summary.daysTracked = series.count
        summary.gainPct = lastIndex - 1

        if series.count >= 2, firstIndex > 0 {
            summary.returnSinceStart = lastIndex / firstIndex - 1
        }

        let withBenchmark = series.filter { ($0.benchmarkClose ?? 0) > 0 }
        if withBenchmark.count >= 2,
           let start = withBenchmark.first?.benchmarkClose, let end = withBenchmark.last?.benchmarkClose {
            summary.benchmarkSinceStart = end / start - 1
        }

        var peak = firstIndex
        var deepest = 0.0
        for snapshot in series {
            guard let index = snapshot.returnIndex else { continue }
            peak = max(peak, index)
            if peak > 0 { deepest = min(deepest, index / peak - 1) }
        }
        summary.maxDrawdown = deepest
        summary.currentDrawdown = peak > 0 ? min(0, lastIndex / peak - 1) : nil

        summary.change7d = change(in: series, days: 7)
        summary.change30d = change(in: series, days: 30)
        return summary
    }

    /// Return over the last `days` calendar days, measured from the latest snapshot
    /// on or before the cut-off. Nil until the history reaches back that far.
    private static func change(in series: [PortfolioSnapshot], days: Int) -> Double? {
        guard let last = series.last, let lastIndex = last.returnIndex,
              let lastDate = dayFormatter.date(from: last.day),
              let cutoffDate = Calendar(identifier: .gregorian).date(byAdding: .day, value: -days, to: lastDate) else { return nil }
        let cutoff = dayFormatter.string(from: cutoffDate)
        guard let base = series.last(where: { $0.day <= cutoff }),
              let baseIndex = base.returnIndex, baseIndex > 0 else { return nil }
        return lastIndex / baseIndex - 1
    }
}

/// Saves one snapshot per day so the app can chart performance over time.
/// Everything stays in the app's own folder on the device.
@MainActor
final class PortfolioHistoryStore: ObservableObject {
    static let shared = PortfolioHistoryStore()

    @Published private(set) var snapshots: [PortfolioSnapshot] = []

    private let fileURL: URL
    /// About three years of daily points; older ones are dropped.
    private let limit = 1095

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            self.fileURL = directory.appendingPathComponent("PortfolioHistory.json")
        }
        if let data = try? Data(contentsOf: self.fileURL),
           let saved = try? JSONDecoder().decode([PortfolioSnapshot].self, from: data) {
            snapshots = saved.sorted { $0.day < $1.day }
        }
    }

    var summary: PerformanceSummary { PerformanceMath.summary(snapshots) }

    /// Adds today's snapshot, or replaces it if today already has one.
    func record(value: Double, cost: Double, benchmarkClose: Double?, date: Date = Date()) {
        guard value > 0, cost > 0 else { return }
        let day = PerformanceMath.dayString(date)
        var snapshot = PortfolioSnapshot(day: day, value: value, cost: cost, benchmarkClose: benchmarkClose)

        if let index = snapshots.firstIndex(where: { $0.day == day }) {
            // Keep a benchmark close recorded earlier today if this refresh has none.
            if snapshot.benchmarkClose == nil { snapshot.benchmarkClose = snapshots[index].benchmarkClose }
            guard snapshots[index] != snapshot else { return }
            snapshots[index] = snapshot
        } else {
            snapshots.append(snapshot)
            snapshots.sort { $0.day < $1.day }
            if snapshots.count > limit { snapshots.removeFirst(snapshots.count - limit) }
        }
        save()
    }

    func reset() {
        snapshots = []
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(snapshots) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
