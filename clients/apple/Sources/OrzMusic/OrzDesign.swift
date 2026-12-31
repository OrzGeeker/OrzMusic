import SwiftUI
import OrzMusicCore

/// 语义化设计令牌。
///
/// 品牌外观与 Web / Android 对齐：近黑画布、暖白文字、薄荷绿强调色、格式色只做
/// 小面积识别（徽标 / 光晕 / 圆点）。**Apple 端固定深色品牌外观**，与上游两个客户端
/// 一致；不是跟随系统亮色。依据见 docs/11 §3。
enum OrzTheme {
    static let bg = Color(hex: 0x0B0D0C)
    static let panel = Color(hex: 0x101311)
    static let panel2 = Color(hex: 0x151917)
    static let panel3 = Color(hex: 0x1A1F1B)
    static let line = Color(hex: 0x242A26)
    static let lineStrong = Color(hex: 0x3A413D)
    static let text = Color(hex: 0xF4F2EA)
    static let muted = Color(hex: 0x89918B)
    static let mutedDim = Color(hex: 0x626A65)
    static let accent = Color(hex: 0x39E58C)
    static let accentSoft = accent.opacity(0.12)
    static let danger = Color(hex: 0xFF6B6B)

    static func formatColor(_ group: String) -> Color {
        switch group {
        case "modules": return Color(hex: 0x8BE9FD)
        case "retro": return Color(hex: 0xFBBF24)
        case "synth": return accent
        case "standard": return Color(hex: 0xA1A1AA)
        default: return Color(hex: 0x94A3B8)
        }
    }

    static func formatColor(format: String) -> Color {
        formatColor(FormatCatalog.meta(format: format).group)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// OrzMusic 品牌标记：暖白圆环 + 薄荷五柱（与 `orz-logo.svg` 同一几何语义）。
struct OrzMark: View {
    var size: CGFloat = 24
    var ringColor: Color = OrzTheme.text
    var barColor: Color = OrzTheme.accent

    private let heights: [CGFloat] = [0.34, 0.62, 0.46, 0.74, 0.30]

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor, lineWidth: max(1.5, size * 0.085))
            HStack(alignment: .center, spacing: size * 0.055) {
                ForEach(Array(heights.enumerated()), id: \.offset) { _, height in
                    Capsule()
                        .fill(barColor)
                        .frame(width: size * 0.075, height: size * height)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 与 Web `brand-home` / Android 侧栏一致的字标：Orz（暖白）+ Music（薄荷）+ CHIP AUDIO。
struct OrzBrandLockup: View {
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 7 : 9) {
            OrzMark(size: compact ? 26 : 32)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("Orz").foregroundStyle(OrzTheme.text)
                    Text("Music").foregroundStyle(OrzTheme.accent)
                }
                .font(.system(size: compact ? 17 : 20, weight: .bold, design: .default))
                .tracking(-0.4)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

                if !compact {
                    Text("CHIP AUDIO")
                        .font(.system(size: 7.5, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(OrzTheme.mutedDim)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("OrzMusic，CHIP AUDIO")
    }
}

struct Eyebrow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .tracking(1.4)
            .foregroundStyle(OrzTheme.accent)
            .lineLimit(1)
    }
}

/// 封面占位：后端没有 album artwork，用近黑面板 + 品牌标记 + 格式色微光代替。
/// 与 Web 的 `.track-art`（黑底 + 品牌 logo）同一语义，格式色只做识别，不整块铺色。
/// 封面 tile 的三种状态。**状态槽只渲染一种内容** —— 以前把波动条叠在
/// 中间的 O 形标上，两个图形重叠（2026-12-03 反馈）。
enum CoverState {
    case idle
    case playing
    case paused
}

struct CoverArt: View {
    let format: String
    var seed: String = ""
    var size: CGFloat = 44
    var state: CoverState = .idle

    var body: some View {
        let tint = OrzTheme.formatColor(format: format)
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        // 光晕必须先裁进圆角再叠描边：`overlay` 不继承形状，中心在角上时会
        // 把那个角涂成方块（真机反馈「一个角是直角」）。
        shape
            .fill(OrzTheme.panel2)
            .overlay {
                RadialGradient(
                    colors: [tint.opacity(0.22), .clear],
                    center: glowCenter,
                    startRadius: 0,
                    endRadius: size * 0.72
                )
                .clipShape(shape)
            }
            .overlay {
                switch state {
                case .idle:
                    OrzMark(size: size * 0.52, ringColor: OrzTheme.text.opacity(0.92))
                case .playing:
                    PlayingBars(active: true)
                case .paused:
                    PlayingBars(active: false)
                }
            }
            .overlay {
                shape.strokeBorder(OrzTheme.line, lineWidth: 1)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private var glowCenter: UnitPoint {
        let seedValue = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff }
        switch seedValue % 4 {
        case 0: return UnitPoint(x: 0.18, y: 0.18)
        case 1: return UnitPoint(x: 0.82, y: 0.18)
        case 2: return UnitPoint(x: 0.18, y: 0.82)
        default: return UnitPoint(x: 0.82, y: 0.82)
        }
    }
}

struct FormatBadge: View {
    let format: String

    var body: some View {
        let meta = FormatCatalog.meta(format: format)
        let color = OrzTheme.formatColor(meta.group)
        Text(format.uppercased())
            .font(.system(size: 9, weight: .heavy))
            .tracking(0.5)
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.11), in: .rect(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(color.opacity(0.24), lineWidth: 1)
            }
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// 播放中的三根柱，替代 SF Symbol，和 Web/Android 的 `playing-bars` 一致。
/// 「正在播放」的跳动柱：三端同一套（5 根、2pt 宽、活动高度 4…11）。
///
/// 暂停时不是消失，而是**静止**成高低错落的一排 —— 既表示"这首是当前曲目"，
/// 又不会和播放态混淆。
struct PlayingBars: View {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 静止时的高度（暂停 / Reduce Motion），刻意做成参差，读起来像"被按住的波形"。
    private static let restingHeights: [CGFloat] = [5, 9, 6, 11, 7]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !active || reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(active ? OrzTheme.accent : OrzTheme.muted)
                        .frame(width: 2, height: height(index: index, time: time))
                }
            }
        }
        .frame(height: 11)
        .accessibilityHidden(true)
    }

    private func height(index: Int, time: TimeInterval) -> CGFloat {
        guard active, !reduceMotion else { return Self.restingHeights[index] }
        let phase = time * 7 + Double(index) * 1.1
        return 4 + CGFloat(abs(sin(phase))) * 7
    }
}

/// 空状态/错误状态统一走系统 `ContentUnavailableView`。
struct LoadFailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("无法连接曲库", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("重试", action: retry)
                .buttonStyle(.glassProminent)
                .tint(OrzTheme.accent)
        }
    }
}

struct ServerStatusLabel: View {
    let online: Bool
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(online ? OrzTheme.accent : OrzTheme.mutedDim)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(online ? OrzTheme.muted : OrzTheme.mutedDim)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 顶栏小圆角按钮（队列 / 刷新 / 保存）：与 Web 的 `.icon-btn` 同一层级。
struct HeaderPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(configuration.isPressed ? OrzTheme.text : OrzTheme.muted)
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(Capsule().fill(OrzTheme.panel2))
            .overlay(Capsule().strokeBorder(OrzTheme.line, lineWidth: 1))
    }
}
