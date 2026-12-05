import Foundation
import SwiftUI

struct OpenRouterClient: AIProviderClient {
    private var apiKey: String? { SecureConfigurationManager.shared.getAPIKey(for: .openRouter) }
    private let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
    // Choose a default router model; can be customized via settings if needed
    private let defaultModel = "openai/gpt-4o-mini"

    func generatePortfolioInsights(for portfolio: [Models.AIStock], prompt: String?) async throws -> Models.PortfolioInsights {
        guard let key = apiKey else { throw Models.AIServiceError.missingAPIKey(.openRouter) }
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let symbols = portfolio.map { $0.symbol }.joined(separator: ", ")
        let userContent = "Analyze portfolio: [\(symbols)]. Return JSON with confidence_score (0-100) and risk_level (Low/Medium/High)."
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        struct InsightsJSON: Codable { let insights: Inner; struct Inner: Codable { let confidence_score: Double; let risk_level: String } }
        if let parsed: InsightsJSON = decodeJSON(InsightsJSON.self, from: content) {
            let confidence = min(max(parsed.insights.confidence_score, 0), 100)
            let risk = parsed.insights.risk_level
            return Models.PortfolioInsights(provider: .openRouter, confidenceScore: confidence, riskLevel: risk, summary: "OpenRouter portfolio analysis", keyInsights: ["Ensemble consensus"], timestamp: Date())
        } else {
            #if DEBUG
            print("[OpenRouterClient] Failed to parse insights JSON. Raw content:\n\(content)")
            #endif
            let confidence = extractConfidence(from: content)
            let risk = extractRisk(from: content)
            return Models.PortfolioInsights(provider: .openRouter, confidenceScore: confidence, riskLevel: risk, summary: "OpenRouter portfolio analysis", keyInsights: ["Ensemble consensus"], timestamp: Date())
        }
    }

    func generateStockPrediction(for symbol: String, currentPrice: Double, previousClose: Double, quantity: Double, prompt: String?) async throws -> Models.EnhancedAIInsight? {
        guard let key = apiKey else { throw Models.AIServiceError.missingAPIKey(.openRouter) }
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .prediction)
        let userContent = """
        Analyze \(symbol) stock with current price $\(currentPrice) and previous close $\(previousClose).
        
        Return ONLY a JSON object with these exact fields (all values 0-100):
        {
          "direction": "up or down",
          "confidence": 75.0,
          "predictedChange": 2.5,
          "profitLikelihood": 70.0,
          "gainPotential": 65.0,
          "upsideChance": 68.0
        }
        """
        
        print("📤 [OpenRouter] Requesting prediction for \(symbol)")
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        print("📥 [OpenRouter] Raw response for \(symbol):\n\(content)")
        
        let parsed = parseStockJSON(from: content)
        guard let p = parsed else {
            print("❌ [OpenRouter] Failed to parse JSON for \(symbol)")
            return nil
        }
        
        print("✅ [OpenRouter] Successfully parsed prediction for \(symbol): confidence=\(p.confidence), profit=\(p.profitLikelihood ?? -1)")
        
