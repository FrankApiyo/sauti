import Foundation
import Testing
@testable import SautiCore

/// Synthetic samples at 16 kHz: no audio device is opened.
@Suite struct SpeechGateTests {
    private static let rate = MonoConverter.sampleRate
    /// SpeechGate's frame: 20 ms.
    private static let frame = Int(rate * 0.02)

    private static func silence(seconds: Double) -> [Float] {
        Array(repeating: 0, count: Int(rate * seconds))
    }

    /// A 300 Hz tone at -13 dB RMS over `frames` frames, then digital silence up to one second.
    private static func tone(frames: Int) -> [Float] {
        let voiced = (0..<(frames * frame)).map { Float(0.3 * sin(2 * Double.pi * 300 * Double($0) / rate)) }
        return voiced + silence(seconds: 1).dropFirst(voiced.count)
    }

    /// The default input sends exact zeros when it is muted or disconnected, for example a
    /// built-in mic with the lid closed.
    @Test func allZeroSamplesAreNoSignal() {
        let verdict = SpeechGate.verdict(Self.silence(seconds: 1))
        #expect(verdict == .noSignal)
        #expect(verdict.notice == "The microphone sent no sound: check the input in Sound settings")
    }

    /// Alternating ±0.001 is -60 dB RMS: a quiet room, not a dead input.
    @Test func lowNoiseIsNoSpeech() {
        let noise = (0..<Int(Self.rate)).map { $0.isMultiple(of: 2) ? Float(0.001) : -0.001 }
        let verdict = SpeechGate.verdict(noise)
        #expect(verdict == .noSpeech)
        #expect(verdict.notice == "No speech heard")
    }

    /// The smallest Float above zero, so any tolerance in the zero check fails this test.
    @Test func oneNonZeroSampleIsNoSpeechNotNoSignal() {
        var samples = Self.silence(seconds: 1)
        samples[100] = .leastNonzeroMagnitude
        #expect(SpeechGate.verdict(samples) == .noSpeech)
    }

    /// Under 0.3 s is a tap, too short to tell a dead input from a quiet one.
    @Test func aSilentRecordingUnderThreeTenthsOfASecondIsNoSpeech() {
        #expect(SpeechGate.verdict(Self.silence(seconds: 0.29)) == .noSpeech)
        #expect(SpeechGate.verdict(Self.silence(seconds: 0.3)) == .noSignal)
    }

    /// Twelve voiced 20 ms frames (0.24 s) are the least that counts as speech.
    @Test(arguments: [(11, SpeechGate.Verdict.noSpeech), (12, .speech), (50, .speech)])
    func speechNeedsTwelveVoicedFrames(frames: Int, expected: SpeechGate.Verdict) {
        let samples = Self.tone(frames: frames)
        #expect(SpeechGate.verdict(samples) == expected)
        #expect(SpeechGate.hasSpeech(samples) == (expected == .speech))
        #expect((SpeechGate.verdict(samples).notice == nil) == (expected == .speech))
    }
}
