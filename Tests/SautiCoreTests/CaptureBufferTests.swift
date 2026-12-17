import Foundation
import Testing
@testable import SautiCore

@Suite struct CaptureBufferTests {
    /// 1,024 frames at 48 kHz come out as about 341 samples at 16 kHz.
    private static let chunk = [Float](repeating: 0.25, count: 341)

    private func recorded(chunks: Int) -> CaptureBuffer {
        let buffer = CaptureBuffer()
        buffer.begin()
        for _ in 0..<chunks { buffer.append(Self.chunk) }
        return buffer
    }

    @Test func takeHandsOverTheRecordingAndKeepsNoCopy() {
        let buffer = recorded(chunks: 100)
        #expect(buffer.count == 34_100)
        #expect(buffer.capacity >= 34_100)

        let taken = buffer.take()

        #expect(taken.count == 34_100)
        #expect(taken.allSatisfy { $0 == 0.25 })
        #expect(buffer.count == 0)
        #expect(buffer.capacity == 0)
        #expect(!buffer.isCapturing)
    }

    @Test func discardDropsTheRecordingAndItsStorage() {
        let buffer = recorded(chunks: 10)
        #expect(buffer.count == 3_410)

        buffer.discard()

        #expect(buffer.count == 0)
        #expect(buffer.capacity == 0)
        #expect(!buffer.isCapturing)
    }

    @Test func samplesArriveOnlyBetweenBeginAndTake() {
        let buffer = CaptureBuffer()
        #expect(!buffer.append(Self.chunk))
        buffer.begin()
        #expect(buffer.isCapturing)
        #expect(buffer.append(Self.chunk))
        #expect(buffer.take().count == 341)
        #expect(!buffer.append(Self.chunk))
        #expect(buffer.count == 0)
    }

    @Test func beginStartsANewRecordingWithoutTheOldOne() {
        let buffer = recorded(chunks: 3)
        buffer.begin()
        buffer.append([0.5])
        #expect(buffer.take() == [0.5])
    }

    @Test func appendsFromManyThreadsAreAllKept() {
        let buffer = CaptureBuffer()
        buffer.begin()
        DispatchQueue.concurrentPerform(iterations: 200) { _ in buffer.append(Self.chunk) }
        #expect(buffer.take().count == 200 * 341)
    }
}
