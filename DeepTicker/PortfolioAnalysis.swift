import Foundation

/// Shared portfolio analysis model used across the app.
/// Consolidates previous nested definitions inside DeepSeek managers.
public struct PortfolioAnalysis: Identifiable, Codable, Equatable {
    public let id: UUID
    public let confidenceScore: Double
    public let riskLevel: String

    public init(id: UUID = UUID(), confidenceScore: Double, riskLevel: String) {
        self.id = id
        self.confidenceScore = confidenceScore
        self.riskLevel = riskLevel
    }
}

/// AI insight data for a stock
/// Shared model used by ConsolidatedPortfolioManager and DataManager
public struct AIInsight: Codable, Identifiable, Equatable {
    public let id: UUID
    public let profitLikelihood: Double?
    public let forecastedGain: Double?
    public let confidence: Double?
    public let upside: Double?
    public let factors: [String]
    public let expectedReturn: Double?
    
    public init(
        id: UUID = UUID(),
        profitLikelihood: Double? = nil,
        forecastedGain: Double? = nil,
        confidence: Double? = nil,
        upside: Double? = nil,
        factors: [String] = [],
        expectedReturn: Double? = nil
    ) {
        self.id = id
        self.profitLikelihood = profitLikelihood
        self.forecastedGain = forecastedGain
        self.confidence = confidence
        self.upside = upside
        self.factors = factors
        self.expectedReturn = expectedReturn
    }
    
    enum CodingKeys: CodingKey {
        case id, profitLikelihood, forecastedGain, confidence, upside, factors, expectedReturn
    }
}
