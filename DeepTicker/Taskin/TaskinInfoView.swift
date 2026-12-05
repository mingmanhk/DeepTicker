import SwiftUI

/// Settings rows that explain where the free data comes from and link to Taskin's tools.
struct TaskinInfoView: View {
    @ObservedObject private var store = StrategyLabStore.shared

    private struct TaskinLink: Identifiable {
        let title: String
        let subtitle: String
        let icon: String
        let path: String
        var id: String { path }
        var url: URL { path.isEmpty ? TaskinService.siteURL : TaskinService.siteURL.appendingPathComponent(path) }
    }

    private let links = [
        TaskinLink(title: "Strategy Lab", subtitle: "Every account, backtests and monthly results", icon: "flask", path: "strategy-lab"),
        TaskinLink(title: "Stock Analysis", subtitle: "AI analysis and prediction dashboard for one stock", icon: "chart.xyaxis.line", path: "stock-analysis"),
        TaskinLink(title: "Markets", subtitle: "Heatmap, movers and the daily market brief", icon: "globe", path: "markets"),
        TaskinLink(title: "All Taskin tools", subtitle: "Free utilities and Mac apps from the same developer", icon: "square.grid.2x2", path: ""),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The Strategy Lab tab and the market brief come from taskin.app. They are free and need no API key. Without a market-data key of your own, prices also come from Taskin: the app sends your ticker symbols (never quantities or costs) and gets back the latest daily close.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(links) { link in
                Link(destination: link.url) {
                    HStack(spacing: 12) {
                        Image(systemName: link.icon)
                            .frame(width: 24)
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(link.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(link.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                if let lastSync = store.lastSync {
                    Text("Last synced \(lastSync.formatted(date: .abbreviated, time: .shortened))\(store.isStale ? " (offline copy)" : "")")
                } else {
                    Text("Not synced yet. Open the Strategy Lab tab to load it.")
                }
                Text("\(store.usage.downloads) downloads, \(store.usage.revalidations) quick checks, \(store.usage.requestsAvoided) requests served from the saved copy (\(ByteCountFormatter.string(fromByteCount: Int64(store.usage.bytesDownloaded), countStyle: .file)) downloaded in total)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
