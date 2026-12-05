import Foundation

// Models for the public, read-only Taskin API (https://taskin.app/api).
// Every field the app does not strictly need is optional, so a server-side
// addition or a null never breaks decoding.

/// Text the API returns in English and Chinese.
nonisolated struct LocalizedText: Decodable, Sendable, Hashable {
    let en: String?
    let zh: String?

    var text: String {
        let prefersChinese = Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
        return (prefersChinese ? (zh ?? en) : (en ?? zh)) ?? ""
    }
}

// MARK: - Strategy Lab: live paper-trading accounts

nonisolated struct LabLiveResponse: Decodable, Sendable {
    let start: String?
    let asOf: String?
    let lastRunAt: String?
    let ai: LabAIModel?
    let bots: [LabBot]
    let disclaimer: String?
}

nonisolated struct LabAIModel: Decodable, Sendable, Hashable {
    let provider: String?
    let model: String?
}

nonisolated struct LabBot: Decodable, Sendable, Identifiable, Hashable {
    let slug: String
    let name: String
    let strategy: String
    let isBenchmark: Bool?
    let isEnsemble: Bool?
    let startDate: String?
    let capital: Double?
    let asOf: String?
    let equity: Double?
    let cash: Double?
    let openPositions: Int?
    let returnPct: Double?
    let points: [LabEquityPoint]?
    let plan: LabPlanSummary?
    let metrics: LabMetrics?

    var id: String { slug }
    var benchmark: Bool { isBenchmark ?? false }
    /// Return since the account's start, as a fraction (0.05 = 5%).
    var liveReturn: Double { returnPct ?? 0 }

    enum CodingKeys: String, CodingKey {
        case slug, name, strategy, capital, equity, cash, openPositions, returnPct, points, plan, metrics
        case isBenchmark = "is_benchmark"
        case isEnsemble = "is_ensemble"
        case startDate = "start_date"
        case asOf = "as_of"
    }
}

nonisolated struct LabEquityPoint: Decodable, Sendable, Hashable {
    let date: String
    let equity: Double
}

nonisolated struct LabPlanSummary: Decodable, Sendable, Hashable {
    let planDate: String?
    let basedOn: String?
    let orders: Int?
    let manage: Int?
    let symbols: [String]?
}

nonisolated struct LabMetrics: Decodable, Sendable, Hashable {
    let winRate: Double?
    let sharpe: Double?
    let maxDrawdownPct: Double?
    let totalTrades: Int?
    let profitFactor: Double?
    let totalReturnPct: Double?
}

// MARK: - Strategy Lab: current holdings and latest picks

nonisolated struct LabOverviewResponse: Decodable, Sendable {
    let bots: [LabOverviewBot]
}

nonisolated struct LabOverviewBot: Decodable, Sendable, Hashable {
    let slug: String
    let strategy: String?
    let holdings: [LabHolding]?
    let picks: [LabPick]?
}

nonisolated struct LabHolding: Decodable, Sendable, Hashable {
    let symbol: String
    let shares: Double?
    let entryDate: String?
    let entryPrice: Double?
    let lastPrice: Double?
    let pnl: Double?
    let returnPct: Double?

    enum CodingKeys: String, CodingKey {
        case symbol, shares, pnl
        case entryDate = "entry_date"
        case entryPrice = "entry_price"
        case lastPrice = "last_price"
        case returnPct = "return_pct"
    }
}

nonisolated struct LabPick: Decodable, Sendable, Hashable {
    let symbol: String
    let signalDate: String?
    let direction: String?
    let consistency: String?
    let riskTier: String?

    enum CodingKeys: String, CodingKey {
        case symbol, direction, consistency
        case signalDate = "signal_date"
        case riskTier = "risk_tier"
    }
}

// MARK: - Strategy Lab: how past signals turned out

nonisolated struct LabOutcomesResponse: Decodable, Sendable {
    let asOf: String?
    let bots: [LabOutcomeBot]
}

