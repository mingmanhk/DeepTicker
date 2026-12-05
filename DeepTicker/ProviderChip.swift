import SwiftUI

// MARK: - Provider Chip Component

/// A compact chip view that displays provider availability status
/// Used throughout the app to show AI provider availability with visual indicators
public struct ProviderChip: View {
    // MARK: - Properties
    
    private let providerName: String
    private let available: Bool
    
    // MARK: - Constants
    
    private enum Constants {
        static let indicatorSize: CGFloat = 8
        static let horizontalSpacing: CGFloat = 6
        static let verticalPadding: CGFloat = 6
        static let horizontalPadding: CGFloat = 10
        static let borderOpacity: Double = 0.2
        static let borderWidth: CGFloat = 1
    }
    
    // MARK: - Initialization
    
    public init(providerName: String, available: Bool) {
        self.providerName = providerName
        self.available = available
    }
    
    // MARK: - Body
    
    public var body: some View {
        HStack(spacing: Constants.horizontalSpacing) {
            statusIndicator
            providerLabel
        }
        .padding(.vertical, Constants.verticalPadding)
        .padding(.horizontal, Constants.horizontalPadding)
        .background(chipBackground)
        .overlay(chipBorder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
    
    // MARK: - View Components
    
    @ViewBuilder
    private var statusIndicator: some View {
        Circle()
            .fill(statusColor)
            .frame(width: Constants.indicatorSize, height: Constants.indicatorSize)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var providerLabel: some View {
        Text(providerName)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
    }
    
    @ViewBuilder
    private var chipBackground: some View {
        Capsule()
            .fill(TaskinTheme.surface)
    }
    
    @ViewBuilder
    private var chipBorder: some View {
        Capsule()
            .strokeBorder(
                Color.secondary.opacity(Constants.borderOpacity),
                lineWidth: Constants.borderWidth
            )
    }
    
    // MARK: - Computed Properties
    
    private var statusColor: Color {
        available ? TaskinTheme.success : TaskinTheme.error
    }
    
    private var accessibilityText: String {
        "\(providerName) \(available ? "available" : "unavailable")"
    }
}

// MARK: - Preview

#Preview("ProviderChip", traits: .sizeThatFitsLayout) {
    VStack(spacing: 16) {
        // Available providers
        HStack(spacing: 12) {
            ProviderChip(providerName: "OpenAI", available: true)
            ProviderChip(providerName: "DeepSeek", available: true)
            ProviderChip(providerName: "Qwen", available: true)
        }
        
        // Unavailable providers
        HStack(spacing: 12) {
            ProviderChip(providerName: "OpenAI", available: false)
            ProviderChip(providerName: "DeepSeek", available: false)
            ProviderChip(providerName: "Qwen", available: false)
        }
        
        // Mixed states
        HStack(spacing: 12) {
            ProviderChip(providerName: "OpenAI", available: true)
            ProviderChip(providerName: "DeepSeek", available: false)
            ProviderChip(providerName: "Qwen", available: true)
        }
    }
    .padding()
}
