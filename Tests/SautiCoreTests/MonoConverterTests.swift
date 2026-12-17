import AVFAudio
import Foundation
import Testing
@testable import SautiCore

/// Synthetic buffers only: no audio device is opened.
@Suite struct MonoConverterTests {
    private static let toneAmplitude: Float = 0.3
    /// SpeechGate's per-frame threshold for a voiced frame.
    private static let speechGateDecibels = -45.0
    /// One second at 16 kHz, less the few hundred samples the converter holds as filter delay.
    private static let oneSecond = 15_600...16_000

    /// `interleaved` uses a discrete layout with the samples of each frame side by side.
    enum Layout: Sendable { case stereo, discrete, unknown, interleaved }

    private static func format(rate: Double, channels: AVAudioChannelCount, layout: Layout) -> AVAudioFormat? {
        let tag: AudioChannelLayoutTag
        switch layout {
        case .stereo: tag = channels == 1 ? kAudioChannelLayoutTag_Mono : kAudioChannelLayoutTag_Stereo
        case .discrete, .interleaved: tag = kAudioChannelLayoutTag_DiscreteInOrder | channels
        case .unknown: tag = kAudioChannelLayoutTag_Unknown | channels
        }
        guard let channelLayout = AVAudioChannelLayout(layoutTag: tag) else { return nil }
        return AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, interleaved: layout == .interleaved, channelLayout: channelLayout)
    }

    /// One second of a 300 Hz tone on the given channels, silence on the others, sent in ten buffers.
    private func convertTone(rate: Double = 48_000, channels: AVAudioChannelCount, voiced: Set<Int>, layout: Layout) throws -> [Float] {
        let format = try #require(Self.format(rate: rate, channels: channels, layout: layout))
        #expect(format.channelCount == channels)
        let converter = try #require(MonoConverter(from: format))
        let chunk = AVAudioFrameCount(rate / 10)
        var output: [Float] = []
        var frame = 0
        while frame < Int(rate) {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk))
            buffer.frameLength = chunk
            let data = try #require(buffer.floatChannelData)
            let count = Int(channels)
            for i in 0..<Int(chunk) {
                let value = Self.toneAmplitude * Float(sin(2 * Double.pi * 300 * Double(frame + i) / rate))
                for channel in 0..<count {
                    let sample = voiced.contains(channel) ? value : 0
                    if layout == .interleaved { data[0][i * count + channel] = sample } else { data[channel][i] = sample }
                }
            }
            output += try #require(converter.convert(buffer))
            frame += Int(chunk)
        }
        return output
    }

    private func decibels(_ samples: [Float]) -> Double {
        let mean = samples.reduce(0) { $0 + Double($1) * Double($1) } / Double(max(samples.count, 1))
        return 20 * log10(max(mean.squareRoot(), 1e-9))
    }

    /// The tone's level after averaging: a voice on one of two channels comes out 6 dB lower.
    private func expectedDecibels(voiced: Int, of channels: Int) -> Double {
        20 * log10(Double(Self.toneAmplitude) / 2.squareRoot() * Double(voiced) / Double(channels))
    }

    /// Each input channel alone and all channels together, for mono, stereo, two- and
    /// four-input interfaces (discrete or unknown layouts) and interleaved input.
    @Test(arguments: [
        (1, [0], Layout.stereo),
        (2, [0], .stereo), (2, [1], .stereo), (2, [0, 1], .stereo),
        (2, [0], .discrete), (2, [1], .discrete),
        (2, [1], .unknown), (2, [1], .interleaved),
        (4, [0], .discrete), (4, [1], .discrete), (4, [2], .discrete), (4, [3], .discrete), (4, [0, 1, 2, 3], .discrete),
        (4, [3], .unknown), (4, [3], .interleaved),
    ] as [(Int, [Int], Layout)])
    func aToneOnAnyInputChannelIsKept(channels: Int, voiced: [Int], layout: Layout) throws {
        let output = try convertTone(channels: AVAudioChannelCount(channels), voiced: Set(voiced), layout: layout)
        #expect(Self.oneSecond.contains(output.count))
        let level = decibels(output)
        #expect(level > Self.speechGateDecibels)
        #expect(abs(level - expectedDecibels(voiced: voiced.count, of: channels)) < 0.5)
    }

    /// Level and count alone would pass a mixer that reads interleaved frames at the wrong stride.
    @Test(arguments: [2, 4])
    func interleavedInputGivesTheSameSamplesAsPlanarInput(channels: Int) throws {
        let voiced: Set<Int> = [channels - 1]
        let planar = try convertTone(channels: AVAudioChannelCount(channels), voiced: voiced, layout: .discrete)
        let interleaved = try convertTone(channels: AVAudioChannelCount(channels), voiced: voiced, layout: .interleaved)
        #expect(Self.oneSecond.contains(planar.count))
        #expect(interleaved == planar)
    }

    @Test func aTwoChannelInputAt44100IsResampledAndMixed() throws {
        let output = try convertTone(rate: 44_100, channels: 2, voiced: [1], layout: .stereo)
        #expect(Self.oneSecond.contains(output.count))
        #expect(abs(decibels(output) - expectedDecibels(voiced: 1, of: 2)) < 0.5)
    }

    /// The tail the resampler holds after a buffer of tone, as it comes out with the next silent buffer.
    private func tailAfterTone(resetBetween: Bool) throws -> [Float] {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let converter = try #require(MonoConverter(from: format))
        let tone = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        tone.frameLength = 4_800
        let data = try #require(tone.floatChannelData)
        for i in 0..<4_800 { data[0][i] = Self.toneAmplitude * Float(sin(2 * Double.pi * 300 * Double(i) / 48_000)) }
        let silence = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        silence.frameLength = 4_800
        _ = try #require(converter.convert(tone))
        if resetBetween { converter.reset() }
        return try #require(converter.convert(silence))
    }

    @Test func withoutAResetTheNextBufferStartsWithTheHeldTail() throws {
        #expect(decibels(try tailAfterTone(resetBetween: false)) > -60)
    }

    @Test func aResetDropsTheHeldTail() throws {
        let tail = try tailAfterTone(resetBetween: true)
        #expect(!tail.isEmpty)
        #expect(decibels(tail) < -150)
    }

    @Test func silenceStaysSilent() throws {
        let output = try convertTone(channels: 2, voiced: [], layout: .stereo)
        #expect(Self.oneSecond.contains(output.count))
        #expect(decibels(output) < -150)
    }

    @Test func onlyFloatFormatsWithARateAndChannelsAreAccepted() throws {
        let float = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        #expect(MonoConverter(from: float) != nil)
        #expect(MonoConverter(from: AVAudioFormat()) == nil)
        let integer = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, channels: 1, interleaved: false))
        #expect(MonoConverter(from: integer) == nil)
    }
}
