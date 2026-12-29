import AVFoundation
import QuartzCore

/// Reads the next step out loud, for when nobody is holding the phone.
final class Voice {
    private let speaker = AVSpeechSynthesizer()
    private var last = ""
    private var lastTime = 0.0

    var talking: Bool { speaker.isSpeaking }

    /// `now` cuts off what is being said. Otherwise the same step is repeated only after a while.
    func say(_ words: String, now: Bool) {
        let time = CACurrentMediaTime()
        if now {
            speaker.stopSpeaking(at: .immediate)
        } else {
            if speaker.isSpeaking || words.isEmpty || time - lastTime < 2.5 { return }
            if words == last && time - lastTime < 7 { return }
        }
        // Speak even when the ring switch is on silent
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        last = words
        lastTime = time
        let u = AVSpeechUtterance(string: words)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        speaker.speak(u)
    }

    func stop() {
        guard !last.isEmpty else { return }
        speaker.stopSpeaking(at: .immediate)
        if (try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)) != nil { last = "" }
    }
}
