import SwiftUI
import UIKit

/// taskin.app's visual tokens, so DeepTicker looks like part of the same product.
///
/// Values mirror the CSS custom properties in Taskin's `NewApp.css`
/// (`--color-primary`, `--color-surface`, `--radius-lg`…), including the dark theme.
/// Change a value there and here together.
enum TaskinTheme {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    // Brand
    static let primary = dynamic(light: 0x2563EB, dark: 0x5C9AFF)
    static let primarySoft = dynamic(light: 0xEFF6FF, dark: 0x14294D)
    /// Filled buttons keep the darker blue in both themes so white text stays readable.
    static let primaryFill = dynamic(light: 0x2563EB, dark: 0x2563EB)
    static let secondary = dynamic(light: 0xEA580C, dark: 0xFF8A47)

    // Surfaces and text
    static let background = dynamic(light: 0xF5F7FB, dark: 0x0B1220)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x121A2B)
    static let sunken = dynamic(light: 0xEEF2F8, dark: 0x0E1526)
    static let text = dynamic(light: 0x0B1220, dark: 0xE7EDF8)
    static let textMuted = dynamic(light: 0x5A6577, dark: 0x93A1B8)
    static let border = dynamic(light: 0xDFE5EF, dark: 0x253247)

    // Status
    static let success = dynamic(light: 0x047857, dark: 0x34D399)
    static let successSoft = dynamic(light: 0xECFDF5, dark: 0x0C3524)
    static let error = dynamic(light: 0xDC2626, dark: 0xF87171)
    static let errorSoft = dynamic(light: 0xFEF2F2, dark: 0x3A1620)
    static let warning = dynamic(light: 0xB45309, dark: 0xFBBF24)
    static let warningSoft = dynamic(light: 0xFFFBEB, dark: 0x38290C)
    static let info = dynamic(light: 0x0369A1, dark: 0x4CC3FF)

    // Shape: --radius-lg for cards, --control-radius for buttons and inputs, pills for chips only.
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 10
}

extension View {
    /// Taskin's card: white surface, hairline border, 12pt corners, a faint shadow.
    func taskinCard(radius: CGFloat = TaskinTheme.cardRadius) -> some View {
        self
            .background(TaskinTheme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(TaskinTheme.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
    }

    /// Taskin's chip: pill shape with a border.
    func taskinChip() -> some View {
        self
            .background(TaskinTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(TaskinTheme.border, lineWidth: 1))
    }
}
