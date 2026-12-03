import AVFoundation

/// Speaks cues aloud so the boxer does not have to watch the screen.
@MainActor
final class CueSpeaker {
    private let synthesizer = AVSpeechSynthesizer()
    var isEnabled = true

    init() {
        // Mix with music and keep speaking with the silent switch on.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
    }

    func say(_ text: String, interrupt: Bool = true) {
        guard isEnabled else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if interrupt { synthesizer.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.55
        synthesizer.speak(utterance)
    }
}
