import SwiftUI
import Charts

/// Shared number and date formatting for the Strategy Lab screens.
enum LabFormat {
    /// 0.0365 → "+3.65%"
    static func percent(_ fraction: Double?, digits: Int = 2) -> String {
        guard let fraction else { return "–" }
        let text = String(format: "%+.\(digits)f%%", fraction * 100)
        // A value that rounds to zero reads better without a sign.
        return Double(text.dropLast()) == 0 ? String(text.dropFirst()) : text
    }

    /// 0.42 → "42%"
    static func share(_ fraction: Double?) -> String {
        guard let fraction else { return "–" }
        return String(format: "%.0f%%", fraction * 100)
    }

    static func price(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.currency(code: "USD"))
    }

    /// "2026-12-04" → "Dec 4"
    static func day(_ string: String?) -> String {
        guard let string, let date = PerformanceMath.dayFormatter.date(from: string) else { return string ?? "–" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func color(for value: Double?) -> Color {
        guard let value, value != 0 else { return .secondary }
        return value > 0 ? AppDesignSystem.Colors.profit : AppDesignSystem.Colors.loss
    }
}

struct LabCard<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(AppDesignSystem.Typography.headline)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .taskinCard()
    }
}

struct LabChip: View {
    let label: String
    let value: String
    var tint: Color = .secondary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TaskinTheme.background, in: RoundedRectangle(cornerRadius: TaskinTheme.controlRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: TaskinTheme.controlRadius, style: .continuous).strokeBorder(TaskinTheme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct StrategyLabTab: View {
    @ObservedObject private var store = StrategyLabStore.shared
    @ObservedObject private var portfolio = UnifiedPortfolioManager.shared

    private var mentions: [LabMention] {
        store.mentions(for: portfolio.items.map(\.symbol))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    statusRow

                    if let message = store.errorMessage {
                        LabCard {
                            Label(message, systemImage: "wifi.exclamationmark")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let brief = store.brief, brief.ai != nil {
                        MarketBriefCard(brief: brief)
                    }

                    if !mentions.isEmpty {
                        mentionsCard
                    }

                    if store.live != nil {
                        leaderboard
                    } else if store.isLoading {
                        ProgressView("Loading Strategy Lab…")
                            .padding(40)
                    }

                    footer
                }
                .padding(16)
            }
            .background(TaskinTheme.background)
            .navigationTitle("Strategy Lab")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Link(destination: TaskinService.siteURL.appendingPathComponent("strategy-lab")) {
                        Image(systemName: "safari")
                    }
                    .accessibilityLabel("Open Strategy Lab on taskin.app")
                }
            }
            .refreshable { await store.load(forceRefresh: true) }
            .task { await store.load() }
            .navigationDestination(for: LabBot.self) { bot in
                BotDetailView(bot: bot)
            }
        }
    }

    // MARK: - Sections

    private var statusRow: some View {
        HStack(spacing: 8) {
            Image(systemName: store.isStale ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                .foregroundStyle(store.isStale ? Color.orange : TaskinTheme.success)
            VStack(alignment: .leading, spacing: 2) {
                Text("Paper trading with virtual money")
                    .font(.subheadline.weight(.medium))
                Group {
                    if let asOf = store.live?.asOf {
                        Text("Prices through \(LabFormat.day(asOf))")
                            + Text(store.isStale ? " · offline, showing saved data" : "")
                    } else {
                        Text("Data from taskin.app")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if store.isLoading {
                ProgressView()
            }
        }
        .padding(.horizontal, 4)
    }

    private var mentionsCard: some View {
        LabCard("Your holdings in today's data") {
            ForEach(mentions) { mention in
                HStack(alignment: .top, spacing: 12) {
                    Text(mention.symbol)
                        .font(.subheadline.weight(.bold))
                        .frame(width: 64, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.label(for: mention))
                            .font(.subheadline)
                        if let detail = mention.detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            Text("Matched on this device, not on Taskin's servers.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    static func label(for mention: LabMention) -> String {
        switch mention.kind {
        case .held: return "Held by \(mention.sourceName)"
        case .planned: return "On \(mention.sourceName)'s order list"
        case .picked: return "Latest signal from \(mention.sourceName)"
        case .briefUp: return "Market brief: flagged as strong"
        case .briefDown: return "Market brief: flagged as weak"
        }
    }

    private var leaderboard: some View {
        LabCard("Live accounts") {
            if let start = store.live?.start {
                Text("Each account started with $10,000 on \(LabFormat.day(start)). Ranked by return so far.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let benchmark = store.benchmark {
                NavigationLink(value: benchmark) {
                    BotRow(bot: benchmark, benchmarkReturn: nil)
                }
                .buttonStyle(.plain)
                Divider()
            }

            ForEach(store.rankedBots) { bot in
                NavigationLink(value: bot) {
                    BotRow(bot: bot, benchmarkReturn: store.benchmark?.liveReturn)
                }
                .buttonStyle(.plain)
                if bot.id != store.rankedBots.last?.id {
                    Divider()
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Text("Strategy Lab is a simulation for research. It is not financial advice, and past results do not predict future returns.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let lastSync = store.lastSync {
                Text("Synced \(lastSync, style: .relative) ago")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.top, 4)
    }
}

/// One line of the leaderboard.
struct BotRow: View {
    let bot: LabBot
    /// SPY's return over the same period; nil on the benchmark's own row.
    let benchmarkReturn: Double?

    var body: some View {
        let profile = BotCatalog.profile(for: bot)
        HStack(spacing: 12) {
            Text(profile.icon)
                .font(.title2)
                .frame(width: 36)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(profile.role)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            EquitySparkline(points: bot.points ?? [], tint: LabFormat.color(for: bot.liveReturn))
                .frame(width: 56, height: 26)
                .accessibilityHidden(true)

            VStack(alignment: .trailing, spacing: 2) {
                Text(LabFormat.percent(bot.liveReturn))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(LabFormat.color(for: bot.liveReturn))
                if let benchmarkReturn {
                    Text("\(LabFormat.percent(bot.liveReturn - benchmarkReturn, digits: 1)) vs SPY")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 84, alignment: .trailing)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct EquitySparkline: View {
    let points: [LabEquityPoint]
    let tint: Color

    var body: some View {
        if points.count >= 2 {
            let values = points.map(\.equity)
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            Chart(Array(points.enumerated()), id: \.offset) { index, point in
                LineMark(x: .value("Day", index), y: .value("Equity", point.equity))
                    .foregroundStyle(tint)
                    .interpolationMethod(.monotone)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: (low == high ? low - 1 : low)...(low == high ? high + 1 : high))
        } else {
            Color.clear
        }
    }
}

/// Taskin's daily AI market brief. The server writes it once for everyone,
/// so showing it here uses none of the user's own AI quota.
struct MarketBriefCard: View {
    let brief: MarketBrief
    @State private var showingDetail = false

    var body: some View {
        LabCard("Market brief") {
            if let ai = brief.ai {
                if let headline = ai.headline?.text, !headline.isEmpty {
                    Text(headline)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    LabChip(label: "Lean", value: (ai.lean ?? "–").capitalized, tint: Self.leanColor(ai.lean))
                    LabChip(label: "Risk", value: (ai.risk ?? "–").capitalized)
                    LabChip(label: "Confidence", value: (ai.confidence ?? "–").capitalized)
                }

                if let summary = ai.summary?.text, !summary.isEmpty {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let indexes = brief.snapshot?.indexes, !indexes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(indexes.prefix(5)) { index in
                                LabChip(
                                    label: index.name ?? index.symbol,
                                    value: index.d1.map { String(format: "%+.1f%%", $0) } ?? "–",
                                    tint: LabFormat.color(for: index.d1)
                                )
                            }
                        }
                    }
                }

                DisclosureGroup("Themes, what to watch, risks", isExpanded: $showingDetail) {
                    VStack(alignment: .leading, spacing: 12) {
                        bulletList("Themes", ai.themes)
                        bulletList("What to watch", ai.watch)
                        bulletList("Risks", ai.risks)
                        pickList("Showing strength", ai.picks?.up)
                        pickList("Showing weakness", ai.picks?.down)
                    }
                    .padding(.top, 8)
                }
                .font(.subheadline.weight(.medium))

                Text(attribution)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var attribution: String {
        var parts = ["Written by Taskin's AI"]
        if let model = brief.model { parts[0] += " (\(model))" }
        if let asOf = brief.asOf { parts.append("prices through \(LabFormat.day(asOf))") }
        parts.append("not financial advice")
        return parts.joined(separator: " · ")
    }

    static func leanColor(_ lean: String?) -> Color {
        switch lean?.lowercased() {
        case "bullish": return AppDesignSystem.Colors.profit
        case "bearish": return AppDesignSystem.Colors.loss
        default: return .secondary
        }
    }

    @ViewBuilder
    private func bulletList(_ title: String, _ items: [LocalizedText]?) -> some View {
        if let items, !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(items, id: \.self) { item in
                    Text("• \(item.text)")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func pickList(_ title: String, _ picks: [BriefPick]?) -> some View {
        if let picks, !picks.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(picks, id: \.self) { pick in
                    HStack(alignment: .top, spacing: 8) {
                        Text(pick.symbol)
                            .font(.subheadline.weight(.bold))
                            .frame(width: 60, alignment: .leading)
                        Text(pick.reason?.text ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

#Preview {
    StrategyLabTab()
}
