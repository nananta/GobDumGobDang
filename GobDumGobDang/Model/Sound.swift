import AVFoundation

/// Quiet music and card sounds during a match. The tones are synthesized, so the app has no audio
/// files. Nothing plays while Sound is turned off in Settings.
enum Sound {
    static func matchStarted() { SoundEngine.shared.matchStarted() }
    static func matchEnded() { SoundEngine.shared.matchEnded() }
    static func soundSettingChanged(_ isOn: Bool) { SoundEngine.shared.soundSettingChanged(isOn) }
    static func leftForeground() { SoundEngine.shared.leftForeground() }
    static func returnedToForeground() { SoundEngine.shared.returnedToForeground() }

    /// The hands leaving the draw pile.
    static func deal() { SoundEngine.shared.play(.deal) }
    /// A card lifted from the hand.
    static func select() { SoundEngine.shared.play(.select) }
    /// A card landing on the table.
    static func place() { SoundEngine.shared.play(.place) }
    /// Captured cards gathered into a pile.
    static func capture() { SoundEngine.shared.play(.capture) }
    /// A ×2 or ×3 mark firing.
    static func multiplier() { SoundEngine.shared.play(.multiplier) }
    static func finish(won: Bool) { SoundEngine.shared.play(won ? .win : .lose) }
}

nonisolated private enum Cue {
    case deal, select, place, capture, multiplier, win, lose
}

/// Plays a looping pad under one-shot card sounds. The pad is rendered once, off the main thread.
@MainActor
private final class SoundEngine {
    static let shared = SoundEngine()

    private let engine = AVAudioEngine()
    private let musicNode = AVAudioPlayerNode()
    private let reverb = AVAudioUnitReverb()
    private let effectNodes = (0..<4).map { _ in AVAudioPlayerNode() }

    private var format: AVAudioFormat?
    private var graphReady = false
    private var inMatch = false
    private var preparingMusic = false
    private var musicSamples: [Float]?
    private var musicBuffer: AVAudioPCMBuffer?
    private var loopScheduled = false
    private var effectSamples: [Cue: [Float]] = [:]
    private var nextEffect = 0
    private var fadeID = 0
    private var interruptionObserver: NSObjectProtocol?

