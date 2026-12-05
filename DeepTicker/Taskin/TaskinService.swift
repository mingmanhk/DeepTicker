import Foundation

/// The Taskin endpoints DeepTicker reads. All are public, read-only and free:
/// the server computes them once a day for every visitor, so the app spends
/// no AI or market-data quota of its own to show them.
nonisolated enum TaskinEndpoint: Sendable, Hashable {
    case live
    case overview
    case signalOutcomes
    case marketBrief
    case botDetail(slug: String)
    /// End-of-day closes for up to 50 symbols.
    case quotes(symbols: [String])

    var path: String {
        switch self {
        case .live: return "strategy-lab/live"
        case .overview: return "strategy-lab/overview"
        case .signalOutcomes: return "strategy-lab/signal-outcomes"
        case .marketBrief: return "markets/brief"
        case .botDetail(let slug): return "strategy-lab/live/\(slug)"
        case .quotes: return "markets/quotes"
        }
    }

    var queryItems: [URLQueryItem] {
        switch self {
        // Sorted, so the same holdings always produce the same URL and share the CDN's copy.
        case .quotes(let symbols): return [URLQueryItem(name: "symbols", value: symbols.sorted().joined(separator: ","))]
        default: return []
        }
    }

    var cacheKey: String {
        let base = path.replacingOccurrences(of: "/", with: "_")
        if case .quotes(let symbols) = self {
            return base + "_" + symbols.sorted().joined(separator: "_").replacingOccurrences(of: ".", with: "-")
        }
        return base
    }

    /// How long a saved copy is shown before the app asks the server again.
    /// The data changes once per trading day (plus hourly position checks),
    /// so anything shorter only burns battery and bandwidth.
    var maxAge: TimeInterval {
        switch self {
        case .live, .overview, .botDetail: return 30 * 60
        case .marketBrief: return 60 * 60
        case .quotes: return 10 * 60
        case .signalOutcomes: return 6 * 60 * 60
        }
    }
}

nonisolated struct TaskinPayload<Value: Sendable>: Sendable {
    let value: Value
    let fetchedAt: Date
    /// True when the network failed and an older saved copy was returned.
    let isStale: Bool
}

/// Request counters shown in Settings, so the saving is visible.
nonisolated struct TaskinUsage: Codable, Sendable, Equatable {
    var downloads = 0
    var revalidations = 0
    var cacheHits = 0
    var bytesDownloaded = 0

    var requestsAvoided: Int { cacheHits }
}

nonisolated enum TaskinError: LocalizedError {
    case badStatus(Int)
    case invalidSlug

    var errorDescription: String? {
        switch self {
        case .badStatus(let code): return "Taskin returned an unexpected response (\(code))."
        case .invalidSlug: return "That strategy account does not exist."
        }
    }
}

nonisolated private struct TaskinCacheMeta: Codable, Sendable {
    var etag: String?
    var fetchedAt: Date
}

nonisolated private struct TaskinCacheEntry: Sendable {
    let data: Data
    let meta: TaskinCacheMeta
}

