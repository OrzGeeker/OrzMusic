import Accelerate
import Foundation

/// 把 PCM 采样算成 0…1 的柱状电平，和 Web `visualizer.js` / Android
/// `VisualizerAudioProcessor` 用同一套参数（1024 点 FFT、40 Hz…16 kHz 对数分组、
/// `((dB + 50) / 50)^1.55`、快起慢落），保证三端看到的是同一种“声场”。
///
/// 只在分析线程上调用，内部不加锁；跨线程的交给调用方。
public final class SpectrumAnalyzer: @unchecked Sendable {
    /// 柱数：Android `VisualizerBus.BAR_COUNT`。
    public static let barCount = 48

    private let fftSize = 1024
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup?
    private var window: [Float]
    private var windowed: [Float]
    private var realPart: [Float]
    private var imagPart: [Float]
    private var magnitudes: [Float]
    private var smoothed = [Float](repeating: 0, count: SpectrumAnalyzer.barCount)

    public init() {
        let size = 1024
        log2n = vDSP_Length(log2(Float(size)))
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: size)
        vDSP_hann_window(&window, vDSP_Length(size), Int32(vDSP_HANN_NORM))
        windowed = [Float](repeating: 0, count: size)
        realPart = [Float](repeating: 0, count: size / 2)
        imagPart = [Float](repeating: 0, count: size / 2)
        magnitudes = [Float](repeating: 0, count: size / 2)
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    /// 清空衰减状态（切歌 / 停止时调用，避免上一首的柱子残留）。
    public func reset() {
        smoothed = [Float](repeating: 0, count: Self.barCount)
    }

    /// - Parameters:
    ///   - mono: 单声道采样（已混音），长度至少 `fftSize`；不足时补零。
    ///   - sampleRate: 采样率。
    /// - Returns: `barCount` 个 0…1 电平。
    public func levels(mono: UnsafePointer<Float>, count: Int, sampleRate: Double) -> [Float] {
        let size = fftSize
        let usable = min(max(count, 0), size)
        if usable > 0 {
            vDSP_vmul(mono, 1, window, 1, &windowed, 1, vDSP_Length(usable))
        }
        if usable < size {
            for index in usable..<size { windowed[index] = 0 }
        }

        guard let fftSetup else {
            return [Float](repeating: 0, count: Self.barCount)
        }

        realPart.withUnsafeMutableBufferPointer { real in
            imagPart.withUnsafeMutableBufferPointer { imag in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imag.baseAddress!)
                windowed.withUnsafeBufferPointer { samples in
                    samples.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: size / 2) { complex in
                        vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(size / 2))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(size / 2))
            }
        }

        // vDSP 的 packed real FFT 输出是真实幅度的一半，乘 2 还原正弦幅度；
        // 再按 N 归一化（与 Android 的 `sqrt(re²+im²) * 4 / N` 同一量级）。
        var scale = Float(2.0 / Double(size))
        vDSP_vsmul(magnitudes, 1, &scale, &magnitudes, 1, vDSP_Length(size / 2))

        let bars = Self.barCount
        var next = [Float](repeating: 0, count: bars)
        let binHz = Float(sampleRate) / Float(size)
        let nyquist = Float(sampleRate) / 2
        let minHz: Float = 40
        let maxHz = min(16_000, nyquist * 0.92)
        guard maxHz > minHz, binHz > 0 else { return next }
        let ratio = maxHz / minHz

        // 低频（前 1/4 根）单独算能量：底鼓/贝斯是“节奏感”的主要来源。
        var bassEnergy: Float = 0

        for bar in 0..<bars {
            let low = minHz * pow(ratio, Float(bar) / Float(bars))
            let high = minHz * pow(ratio, Float(bar + 1) / Float(bars))
            let binLow = min(max(Int(low / binHz), 1), size / 2 - 2)
            let binHigh = min(max(Int(high / binHz) + 1, binLow + 1), size / 2 - 1)
            var peak: Float = 0
            for bin in binLow..<binHigh where magnitudes[bin] > peak {
                peak = magnitudes[bin]
            }
            let db = 20 * log10(peak + 1e-6)
            // 绝对电平只做一次映射（-58…-6 dB），靠“变化”出节奏：
            // 之前用每柱 AGC 做相对归一化，稳态段落全被拉到顶，反而糊成一堵墙。
            let absolute = min(max((db + 58) / 52, 0), 1)
            // 瞬态增强：比上一帧明显变大时额外抬一截（鼓点/重音）。
            let rise = max(0, absolute - smoothed[bar])
            var level = min(1, absolute + rise * 1.8)
            if bar < bars / 4 {
                bassEnergy = max(bassEnergy, level)
                level = min(1, level * 1.08)
            }
            // 快起慢落：上升保留 0.20 旧值（几乎立刻到位），回落留 0.72。
            let keep: Float = level > smoothed[bar] ? 0.20 : 0.72
            next[bar] = min(max(smoothed[bar] * keep + level * (1 - keep), 0), 1)
        }

        // 强低频冲击时中高频轻轻跟一下，幅度克制，避免整排一起顶到 1。
        if bassEnergy > 0.72 {
            let punch = (bassEnergy - 0.72) * 0.18
            for bar in (bars / 4)..<bars {
                next[bar] = min(1, next[bar] + punch)
            }
        }
        smoothed = next
        return next
    }
}
