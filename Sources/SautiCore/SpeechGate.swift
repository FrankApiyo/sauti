import Foundation

/// Detects whether a recording holds speech, so silence never reaches the engine,
/// which can invent words for it.
public enum SpeechGate {
    /// Shorter recordings are taps, not dictation.
    private static let shortestSeconds = 0.3

    public enum Verdict: Equatable, Sendable {
        case speech
        /// Too short, or too quiet for speech.
        case noSpeech
        /// Every sample is exactly zero, as from a muted input or a built-in mic that a closed
        /// lid disconnects; a quiet room is never this clean.
        case noSignal

        /// The pill for a recording that is not transcribed; nil for speech.
        public var notice: String? {
            switch self {
            case .speech: nil
            case .noSpeech: "No speech heard"
            case .noSignal: "The microphone sent no sound: check the input in Sound settings"
            }
        }
    }

    public static func verdict(_ samples: [Float], sampleRate: Double = MonoConverter.sampleRate) -> Verdict {
        if hasSpeech(samples, sampleRate: sampleRate) { return .speech }
        let longEnough = samples.count >= Int(sampleRate * shortestSeconds)
        return longEnough && samples.allSatisfy { $0 == 0 } ? .noSignal : .noSpeech
    }

    public static func hasSpeech(_ samples: [Float], sampleRate: Double = MonoConverter.sampleRate) -> Bool {
        let frame = Int(sampleRate * 0.02)
        guard samples.count >= Int(sampleRate * shortestSeconds) else { return false }
        var voiced = 0
        var start = 0
        while start + frame <= samples.count {
            var sum: Float = 0
            for i in start..<(start + frame) { sum += samples[i] * samples[i] }
            if 20 * log10(max((sum / Float(frame)).squareRoot(), 1e-6)) > -45 { voiced += 1 }
            start += frame
        }
        return voiced >= 12
    }
}
