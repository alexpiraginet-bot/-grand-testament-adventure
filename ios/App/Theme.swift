import SwiftUI

/// Marfim, bordô e dourado: the palette of src/ui-theme.css.
enum Theme {
    static let ground = color(0xf7f0e5), surface = color(0xfffbf3), raised = color(0xeee3d5), line = color(0xd9c3b7)
    static let ink = color(0x361b28), secondary = color(0x513836), muted = color(0x674b42)
    static let action = color(0x4b1e31), onAction = color(0xf8e6bc)
    static let accent = color(0x784b25), gold = color(0xc3a36a), danger = color(0x8e2a22)

    private static func color(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.onAction)
            .background(Theme.action.opacity(configuration.isPressed ? 0.82 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct SecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(Theme.action)
            .background(Theme.raised.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Title, text and buttons on ivory, used outside the gameplay.
struct Card<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(title).font(.system(.title, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink)
                Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                content
            }
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: 420)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.gold.opacity(0.6)))
        .padding(20)
    }
}
