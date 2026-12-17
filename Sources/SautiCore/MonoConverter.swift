import AVFAudio

/// Turns float input buffers of any rate, channel count and channel layout into 16 kHz
/// mono floats. The channels are averaged before resampling: `AVAudioConverter.downmix`
/// mixes only known speaker layouts and turns discrete multi-input layouts into silence.
public final class MonoConverter {
    public static let sampleRate = 16_000.0

    private let monoFormat: AVAudioFormat
    private let outFormat: AVAudioFormat
    private let converter: AVAudioConverter

    public init?(from inFormat: AVAudioFormat) {
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0, inFormat.commonFormat == .pcmFormatFloat32,
              let monoFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: inFormat.sampleRate, channels: 1, interleaved: false),
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: monoFormat, to: outFormat)
        else { return nil }
        self.monoFormat = monoFormat
        self.outFormat = outFormat
        self.converter = converter
    }

    /// Drops the samples the resampler holds from the last buffer, so a new recording
    /// does not start with the end of the previous one.
    public func reset() {
        converter.reset()
    }

    public func convert(_ buffer: AVAudioPCMBuffer) -> [Float]? {
        guard let mono = mixedToMono(buffer) else { return nil }
        let capacity = AVAudioFrameCount(Double(mono.frameLength) * outFormat.sampleRate / monoFormat.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
        let input = OneShotInput(mono)
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in input.next(status) }
        guard error == nil, let data = out.floatChannelData else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
    }

    private func mixedToMono(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        guard channels > 0, let source = buffer.floatChannelData,
              let mono = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: buffer.frameLength),
              let target = mono.floatChannelData?[0]
        else { return nil }
        mono.frameLength = buffer.frameLength
        let interleaved = buffer.format.isInterleaved
        let scale = 1 / Float(channels)
        for frame in 0..<frames {
            var sum: Float = 0
            for channel in 0..<channels {
                sum += interleaved ? source[0][frame * channels + channel] : source[channel][frame]
            }
            target[frame] = sum * scale
        }
        return mono
    }
}

/// Gives the converter one buffer, then reports that no more data is ready. Unchecked:
/// `AVAudioConverter.convert(to:error:withInputFrom:)` calls the block synchronously.
private final class OneShotInput: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?

    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

    func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        guard let buffer else {
            status.pointee = .noDataNow
            return nil
        }
        self.buffer = nil
        status.pointee = .haveData
        return buffer
    }
}