/// Reads Taskin's public API with an on-disk cache.
///
/// Each response is stored with its ETag. A fresh copy is served without any
/// request; an expired one is revalidated with `If-None-Match`, which costs a
/// few hundred bytes when nothing changed; and if the network is down the
/// last copy is returned and flagged as stale.
actor TaskinService {
    static let shared = TaskinService()
    nonisolated static let siteURL = URL(string: "https://taskin.app")!

    private let baseURL: URL
    private let session: URLSession
    private let cacheDirectory: URL
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private var inFlight: [String: Task<TaskinCacheEntry, Error>] = [:]
    private var staleKeys: Set<String> = []
    private(set) var usage: TaskinUsage

    private static let usageKey = "taskin.usage"

    init(
        baseURL: URL = URL(string: "https://taskin.app/api")!,
        session: URLSession? = nil,
        cacheDirectory: URL? = nil,
        defaults: UserDefaults = .standard,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.baseURL = baseURL
        self.defaults = defaults
        self.now = now

        if let session {
            self.session = session
        } else {
            // The app keeps its own cache, so URLSession's is switched off.
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.timeoutIntervalForRequest = 15
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }

        let directory = cacheDirectory
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Taskin", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.cacheDirectory = directory

        if let data = defaults.data(forKey: Self.usageKey),
           let saved = try? JSONDecoder().decode(TaskinUsage.self, from: data) {
            usage = saved
        } else {
            usage = TaskinUsage()
        }
    }

    // MARK: - Public

    func fetch<Value: Decodable & Sendable>(
        _ endpoint: TaskinEndpoint,
        as type: Value.Type = Value.self,
        forceRefresh: Bool = false
    ) async throws -> TaskinPayload<Value> {
        if case .botDetail(let slug) = endpoint,
           slug.range(of: "^[a-z0-9-]{1,64}$", options: .regularExpression) == nil {
            throw TaskinError.invalidSlug
        }

        let entry = try await entry(for: endpoint, forceRefresh: forceRefresh)
        do {
            let value = try JSONDecoder().decode(Value.self, from: entry.data)
            return TaskinPayload(
                value: value,
                fetchedAt: entry.meta.fetchedAt,
                isStale: staleKeys.contains(endpoint.cacheKey)
            )
        } catch {
            // A copy that no longer decodes is useless; drop it so the next call downloads again.
            removeCache(for: endpoint.cacheKey)
            throw error
        }
    }

    func clearCache() {
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        staleKeys.removeAll()
    }

    // MARK: - Cache and network

    private func entry(for endpoint: TaskinEndpoint, forceRefresh: Bool) async throws -> TaskinCacheEntry {
        let key = endpoint.cacheKey
        let cached = readCache(for: key)

        if let cached, !forceRefresh,
           now().timeIntervalSince(cached.meta.fetchedAt) < endpoint.maxAge {
            usage.cacheHits += 1
            saveUsage()
            return cached
        }

        // Several screens can ask for the same endpoint at once; they share one request.
        if let running = inFlight[key] {
            return try await running.value
        }
        let task = Task { try await self.load(endpoint, cached: cached) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        return try await task.value
    }

    private func load(_ endpoint: TaskinEndpoint, cached: TaskinCacheEntry?) async throws -> TaskinCacheEntry {
        let key = endpoint.cacheKey
        var url = baseURL.appendingPathComponent(endpoint.path)
        if !endpoint.queryItems.isEmpty { url.append(queryItems: endpoint.queryItems) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let etag = cached?.meta.etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TaskinError.badStatus(-1) }

            if http.statusCode == 304, let cached {
                let entry = TaskinCacheEntry(
                    data: cached.data,
                    meta: TaskinCacheMeta(etag: cached.meta.etag, fetchedAt: now())
                )
                writeMeta(entry.meta, for: key)
                staleKeys.remove(key)
                usage.revalidations += 1
                saveUsage()
                return entry
            }

            guard http.statusCode == 200 else { throw TaskinError.badStatus(http.statusCode) }

            let entry = TaskinCacheEntry(
                data: data,
                meta: TaskinCacheMeta(etag: http.value(forHTTPHeaderField: "ETag"), fetchedAt: now())
            )
            writeCache(entry, for: key)
            staleKeys.remove(key)
            usage.downloads += 1
            usage.bytesDownloaded += data.count
            saveUsage()
            return entry
        } catch {
            // Offline or server trouble: yesterday's numbers are better than an empty screen.
            if let cached {
                staleKeys.insert(key)
                return cached
            }
            throw error
        }
    }

    private func dataURL(for key: String) -> URL { cacheDirectory.appendingPathComponent("\(key).json") }
    private func metaURL(for key: String) -> URL { cacheDirectory.appendingPathComponent("\(key).meta") }

    private func readCache(for key: String) -> TaskinCacheEntry? {
        guard let data = try? Data(contentsOf: dataURL(for: key)),
              let metaData = try? Data(contentsOf: metaURL(for: key)),
              let meta = try? JSONDecoder().decode(TaskinCacheMeta.self, from: metaData) else { return nil }
        return TaskinCacheEntry(data: data, meta: meta)
    }

    private func writeCache(_ entry: TaskinCacheEntry, for key: String) {
        try? entry.data.write(to: dataURL(for: key), options: .atomic)
        writeMeta(entry.meta, for: key)
    }

    private func writeMeta(_ meta: TaskinCacheMeta, for key: String) {
        if let data = try? JSONEncoder().encode(meta) {
            try? data.write(to: metaURL(for: key), options: .atomic)
        }
    }

    private func removeCache(for key: String) {
        try? FileManager.default.removeItem(at: dataURL(for: key))
        try? FileManager.default.removeItem(at: metaURL(for: key))
    }

    private func saveUsage() {
        if let data = try? JSONEncoder().encode(usage) {
            defaults.set(data, forKey: Self.usageKey)
        }
    }
}
