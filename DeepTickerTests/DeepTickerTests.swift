import Foundation
import Testing
@testable import DeepTicker

// MARK: - Fixtures (trimmed from real taskin.app responses)

private let liveJSON = """
{"start":"2026-12-01","asOf":"2026-12-04","lastRunAt":"2026-12-05T18:28:13.904Z",
 "ai":{"provider":"claude","model":"claude-sonnet-5-5"},
 "bots":[
  {"slug":"benchmark-spy","name":"基准","strategy":"buy_and_hold","is_benchmark":true,"is_ensemble":false,
   "start_date":"2026-12-01","capital":10000,"metrics":{"winRate":0,"profitFactor":null,"maxDrawdownPct":0.016,"totalTrades":1},
   "as_of":"2026-12-04","equity":9879.07,"cash":0.03,"openPositions":1,"returnPct":-0.012093,
   "points":[{"date":"2026-12-01","equity":10037.96},{"date":"2026-12-04","equity":9879.07}],
   "plan":{"planDate":"2026-12-07","basedOn":"2026-12-04","orders":0,"manage":1,"symbols":[]}},
  {"slug":"ai-rsi","name":"均值回归 + AI","strategy":"ai_rsi_mean_reversion","is_benchmark":false,"is_ensemble":false,
   "start_date":"2026-12-01","capital":10000,"metrics":null,"as_of":"2026-12-04",
   "equity":10136,"cash":4000,"openPositions":3,"returnPct":0.0136,"points":[],
   "plan":{"planDate":"2026-12-07","basedOn":"2026-12-04","orders":2,"manage":3,"symbols":["MSFT","BNS"]}},
  {"slug":"opt-regime-spread","name":"期权","strategy":"opt_regime_spread","is_benchmark":false,"is_ensemble":false,
   "capital":10000,"equity":8602,"cash":8000,"openPositions":1,"returnPct":-0.1398,
   "plan":{"planDate":"2026-12-07","orders":1,"manage":0,"symbols":["SPY ~728/723P 30–45d"]}}
 ],"disclaimer":"…"}
""".data(using: .utf8)!

private let overviewJSON = """
{"bots":[
 {"slug":"benchmark-spy","strategy":"buy_and_hold","holdings":[{"symbol":"SPY","shares":15,"entry_date":"2025-08-11","entry_price":638.1,"last_price":727.35,"pnl":1338.8,"return_pct":0.1399}],"picks":[]},
 {"slug":"maestro","strategy":"adaptive_blend","holdings":[{"symbol":"BAX","shares":78,"entry_date":"2026-12-04","entry_price":26.18,"last_price":26.54,"pnl":28.6,"return_pct":0.014}],
  "picks":[{"symbol":"VICI","signal_date":"2026-12-04","direction":"bullish","consistency":"mixed","risk_tier":"medium","outcome":null}]}
]}
""".data(using: .utf8)!

private let briefJSON = """
{"ai":{"lean":"neutral","risk":"medium","confidence":"low",
  "headline":{"en":"Tech-led selloff","zh":"科技领跌"},"summary":{"en":"Tech fell 3.8%.","zh":"科技下跌。"},
  "themes":[{"en":"Tech -3.8%","zh":"科技-3.8%"}],"watch":[],"risks":[],"leading":["Health care"],"lagging":["Technology"],
  "picks":{"up":[{"symbol":"LLY","reason":{"en":"Rose 2.4%","zh":"上涨"},"refClose":1424.07}],
           "down":[{"symbol":"ORCL","reason":{"en":"Fell 9.4%","zh":"下跌"},"refClose":97.52}]}},
 "asOf":"2026-12-04","model":"claude-sonnet-5-5","provider":"claude",
 "snapshot":{"asOf":"2026-12-04","indexes":[{"symbol":"SPY","name":"S&P 500","close":728.08,"d1":-1.5,"d5":0,"d20":-0.7,"vs50":-3.4}],
             "breadth":{"total":1920,"upShare":46,"advancers":883,"decliners":1018}},
 "generatedAt":"2026-12-05T14:43:28.574Z","recorded":true}
""".data(using: .utf8)!

