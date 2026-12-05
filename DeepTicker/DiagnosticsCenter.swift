import Foundation
import SwiftUI
import Combine

@MainActor
final class DiagnosticsCenter: ObservableObject {
    static let shared = DiagnosticsCenter()

    // MARK: - Settings
    @Published var diagnosticsEnabled: Bool = false
    @Published var redactSensitiveData: Bool = true
    @Published var persistLogs: Bool = false
    @Published var includeBodies: Bool = false

    // Retention
    @Published var maxEntries: Int = 2000
    @Published var maxAgeDays: Int = 7
    @Published var maxSizeMB: Int = 5

    // Developer unlock (hidden 7-tap)
    @Published var developerUnlocked: Bool = false

    // MARK: - Logs
    @Published private(set) var entries: [DiagnosticsEntry] = []

    private var persistenceURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("DiagnosticsLogs.json")
    }

    private init() {
        loadSettings()
        cleanupIfNeeded()
        DiagnosticsBootstrapper.setGlobalInterception(enabled: diagnosticsEnabled)
    }

    // MARK: - Logging
    @discardableResult
    func logRequest(provider: DiagnosticsProvider, category: DiagnosticsCategory, title: String, request: DiagnosticsPayload) -> UUID {
        guard diagnosticsEnabled else { return UUID() }
        let entry = DiagnosticsEntry(provider: provider, category: category, title: title, request: request)
        entries.append(entry)
        enforceRetention()
        persistIfNeeded()
        return entry.id
    }

    func logResponse(id: UUID, statusCode: Int, duration: TimeInterval, response: DiagnosticsPayload) {
        guard diagnosticsEnabled else { return }
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].status = (200..<400).contains(statusCode) ? .success : .error
        entries[index].statusCode = statusCode
        entries[index].duration = duration
        entries[index].response = response
        enforceRetention()
        persistIfNeeded()
    }

    func logError(id: UUID, error: Error) {
        guard diagnosticsEnabled else { return }
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].status = .error
        entries[index].errorDescription = String(describing: error)
        enforceRetention()
        persistIfNeeded()
    }

    func clear() {
        entries.removeAll()
        persistIfNeeded()
    }

    // MARK: - Export
    func exportJSON(redacted: Bool = true) -> Data? {
        let currentIncludeBodies = includeBodies
        let currentRedactSensitiveData = redactSensitiveData
        let currentDiagnosticsEnabled = diagnosticsEnabled
        let currentMaxEntries = maxEntries
        let currentMaxAgeDays = maxAgeDays
        let currentMaxSizeMB = maxSizeMB

        let dateFormatter = ISO8601DateFormatter()
        // Build metadata
        let metadata: [String: Any] = [
            "generatedAt": dateFormatter.string(from: Date()),
            "appVersion": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            "build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
            "platform": ProcessInfo.processInfo.operatingSystemVersionString,
            "settings": [
                "diagnosticsEnabled": currentDiagnosticsEnabled,
                "redactSensitiveData": currentRedactSensitiveData,
                "persistLogs": persistLogs,
                "includeBodies": currentIncludeBodies,
                "maxEntries": currentMaxEntries,
                "maxAgeDays": currentMaxAgeDays,
                "maxSizeMB": currentMaxSizeMB
            ]
        ]

        let exportEntries: [[String: Any]] = entries.map { entry in
            var dict: [String: Any] = [
                "id": entry.id.uuidString,
                "provider": entry.provider.rawValue,
                "category": entry.category.rawValue,
                "title": entry.title,
                "createdAt": dateFormatter.string(from: entry.createdAt),
                "status": entry.status.rawValue,
            ]
            if let duration = entry.duration { dict["duration"] = duration }
            if let code = entry.statusCode { dict["statusCode"] = code }
            if let err = entry.errorDescription { dict["error"] = err }

            @MainActor func payloadDict(_ p: DiagnosticsPayload?) -> [String: Any]? {
                guard let p else { return nil }
                let processed = DiagnosticsExportHelper.process(
                    headers: p.headers,
                    body: p.body,
                    redacted: redacted,
                    redactSensitiveData: currentRedactSensitiveData,
                    includeBodies: currentIncludeBodies
                )
                var out: [String: Any] = [:]
                if let url = p.url { out["url"] = url }
                if let method = p.method { out["method"] = method }
                if !processed.0.isEmpty { out["headers"] = processed.0 }
                if let body = processed.1, let bodyString = String(data: body, encoding: .utf8) {
                    out["body"] = bodyString
                }
                return out
            }

            if let req = payloadDict(entry.request) { dict["request"] = req }
            if let res = payloadDict(entry.response) { dict["response"] = res }
            return dict
        }

        let top: [String: Any] = [
            "metadata": metadata,
            "entries": exportEntries
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: top, options: [.prettyPrinted, .withoutEscapingSlashes])
            return data
        } catch {
            return nil
        }
    }

    // MARK: - Retention
    private func enforceRetention() {
        // Cap by count
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        // Cap by age
        let maxAge = TimeInterval(maxAgeDays * 24 * 60 * 60)
        let cutoff = Date().addingTimeInterval(-maxAge)
        entries.removeAll { $0.createdAt < cutoff }
        // Cap by total size (rough estimation using body sizes)
        var estimatedBytes = 0
        for e in entries {
            estimatedBytes += (e.request?.body?.count ?? 0)
            estimatedBytes += (e.response?.body?.count ?? 0)
        }
        let maxBytes = maxSizeMB * 1024 * 1024
        while estimatedBytes > maxBytes && !entries.isEmpty {
            let removed = entries.removeFirst()
            estimatedBytes -= (removed.request?.body?.count ?? 0)
            estimatedBytes -= (removed.response?.body?.count ?? 0)
        }
    }

    func cleanupIfNeeded() {
        enforceRetention()
    }

    // MARK: - Persistence
    private func persistIfNeeded() {
        if persistLogs {
            let entriesSnapshot = self.entries
            Task.detached(priority: .utility) {
                do {
                    let data = try JSONEncoder().encode(entriesSnapshot)
                    try await data.write(to: self.persistenceURL, options: [.atomic])
                } catch {
                    // silently ignore persistence errors
                }
                await MainActor.run {
                    self.cleanupIfNeeded()
                }
            }
        } else {
            if FileManager.default.fileExists(atPath: persistenceURL.path) {
                try? FileManager.default.removeItem(at: persistenceURL)
            }
            cleanupIfNeeded()
        }
    }

    // MARK: - Settings persistence
    private func loadSettings() {
        let d = UserDefaults.standard
        diagnosticsEnabled = d.bool(forKey: "DiagnosticsEnabled")
        redactSensitiveData = d.object(forKey: "DiagnosticsRedact") as? Bool ?? true
        persistLogs = d.bool(forKey: "DiagnosticsPersist")
        includeBodies = d.object(forKey: "DiagnosticsIncludeBodies") as? Bool ?? false
        maxEntries = d.object(forKey: "DiagnosticsMaxEntries") as? Int ?? 2000
        maxAgeDays = d.object(forKey: "DiagnosticsMaxAgeDays") as? Int ?? 7
        maxSizeMB = d.object(forKey: "DiagnosticsMaxSizeMB") as? Int ?? 5
        developerUnlocked = d.bool(forKey: "DiagnosticsDevUnlocked")

        if persistLogs {
            if let data = try? Data(contentsOf: persistenceURL) {
                if let loadedEntries = try? JSONDecoder().decode([DiagnosticsEntry].self, from: data) {
                    entries = loadedEntries
                }
            }
        }
    }

    func saveSettings() {
        let d = UserDefaults.standard
        d.set(diagnosticsEnabled, forKey: "DiagnosticsEnabled")
        d.set(redactSensitiveData, forKey: "DiagnosticsRedact")
        d.set(persistLogs, forKey: "DiagnosticsPersist")
        d.set(includeBodies, forKey: "DiagnosticsIncludeBodies")
        d.set(maxEntries, forKey: "DiagnosticsMaxEntries")
        d.set(maxAgeDays, forKey: "DiagnosticsMaxAgeDays")
        d.set(maxSizeMB, forKey: "DiagnosticsMaxSizeMB")
        d.set(developerUnlocked, forKey: "DiagnosticsDevUnlocked")
    }
}