        let signal = Models.AIMarketSignalData(
            todaysProfitLikelihood: clamp01to100(p.profitLikelihood ?? p.confidence),
            forecastedGainPotential: clamp01to100(p.gainPotential ?? abs(p.predictedChange) * 10),
            profitConfidenceScore: clamp01to100(p.confidence),
            projectedUpsideChance: clamp01to100(p.upsideChance ?? p.confidence)
        )
        return Models.EnhancedAIInsight(symbol: symbol, marketSignal: signal, technicalIndicators: nil, volumeAnalysis: nil, sentimentAnalysis: nil, riskFactors: ["OpenRouter ensemble"], timestamp: Date(), provider: .openRouter)
    }

    func generateMarketingBriefing(for symbols: [String], customPrompt: String?) async throws -> DeepSeekManager.MarketingBriefing? {
        guard let key = apiKey else { 
            print("❌ [OpenRouter] Missing API key for marketing briefing")
            throw Models.AIServiceError.missingAPIKey(.openRouter) 
        }
        
        print("📤 [OpenRouter] Generating marketing briefing for: \(symbols.joined(separator: ", "))")
        
        let systemPrompt = customPrompt ?? SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let userContent = """
        Create a comprehensive marketing briefing for these stocks: \(symbols.joined(separator: ", ")).
        
        Return ONLY a JSON object with these exact fields:
        {
          "overview": "Overall market situation and portfolio outlook",
          "keyDrivers": "Main factors driving performance",
          "highlightsAndActivity": "Notable highlights and recent activity",
          "riskFactors": "Key risks to be aware of"
        }
        """
        
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        
        print("📥 [OpenRouter] Received marketing briefing response: \(content.count) characters")
        
        guard let briefing = parseBriefing(from: content) else {
            print("❌ [OpenRouter] Failed to parse marketing briefing JSON")
            print("📄 [OpenRouter] Raw response:\n\(content)")
            return nil
        }
        
        print("✅ [OpenRouter] Successfully parsed marketing briefing")
        return briefing
    }

    // MARK: - Parsing helpers (same as OpenAI client)

    private func extractConfidence(from text: String) -> Double {
        let pattern = "confidence_score\\D+(\\d{1,3})"
        if let match = text.range(of: pattern, options: .regularExpression) {
            let numStr = String(text[match]).components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
            if let value = Double(numStr) { return min(max(value, 0), 100) }
        }
        return 50
    }

    private func extractRisk(from text: String) -> String {
        for level in ["Low", "Medium", "High"] {
            if text.localizedCaseInsensitiveContains(level) { return level }
        }
        return "Medium"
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
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            direction = try container.decodeIfPresent(String.self, forKey: .direction)
            confidence = try container.decode(Double.self, forKey: .confidence)
            
            // Try both snake_case and camelCase for predictedChange
            if let val = try? container.decode(Double.self, forKey: .predictedChange) {
                predictedChange = val
            } else if let val = try? container.decode(Double.self, forKey: CodingKeys(stringValue: "predictedChange")!) {
                predictedChange = val
            } else {
                predictedChange = 0.0
            }
            
            profitLikelihood = try container.decodeIfPresent(Double.self, forKey: .profitLikelihood)
            gainPotential = try container.decodeIfPresent(Double.self, forKey: .gainPotential)
            upsideChance = try container.decodeIfPresent(Double.self, forKey: .upsideChance)
        }
    }

    private func parseStockJSON(from text: String) -> StockJSON? {
        guard let parsed: StockJSON = decodeJSON(StockJSON.self, from: text) else {
            print("❌ [OpenRouter] JSON parsing failed for text:\n\(text)")
            return nil
        }
        return parsed
    }

    private func parseBriefing(from text: String) -> DeepSeekManager.MarketingBriefing? {
        print("🔍 [OpenRouter] Attempting to parse marketing briefing JSON")
        
        struct Briefing: Codable { 
            let overview: String
            let keyDrivers: String
            let highlightsAndActivity: String
            let riskFactors: String
        }
        
        guard let brief: Briefing = decodeJSON(Briefing.self, from: text) else {
            print("❌ [OpenRouter] Failed to decode marketing briefing")
            
            // Try to find and print the JSON part
            if let jsonPart = largestJSONObject(in: text) {
                print("📄 [OpenRouter] Largest JSON found:\n\(jsonPart)")
            } else {
                print("📄 [OpenRouter] No JSON object found in response")
            }
            
            return nil
        }
        
        print("✅ [OpenRouter] Successfully decoded marketing briefing")
        print("   Overview length: \(brief.overview.count)")
        print("   Key Drivers length: \(brief.keyDrivers.count)")
        print("   Highlights length: \(brief.highlightsAndActivity.count)")
        print("   Risk Factors length: \(brief.riskFactors.count)")
        
        return DeepSeekManager.MarketingBriefing(
            overview: brief.overview,
            keyDrivers: brief.keyDrivers,
            highlightsAndActivity: brief.highlightsAndActivity,
            riskFactors: brief.riskFactors,
            timestamp: Date()
        )
    }

    private func clamp01to100(_ v: Double) -> Double { v <= 1 ? v * 100 : min(max(v, 0), 100) }

    // MARK: - Robust JSON helpers
    private func stripCodeFences(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstNewline = s.firstIndex(of: "\n") { s = String(s[s.index(after: firstNewline)...]) } else { s = s.replacingOccurrences(of: "```", with: "") }
        }
        if s.hasSuffix("```") {
            if let range = s.range(of: "```", options: .backwards) { s.removeSubrange(range) }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func largestJSONObject(in text: String) -> String? {
        let chars = Array(text)
        var stack: [Int] = []
        var best: (Int, Int)?
        for (i, c) in chars.enumerated() {
            if c == "{" { stack.append(i) }
            else if c == "}" {
                if let start = stack.popLast() {
                    if best == nil || (i - start) > (best!.1 - best!.0) { best = (start, i) }
                }
            }
        }
        if let b = best { return String(chars[b.0...b.1]) }
        return nil
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        if let data = text.data(using: .utf8), let decoded = try? JSONDecoder().decode(T.self, from: data) { return decoded }
        let stripped = stripCodeFences(text)
        if let data = stripped.data(using: .utf8), let decoded = try? JSONDecoder().decode(T.self, from: data) { return decoded }
        if let json = largestJSONObject(in: text), let data = json.data(using: .utf8), let decoded = try? JSONDecoder().decode(T.self, from: data) { return decoded }
        return nil
    }
}
