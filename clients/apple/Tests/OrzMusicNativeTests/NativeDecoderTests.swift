import Foundation
import Testing
@testable import OrzMusicNative

struct NativeDecoderTests {
    /// 与 upstream `Tests/SDK/parallel_conformance.c` 同一份最小 MIDI。
    private let midiFixture: Data = {
        let bytes: [UInt8] = [
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "h"), UInt8(ascii: "d"),
            0, 0, 0, 6, 0, 0, 0, 1, 0, 96,
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "r"), UInt8(ascii: "k"),
            0, 0, 0, 15,
            0, 0xC0, 0,
            0, 0x90, 60, 100,
            96, 0x80, 60, 0,
            0, 0xFF, 0x2F, 0,
        ]
        return Data(bytes)
    }()

    @Test func `Runtime reports full profile and 23 formats`() {
        #expect(NativeDecoderSupport.formats.count == 23)
        #expect(NativeDecoderSupport.supports(format: "mod"))
        #expect(NativeDecoderSupport.supports(format: "XM"))
        #expect(NativeDecoderSupport.supports(format: "sc68"))
        #expect(NativeDecoderSupport.buildInfo.profile == "full")
        #expect(NativeDecoderSupport.buildInfo.version == "1.5.0")
        #expect(NativeDecoderSupport.buildInfo.cacheNamespace.contains("1.5.0"))
    }

    @Test func `Decodes MIDI fixture to PCM`() throws {
        let decoder = try OrzNativeDecoder(data: midiFixture, format: "mid")
        #expect(decoder.info.sampleRate > 0)
        #expect(decoder.info.channels > 0)

        var frames = 0
        for _ in 0..<8 {
            let pcm = try decoder.render(maxFrames: 512)
            if pcm.isEmpty { break }
            frames += pcm.count / decoder.info.channels
            #expect(pcm.contains { $0 != 0 })
        }
        #expect(frames > 0)
    }

    @Test func `Buffer reuse render matches the allocating path`() throws {
        let decoder = try OrzNativeDecoder(data: midiFixture, format: "mid")
        let frames = 512
        let capacity = frames * decoder.info.channels
        let scratch = UnsafeMutablePointer<Float>.allocate(capacity: capacity)
        defer { scratch.deallocate() }

        // Two handles over the same bytes must produce identical PCM; the
        // reuse path must not change what is rendered.
        let viaBuffer = try decoder.render(into: scratch, maxFrames: frames)
        #expect(viaBuffer > 0)
        let buffered = Array(UnsafeBufferPointer(start: scratch, count: viaBuffer * decoder.info.channels))

        let fresh = try OrzNativeDecoder(data: midiFixture, format: "mid")
        let allocating = try fresh.render(maxFrames: frames)
        #expect(allocating.count == buffered.count)
        #expect(allocating == buffered)

        #expect(throws: (any Error).self) {
            _ = try decoder.render(into: scratch, maxFrames: 0)
        }
    }

    @Test func `Subsong metadata and seek capability come from ABI 1.1`() throws {
        let decoder = try OrzNativeDecoder(data: midiFixture, format: "mid")
        // MIDI is single-song and declares neither native nor render-forward seek.
        #expect(decoder.info.subsongCount == 1)
        #expect(decoder.info.formatID == "mid")
        #expect(!decoder.info.supportsSeek)
        #expect(!decoder.info.supportsFastForwardSeek)

        let subsongs = decoder.subsongs()
        #expect(subsongs.count == 1)
        #expect(subsongs.first?.index == 0)
        #expect(subsongs.first?.isDefault == true)
        #expect((subsongs.first?.durationMs ?? 0) > 0)
        #expect(subsongs.first?.displayName == "Subsong 1")  // no title in MIDI
    }

    @Test func `Rejects empty input`() {
        #expect(throws: (any Error).self) {
            _ = try OrzNativeDecoder(data: Data(), format: "mod")
        }
    }
}
