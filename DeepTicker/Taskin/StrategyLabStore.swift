import Foundation
import Combine

/// One place a holding shows up in Taskin's data.
nonisolated struct LabMention: Sendable, Hashable, Identifiable {
    enum Kind: String, Sendable {
        case held        // a strategy account currently owns it
        case planned     // on an account's order list for the next session
        case picked      // in an account's latest signals
        case briefUp     // the market brief expects strength
        case briefDown   // the market brief expects weakness
    }

    let symbol: String
    let kind: Kind
    /// Bot slug, or "brief" for the market brief.
    let source: String
    let sourceName: String
    let detail: String?

    var id: String { "\(symbol)|\(kind.rawValue)|\(source)" }
}

/// Finds the user's holdings inside Taskin's public data.
///
/// The comparison runs on the device. The app downloads the same public
/// lists for everyone; matching never sends anything. (Price lookups are separate:
/// `TaskinQuoteSource` sends ticker symbols only.)
nonisolated enum PortfolioMatcher {
    static func normalize(_ symbol: String) -> String {
        // Options plans arrive as "SPY ~728/723P 30–45d"; the ticker is the first word.
        let ticker = symbol.split(separator: " ").first.map(String.init) ?? symbol
        return ticker.uppercased().replacingOccurrences(of: "-", with: ".")
    }

    static func mentions(
        symbols: [String],
        live: LabLiveResponse?,
        overview: LabOverviewResponse?,
        brief: MarketBrief?
    ) -> [LabMention] {
        let wanted = Set(symbols.map(normalize))
        guard !wanted.isEmpty else { return [] }

        var found: [LabMention] = []
        var seen = Set<String>()
        func add(_ mention: LabMention) {
            if seen.insert(mention.id).inserted { found.append(mention) }
        }

        let liveBots = Dictionary(uniqueKeysWithValues: (live?.bots ?? []).map { ($0.slug, $0) })

        for bot in live?.bots ?? [] where !bot.benchmark {
            let name = BotCatalog.profile(for: bot).name
            for raw in bot.plan?.symbols ?? [] {
                let symbol = normalize(raw)
                guard wanted.contains(symbol) else { continue }
                add(LabMention(symbol: symbol, kind: .planned, source: bot.slug, sourceName: name,
                               detail: bot.plan?.planDate.map { "Order planned for \($0)" }))
            }
        }

        for bot in overview?.bots ?? [] {
            // The benchmark only ever holds SPY; that says nothing about SPY.
            if liveBots[bot.slug]?.benchmark == true || bot.strategy == "buy_and_hold" { continue }
            let name = BotCatalog.profile(strategy: bot.strategy ?? "", fallbackName: liveBots[bot.slug]?.name ?? bot.slug).name

            for holding in bot.holdings ?? [] {
                let symbol = normalize(holding.symbol)
                guard wanted.contains(symbol) else { continue }
                let detail = holding.returnPct.map { String(format: "Held since %@, %+.1f%%", holding.entryDate ?? "entry", $0 * 100) }
                add(LabMention(symbol: symbol, kind: .held, source: bot.slug, sourceName: name, detail: detail))
            }
            for pick in bot.picks ?? [] {
                let symbol = normalize(pick.symbol)
                guard wanted.contains(symbol) else { continue }
                let detail = [pick.direction, pick.riskTier.map { "\($0) risk" }].compactMap { $0 }.joined(separator: ", ")
                add(LabMention(symbol: symbol, kind: .picked, source: bot.slug, sourceName: name,
                               detail: detail.isEmpty ? nil : detail.capitalized))
            }
        }

        for pick in brief?.ai?.picks?.up ?? [] where wanted.contains(normalize(pick.symbol)) {
            add(LabMention(symbol: normalize(pick.symbol), kind: .briefUp, source: "brief",
                           sourceName: "Market brief", detail: pick.reason?.text))
        }
        for pick in brief?.ai?.picks?.down ?? [] where wanted.contains(normalize(pick.symbol)) {
            add(LabMention(symbol: normalize(pick.symbol), kind: .briefDown, source: "brief",
                           sourceName: "Market brief", detail: pick.reason?.text))
        }

        return found.sorted { ($0.symbol, $0.kind.rawValue) < ($1.symbol, $1.kind.rawValue) }
    }
}

/// Holds everything the Strategy Lab screens show and keeps it in sync with Taskin.
@MainActor
final class StrategyLabStore: ObservableObject {
    static let shared = StrategyLabStore()

    @Published private(set) var live: LabLiveResponse?
    @Published private(set) var overview: LabOverviewResponse?
    @Published private(set) var outcomes: LabOutcomesResponse?
    @Published private(set) var brief: MarketBrief?
    @Published private(set) var isLoading = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var isStale = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var usage = TaskinUsage()

    private let service: TaskinService

    init(service: TaskinService = .shared) {
        self.service = service
    }

    var hasData: Bool { live != nil || brief != nil }

    var benchmark: LabBot? { live?.bots.first { $0.benchmark } }

    /// Strategy accounts, best live return first. The benchmark is listed separately.
    var rankedBots: [LabBot] {
        (live?.bots ?? []).filter { !$0.benchmark }.sorted { $0.liveReturn > $1.liveReturn }
    }

    /// SPY's latest close from the market brief, used as the comparison line for the portfolio.
    var benchmarkClose: (day: String, close: Double)? {
        guard let spy = brief?.snapshot?.indexes?.first(where: { $0.symbol == "SPY" }),
              let close = spy.close, close > 0,
              let day = brief?.snapshot?.asOf ?? brief?.asOf else { return nil }
        return (day, close)
    }

    func mentions(for symbols: [String]) -> [LabMention] {
        PortfolioMatcher.mentions(symbols: symbols, live: live, overview: overview, brief: brief)
    }

    func hitRate(for slug: String, horizon: String = "5") -> LabHorizon? {
        outcomes?.bots.first { $0.slug == slug }?.horizons?[horizon]
    }

    func detail(for slug: String) async throws -> LabBotDetailResponse {
        try await service.fetch(.botDetail(slug: slug), as: LabBotDetailResponse.self).value
    }

    /// Loads all four feeds together. Saved copies are used while they are fresh,
    /// so calling this on every screen appearance costs nothing.
    func load(forceRefresh: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        async let liveResult = try? service.fetch(.live, as: LabLiveResponse.self, forceRefresh: forceRefresh)
        async let overviewResult = try? service.fetch(.overview, as: LabOverviewResponse.self, forceRefresh: forceRefresh)
        async let outcomesResult = try? service.fetch(.signalOutcomes, as: LabOutcomesResponse.self, forceRefresh: forceRefresh)
        async let briefResult = try? service.fetch(.marketBrief, as: MarketBrief.self, forceRefresh: forceRefresh)

        let (newLive, newOverview, newOutcomes, newBrief) = await (liveResult, overviewResult, outcomesResult, briefResult)

        if let newLive { live = newLive.value }
        if let newOverview { overview = newOverview.value }
        if let newOutcomes { outcomes = newOutcomes.value }
        if let newBrief { brief = newBrief.value }

        let fetchDates = [newLive?.fetchedAt, newOverview?.fetchedAt, newBrief?.fetchedAt].compactMap { $0 }
        if let oldest = fetchDates.min() { lastSync = oldest }
        isStale = [newLive?.isStale, newOverview?.isStale, newBrief?.isStale].contains(true)

        if newLive == nil && newBrief == nil && !hasData {
            errorMessage = "Could not reach taskin.app. Check your connection and pull to refresh."
        } else {
            errorMessage = nil
        }
        usage = await service.usage
    }
}
