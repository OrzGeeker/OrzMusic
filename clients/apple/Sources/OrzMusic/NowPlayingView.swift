import SwiftUI
import OrzMusicCore

struct NowPlayingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var scrubValue: Double?

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 760

            ZStack {
                #if os(macOS)
                ambientBackground
                #endif

                if let song = model.queue.current {
                    if wide {
                        let layout = wideLayout(proxy: proxy)
                        HStack(alignment: .center, spacing: layout.gap) {
                            VStack(spacing: 14) {
                                artwork(song, side: layout.side)
                                spectrum(wide: true, side: layout.side)
                            }
                            VStack(spacing: 8) {
                                Eyebrow(text: "正在播放")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                controls(song)
                                    .frame(maxWidth: 440)
                            }
                            // 右列吃掉剩余宽度，绝不越过 sheet 边界（之前固定 420+44+440
                            // 在 760 宽的 macOS sheet 上会裁掉标题/进度条/音量条右侧）。
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .padding(.horizontal, layout.padding)
                        .padding(.vertical, layout.verticalPadding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // 关闭按钮固定在 sheet 右上角（与设置/队列 sheet 一致），
                        // 不跟着右侧控制列垂直居中。
                        .overlay(alignment: .topTrailing) {
                            closeButton
                                .padding(.top, max(16, layout.verticalPadding * 0.55))
                                .padding(.trailing, max(20, layout.padding * 0.65))
                        }
                    } else {
                        // 小屏（iPhone SE）高度不够时整页可滚动，否则音量行会被裁掉。
                        ScrollView(.vertical) {
                            VStack(spacing: 12) {
                                HStack(spacing: 8) {
                                    Eyebrow(text: "正在播放")
                                    Spacer()
                                    closeButton
                                }
                                VStack(spacing: 8) {
                                    artwork(song, side: artworkSide(proxy: proxy, wide: false))
                                    spectrum(wide: false, side: artworkSide(proxy: proxy, wide: false))
                                }
                                controls(song)
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollIndicators(.hidden)
                    }
                } else {
                    ContentUnavailableView {
                        Label("还没有在播放的曲目", systemImage: "music.note")
                    } description: {
                        Text("从曲库或搜索里选一首。")
                    }
                    .foregroundStyle(OrzTheme.text)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.hidden)
        #if os(iOS)
        .presentationDetents([.large])
        .presentationBackground { ambientBackground }
        #else
        .frame(minWidth: 860, minHeight: 620)
        #endif
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            ZStack {
                Circle().fill(OrzTheme.panel2)
                Circle().strokeBorder(OrzTheme.lineStrong.opacity(0.6), lineWidth: 1)
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(OrzTheme.text)
            }
            .frame(width: 38, height: 38)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("关闭正在播放")
    }

    // MARK: - 背景

    private var ambientBackground: some View {
        let tint = model.queue.current.map { OrzTheme.formatColor(format: $0.fileFormat) } ?? OrzTheme.accent
        return ZStack {
            OrzTheme.bg
            RadialGradient(
                colors: [OrzTheme.accent.opacity(0.10), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 520
            )
            RadialGradient(
                colors: [tint.opacity(0.16), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 620
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - 封面

    private struct WideLayout {
        let padding: CGFloat
        let verticalPadding: CGFloat
        let gap: CGFloat
        let side: CGFloat
    }

    /// 宽屏双栏：封面与右侧控制区必须一起放进实际 sheet 宽度，
    /// 窗口被缩到最小宽度（860）时也不会把控制区裁到屏幕外。
    private func wideLayout(proxy: GeometryProxy) -> WideLayout {
        let padding = min(44, max(24, proxy.size.width * 0.045))
        let verticalPadding = min(44, max(20, proxy.size.height * 0.05))
        let gap = min(44, max(20, proxy.size.width * 0.04))
        let availableWidth = max(280, proxy.size.width - padding * 2 - gap)
        let side = min(
            max(160, proxy.size.height - verticalPadding * 2 - 70),
            420,
            availableWidth * 0.46
        )
        return WideLayout(padding: padding, verticalPadding: verticalPadding, gap: gap, side: side)
    }

    private func artworkSide(proxy: GeometryProxy, wide: Bool) -> CGFloat {
        if wide {
            return wideLayout(proxy: proxy).side
        }
        // 0.42 在 SE 这类 4.7" 屏会把控制区挤到屏幕外，收到 0.36 并留出滚动余量。
        return min(proxy.size.width - 64, proxy.size.height * 0.36, 320)
    }

    /// 封面正下方的镜像声场，和 Android `NowPlayingCover` 的柱状条同一位置。
    @ViewBuilder
    private func spectrum(wide: Bool, side: CGFloat) -> some View {
        if model.visualizerEnabled {
            SpectrumBars(
                levels: model.spectrum.levels,
                active: model.isPlaying,
                maxBars: wide ? 24 : 16
            )
            .frame(width: side * 0.9, height: wide ? 56 : 34)
        }
    }

    private func artwork(_ song: Song, side: CGFloat) -> some View {
        let tint = OrzTheme.formatColor(format: song.fileFormat)
        let shape = RoundedRectangle(cornerRadius: side * 0.08, style: .continuous)
        return shape
            .fill(OrzTheme.panel)
            .overlay {
                RadialGradient(
                    colors: [tint.opacity(0.22), .clear],
                    center: glowCenter(for: song.id),
                    startRadius: 0,
                    endRadius: side * 0.72
                )
                .clipShape(shape)
            }
            .overlay {
                OrzMark(size: side * 0.42, ringColor: OrzTheme.text.opacity(0.94))
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    Text(FormatCatalog.meta(format: song.fileFormat).label.uppercased())
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.6)
                        .foregroundStyle(tint)
                    Text(strategyLabel(song))
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(OrzTheme.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(OrzTheme.panel3.opacity(0.92), in: .capsule)
                .overlay(Capsule().strokeBorder(OrzTheme.line, lineWidth: 1))
                .padding(side * 0.055)
            }
            .overlay {
                RoundedRectangle(cornerRadius: side * 0.08, style: .continuous)
                    .strokeBorder(OrzTheme.lineStrong.opacity(0.7), lineWidth: 1)
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.55), radius: 34, y: 18)
            .accessibilityHidden(true)
    }

    private func glowCenter(for seed: String) -> UnitPoint {
        let value = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff }
        switch value % 4 {
        case 0: return UnitPoint(x: 0.25, y: 0.2)
        case 1: return UnitPoint(x: 0.78, y: 0.22)
        case 2: return UnitPoint(x: 0.22, y: 0.78)
        default: return UnitPoint(x: 0.8, y: 0.78)
        }
    }

    // MARK: - 控制区

    private func controls(_ song: Song) -> some View {
        @Bindable var model = model

        return VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(song.title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(OrzTheme.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(song.artistName)
                    .font(.system(size: 14))
                    .foregroundStyle(OrzTheme.muted)
                    .lineLimit(1)
                if model.subsongs.count > 1 {
                    subsongMenu
                        .padding(.top, 2)
                }
            }
            .accessibilityElement(children: .combine)

            progressSection

            HStack(spacing: 14) {
                    circleControl("gobackward.15", size: 42, label: "后退 15 秒") {
                        model.skip(by: -15)
                    }
                    .disabled(!model.canSeek)

                    circleControl("backward.fill", size: 46, label: "上一首") {
                        model.playPrevious()
                    }
                    .disabled(!model.queue.hasPrevious)

                    mainPlayButton

                    circleControl("forward.fill", size: 46, label: "下一首") {
                        model.playNext()
                    }
                    .disabled(!model.queue.hasNext)

                circleControl("goforward.15", size: 42, label: "前进 15 秒") {
                    model.skip(by: 15)
                }
                .disabled(!model.canSeek)
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: model.isPlaying)

            HStack(spacing: 10) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(OrzTheme.mutedDim)
                Slider(value: $model.volume, in: 0...1)
                    .tint(OrzTheme.accent)
                    .accessibilityLabel("音量")
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(OrzTheme.mutedDim)
            }

            if let error = model.errorText {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(OrzTheme.danger)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
        }
    }

    private var mainPlayButton: some View {
        Button {
            model.togglePlayback()
        } label: {
            ZStack {
                Circle()
                    .fill(OrzTheme.bg.opacity(0.55))
                Circle()
                    .strokeBorder(OrzTheme.accent, lineWidth: 2)
                if model.isPreparing {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(OrzTheme.text)
                } else {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 27, weight: .bold))
                        .foregroundStyle(OrzTheme.text)
                }
            }
            .frame(width: 76, height: 76)
            .shadow(color: OrzTheme.accent.opacity(0.30), radius: 20)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(model.isPreparing)
        .accessibilityLabel(model.isPreparing ? "正在解码" : (model.isPlaying ? "暂停" : "播放"))
    }

    /// 多曲文件的子歌选择（`orz_get_subsong_info` 的标题/默认项）。
    private var subsongMenu: some View {
        let current = model.subsongs.first(where: { $0.isDefault }) ?? model.subsongs.first
        return Menu {
            ForEach(model.subsongs) { subsong in
                Button {
                    model.selectSubsong(subsong.index)
                } label: {
                    if subsong.index == current?.index {
                        Label(subsong.displayName, systemImage: "checkmark")
                    } else {
                        Text(subsong.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 9, weight: .bold))
                Text(current?.displayName ?? "Subsong")
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                Text("\(model.subsongs.count)")
                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                    .foregroundStyle(OrzTheme.accent)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(OrzTheme.muted)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(OrzTheme.panel2, in: .capsule)
            .overlay(Capsule().strokeBorder(OrzTheme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("选择子歌")
    }

    private var progressSection: some View {
        VStack(spacing: 2) {
            Slider(
                value: Binding(
                    get: { scrubValue ?? model.position },
                    set: { scrubValue = $0 }
                ),
                in: 0...max(model.duration, 1),
                onEditingChanged: { editing in
                    if !editing, let value = scrubValue {
                        model.seek(to: value)
                        scrubValue = nil
                    }
                }
            )
            .tint(OrzTheme.accent)
            .disabled(model.duration <= 0 || !model.canSeek)
            .accessibilityLabel("播放进度")
            .accessibilityHint(model.canSeek ? "" : "该格式不支持定位")
            .accessibilityValue("\(timeText(scrubValue ?? model.position)) / \(timeText(model.duration))")

            HStack {
                Text(timeText(scrubValue ?? model.position))
                Spacer()
                Text(timeText(model.duration))
            }
            .font(.system(size: 10).monospacedDigit())
            .foregroundStyle(OrzTheme.mutedDim)
        }
    }

    /// 显式画圆，不再依赖 `glassEffect(in: .circle)`：
    /// `GlassEffectContainer` 在贴边/贴安全区时会把最外侧那个圆压在方角上
    /// （2026-12-02 真机反馈：左边 15 秒按钮左上角是直角）。
    private func circleControl(
        _ systemName: String,
        size: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(OrzTheme.panel2)
                Circle().strokeBorder(OrzTheme.line, lineWidth: 1)
                Image(systemName: systemName)
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(OrzTheme.text)
            }
            .frame(width: size, height: size)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(label)
    }

    private func strategyLabel(_ song: Song) -> String {
        switch song.strategy {
        case .directFile: return "DIRECT"
        case .serverDecode: return "SERVER DECODE"
        case .wasmDecode: return "NATIVE"
        }
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
