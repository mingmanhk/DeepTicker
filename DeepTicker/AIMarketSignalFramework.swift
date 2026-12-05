import Foundation
import SwiftUI
import Combine

// MARK: - Supporting Data Types

/// AI Market Signal Framework - Composite scoring system for portfolio analysis
// Note: Using the public AIMarketSignal from AIMarketSignal.swift instead of defining a duplicate struct

enum SignalStrength: String, CaseIterable {
    case weak = "Weak Signal"
    case moderate = "Moderate Signal"
    case strong = "Strong Signal"
    
    var emoji: String {
        switch self {
        case .weak: return "⚠️"
        case .moderate: return "⚖️"
        case .strong: return "🚀"
        }
    }
    
    var color: Color {
        switch self {
        case .weak: return .red
        case .moderate: return .yellow
        case .strong: return .green
        }
    }
    
    var description: String {
        switch self {
        case .weak: return "Low confidence in positive movement"
        case .moderate: return "Mixed signals, proceed with caution"
        case .strong: return "High confidence in favorable outcomes"
        }
    }
}
