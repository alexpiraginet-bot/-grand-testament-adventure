import AVFoundation
import GTACore
import Observation
import SwiftUI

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
        // A film that does not start must not hold the game.
        Task { [weak self] in
            var waited = 0
            while waited < 3 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self, !self.isLeaving, self.second < 0.05 else { return }
                // Behind a call it only waits.
                if !self.isAway { waited += 1 }
            }
            self?.finish()
        }
    }

    private func tick(_ now: Double) {
        guard now.isFinite, !isLeaving else { return }
        second = now
        isNearEnd = now > story.seconds - 2.5
        let next = story.line(at: now)
        if next != line { line = next }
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
            if !show.isLeaving { Color.black.ignoresSafeArea() }
            if height == .compact {
                HStack(spacing: 24) {
                    FilmLayer(player: show.player, fills: false).aspectRatio(9.0 / 16, contentMode: .fit).ignoresSafeArea(edges: .vertical)
                    passage.frame(maxWidth: .infinity)
                }
                .opacity(show.isLeaving ? 0 : 1)
            } else {
                FilmLayer(player: show.player, fills: true).ignoresSafeArea()
                    // Through the last cloud, as if one fell through it.
                    .scaleEffect(show.isLeaving && !isStill ? 1.7 : 1)
                    .opacity(show.isLeaving ? 0 : 1)
                VStack { Spacer(); passage.padding(.bottom, 84) }
            }
        }
        .animation(.easeIn(duration: isStill ? 0.6 : 1.6), value: show.isLeaving)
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
                    Text("Bíblia Livre · \(line.reference)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.playGold)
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
        .padding(.top, 8).padding(.trailing, 14)
        .accessibilityLabel(label).accessibilityIdentifier("saltar-abertura")
    }
}
