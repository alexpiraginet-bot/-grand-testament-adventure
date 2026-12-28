import SwiftUI

/// Marfim, bordô e dourado: the palette of src/ui-theme.css.
enum Theme {
    static let ground = color(0xf7f0e5), surface = color(0xfffbf3), raised = color(0xeee3d5), line = color(0xd9c3b7)
    static let ink = color(0x361b28), secondary = color(0x513836), muted = color(0x674b42)
    static let action = color(0x4b1e31), onAction = color(0xf8e6bc)
    static let accent = color(0x784b25), gold = color(0xc3a36a), danger = color(0x8e2a22)
    /// Over the world, while he plays: a brighter gold, and the dark ground of the mission.
    static let playGold = color(0xffcf73), playBox = color(0x14100d).opacity(0.82)

    private static func color(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension View {
    /// Letters with a dark edge, to be read over sand, water and sky.
    func outlined() -> some View {
        shadow(color: .black.opacity(0.95), radius: 0.7).shadow(color: .black.opacity(0.85), radius: 2.2, y: 1)
    }

    /// A soft dark under small letters, for the hours when sand and sky are as bright as they are.
    func veiled(_ strength: Double = 0.5, reach: CGFloat = 26) -> some View {
        background {
            EllipticalGradient(stops: [.init(color: .black.opacity(strength), location: 0), .init(color: .black.opacity(strength * 0.62), location: 0.55), .init(color: .clear, location: 1)])
                .padding(-reach).allowsHitTesting(false)
        }
    }
}

private extension View {
    /// In the largest letters the words of a button take a second line instead of losing their end.
    func wrapped() -> some View { dynamicTypeSize(...DynamicTypeSize.accessibility2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 6) }
}

extension View {
    /// A button of one word becomes smaller before it is broken inside the word.
    func inOneLine() -> some View { lineLimit(1).minimumScaleFactor(0.6) }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline).wrapped()
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.onAction)
            .background(Theme.action.opacity(configuration.isPressed ? 0.82 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct SecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold)).wrapped()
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
        // It only scrolls where it is taller than the screen, as when the phone lies on its side.
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page }
        }
        .frame(maxWidth: 420)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.gold.opacity(0.6)))
        .padding(20)
    }

    private var page: some View {
        VStack(spacing: 14) {
            Text(title).font(.system(.title, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink)
            Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
            content
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
    }
}
