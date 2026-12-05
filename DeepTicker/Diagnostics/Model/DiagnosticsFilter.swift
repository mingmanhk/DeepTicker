import Foundation

struct DiagnosticsFilter: Equatable {
    var provider: DiagnosticsProvider?
    var category: DiagnosticsCategory?
    var status: DiagnosticsStatus?
    var searchText: String = ""
    var timeRange: TimeInterval = 0 // 0=All, 300=5m, 3600=1h, 86400=24h

    private var cutoffDate: Date? {
        timeRange > 0 ? Date().addingTimeInterval(-timeRange) : nil
    }

    func filter(_ entries: [DiagnosticsEntry]) -> [DiagnosticsEntry] {
        let cutoff = cutoffDate
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return entries.filter { e in
            (provider.map { e.provider == $0 } ?? true) &&
            (category.map { e.category == $0 } ?? true) &&
            (status.map { e.status == $0 } ?? true) &&
            (cutoff.map { e.createdAt >= $0 } ?? true) &&
            (query.isEmpty ||
             e.title.localizedCaseInsensitiveContains(query) ||
             (e.request?.url?.localizedCaseInsensitiveContains(query) ?? false))
        }
    }
}
