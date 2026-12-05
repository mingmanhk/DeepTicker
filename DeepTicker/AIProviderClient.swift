import Foundation
import SwiftUI

// MARK: - Models Namespace
// Centralized namespace for AI-related data models to avoid naming conflicts
enum Models {
    // MARK: - Stock Data
    struct AIStock: Codable, Identifiable {
        let id: UUID
        let symbol: String
        let price: Double
        let change: Double
        let changePercent: Double
        
        init(id: UUID = UUID(), symbol: String, price: Double, change: Double, changePercent: Double) {
            self.id = id
            self.symbol = symbol
            self.price = price
            self.change = change
            self.changePercent = changePercent
        }
    }
    
    // MARK: - Portfolio Insights
    struct PortfolioInsights: Codable {
        let provider: AIProvider
        let confidenceScore: Double
        let riskLevel: String
        let summary: String
        let keyInsights: [String]
        let timestamp: Date
    }
    
    // MARK: - Enhanced AI Insight
    struct EnhancedAIInsight: Codable {
        let symbol: String
        let marketSignal: AIMarketSignalData
        let technicalIndicators: TechnicalIndicators?
        let volumeAnalysis: VolumeAnalysis?
        let sentimentAnalysis: SentimentAnalysis?
        let riskFactors: [String]
        let timestamp: Date
        let provider: AIProvider
    }
    
    // MARK: - Supporting Structures
    struct AIMarketSignalData: Codable {
        let todaysProfitLikelihood: Double
        let forecastedGainPotential: Double
        let profitConfidenceScore: Double
        let projectedUpsideChance: Double
    }
    
    struct TechnicalIndicators: Codable {
        let rsi: Double?
        let macd: Double?
        let movingAverage: Double?
    }
    
    struct VolumeAnalysis: Codable {
        let currentVolume: Double?
        let averageVolume: Double?
        let volumeTrend: String?
    }
    
    struct SentimentAnalysis: Codable {
        let score: Double?
        let trend: String?
        let sources: [String]?
    }
    
    // MARK: - Error Types
    enum AIServiceError: Error, LocalizedError {
        case missingAPIKey(AIProvider)
        case invalidResponse
        case networkError(Error)
        case parsingError(String)
        
        var errorDescription: String? {
            switch self {
            case .missingAPIKey(let provider):
                return "Missing API key for \(provider.displayName)"
            case .invalidResponse:
                return "Invalid response from AI service"
            case .networkError(let error):
                return "Network error: \(error.localizedDescription)"
            case .parsingError(let details):
                return "Failed to parse response: \(details)"
            }
        }
    }
}

// Type aliases for convenience (backward compatibility)
typealias ModelAIStock = Models.AIStock
typealias ModelPortfolioInsights = Models.PortfolioInsights
typealias ModelEnhancedAIInsight = Models.EnhancedAIInsight
typealias LocalAIServiceError = Models.AIServiceError

/// Provider-agnostic interface for AI operations used across the app
protocol AIProviderClient {
    /// Generate portfolio-level insights (used for AI Summary)
    func generatePortfolioInsights(for portfolio: [ModelAIStock], prompt: String?) async throws -> ModelPortfolioInsights

    /// Generate a per-stock prediction with explicit context so results vary per symbol
    func generateStockPrediction(
        for symbol: String,
        currentPrice: Double,
        previousClose: Double,
        quantity: Double,
        prompt: String?
    ) async throws -> ModelEnhancedAIInsight?

    /// Generate a marketing briefing for the selected symbols
    func generateMarketingBriefing(for symbols: [String], customPrompt: String?) async throws -> DeepSeekManager.MarketingBriefing?
}

/// Factory that provides the appropriate client implementation for a given provider
enum AIProviderClientFactory {
    static func makeClient(for provider: AIProvider, config: SecureConfigurationManager = .shared) throws -> AIProviderClient {
        guard let _ = config.getAPIKey(for: provider) else {
            throw LocalAIServiceError.missingAPIKey(provider)
        }
        switch provider {
        case .deepSeek:
            return DeepSeekClient()
        case .openAI:
            return OpenAIClient()
        case .openRouter:
            return OpenRouterClient()
        case .qwen:
            return QwenClient()
        }
    }
}
