import Foundation
import SwiftUI

public enum DiagnosticsProvider: String, CaseIterable, Identifiable, Sendable, Codable {
    case openAI = "OpenAI"
    case deepSeek = "DeepSeek"
    case qwen = "Qwen"
    case openRouter = "OpenRouter"
    case yahoo = "Yahoo"
    case alpha = "AlphaVantage"
    case other = "Other"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .openAI: return .purple
        case .deepSeek: return .indigo
        case .qwen: return .orange
        case .openRouter: return .teal
        case .yahoo: return TaskinTheme.primary
        case .alpha: return TaskinTheme.success
        case .other: return .gray
        }
    }
}

public enum DiagnosticsCategory: String, CaseIterable, Identifiable, Sendable, Codable {
    case llm = "LLM"
    case marketData = "Market Data"
    case other = "Other"

    public var id: String { rawValue }
}

public enum DiagnosticsStatus: String, CaseIterable, Identifiable, Sendable, Codable {
    case pending = "Pending"
    case success = "Success"
    case error = "Error"

    public var id: String { rawValue }
}

public struct DiagnosticsPayload: Codable, Sendable {
    public var url: String?
    public var method: String?
    public var headers: [String: String]
    public var body: Data?

    public init(url: String? = nil, method: String? = nil, headers: [String: String] = [:], body: Data? = nil) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }
}

public struct DiagnosticsEntry: Identifiable, Codable, Sendable {
    public let id: UUID
    public var provider: DiagnosticsProvider
    public var category: DiagnosticsCategory
    public var title: String
    public var createdAt: Date
    public var duration: TimeInterval?
    public var status: DiagnosticsStatus

    public var request: DiagnosticsPayload?
    public var response: DiagnosticsPayload?
    public var statusCode: Int?
    public var errorDescription: String?

    public init(
        id: UUID = UUID(),
        provider: DiagnosticsProvider,
        category: DiagnosticsCategory,
        title: String,
        createdAt: Date = Date(),
        duration: TimeInterval? = nil,
        status: DiagnosticsStatus = .pending,
        request: DiagnosticsPayload? = nil,
        response: DiagnosticsPayload? = nil,
        statusCode: Int? = nil,
        errorDescription: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.category = category
        self.title = title
        self.createdAt = createdAt
        self.duration = duration
        self.status = status
        self.request = request
        self.response = response
        self.statusCode = statusCode
        self.errorDescription = errorDescription
    }
}