    /// Heard level of the pad, after its samples have already been kept soft.
    private let musicLevel: Float = 0.72

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.sound) as? Bool ?? true
    }

    private init() {}

    func matchStarted() {
        inMatch = true
        playMusicIfAllowed()
    }

    func matchEnded() {
        inMatch = false
        fadeMusicOut(releaseEngine: true)
    }

    func soundSettingChanged(_ isOn: Bool) {
        if isOn {
            playMusicIfAllowed()
        } else {
            fadeMusicOut(releaseEngine: false)
        }
    }

    func leftForeground() {
        guard graphReady, musicNode.isPlaying else { return }
        musicNode.pause()
    }

    func returnedToForeground() {
        guard inMatch, isEnabled else { return }
        let wasRunning = graphReady && engine.isRunning
        guard startEngineIfNeeded() else { return }
        // A pause keeps the loop queued, so playing again continues it. If the engine was torn
        // down, or the pad is not ready yet, start from the beginning.
        if wasRunning, loopScheduled {
            if !musicNode.isPlaying { musicNode.play() }
            return
        }
        if musicSamples != nil {
            beginLoop(fadingIn: true)
        } else {
            playMusicIfAllowed()
        }
    }

    func play(_ cue: Cue) {
        guard isEnabled else { return }
        guard startEngineIfNeeded() else { return }
        let samples = effectSamples[cue] ?? Ambience.effect(cue)
        effectSamples[cue] = samples
        guard let buffer = buffer(from: samples, widened: false) else { return }
        let node = effectNodes[nextEffect]
        nextEffect = (nextEffect + 1) % effectNodes.count
        node.scheduleBuffer(buffer, at: nil)
        node.play()
    }

    // MARK: Music

    private func playMusicIfAllowed() {
        guard inMatch, isEnabled else { return }
        guard startEngineIfNeeded() else { return }
        guard musicSamples != nil else {
            prepareMusicIfNeeded()
            return
        }
        if musicNode.isPlaying { return }
        beginLoop(fadingIn: true)
    }

    private func beginLoop(fadingIn: Bool) {
        guard let musicSamples else { return }
        if musicBuffer == nil {
            musicBuffer = buffer(from: musicSamples, widened: true)
        }
        guard let musicBuffer else { return }
        musicNode.stop()
        musicNode.scheduleBuffer(musicBuffer, at: nil, options: .loops)
        loopScheduled = true
        musicNode.volume = fadingIn ? 0 : musicLevel
        musicNode.play()
        if fadingIn {
            fadeMusic(to: musicLevel, duration: 1.2, thenStop: false, releaseEngine: false)
        }
    }

    private func prepareMusicIfNeeded() {
        guard !preparingMusic else { return }
        preparingMusic = true
        Task.detached(priority: .userInitiated) {
            let samples = Ambience.music()
            await SoundEngine.shared.musicArrived(samples)
        }
    }

    private func musicArrived(_ samples: [Float]) {
        preparingMusic = false
        musicSamples = samples
        musicBuffer = nil
        playMusicIfAllowed()
    }

    private func fadeMusicOut(releaseEngine: Bool) {
        silenceEffects()
        guard graphReady, musicNode.isPlaying else {
            if releaseEngine { self.releaseEngine() }
            return
        }
        fadeMusic(to: 0, duration: 0.55, thenStop: true, releaseEngine: releaseEngine)
    }

    private func fadeMusic(to target: Float, duration: Double, thenStop: Bool, releaseEngine: Bool) {
        fadeID += 1
        let fadeID = fadeID
        let start = musicNode.volume
        let steps = 14
        Task { @MainActor in
            for step in 1...steps {
                if Task.isCancelled || fadeID != self.fadeID { return }
                let t = Float(step) / Float(steps)
                self.musicNode.volume = start + (target - start) * t
                try? await Task.sleep(for: .seconds(duration / Double(steps)))
            }
            guard fadeID == self.fadeID else { return }
            guard thenStop else { return }
            self.musicNode.stop()
            self.loopScheduled = false
            self.musicNode.volume = self.musicLevel
            if releaseEngine { self.releaseEngine() }
        }
    }

    private func silenceEffects() {
        guard graphReady else { return }
        for node in effectNodes where node.isPlaying {
            node.stop()
        }
    }

    // MARK: Engine

    @discardableResult
    private func startEngineIfNeeded() -> Bool {
        if !graphReady {
            guard buildGraph() else { return false }
            graphReady = true
            observeInterruptions()
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default)
        try? session.setActive(true)
        guard !engine.isRunning else { return true }
        do {
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    private func buildGraph() -> Bool {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(Ambience.sampleRate), channels: 2) else {
            return false
        }
        self.format = format
        engine.attach(musicNode)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 28
        engine.connect(musicNode, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: nil)
        for node in effectNodes {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        return true
    }

    private func releaseEngine() {
        guard graphReady, !inMatch else { return }
        engine.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func observeInterruptions() {
        guard interruptionObserver == nil else { return }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in
                SoundEngine.shared.handleInterruption(type)
            }
        }
    }

    private func handleInterruption(_ rawType: UInt?) {
        guard let rawType, let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        switch type {
        case .began:
            leftForeground()
        case .ended:
            returnedToForeground()
        default:
            break
        }
    }

    /// One-shot sounds stay centred. The pad is widened a little so the table feels less flat.
    private func buffer(from mono: [Float], widened: Bool) -> AVAudioPCMBuffer? {
        guard let format, !mono.isEmpty else { return nil }
        let count = mono.count
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        guard let left = buffer.floatChannelData?[0], let right = buffer.floatChannelData?[1] else { return nil }
        if widened {
            let delayLeft = Int(0.012 * Ambience.sampleRate)
            let delayRight = Int(0.018 * Ambience.sampleRate)
            for index in 0..<count {
                let echoLeft = mono[(index - delayLeft + count) % count]
                let echoRight = mono[(index - delayRight + count) % count]
                left[index] = mono[index] * 0.82 + echoLeft * 0.26
                right[index] = mono[index] * 0.82 + echoRight * 0.26
            }
        } else {
            for index in 0..<count {
                left[index] = mono[index]
                right[index] = mono[index]
            }
        }
        return buffer
    }
}