private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    try JSONDecoder().decode(type, from: data)
}

private func temporaryDefaults() -> UserDefaults {
    let name = "DeepTickerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

// MARK: - Decoding

struct TaskinDecodingTests {
    @Test func liveResponseDecodesWithNullsAndMissingFields() throws {
        let live = try decode(LabLiveResponse.self, liveJSON)
        #expect(live.bots.count == 3)
        #expect(live.bots[0].benchmark)
        #expect(live.bots[0].metrics?.profitFactor == nil)
        #expect(live.bots[1].metrics == nil)
        #expect(live.bots[1].plan?.symbols == ["MSFT", "BNS"])
        #expect(live.bots[2].points == nil)
        #expect(live.ai?.model == "claude-sonnet-5-5")
    }

    @Test func briefDecodesAndToleratesAMissingAISection() throws {
        let brief = try decode(MarketBrief.self, briefJSON)
        #expect(brief.ai?.lean == "neutral")
        #expect(brief.ai?.picks?.down?.first?.symbol == "ORCL")
        #expect(brief.snapshot?.indexes?.first?.close == 728.08)

        // The server sends `"ai": false` when no brief could be written.
        let empty = try decode(MarketBrief.self, #"{"ai":false,"asOf":"2026-12-04"}"#.data(using: .utf8)!)
        #expect(empty.ai == nil)
        #expect(empty.asOf == "2026-12-04")
    }

    @Test func unknownStrategyFallsBackToTheServerName() {
        let profile = BotCatalog.profile(strategy: "brand_new_strategy", fallbackName: "New Bot")
        #expect(profile.name == "New Bot")
        #expect(BotCatalog.profile(strategy: "turtle_breakout", fallbackName: "x").name == "Trend Breakout (Turtle)")
        #expect(BotCatalog.usesAIReview("ai_turtle_breakout"))
        #expect(!BotCatalog.usesAIReview("turtle_breakout"))
    }
}

// MARK: - Matching holdings against Taskin data

struct PortfolioMatcherTests {
    @Test func findsPlannedHeldPickedAndBriefMentions() throws {
        let live = try decode(LabLiveResponse.self, liveJSON)
        let overview = try decode(LabOverviewResponse.self, overviewJSON)
        let brief = try decode(MarketBrief.self, briefJSON)

        let mentions = PortfolioMatcher.mentions(
            symbols: ["msft", "BAX", "VICI", "ORCL", "LLY", "AAPL"],
            live: live, overview: overview, brief: brief
        )
        let kinds = Dictionary(grouping: mentions, by: \.symbol).mapValues { $0.map(\.kind) }

        #expect(kinds["MSFT"] == [.planned])
        #expect(kinds["BAX"] == [.held])
        #expect(kinds["VICI"] == [.picked])
        #expect(kinds["ORCL"] == [.briefDown])
        #expect(kinds["LLY"] == [.briefUp])
        #expect(kinds["AAPL"] == nil)
        #expect(mentions.first { $0.symbol == "MSFT" }?.sourceName == "Mean Reversion + AI")
    }

    @Test func benchmarkHoldingIsNotASignal() throws {
        let live = try decode(LabLiveResponse.self, liveJSON)
        let overview = try decode(LabOverviewResponse.self, overviewJSON)
        let mentions = PortfolioMatcher.mentions(symbols: ["SPY"], live: live, overview: overview, brief: nil)
        // SPY is held by the benchmark (ignored) and named in an options plan (kept).
        #expect(mentions.map(\.kind) == [.planned])
        #expect(mentions.first?.source == "opt-regime-spread")
    }

    @Test func normalizesShareClassesAndOptionDescriptions() {
        #expect(PortfolioMatcher.normalize("brk-b") == "BRK.B")
        #expect(PortfolioMatcher.normalize("SPY ~728/723P 30–45d") == "SPY")
        #expect(PortfolioMatcher.mentions(symbols: [], live: nil, overview: nil, brief: nil).isEmpty)
    }
}

// MARK: - Performance maths

struct PerformanceMathTests {
    private func snapshot(_ day: String, value: Double, cost: Double, spy: Double? = nil) -> PortfolioSnapshot {
        PortfolioSnapshot(day: day, value: value, cost: cost, benchmarkClose: spy)
    }

    @Test func emptyHistoryGivesAnEmptySummary() {
        #expect(PerformanceMath.summary([]) == PerformanceSummary())
    }

    @Test func addingMoneyIsNotCountedAsAGain() {
        // Day 2 doubles the position at the same price: value and cost both double.
        let summary = PerformanceMath.summary([
            snapshot("2026-12-01", value: 1000, cost: 1000),
            snapshot("2026-12-02", value: 2000, cost: 2000),
        ])
        #expect(abs((summary.returnSinceStart ?? 1)) < 1e-9)
        #expect(summary.maxDrawdown == 0)
    }

    @Test func returnDrawdownAndBenchmarkAreComputedFromTheSeries() {
        let summary = PerformanceMath.summary([
            snapshot("2026-11-01", value: 1000, cost: 1000, spy: 700),
            snapshot("2026-11-10", value: 1200, cost: 1000, spy: 707),
            snapshot("2026-11-20", value: 900, cost: 1000, spy: 714),
            snapshot("2026-12-01", value: 1100, cost: 1000, spy: 721),
        ])
        #expect(summary.daysTracked == 4)
        #expect(abs((summary.gainPct ?? 0) - 0.10) < 1e-9)
        #expect(abs((summary.returnSinceStart ?? 0) - 0.10) < 1e-9)
        #expect(abs((summary.benchmarkSinceStart ?? 0) - 0.03) < 1e-9)
        #expect(abs((summary.excessReturn ?? 0) - 0.07) < 1e-9)
        // Peak 1.2 → trough 0.9 is a 25% fall; today 1.1 is 8.33% below the peak.
        #expect(abs((summary.maxDrawdown ?? 0) + 0.25) < 1e-9)
        #expect(abs((summary.currentDrawdown ?? 0) + (1 - 1.1 / 1.2)) < 1e-9)
        // 7 days before Dec 1 is Nov 24; the latest point on or before it is Nov 20 (0.9).
        #expect(abs((summary.change7d ?? 0) - (1.1 / 0.9 - 1)) < 1e-9)
        // 30 days back is Nov 1 exactly.
        #expect(abs((summary.change30d ?? 0) - 0.10) < 1e-9)
    }

    @Test func periodChangeIsNilUntilHistoryReachesBackFarEnough() {
        let summary = PerformanceMath.summary([
            snapshot("2026-12-01", value: 1000, cost: 1000),
            snapshot("2026-12-03", value: 1050, cost: 1000),
        ])
        #expect(summary.change7d == nil)
        #expect(summary.change30d == nil)
    }
}

@MainActor
struct PortfolioHistoryStoreTests {
    @Test func recordsOnePointPerDayAndPersists() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let morning = Date(timeIntervalSince1970: 1_796_500_000)

        let store = PortfolioHistoryStore(fileURL: url)
        store.record(value: 1000, cost: 900, benchmarkClose: 720, date: morning)
        store.record(value: 1010, cost: 900, benchmarkClose: nil, date: morning.addingTimeInterval(3600))
        store.record(value: 0, cost: 900, benchmarkClose: nil, date: morning.addingTimeInterval(86_400 * 2))

        #expect(store.snapshots.count == 1)
        #expect(store.snapshots[0].value == 1010)
        // A later refresh without a benchmark keeps the one recorded earlier that day.
        #expect(store.snapshots[0].benchmarkClose == 720)

        let reloaded = PortfolioHistoryStore(fileURL: url)
        #expect(reloaded.snapshots == store.snapshots)
    }
}

// MARK: - Alerts

@MainActor
struct MonitorTests {
    private let mentions = [
        LabMention(symbol: "MSFT", kind: .planned, source: "ai-rsi", sourceName: "Mean Reversion + AI", detail: nil),
        LabMention(symbol: "BAX", kind: .held, source: "maestro", sourceName: "Maestro", detail: nil),
        LabMention(symbol: "ORCL", kind: .briefDown, source: "brief", sourceName: "Market brief", detail: "Fell 9.4%"),
    ]

    @Test func rulesRespectThresholdsAndToggles() {
        var summary = PerformanceSummary()
        summary.currentDrawdown = -0.12
        let holdings = [
            HoldingQuote(symbol: "AAPL", dailyChangePct: 5.4),
            HoldingQuote(symbol: "TSLA", dailyChangePct: -7.0),
            HoldingQuote(symbol: "KO", dailyChangePct: 0.3),
            HoldingQuote(symbol: "NEW", dailyChangePct: nil),
        ]

        let all = MonitorRules.alerts(day: "2026-12-05", holdings: holdings, mentions: mentions, summary: summary, settings: MonitorSettings())
        #expect(all.filter { $0.kind == .priceMove }.map(\.symbol) == ["AAPL", "TSLA"])
        // "Held" mentions change slowly and are not alerted.
        #expect(all.filter { $0.kind == .strategyLab }.map(\.symbol) == ["MSFT", "ORCL"])
        #expect(all.filter { $0.kind == .drawdown }.count == 1)

        var quiet = MonitorSettings()
        quiet.priceMoveThreshold = 10
        quiet.strategyLabEnabled = false
        quiet.drawdownThreshold = 15
        #expect(MonitorRules.alerts(day: "2026-12-05", holdings: holdings, mentions: mentions, summary: summary, settings: quiet).isEmpty)
    }

    @Test func eachAlertIsRaisedOncePerDay() {
        let monitor = PortfolioMonitor(defaults: temporaryDefaults(), deliversNotifications: false)
        let holdings = [HoldingQuote(symbol: "AAPL", dailyChangePct: 6)]
        let day1 = Date(timeIntervalSince1970: 1_796_500_000)

        #expect(monitor.evaluate(holdings: holdings, mentions: [], summary: PerformanceSummary(), date: day1).count == 1)
        #expect(monitor.evaluate(holdings: holdings, mentions: [], summary: PerformanceSummary(), date: day1.addingTimeInterval(600)).isEmpty)
        #expect(monitor.evaluate(holdings: holdings, mentions: [], summary: PerformanceSummary(), date: day1.addingTimeInterval(86_400 * 2)).count == 1)
        #expect(monitor.alerts.count == 2)
    }
}

// MARK: - AI cost policy

@MainActor
struct AICostPolicyTests {
    @Test func automaticRunsWaitForTheInterval() {
        let policy = AICostPolicy(defaults: temporaryDefaults())
        let start = Date(timeIntervalSince1970: 1_796_500_000)
        #expect(policy.interval == .twelveHours)
        #expect(policy.isDue("prediction.AAPL", now: start))

        policy.recordRun("prediction.AAPL", now: start)
        #expect(!policy.isDue("prediction.AAPL", now: start.addingTimeInterval(11 * 3600)))
        #expect(policy.isDue("prediction.AAPL", now: start.addingTimeInterval(12 * 3600)))
        // A different holding has its own clock.
        #expect(policy.isDue("prediction.MSFT", now: start.addingTimeInterval(60)))
    }

    @Test func manualModeNeverRunsOnItsOwn() {
        let policy = AICostPolicy(defaults: temporaryDefaults())
        policy.interval = .manual
        #expect(!policy.isDue("never-run-before"))
    }

    @Test func countersResetEachDayAndSettingsPersist() {
        let defaults = temporaryDefaults()
        let start = Date(timeIntervalSince1970: 1_796_500_000)
        let policy = AICostPolicy(defaults: defaults)
        policy.interval = .daily
        policy.recordRun("a", calls: 5, now: start)
        policy.recordAvoided(calls: 7, now: start)
        #expect(policy.callsToday == 5)
        #expect(policy.callsAvoidedToday == 7)

        policy.recordAvoided(calls: 1, now: start.addingTimeInterval(86_400 * 2))
        #expect(policy.callsToday == 0)
        #expect(policy.callsAvoidedToday == 1)

        let reloaded = AICostPolicy(defaults: defaults)
        #expect(reloaded.interval == .daily)
        #expect(!reloaded.isDue("a", now: start.addingTimeInterval(3600)))
    }

    @Test func signatureIgnoresOrderAndCase() {
        #expect(AICostPolicy.signature(symbols: ["msft", "AAPL"]) == AICostPolicy.signature(symbols: ["aapl", "MSFT"]))
        #expect(AICostPolicy.signature(symbols: ["AAPL"]) != AICostPolicy.signature(symbols: ["AAPL", "MSFT"]))
    }
}

// MARK: - Taskin client: caching and offline behaviour

/// Answers requests from a script instead of the network and counts them.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct Reply {
        var status = 200
        var body = Data()
        var etag: String?
        var fails = false
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var replies: [String: [Reply]] = [:]
    nonisolated(unsafe) private static var seen: [String: [URLRequest]] = [:]

    static func script(host: String, _ list: [Reply]) {
        lock.lock(); defer { lock.unlock() }
        replies[host] = list
        seen[host] = []
    }

    static func requests(host: String) -> [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return seen[host] ?? []
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let host = request.url?.host ?? ""
        Self.lock.lock()
        Self.seen[host, default: []].append(request)
        let reply = (Self.replies[host]?.isEmpty == false) ? Self.replies[host]!.removeFirst() : Reply(fails: true)
        Self.lock.unlock()

        if reply.fails {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        var headers = ["Content-Type": "application/json"]
        if let etag = reply.etag { headers["ETag"] = etag }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// A clock the test can move forward.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_796_500_000)
    var now: Date { lock.lock(); defer { lock.unlock() }; return current }
    func advance(_ seconds: TimeInterval) { lock.lock(); current += seconds; lock.unlock() }
}

struct TaskinServiceTests {
    private func makeService(host: String, clock: TestClock) -> TaskinService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("taskin-\(UUID().uuidString)")
        return TaskinService(
            baseURL: URL(string: "https://\(host)/api")!,
            session: URLSession(configuration: configuration),
            cacheDirectory: directory,
            defaults: temporaryDefaults(),
            now: { clock.now }
        )
    }

    @Test func freshCopyIsServedWithoutARequest() async throws {
        let host = "fresh.test"
        let clock = TestClock()
        StubURLProtocol.script(host: host, [.init(body: liveJSON, etag: "W/\"v1\"")])
        let service = makeService(host: host, clock: clock)

        let first = try await service.fetch(.live, as: LabLiveResponse.self)
        clock.advance(10 * 60)
        let second = try await service.fetch(.live, as: LabLiveResponse.self)

        #expect(first.value.bots.count == 3)
        #expect(second.value.bots.count == 3)
        #expect(!second.isStale)
        #expect(StubURLProtocol.requests(host: host).count == 1)
        let usage = await service.usage
        #expect(usage.downloads == 1)
        #expect(usage.cacheHits == 1)
        #expect(usage.bytesDownloaded == liveJSON.count)
    }

    @Test func expiredCopyIsRevalidatedWithItsETag() async throws {
        let host = "revalidate.test"
        let clock = TestClock()
        StubURLProtocol.script(host: host, [.init(body: liveJSON, etag: "W/\"v1\""), .init(status: 304)])
        let service = makeService(host: host, clock: clock)

        _ = try await service.fetch(.live, as: LabLiveResponse.self)
        clock.advance(31 * 60)
        let second = try await service.fetch(.live, as: LabLiveResponse.self)
        // The 304 renewed the copy, so the next call is a cache hit again.
        clock.advance(60)
        _ = try await service.fetch(.live, as: LabLiveResponse.self)

        let requests = StubURLProtocol.requests(host: host)
        #expect(requests.count == 2)
        #expect(requests[0].value(forHTTPHeaderField: "If-None-Match") == nil)
        #expect(requests[1].value(forHTTPHeaderField: "If-None-Match") == "W/\"v1\"")
        #expect(second.value.bots.count == 3)
        #expect(!second.isStale)
        let usage = await service.usage
        #expect(usage.downloads == 1)
        #expect(usage.revalidations == 1)
        #expect(usage.cacheHits == 1)
    }

    @Test func offlineFallsBackToTheSavedCopyAndFlagsIt() async throws {
        let host = "offline.test"
        let clock = TestClock()
        StubURLProtocol.script(host: host, [.init(body: liveJSON), .init(fails: true), .init(body: liveJSON)])
        let service = makeService(host: host, clock: clock)

        _ = try await service.fetch(.live, as: LabLiveResponse.self)
        clock.advance(2 * 3600)
        let offline = try await service.fetch(.live, as: LabLiveResponse.self)
        #expect(offline.isStale)
        #expect(offline.value.bots.count == 3)

        // Back online: the flag clears.
        let online = try await service.fetch(.live, as: LabLiveResponse.self)
        #expect(!online.isStale)
    }

    @Test func failsCleanlyWithNothingSaved() async {
        let host = "empty.test"
        StubURLProtocol.script(host: host, [.init(fails: true), .init(status: 500)])
        let service = makeService(host: host, clock: TestClock())

        await #expect(throws: URLError.self) {
            _ = try await service.fetch(.live, as: LabLiveResponse.self)
        }
        await #expect(throws: TaskinError.self) {
            _ = try await service.fetch(.live, as: LabLiveResponse.self)
        }
    }

    @Test func rejectsAMalformedAccountSlugBeforeAnyRequest() async {
        let host = "slug.test"
        StubURLProtocol.script(host: host, [])
        let service = makeService(host: host, clock: TestClock())

        await #expect(throws: TaskinError.self) {
            _ = try await service.fetch(.botDetail(slug: "../admin"), as: LabBotDetailResponse.self)
        }
        #expect(StubURLProtocol.requests(host: host).isEmpty)
    }
}