nonisolated struct LabOutcomeBot: Decodable, Sendable, Hashable {
    let slug: String
    let signals: Int?
    /// Keyed by holding period in trading days: "1", "5", "10".
    let horizons: [String: LabHorizon]?
    let settled: Int?
}

nonisolated struct LabHorizon: Decodable, Sendable, Hashable {
    let n: Int?
    let hitRate: Double?
    let avgReturn: Double?
}

// MARK: - Strategy Lab: one account in detail

nonisolated struct LabBotDetailResponse: Decodable, Sendable {
    let holdings: [LabPosition]?
    let trades: [LabPosition]?
    let plan: LabPlanDetail?
}

nonisolated struct LabPosition: Decodable, Sendable, Hashable, Identifiable {
    let symbol: String
    let entryDate: String?
    let exitDate: String?
    let entryPrice: Double?
    let exitPrice: Double?
    let stopPrice: Double?
    let targetPrice: Double?
    let pnl: Double?
    let returnPct: Double?
    let exitReason: String?

    var id: String { "\(symbol)-\(entryDate ?? "")-\(exitDate ?? "")" }

    enum CodingKeys: String, CodingKey {
        case symbol, pnl
        case entryDate = "entry_date"
        case exitDate = "exit_date"
        case entryPrice = "entry_price"
        case exitPrice = "exit_price"
        case stopPrice = "stop_price"
        case targetPrice = "target_price"
        case returnPct = "return_pct"
        case exitReason = "exit_reason"
    }
}

nonisolated struct LabPlanDetail: Decodable, Sendable, Hashable {
    let planDate: String?
    let basedOn: String?
    let orders: [LabPlannedOrder]?

    enum CodingKeys: String, CodingKey {
        case orders
        case planDate = "plan_date"
        case basedOn = "based_on"
    }
}

nonisolated struct LabPlannedOrder: Decodable, Sendable, Hashable, Identifiable {
    let symbol: String
    let refPrice: Double?
    let stopPrice: Double?
    let targetPrice: Double?
    let riskTier: String?

    var id: String { symbol }
}

// MARK: - Market brief

nonisolated struct MarketBrief: Decodable, Sendable {
    let ai: BriefAI?
    let asOf: String?
    let model: String?
    let provider: String?
    let snapshot: BriefSnapshot?
    let generatedAt: String?

    enum CodingKeys: String, CodingKey { case ai, asOf, model, provider, snapshot, generatedAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // `ai` is an object when a brief exists and may be null or false when it does not.
        ai = try? c.decode(BriefAI.self, forKey: .ai)
        asOf = try? c.decode(String.self, forKey: .asOf)
        model = try? c.decode(String.self, forKey: .model)
        provider = try? c.decode(String.self, forKey: .provider)
        snapshot = try? c.decode(BriefSnapshot.self, forKey: .snapshot)
        generatedAt = try? c.decode(String.self, forKey: .generatedAt)
    }
}

nonisolated struct BriefAI: Decodable, Sendable {
    let lean: String?
    let risk: String?
    let confidence: String?
    let headline: LocalizedText?
    let summary: LocalizedText?
    let themes: [LocalizedText]?
    let watch: [LocalizedText]?
    let risks: [LocalizedText]?
    let leading: [String]?
    let lagging: [String]?
    let picks: BriefPicks?
}

nonisolated struct BriefPicks: Decodable, Sendable {
    let up: [BriefPick]?
    let down: [BriefPick]?
}

nonisolated struct BriefPick: Decodable, Sendable, Hashable {
    let symbol: String
    let reason: LocalizedText?
    let refClose: Double?
}

nonisolated struct BriefSnapshot: Decodable, Sendable {
    let asOf: String?
    let indexes: [BriefQuote]?
    let breadth: BriefBreadth?
}

nonisolated struct BriefQuote: Decodable, Sendable, Hashable, Identifiable {
    let symbol: String
    let name: String?
    let close: Double?
    let d1: Double?
    let d5: Double?
    let d20: Double?

    var id: String { symbol }
}

nonisolated struct BriefBreadth: Decodable, Sendable, Hashable {
    let upShare: Double?
    let advancers: Int?
    let decliners: Int?
}
