import AVFoundation
import GTACore
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Plays the film once. Whatever goes wrong with it, the game begins.
@MainActor
@Observable
final class ProloguePlayer {
    let story: Prologue
    /// He only wants to see it again, from the settings.
    let isRepeat: Bool
    private(set) var line: Prologue.Line?
    /// The last picture stays, and the world appears behind it.
    private(set) var isLeaving = false
    /// The world has a moment to be there when the clouds open.
    @ObservationIgnored private(set) var isNearEnd = false
    @ObservationIgnored let player: AVPlayer
    @ObservationIgnored private var second = 0.0
    @ObservationIgnored private var isAway = false
    @ObservationIgnored private var clock: Any?
    @ObservationIgnored private var watching: [NSObjectProtocol] = []
    @ObservationIgnored private let done: (ProloguePlayer) -> Void

    init?(_ story: Prologue, isRepeat: Bool, isMuted: Bool, done: @escaping (ProloguePlayer) -> Void) {
        let file = Bundle.main.bundleURL.appendingPathComponent(story.film.url)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        (self.story, self.isRepeat, self.done) = (story, isRepeat, done)
        player = AVPlayer(url: file)
        player.isMuted = isMuted
        player.actionAtItemEnd = .pause
        player.preventsDisplaySleepDuringVideoPlayback = true
        for name in [Notification.Name.AVPlayerItemDidPlayToEndTime, .AVPlayerItemFailedToPlayToEndTime] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: player.currentItem, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.finish() }
            })
        }
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        player.play()
        // The system stops a film when headphones leave or an alarm rings, and does not start it again. One that stands for six seconds must not hold the game.
        Task { [weak self] in
            var last = 0.0, still = 0
            while still < 3 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self, !self.isLeaving else { return }
                // Behind a call it only waits.
                if self.isAway { continue }
                if self.second > last + 0.05 { (last, still) = (self.second, 0) } else {
                    still += 1
                    self.player.play()
                }
            }
            self?.finish()
        }
    }

    private func tick(_ now: Double) {
        guard now.isFinite, !isLeaving else { return }
        second = now
        isNearEnd = now > story.seconds - 2.5
        let next = story.line(at: now)
        guard next != line else { return }
        line = next
        #if canImport(UIKit)
        // Whoever listens to the screen hears each passage when it comes.
        if let next { UIAccessibility.post(notification: .announcement, argument: "\(next.text) \(next.reference)") }
        #endif
    }

    /// At its end, or when he has seen enough.
    func finish() {
        guard !isLeaving else { return }
        player.pause()
        (line, isLeaving) = (nil, true)
        done(self)
    }

    func hold(_ away: Bool) {
        isAway = away
        guard !isLeaving else { return }
        if away { player.pause() } else { player.play() }
    }

    func close() {
        player.pause()
        if let clock { player.removeTimeObserver(clock) }
        clock = nil
        for w in watching { NotificationCenter.default.removeObserver(w) }
        watching = []
    }
}

/// The film fills an upright phone. On its side it stands at the left, and the passage beside it.
struct PrologueView: View {
    let show: ProloguePlayer
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        ZStack {
            // Upright the film covers all of it, so it goes at once: fading along with the film it darkened the cloud of the game.
            Color.black.ignoresSafeArea().opacity(show.isLeaving ? 0 : 1)
                .animation(height == .compact ? .easeOut(duration: 0.3) : nil, value: show.isLeaving)
            // One film view for both ways of holding the phone, so that turning it does not blink.
            GeometryReader { box in
                let isWide = height == .compact, rim = isWide ? 62.0 : 0, film = isWide ? box.size.height * 9 / 16 : box.size.width
                FilmLayer(player: show.player, fills: !isWide)
                    .frame(width: film, height: box.size.height)
                    // Through the last cloud, as if one fell through it.
                    .scaleEffect(show.isLeaving && !isStill && !isWide ? 1.7 : 1)
                    .opacity(show.isLeaving ? 0 : 1)
                    .offset(x: rim)
                passage
                    .padding(.horizontal, isWide ? 24 : 0).padding(.bottom, isWide ? 0 : 118)
                    .frame(width: max(0, box.size.width - (isWide ? film + 2 * rim : 0)), height: box.size.height, alignment: isWide ? .center : .bottom)
                    .offset(x: isWide ? rim + film : 0)
            }
            .ignoresSafeArea()
        }
        .animation(.easeIn(duration: isStill ? 0.6 : 1), value: show.isLeaving)
        .overlay(alignment: .topTrailing) { if !show.isLeaving { SkipButton(label: "Pular a abertura", action: show.finish) } }
        .allowsHitTesting(!show.isLeaving)
        .accessibilityElement(children: .contain).accessibilityIdentifier("abertura")
    }

    private var passage: some View {
        ZStack {
            if let line = show.line {
                VStack(spacing: 10) {
                    Text(line.text).font(.system(.title3, design: .serif)).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Rectangle().fill(Theme.playGold).frame(width: 34, height: 1.5).accessibilityHidden(true)
                    Text("Bíblia Livre · \(line.reference.unbroken)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.playGold)
                }
                .multilineTextAlignment(.center).outlined().veiled(0.55)
                .padding(.horizontal, 28)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: show.line)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// Small, at the rim, and large enough for a thumb.
struct SkipButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Pular").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(.black.opacity(0.42), in: Capsule())
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.top, 8).padding(.trailing, 14)
        .accessibilityLabel(label).accessibilityIdentifier("saltar-abertura")
    }
}
