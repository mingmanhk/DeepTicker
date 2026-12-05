import Foundation

nonisolated struct TaskinQuotesResponse: Decodable, Sendable {
    let asOf: String?
    let quotes: [TaskinQuote]
    let missing: [String]?
}

nonisolated struct TaskinQuote: Decodable, Sendable, Hashable {
    let symbol: String
    /// Trading day of `close`, "yyyy-MM-dd".
    let date: String
    let close: Double
    let previousClose: Double?
}

/// Free end-of-day prices from taskin.app, used when the user has not added
/// a market-data key of their own (and as a fallback when their provider fails).
///
/// One request covers the whole portfolio. Closing prices change once a day,
/// so answers are kept in memory and repeat lookups cost nothing.
actor TaskinQuoteSource {
    static let shared = TaskinQuoteSource()
    /// The server accepts at most this many symbols per request.
    static let batchLimit = 50

    private let service: TaskinService
    private let now: @Sendable () -> Date
    private var known: [String: (quote: TaskinQuote, at: Date)] = [:]
    /// Symbols Taskin has no bars for, so they are not asked for again every refresh.
    private var unknown: [String: Date] = [:]
    private let memoryAge: TimeInterval = 10 * 60

    init(service: TaskinService = .shared, now: @escaping @Sendable () -> Date = { Date() }) {
        self.service = service
        self.now = now
    }

    func quote(for symbol: String) async -> TaskinQuote? {
        await quotes(for: [symbol])[PortfolioMatcher.normalize(symbol)]
    }

    /// Quotes keyed by normalized symbol. Symbols Taskin does not cover are simply absent.
    func quotes(for symbols: [String], forceRefresh: Bool = false) async -> [String: TaskinQuote] {
        let wanted = Array(Set(symbols.map(PortfolioMatcher.normalize))).sorted()
        let current = now()
        var result: [String: TaskinQuote] = [:]
        var toFetch: [String] = []

        for symbol in wanted {
            if !forceRefresh, let hit = known[symbol], current.timeIntervalSince(hit.at) < memoryAge {
                result[symbol] = hit.quote
            } else if !forceRefresh, let missedAt = unknown[symbol], current.timeIntervalSince(missedAt) < memoryAge {
                continue
            } else {
                toFetch.append(symbol)
            }
        }

        for start in stride(from: 0, to: toFetch.count, by: Self.batchLimit) {
            let batch = Array(toFetch[start..<min(start + Self.batchLimit, toFetch.count)])
            guard let payload = try? await service.fetch(
                .quotes(symbols: batch), as: TaskinQuotesResponse.self, forceRefresh: forceRefresh
            ) else { continue }

            for quote in payload.value.quotes where quote.close > 0 {
                known[quote.symbol] = (quote, current)
                unknown[quote.symbol] = nil
                result[quote.symbol] = quote
            }
            for symbol in payload.value.missing ?? [] {
                unknown[symbol] = current
            }
        }
        return result
    }
}
