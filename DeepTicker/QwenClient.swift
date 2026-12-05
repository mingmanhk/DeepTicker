import Foundation
import SwiftUI

struct QwenClient: AIProviderClient {
    private var apiKey: String? { SecureConfigurationManager.shared.getAPIKey(for: .qwen) }
    private let endpoint = URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions")!
    // Using a reliable Qwen model identifier
    private let defaultModel = "qwen-plus" 

    func generatePortfolioInsights(for portfolio: [Models.AIStock], prompt: String?) async throws -> Models.PortfolioInsights {
        guard let key = apiKey else { throw Models.AIServiceError.missingAPIKey(.qwen) }
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let symbols = portfolio.map { $0.symbol }.joined(separator: ", ")
        
        // Strict JSON prompt
        let userContent = """
        Analyze portfolio: [\(symbols)]. 
        Return ONLY a JSON object with this exact structure:
        {
          "insights": {
            "confidence_score": 75.0,
            "risk_level": "Medium"
          }
        }
        """
        
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        
        struct PortfolioResponse: Codable {
            struct Insights: Codable {
                let confidenceScore: Double
                let riskLevel: String
                enum CodingKeys: String, CodingKey {
                    case confidenceScore = "confidence_score"
                    case riskLevel = "risk_level"
                }
            }
            let insights: Insights
        }
        
        if let parsed = AIClientHelpers.decodeJSON(PortfolioResponse.self, from: content) {
            let confidence = min(max(parsed.insights.confidenceScore, 0), 100)
            let risk = parsed.insights.riskLevel
            return Models.PortfolioInsights(
                provider: .qwen, 
                confidenceScore: confidence, 
                riskLevel: risk, 
                summary: "Qwen AI portfolio analysis completed.", 
                keyInsights: ["Qwen-Plus Analysis"], 
                timestamp: Date()
            )
        } else {
            #if DEBUG
            print("[QwenClient] Failed to parse insights JSON. Raw content:\n\(content)")
            #endif
            let confidence = extractConfidence(from: content)
            let risk = extractRisk(from: content)
            return Models.PortfolioInsights(
                provider: .qwen, 
                confidenceScore: confidence, 
                riskLevel: risk, 
                summary: "Qwen analysis (fallback)", 
                keyInsights: ["Fallback Analysis"], 
                timestamp: Date()
            )
        }
    }

    func generateStockPrediction(for symbol: String, currentPrice: Double, previousClose: Double, quantity: Double, prompt: String?) async throws -> Models.EnhancedAIInsight? {
        guard let key = apiKey else { throw Models.AIServiceError.missingAPIKey(.qwen) }
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .prediction)
        
        // Explicit prompt for Qwen to ensure JSON adherence
        let userContent = """
        Analyze \(symbol) (Price: $\(currentPrice)).
        Return ONLY valid JSON:
        {
          "direction": "up",
          "confidence": 75.0,
          "predicted_change": 2.5,
          "profit_likelihood": 70.0,
          "gain_potential": 65.0,
          "upside_chance": 68.0
        }
        """
        
        print("📤 [Qwen] Requesting prediction for \(symbol)")
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        print("📥 [Qwen] Raw response for \(symbol):\n\(content)")
        
        let parsed = parseStockJSON(from: content)
        guard let p = parsed else {
            print("❌ [Qwen] Failed to parse JSON for \(symbol)")
            return nil
        }
        
        print("✅ [Qwen] Successfully parsed prediction for \(symbol)")
        
        let signal = Models.AIMarketSignalData(
            todaysProfitLikelihood: clamp01to100(p.profitLikelihood ?? p.confidence),
            forecastedGainPotential: clamp01to100(p.gainPotential ?? abs(p.predictedChange) * 10),
            profitConfidenceScore: clamp01to100(p.confidence),
            projectedUpsideChance: clamp01to100(p.upsideChance ?? p.confidence)
        )
        return Models.EnhancedAIInsight(symbol: symbol, marketSignal: signal, technicalIndicators: nil, volumeAnalysis: nil, sentimentAnalysis: nil, riskFactors: ["Qwen Reasoning"], timestamp: Date(), provider: .qwen)
    }

    func generateMarketingBriefing(for symbols: [String], customPrompt: String?) async throws -> DeepSeekManager.MarketingBriefing? {
        guard let key = apiKey else {
            print("❌ [Qwen] Missing API key for marketing briefing")
            throw Models.AIServiceError.missingAPIKey(.qwen)
        }
        
        print("📤 [Qwen] Generating marketing briefing for: \(symbols.joined(separator: ", "))")
        
        let systemPrompt = customPrompt ?? SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let userContent = """
        Create a marketing briefing for: \(symbols.joined(separator: ", ")).
        Return ONLY valid JSON with keys: "overview", "key_drivers", "highlights_and_activity", "risk_factors".
        """
        
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        
        print("📥 [Qwen] Received marketing briefing response: \(content.count) characters")
        
        guard let briefing = parseBriefing(from: content) else {
            print("❌ [Qwen] Failed to parse marketing briefing JSON")
            #if DEBUG
            print("📄 [Qwen] Raw response:\n\(content)")
            #endif
            return nil
        }
        
        print("✅ [Qwen] Successfully parsed marketing briefing")
        return briefing
    }

    // MARK: - Parsing helpers

    private func extractConfidence(from text: String) -> Double {
        AIClientHelpers.extractConfidence(from: text)
    }

    private func extractRisk(from text: String) -> String {
        AIClientHelpers.extractRisk(from: text)
    }

    private struct StockJSON: Codable {
        let direction: String?
        let confidence: Double
        let predictedChange: Double
        let profitLikelihood: Double?
        let gainPotential: Double?
        let upsideChance: Double?
        
        enum CodingKeys: String, CodingKey {
            case direction
            case confidence
            case predictedChange = "predicted_change"
            case profitLikelihood = "profit_likelihood"
            case gainPotential = "gain_potential"
            case upsideChance = "upside_chance"
        }
    }

    private func parseStockJSON(from text: String) -> StockJSON? {
        return AIClientHelpers.decodeJSON(StockJSON.self, from: text)
    }

    private func parseBriefing(from text: String) -> DeepSeekManager.MarketingBriefing? {
        struct BriefingJSON: Codable {
            let overview: String
            let keyDrivers: String
            let highlightsAndActivity: String
            let riskFactors: String
            
            enum CodingKeys: String, CodingKey {
                case overview
                case keyDrivers = "key_drivers"
                case highlightsAndActivity = "highlights_and_activity"
                case riskFactors = "risk_factors"
            }
        }
        
        guard let brief = AIClientHelpers.decodeJSON(BriefingJSON.self, from: text) else {
            return nil
        }
        
        return DeepSeekManager.MarketingBriefing(
            overview: brief.overview,
            keyDrivers: brief.keyDrivers,
            highlightsAndActivity: brief.highlightsAndActivity,
            riskFactors: brief.riskFactors,
            timestamp: Date()
        )
    }

    private func clamp01to100(_ v: Double) -> Double { AIClientHelpers.clamp01to100(v) }
    
    // Helper for decoding
    private func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        AIClientHelpers.decodeJSON(type, from: text)
    }
}