/// The notes themselves. D major, slow, and sine-soft: a pad with a few distant bells.
nonisolated private enum Ambience {
    static let sampleRate: Float = 44_100

    private struct Voice {
        var frequency: Float
        var amplitude: Float
        var tremolo: Float
        var phase: Float
    }

    /// D2 through the ninth, with a few voices nudged sharp so the pad slowly beats.
    private static let pad: [Voice] = [
        Voice(frequency: 73.42, amplitude: 0.04, tremolo: 0.04, phase: 0),
        Voice(frequency: 146.83, amplitude: 0.068, tremolo: 0.055, phase: 0.4),
        Voice(frequency: 147.25, amplitude: 0.03, tremolo: 0.063, phase: 1.7),
        Voice(frequency: 220, amplitude: 0.048, tremolo: 0.07, phase: 2.2),
        Voice(frequency: 220.4, amplitude: 0.024, tremolo: 0.048, phase: 0.8),
        Voice(frequency: 293.66, amplitude: 0.034, tremolo: 0.05, phase: 1.1),
        Voice(frequency: 369.99, amplitude: 0.018, tremolo: 0.08, phase: 2.6),
        Voice(frequency: 329.63, amplitude: 0.011, tremolo: 0.06, phase: 0.2),
    ]

    /// Bells, kept out of the first and last moments so the loop join stays a plain pad.
    private static let bells: [(time: Float, frequency: Float, amplitude: Float)] = [
        (1.8, 440, 0.07),
        (4.3, 369.99, 0.064),
        (6.7, 587.33, 0.052),
        (9.2, 493.88, 0.06),
        (11.6, 329.63, 0.05),
        (13.7, 440, 0.058),
    ]

    static func music() -> [Float] {
        let seconds: Float = 16
        let fade: Float = 1.15
        let body = Int(seconds * sampleRate)
        let tail = Int(fade * sampleRate)
        var rendered = [Float](repeating: 0, count: body + tail)
        for voice in pad {
            addVoice(&rendered, frequency: voice.frequency, amplitude: voice.amplitude, tremolo: voice.tremolo, phase: voice.phase)
        }
        for bell in bells {
            addBell(&rendered, time: bell.time, frequency: bell.frequency, amplitude: bell.amplitude, decay: 2.15, duration: 1.8)
        }
        lowpass(&rendered, cutoff: 4600)
        var loop = Array(rendered.prefix(body))
        for index in 0..<tail {
            let t = Float(index) / Float(tail)
            let fadeIn = sin(t * .pi / 2)
            let fadeOut = cos(t * .pi / 2)
            loop[index] = rendered[index] * fadeIn + rendered[body + index] * fadeOut
        }
        limit(&loop, ceiling: 0.3)
        return loop
    }

    static func effect(_ cue: Cue) -> [Float] {
        switch cue {
        case .deal:
            return taps(count: 6, spacing: 0.055, frequency: 186, fall: 8, amplitude: 0.26, decay: 28)
        case .select:
            return taps(count: 1, spacing: 0, frequency: 540, fall: 0, amplitude: 0.16, decay: 42)
        case .place:
            var samples = taps(count: 1, spacing: 0, frequency: 168, fall: 0, amplitude: 0.42, decay: 18)
            addTap(&samples, time: 0, frequency: 620, amplitude: 0.12, decay: 46)
            limit(&samples, ceiling: 0.5)
            return samples
        case .capture:
            return bells([(0, 523.25, 0.3), (0.09, 783.99, 0.24)], decay: 3.1, duration: 0.85)
        case .multiplier:
            return bells([(0, 659.25, 0.26), (0.09, 880, 0.24), (0.18, 1174.66, 0.2)], decay: 3.5, duration: 0.8)
        case .win:
            return bells(
                [(0, 293.66, 0.24), (0.15, 369.99, 0.22), (0.3, 440, 0.2), (0.45, 587.33, 0.18)],
                decay: 2.5,
                duration: 1.45
            )
        case .lose:
            return bells([(0, 440, 0.2), (0.2, 369.99, 0.16)], decay: 2.3, duration: 1.05)
        }
    }

    private static func bells(
        _ notes: [(time: Float, frequency: Float, amplitude: Float)],
        decay: Float,
        duration: Float
    ) -> [Float] {
        let end = (notes.map(\.time).max() ?? 0) + duration
        var samples = [Float](repeating: 0, count: Int(end * sampleRate))
        for note in notes {
            addBell(&samples, time: note.time, frequency: note.frequency, amplitude: note.amplitude, decay: decay, duration: duration)
        }
        limit(&samples, ceiling: 0.48)
        fadeTail(&samples)
        return samples
    }

    private static func taps(count: Int, spacing: Float, frequency: Float, fall: Float, amplitude: Float, decay: Float) -> [Float] {
        let length = spacing * Float(max(count - 1, 0)) + 0.22
        var samples = [Float](repeating: 0, count: Int(length * sampleRate))
        for index in 0..<count {
            addTap(
                &samples,
                time: spacing * Float(index),
                frequency: frequency - fall * Float(index),
                amplitude: amplitude,
                decay: decay
            )
        }
        limit(&samples, ceiling: 0.48)
        fadeTail(&samples)
        return samples
    }

    private static func addVoice(
        _ samples: inout [Float],
        frequency: Float,
        amplitude: Float,
        tremolo: Float,
        phase: Float
    ) {
        var angle: Float = 0
        let step = 2 * .pi * frequency / sampleRate
        for index in samples.indices {
            let time = Float(index) / sampleRate
            let breathe = 0.86 + 0.14 * sin(2 * .pi * tremolo * time + phase)
            samples[index] += sin(angle) * amplitude * breathe
            angle += step
            if angle > 2 * .pi { angle -= 2 * .pi }
        }
    }

    /// A soft bell: the modulator dies before the carrier, so the strike is gentle.
    private static func addBell(
        _ samples: inout [Float],
        time: Float,
        frequency: Float,
        amplitude: Float,
        decay: Float,
        duration: Float
    ) {
        let start = Int(time * sampleRate)
        let count = Int(duration * sampleRate)
        for step in 0..<count {
            let index = start + step
            guard samples.indices.contains(index) else { break }
            let t = Float(step) / sampleRate
            let env = min(1, t / 0.018) * exp(-t * decay)
            let modulator = sin(2 * .pi * frequency * 2 * t) * exp(-t * decay * 2.5) * 1.5
            samples[index] += sin(2 * .pi * frequency * t + modulator) * env * amplitude
        }
    }

    private static func addTap(_ samples: inout [Float], time: Float, frequency: Float, amplitude: Float, decay: Float) {
        let start = Int(time * sampleRate)
        let count = Int(0.2 * sampleRate)
        for step in 0..<count {
            let index = start + step
            guard samples.indices.contains(index) else { break }
            let t = Float(step) / sampleRate
            let env = min(1, t / 0.003) * exp(-t * decay)
            samples[index] += sin(2 * .pi * frequency * t) * env * amplitude
            samples[index] += sin(2 * .pi * frequency * 2.4 * t) * env * amplitude * 0.22
        }
    }

    private static func lowpass(_ samples: inout [Float], cutoff: Float) {
        let dt = 1 / sampleRate
        let alpha = dt / (dt + 1 / (2 * .pi * cutoff))
        var state: Float = 0
        for index in samples.indices {
            state += alpha * (samples[index] - state)
            samples[index] = state
        }
    }

    private static func limit(_ samples: inout [Float], ceiling: Float) {
        var peak: Float = 0
        for sample in samples { peak = max(peak, abs(sample)) }
        guard peak > ceiling else { return }
        let gain = ceiling / peak
        for index in samples.indices { samples[index] *= gain }
    }

    /// Guarantees a one-shot ends on silence, so a buffer boundary never clicks.
    private static func fadeTail(_ samples: inout [Float]) {
        let count = min(samples.count, Int(0.012 * sampleRate))
        guard count > 1 else { return }
        for step in 0..<count {
            let index = samples.count - count + step
            samples[index] *= Float(count - step) / Float(count)
        }
    }
}
