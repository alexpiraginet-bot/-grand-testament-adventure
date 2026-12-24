import SwiftUI

/// While he sleeps nothing is left of the interface but the hour, and the dark between his room and the sky over the village.
struct NightView: View {
    let veil: Double, hour: String, day: String

    var body: some View {
        ZStack {
            Color.black.opacity(veil).ignoresSafeArea()
            VStack(spacing: 6) {
                Spacer()
                Text(hour).font(.system(.title, design: .serif).weight(.semibold))
                Rectangle().fill(Theme.playGold).frame(width: 40, height: 2)
                Text(day).font(.system(.footnote, design: .monospaced).weight(.bold)).foregroundStyle(Theme.playGold)
            }
            .outlined()
            .opacity(1 - veil)
            .padding(.bottom, 34)
            .accessibilityElement(children: .combine)
        }
        .foregroundStyle(.white)
    }
}
