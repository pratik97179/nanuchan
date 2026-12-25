import AVFAudio

/// Six wooden bars, for making music together. Stays silent when the phone is set to silent.
final class Chime {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var sounds: [AVAudioPCMBuffer] = []
    private var next = 0

    func play(_ bar: Int) {
        if sounds.isEmpty { prepare() }
        guard sounds.indices.contains(bar) else { return }
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return }
        let player = players[next]
        next = (next + 1) % players.count
        player.scheduleBuffer(sounds[bar], at: nil, options: .interrupts)
        player.play()
    }

    private func prepare() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        players = (0..<4).map { _ in AVAudioPlayerNode() }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        // Five notes that always sound good together, and the first one again an octave higher.
        sounds = [523.25, 587.33, 659.25, 783.99, 880, 1046.5].compactMap { pitch in
            let count = AVAudioFrameCount(44_100 * 0.9)
            guard let sound = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count), let samples = sound.floatChannelData?[0] else { return nil }
            sound.frameLength = count
            for i in 0..<Int(count) {
                let t = Double(i) / 44_100, knock = min(1, t * 700)
                samples[i] = Float(knock * (sin(2 * .pi * pitch * t) * exp(-t * 6) + 0.35 * sin(2 * .pi * pitch * 3.93 * t) * exp(-t * 16)) * 0.32)
            }
            return sound
        }
    }
}
