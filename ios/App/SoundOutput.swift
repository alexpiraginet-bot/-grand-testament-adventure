import AVFoundation
import GTACore

/// The speaker of the iPhone: reads the recordings and lets the audio unit ask the mixer for samples.
/// Without a working device the game goes on in silence.
@MainActor
final class SoundOutput {
    let scene: Soundscape
    private let engine = AVAudioEngine()
    private var connected = false
    /// Somebody wants to hear the game now, and not a film or nothing.
    private var isWanted = false
    private var watching: [NSObjectProtocol] = []
    private static let rate = 48000.0

    init(habitats: [NatureEmitter]) {
        scene = Soundscape(rate: Self.rate, habitats: habitats)
        let center = NotificationCenter.default
        // Headphones that leave, and calls that end.
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification] {
            watching.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if self?.isWanted == true { self?.start() } }
            })
        }
        Task { await load() }
    }

    deinit { for w in watching { NotificationCenter.default.removeObserver(w) } }

    /// Safe to call again. The silent switch of the iPhone is respected and other music goes on.
    func start() {
        isWanted = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default)
        try? session.setActive(true)
        if !connected {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 2) else { return }
            let node = Self.node(scene.mixer, format)
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            connected = true
        }
        if !engine.isRunning { try? engine.start() }
    }

    func stop() {
        isWanted = false
        engine.pause()
    }

    /// During a call nothing is played, and what would be heard then must not wait for its end.
    var isRunning: Bool { engine.isRunning }

    /// Outside the main actor, because the audio thread runs the closure.
    private nonisolated static func node(_ mixer: SoundMixer, _ format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2, let left = buffers[0].mData, let right = buffers[1].mData else { return noErr }
            mixer.render(left.assumingMemoryBound(to: Float.self), right.assumingMemoryBound(to: Float.self), Int(frames))
            return noErr
        }
    }

    private func load() async {
        async let tape = Self.wave("audio/vila/" + SoundTables.tapeFile)
        async let effects = Self.wave("efeitos.wav")
        async let voices = Self.recording("audio/vila/" + SoundTables.voiceFile)
        scene.tape = await tape
        scene.effects = await effects
        scene.voices = await voices
        if let wave = await Self.wave("sons.wav"), let list = try? Resource.data("sons.json") { scene.workshop = WorkshopTakes(list, wave) }
        scene.weather = await Task.detached(priority: .utility) { Dictionary(uniqueKeysWithValues: WeatherTone.allCases.map { ($0, $0.samples) }) }.value
        for kind in [NatureKind.birds, .lake, .chicken, .donkey, .sheep] {
            if let samples = await Self.recording("audio/fauna/\(kind.rawValue).mp3") { scene.nature[kind] = samples }
        }
    }

    private nonisolated static func wave(_ path: String) async -> SoundSamples? { (try? Resource.data(path)).flatMap(SoundSamples.init(wav:)) }

    private nonisolated static func recording(_ path: String) async -> SoundSamples? {
        guard let file = try? AVAudioFile(forReading: Bundle.main.bundleURL.appendingPathComponent(path)),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channels = buffer.floatChannelData else { return nil }
        let count = Int(file.processingFormat.channelCount), share = 1 / Float(count)
        var mono = [Float](repeating: 0, count: Int(buffer.frameLength))
        for c in 0..<count { for i in mono.indices { mono[i] += channels[c][i] * share } }
        return SoundSamples(mono, rate: file.processingFormat.sampleRate)
    }
}
