import SwiftUI
import Charts

/// One Strategy Lab account: what it does, how it is doing, what it holds and what it plans next.
struct BotDetailView: View {
    let bot: LabBot

    @ObservedObject private var store = StrategyLabStore.shared
    @State private var detail: LabBotDetailResponse?
    @State private var loadFailed = false

    private var profile: BotProfile { BotCatalog.profile(for: bot) }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                header
                statsCard
                if (bot.points?.count ?? 0) >= 2 { equityCard }
                planCard
                holdingsCard
                tradesCard

                Text("Simulated with virtual money for research. Not financial advice.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                detail = try await store.detail(for: bot.slug)
            } catch {
                loadFailed = true
            }
        }
    }

    private var header: some View {
        LabCard {
            HStack(alignment: .top, spacing: 12) {
                Text(profile.icon)
                    .font(.system(size: 40))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.role)
                        .font(.headline)
                    if !profile.style.isEmpty {
                        Text(profile.style)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if BotCatalog.usesAIReview(bot.strategy), let model = store.live?.ai?.model {
                        Text("AI review by \(model)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var statsCard: some View {
        let benchmarkReturn = bot.benchmark ? nil : store.benchmark?.liveReturn
        let hit = store.hitRate(for: bot.slug)
        return LabCard("Since \(LabFormat.day(bot.startDate))") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                LabChip(label: "Return", value: LabFormat.percent(bot.liveReturn), tint: LabFormat.color(for: bot.liveReturn))
                if let benchmarkReturn {
                    LabChip(label: "vs SPY", value: LabFormat.percent(bot.liveReturn - benchmarkReturn, digits: 1),
                            tint: LabFormat.color(for: bot.liveReturn - benchmarkReturn))
                }
                LabChip(label: "Equity", value: LabFormat.price(bot.equity))
                LabChip(label: "Cash", value: LabFormat.price(bot.cash))
                LabChip(label: "Positions", value: "\(bot.openPositions ?? 0)")
                LabChip(label: "Max drawdown", value: bot.metrics?.maxDrawdownPct.map { LabFormat.percent(-$0, digits: 1) } ?? "–")
                if let rate = hit?.hitRate, let count = hit?.n, count > 0 {
                    LabChip(label: "5-day hit rate", value: "\(LabFormat.share(rate)) of \(count)")
                }
            }
            if let count = hit?.n, count > 0, count < 20 {
                Text("Only \(count) settled signals so far. That is too few to judge the strategy.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var equityCard: some View {
        LabCard("Account value") {
            let points = bot.points ?? []
            Chart(points, id: \.date) { point in
                if let date = PerformanceMath.dayFormatter.date(from: point.date) {
                    LineMark(x: .value("Day", date), y: .value("Equity", point.equity))
                        .foregroundStyle(LabFormat.color(for: bot.liveReturn))
                        .interpolationMethod(.monotone)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 160)
        }
    }

    @ViewBuilder
    private var planCard: some View {
        if let plan = detail?.plan, let orders = plan.orders, !orders.isEmpty {
            LabCard("Planned for \(LabFormat.day(plan.planDate))") {
                ForEach(orders) { order in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(order.symbol)
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            if let tier = order.riskTier {
                                Text("\(tier.capitalized) risk")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text("Reference \(LabFormat.price(order.refPrice)) · stop \(LabFormat.price(order.stopPrice)) · target \(LabFormat.price(order.targetPrice))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else if detail != nil {
            LabCard("Next session") {
                Text("No new orders planned.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var holdingsCard: some View {
        if let holdings = detail?.holdings, !holdings.isEmpty {
            LabCard("Open positions") {
                ForEach(holdings) { position in
                    positionRow(position, closed: false)
                }
            }
        } else if detail == nil && !loadFailed {
            ProgressView()
                .padding()
        } else if loadFailed {
            LabCard {
                Label("Could not load positions. Pull down on the Strategy Lab tab to retry.", systemImage: "wifi.exclamationmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var tradesCard: some View {
        if let trades = detail?.trades, !trades.isEmpty {
            LabCard("Recent closed trades") {
                ForEach(trades.prefix(10)) { position in
                    positionRow(position, closed: true)
                }
            }
        }
    }

    private func positionRow(_ position: LabPosition, closed: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(position.symbol)
                    .font(.subheadline.weight(.bold))
                Text(closed
                     ? "\(LabFormat.day(position.entryDate)) → \(LabFormat.day(position.exitDate))"
                     : "Since \(LabFormat.day(position.entryDate)) · stop \(LabFormat.price(position.stopPrice)) · target \(LabFormat.price(position.targetPrice))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(LabFormat.percent(position.returnPct, digits: 1))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(LabFormat.color(for: position.returnPct))
        }
    }
}