// MARK: - Taskin quotes

struct TaskinQuoteTests {
    private let quotesJSON = """
    {"asOf":"2026-12-04","quotes":[
      {"symbol":"AAPL","date":"2026-12-04","close":241.3,"previousClose":240.2,"changePct":0.458},
      {"symbol":"BRK.B","date":"2026-12-04","close":581.95,"previousClose":null,"changePct":null}],
     "missing":["NOPE"],"delayed":true,"note":"End-of-day"}
    """.data(using: .utf8)!

    private func makeSource(host: String, clock: TestClock) -> TaskinQuoteSource {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let service = TaskinService(
            baseURL: URL(string: "https://\(host)/api")!,
            session: URLSession(configuration: configuration),
            cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("quotes-\(UUID().uuidString)"),
            defaults: UserDefaults(suiteName: "DeepTickerTests.\(UUID().uuidString)")!,
            now: { clock.now }
        )
        return TaskinQuoteSource(service: service, now: { clock.now })
    }

    @Test func onePortfolioIsOneRequestAndRepeatsAreFree() async {
        let host = "quotes.test"
        let clock = TestClock()
        StubURLProtocol.script(host: host, [.init(body: quotesJSON)])
        let source = makeSource(host: host, clock: clock)

        let first = await source.quotes(for: ["nope", "brk-b", "AAPL", "aapl"])
        #expect(first["AAPL"]?.close == 241.3)
        #expect(first["AAPL"]?.previousClose == 240.2)
        #expect(first["BRK.B"]?.previousClose == nil)
        #expect(first["NOPE"] == nil)

        // Per-symbol lookups afterwards, including the uncovered symbol, make no request.
        clock.advance(60)
        #expect(await source.quote(for: "AAPL")?.close == 241.3)
        #expect(await source.quote(for: "NOPE") == nil)

        let requests = StubURLProtocol.requests(host: host)
        #expect(requests.count == 1)
        #expect(requests.first?.url?.path == "/api/markets/quotes")
        // Symbols are normalized, de-duplicated and sorted so every device shares the CDN copy.
        #expect(requests.first?.url?.query?.removingPercentEncoding == "symbols=AAPL,BRK.B,NOPE")
    }

    @Test func aFailedRequestReturnsNothingInsteadOfThrowing() async {
        let host = "quotes-down.test"
        StubURLProtocol.script(host: host, [.init(status: 404)])
        let source = makeSource(host: host, clock: TestClock())
        #expect(await source.quotes(for: ["AAPL"]).isEmpty)
    }
}
