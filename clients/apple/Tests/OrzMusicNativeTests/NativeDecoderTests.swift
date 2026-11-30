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
        #expect(NativeDecoderSupport.buildInfo.version == "1.4.0")
        #expect(NativeDecoderSupport.buildInfo.cacheNamespace.contains("1.4.0"))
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

    @Test func `Rejects empty input`() {
        #expect(throws: (any Error).self) {
            _ = try OrzNativeDecoder(data: Data(), format: "mod")
        }
    }
}
