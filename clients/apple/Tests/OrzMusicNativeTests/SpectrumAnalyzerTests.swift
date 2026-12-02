import Foundation
import Testing
@testable import OrzMusicNative

/// `SpectrumAnalyzer` 是纯计算：给定 PCM 就该给出确定的柱子，和播放器无关，
/// 所以这里不需要起 AVAudioEngine。
@Suite("SpectrumAnalyzer")
struct SpectrumAnalyzerTests {
    private let sampleRate = 48_000.0
    private let frameCount = 1024

    private func sine(frequency: Double, amplitude: Float, frames: Int) -> [Float] {
        (0..<frames).map { index in
            amplitude * Float(sin(2 * Double.pi * frequency * Double(index) / sampleRate))
        }
    }

    private func levels(_ samples: [Float], analyzer: SpectrumAnalyzer) -> [Float] {
        samples.withUnsafeBufferPointer { buffer in
            analyzer.levels(mono: buffer.baseAddress!, count: buffer.count, sampleRate: sampleRate)
        }
    }

    /// 1 kHz 正弦应落在对数分组的第 25 根柱附近（40 Hz…16 kHz 共 48 根）。
    @Test func `Places a pure tone in the matching band`() {
        let analyzer = SpectrumAnalyzer()
        // 预热几帧，让快起慢落稳定下来。
        var result: [Float] = []
        for _ in 0..<4 {
            result = levels(sine(frequency: 1_000, amplitude: 0.8, frames: frameCount), analyzer: analyzer)
        }

        #expect(result.count == SpectrumAnalyzer.barCount)
        let peakIndex = result.enumerated().max(by: { $0.element < $1.element })?.offset ?? -1
        #expect((24...27).contains(peakIndex), "peak bar \(peakIndex) 不在 1 kHz 对应的频段")
        #expect(result[peakIndex] > 0.6)
        // 低频端不该被 1 kHz 带起来。
        #expect(result[0] < 0.2)
        #expect(result.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    @Test func `Silence stays flat`() {
        let analyzer = SpectrumAnalyzer()
        let silent = [Float](repeating: 0, count: frameCount)
        var result: [Float] = []
        for _ in 0..<3 { result = levels(silent, analyzer: analyzer) }
        #expect(result.allSatisfy { $0 == 0 })
    }

    /// 快起慢落：输入变静音后柱子不会立刻塌到 0。
    @Test func `Decays instead of dropping instantly`() {
        let analyzer = SpectrumAnalyzer()
        var loud: [Float] = []
        for _ in 0..<4 {
            loud = levels(sine(frequency: 440, amplitude: 0.9, frames: frameCount), analyzer: analyzer)
        }
        let peak = loud.max() ?? 0
        #expect(peak > 0.5)

        let quiet = levels([Float](repeating: 0, count: frameCount), analyzer: analyzer)
        let afterOneFrame = quiet.max() ?? 0
        #expect(afterOneFrame > 0, "一帧静音就归零说明没有做慢回落")
        #expect(afterOneFrame < peak)

        var tail = quiet
        for _ in 0..<20 { tail = levels([Float](repeating: 0, count: frameCount), analyzer: analyzer) }
        #expect((tail.max() ?? 0) < 0.05, "静音 20 帧后应基本归零")
    }

    @Test func `Reset clears the decay tail`() {
        let analyzer = SpectrumAnalyzer()
        _ = levels(sine(frequency: 440, amplitude: 0.9, frames: frameCount), analyzer: analyzer)
        analyzer.reset()
        let result = levels([Float](repeating: 0, count: frameCount), analyzer: analyzer)
        #expect(result.allSatisfy { $0 == 0 })
    }

    @Test func `Short buffers are zero padded, not read past the end`() {
        let analyzer = SpectrumAnalyzer()
        let short = sine(frequency: 1_000, amplitude: 0.8, frames: 256)
        let result = levels(short, analyzer: analyzer)
        #expect(result.count == SpectrumAnalyzer.barCount)
        #expect(result.allSatisfy { $0.isFinite })
    }
}
