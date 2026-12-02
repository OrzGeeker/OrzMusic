import Observation
import SwiftUI

/// 播放管线 → UI 的声场数据。和 Android `VisualizerBus` / Web `OrzAudioVisualizer`
/// 同一层职责：播放器只管推 0…1 的电平，这里只负责保存与衰减。
///
/// 单独成一个 `@Observable` 对象而不是挂在 `AppModel` 上，是为了让 30 Hz 的柱状
/// 更新只重绘声场视图，不惊动曲库列表。
@Observable
final class SpectrumModel {
    static let barCount = 48

    private(set) var levels: [Float]
    private(set) var isLive = false
    /// 最近一次收到真实采样的时间（判断“播放中但没有 tap”用）。
    @ObservationIgnored private(set) var lastFrameAt: Date?

    init() {
        levels = [Float](repeating: 0, count: Self.barCount)
    }

    func update(_ levels: [Float]) {
        guard !levels.isEmpty else { return }
        self.levels = levels
        isLive = true
        lastFrameAt = Date()
    }

    /// 暂停/换曲：把柱子收回到静默，不立刻清零，看起来像自然衰减。
    func decay() {
        isLive = false
        let damped = levels.map { $0 * 0.4 }
        levels = damped
    }

    func reset() {
        levels = [Float](repeating: 0, count: Self.barCount)
        isLive = false
        lastFrameAt = nil
    }
}

/// 镜像柱状声场，配色与 Web `spectrumColor()` 一致（薄荷 → 青 → 紫 → 琥珀）。
/// 柱数按可用宽度压缩/拉伸，与 Android `VisualizerBars(maxBars:)` 的线性插值一致。
struct SpectrumBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var levels: [Float]
    var active: Bool
    var maxBars: Int = 0
    var showsIdleBaseline = true

    var body: some View {
        Canvas { context, size in
            let source = max(levels.count, 1)
            let bars = maxBars > 0 ? max(1, maxBars) : source
            let gap = bars <= 12 ? 2.0 : 3.0
            let width = max(1, (size.width - gap * CGFloat(bars - 1)) / CGFloat(bars))
            let middle = size.height / 2
            let minimum = size.height * 0.07

            for index in 0..<bars {
                let position = bars <= 1 ? 0 : Double(index) * Double(source - 1) / Double(bars - 1)
                let low = min(Int(position), source - 1)
                let high = min(low + 1, source - 1)
                let fraction = Float(position - Double(low))
                let value = ((levels.indices.contains(low) ? levels[low] : 0) * (1 - fraction)
                    + (levels.indices.contains(high) ? levels[high] : 0) * fraction)
                let level = CGFloat(min(max(value, 0), 1))
                let height = max(minimum, size.height * (0.07 + 0.93 * level))
                let rect = CGRect(
                    x: CGFloat(index) * (width + gap),
                    y: middle - height / 2,
                    width: width,
                    height: height
                )
                let path = Path(roundedRect: rect, cornerRadius: width / 2)
                let color = active
                    ? Self.color(at: Double(index) / Double(max(bars - 1, 1)))
                    : OrzTheme.mutedDim
                context.fill(path, with: .color(color.opacity(active ? 0.72 : 0.28)))
            }
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.05), value: levels)
        .accessibilityHidden(true)
    }

    /// 频段位置 0…1 → 颜色，和 Web `spectrumColor()` 同一组停靠点。
    static func color(at position: Double) -> Color {
        let green = (0.224, 0.898, 0.549)   // #39E58C
        let cyan = (0.133, 0.827, 0.933)    // #22D3EE
        let purple = (0.655, 0.545, 0.980)  // #A78BFA
        let amber = (0.984, 0.749, 0.141)   // #FBBF24

        func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> Color {
            Color(
                red: a.0 + (b.0 - a.0) * t,
                green: a.1 + (b.1 - a.1) * t,
                blue: a.2 + (b.2 - a.2) * t
            )
        }

        let value = min(max(position, 0), 1)
        if value < 0.33 { return mix(green, cyan, value / 0.33) }
        if value < 0.66 { return mix(cyan, purple, (value - 0.33) / 0.33) }
        return mix(purple, amber, (value - 0.66) / 0.34)
    }
}

/// 播放坞上方的可折叠声场面板，对齐 Web `.viz-panel` / Android `VisualizerPanel`。
struct VisualizerPanel: View {
    @Environment(AppModel.self) private var model
    let compact: Bool
    var onCollapse: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
            Group {
                HStack(spacing: 8) {
                    Text("全息声场")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(OrzTheme.accent)
                    Text(model.spectrum.isLive ? "PCM · 实时" : "PCM · 待机")
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(OrzTheme.mutedDim)
                    Spacer()
                    Button(action: onCollapse) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(HeaderPillStyle())
                    .accessibilityLabel("收起声场")
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)

                SpectrumBars(
                    levels: model.spectrum.levels,
                    active: model.isPlaying,
                    maxBars: compact ? 32 : 48
                )
                .frame(height: compact ? 44 : 64)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .background(.ultraThinMaterial)
    }
}

/// 收起后的入口，对齐 Web `.viz-expand-btn` / Android `CollapsedVisualizer`。
struct VisualizerExpandButton: View {
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 5) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 9, weight: .bold))
                Text("声场")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(OrzTheme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(OrzTheme.accentSoft, in: .capsule)
            .overlay(Capsule().strokeBorder(OrzTheme.accent.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("展开声场")
    }
}
