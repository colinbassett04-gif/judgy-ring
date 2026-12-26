import SwiftUI
import UIKit

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

enum Theme {
    static let bg = Color(light: 0xFFF4E6, dark: 0x16111D)
    static let card = Color(light: 0xFFFFFF, dark: 0x241C2E)
    static let ink = Color(light: 0x1B1820, dark: 0xF5EBDD)
    static let subtle = Color(light: 0x6B6270, dark: 0xB5A9B9)

    static let heart = Color(hex: 0xFF4F8B)
    static let moves = Color(light: 0x7DC41F, dark: 0xB6F23C)
    static let sleep = Color(hex: 0x8B5CF6)
    static let stress = Color(hex: 0xFF8A3D)
    static let oxygen = Color(hex: 0x2EC4E6)
    static let hrv = Color(hex: 0x14B8A6)
    static let score = Color(hex: 0xFFD23F)
    static let calm = Color(hex: 0x4A90E2)

    static func stage(_ s: SleepStage) -> Color {
        switch s {
        case .deep: return Color(hex: 0x4C1D95)
        case .light: return Color(hex: 0x8B5CF6)
        case .rem: return Color(hex: 0x22D3EE)
        case .awake: return Color(hex: 0xFF8A3D)
        }
    }

    static func stressColor(_ v: Int) -> Color {
        switch v {
        case ..<30: return Color(hex: 0x2EC4E6)
        case 30..<60: return Color(light: 0x7DC41F, dark: 0xB6F23C)
        case 60..<80: return Color(hex: 0xFF8A3D)
        default: return Color(hex: 0xFF4F8B)
        }
    }
}

extension Font {
    static func judgy(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Chunky "sticker" card: thick outline + hard offset shadow.
struct StickerCard<Content: View>: View {
    var tint: Color = Theme.card
    var tilt: Double = 0
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.ink)
                        .offset(x: 4, y: 5)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.card)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(tint)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Theme.ink, lineWidth: 2.5)
                }
            )
            .rotationEffect(.degrees(tilt))
    }
}

struct ChunkyButtonStyle: ButtonStyle {
    var color: Color = Theme.score
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.judgy(17))
            .foregroundStyle(Color(hex: 0x1B1820))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                ZStack {
                    Capsule().fill(Theme.ink).offset(x: configuration.isPressed ? 1 : 3, y: configuration.isPressed ? 1 : 4)
                    Capsule().fill(color)
                    Capsule().strokeBorder(Theme.ink, lineWidth: 2.5)
                }
            )
            .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 3 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
