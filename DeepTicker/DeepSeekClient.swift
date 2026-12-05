import Foundation
import SwiftUI

struct DeepSeekClient: AIProviderClient {
    func generatePortfolioInsights(for portfolio: [Models.AIStock], prompt: String?) async throws -> Models.PortfolioInsights {
        // Map AIStock to DeepSeek stock model
        let stocks = portfolio.map { stock in
            DeepSeekManager.Stock(
                symbol: stock.symbol,
                currentPrice: stock.price,
                previousClose: max(0.01, stock.price - (stock.changePercent / 100.0) * stock.price),
                quantity: 1
            )
        }
        let analysis = try await DeepSeekManager.shared.generatePortfolioAnalysis(for: stocks)
        let confidence = max(0, min(100, analysis.confidenceScore * 100))
        return Models.PortfolioInsights(
            provider: .deepSeek,
            confidenceScore: confidence,
            riskLevel: analysis.riskLevel,
            summary: "DeepSeek portfolio analysis",
            keyInsights: ["AI-driven analysis", "Risk assessment", "Profit optimization"],
            timestamp: Date()
        )
    }

    func generateStockPrediction(for symbol: String, currentPrice: Double, previousClose: Double, quantity: Double, prompt: String?) async throws -> Models.EnhancedAIInsight? {
        let stock = DeepSeekManager.Stock(symbol: symbol, currentPrice: currentPrice, previousClose: previousClose, quantity: quantity)
        do {
            let prediction = try await DeepSeekManager.shared.generateStockPrediction(for: stock, historicalData: [])
            let baseConfidence = prediction.confidence <= 1.0 ? prediction.confidence * 100 : prediction.confidence
            let profit = max(0, min(100, prediction.profitLikelihood ?? baseConfidence))
            let gain = max(0, min(100, prediction.gainPotential ?? abs(prediction.predictedChange) * 10))
            let conf = max(0, min(100, baseConfidence))
            let upside = max(0, min(100, prediction.upsideChance ?? baseConfidence))
            let signal = Models.AIMarketSignalData(
                todaysProfitLikelihood: profit,
                forecastedGainPotential: gain,
                profitConfidenceScore: conf,
                projectedUpsideChance: upside
            )
            return Models.EnhancedAIInsight(
                symbol: symbol,
                marketSignal: signal,
                technicalIndicators: nil,
                volumeAnalysis: nil,
                sentimentAnalysis: nil,
                riskFactors: ["Market volatility", "Sector rotation risk"],
                timestamp: prediction.timestamp,
                provider: .deepSeek
            )
        } catch {
            print("DeepSeek prediction error for \(symbol): \(error)")
            return nil
        }
    }

    func generateMarketingBriefing(for symbols: [String], customPrompt: String?) async throws -> DeepSeekManager.MarketingBriefing? {
        let stocks = symbols.map { DeepSeekManager.Stock(symbol: $0, currentPrice: 150, previousClose: 148, quantity: 1) }
        return try await DeepSeekManager.shared.generateMarketingBriefing(for: stocks, customPrompt: customPrompt ?? SettingsManager.defaultAIMarketingBriefingPrompt)
    }
}
