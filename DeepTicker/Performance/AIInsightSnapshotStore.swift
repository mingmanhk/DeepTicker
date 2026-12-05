import Foundation

/// The AI Insights tab's last result for one provider, saved so reopening the
/// app shows it again instead of paying for the same analysis twice.
struct AIInsightSnapshot: Codable {
    /// The holdings the analysis covered; a different portfolio needs a new analysis.
    let signature: String
    let refreshedAt: Date
    var summaryText: String?
    var todaySummary: TodayAISummary?
    var stockInsights: [String: AIStockInsight]
    var briefing: DeepSeekManager.MarketingBriefing?
}

enum AIInsightSnapshotStore {
    private static var directory: URL {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AIInsights", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func fileURL(for provider: AIProvider) -> URL {
        directory.appendingPathComponent("\(provider.rawValue).json")
    }

    static func load(provider: AIProvider, signature: String) -> AIInsightSnapshot? {
        guard let data = try? Data(contentsOf: fileURL(for: provider)),
              let snapshot = try? JSONDecoder().decode(AIInsightSnapshot.self, from: data),
              snapshot.signature == signature else { return nil }
        return snapshot
    }

    static func save(_ snapshot: AIInsightSnapshot, provider: AIProvider) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: fileURL(for: provider), options: .atomic)
        }
    }

    static func clear(provider: AIProvider) {
        try? FileManager.default.removeItem(at: fileURL(for: provider))
    }
}
