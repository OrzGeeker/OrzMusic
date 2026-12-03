import SwiftUI
import OrzMusicCore

/// 底部播放坞：对齐 Web `.player-dock` / Android `PlayerDock`。
/// 宽屏是「曲目 / 传输 / 时间+音量+队列」三段；窄屏收成一行。
/// 外层是 Liquid Glass 材质，内容仍保持高对比。
struct PlayerDock: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    let onOpenQueue: () -> Void
    let onOpenNowPlaying: () -> Void

    @State private var scrubValue: Double?

    var body: some View {
        VStack(spacing: 0) {
            DockProgress(
                progress: model.progress,
                enabled: model.duration > 0 && model.canSeek,
                onSeek: { fraction in
                    model.seek(to: fraction * model.duration)
                }
            )

            if let song = model.queue.current {
                if wide {
                    wideContent(song)
                } else {
                    compactContent(song)
                }
            } else {
                idleContent
            }
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
        }
    }

    private func wideContent(_ song: Song) -> some View {
        @Bindable var model = model

        return HStack(spacing: 14) {
            Button(action: onOpenNowPlaying) {
                HStack(spacing: 10) {
                    CoverArt(format: song.fileFormat, seed: song.id, size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrzTheme.text)
                            .lineLimit(1)
                        Text(song.artistName)
                            .font(.system(size: 11))
                            .foregroundStyle(OrzTheme.muted)
                            .lineLimit(1)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)

            transport(playSize: 52)

            HStack(spacing: 14) {
                Text("\(timeText(model.position)) / \(timeText(model.duration))")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(OrzTheme.muted)
                    .frame(width: 86, alignment: .trailing)

                HStack(spacing: 6) {
                    Image(systemName: model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(OrzTheme.mutedDim)
                    Slider(value: $model.volume, in: 0...1)
                        .tint(OrzTheme.accent)
                        .frame(width: 92)
                        .accessibilityLabel("音量")
                }

                Button(action: onOpenQueue) {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet")
                        Text("\(model.queue.count)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(OrzTheme.accent)
                    }
                }
                .buttonStyle(HeaderPillStyle())
                .accessibilityLabel("播放队列，\(model.queue.count) 首")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
    }

    /// 窄屏播放坞：曲目 + 上一首/播放/下一首 + 时长 + 队列。
    ///
    /// 2026-12-03 补齐：以前窄屏只有「播放」和「队列」，Web 与 Android 的窄屏
    /// 都有上一首/下一首和时长 —— 小屏上反而少了两条最常用的操作。
    private func compactContent(_ song: Song) -> some View {
        HStack(spacing: 8) {
            Button(action: onOpenNowPlaying) {
                HStack(spacing: 9) {
                    CoverArt(format: song.fileFormat, seed: song.id, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(song.title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(OrzTheme.text)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text(song.artistName)
                                .lineLimit(1)
                            Text("·")
                            Text(timeText(model.position))
                                .monospacedDigit()
                            Text("/")
                            Text(timeText(model.duration))
                                .monospacedDigit()
                        }
                        .font(.system(size: 10))
                        .foregroundStyle(OrzTheme.muted)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .layoutPriority(-1)

            Spacer(minLength: 2)

            compactSkipButton(
                symbol: "backward.fill",
                label: "上一首",
                enabled: model.queue.hasPrevious
            ) { model.playPrevious() }

            playButton(size: 40)

            compactSkipButton(
                symbol: "forward.fill",
                label: "下一首",
                enabled: model.queue.hasNext
            ) { model.playNext() }

            Button(action: onOpenQueue) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrzTheme.muted)
                    .frame(width: 34, height: 40)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("播放队列，\(model.queue.count) 首")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    private func compactSkipButton(
        symbol: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(OrzTheme.text)
                .frame(width: 32, height: 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(label)
    }

    private var idleContent: some View {
        HStack(spacing: 10) {
            OrzMark(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("选择一首曲目开始播放")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(OrzTheme.text)
                Text("KEYGEN · CHIPTUNE")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(OrzTheme.mutedDim)
            }
            Spacer()

            if wide {
                transport(playSize: 52)
                    .disabled(true)
                    .opacity(0.35)
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrzTheme.mutedDim)
                    .frame(width: 34, height: 34)
                    .opacity(0.5)
            }

            if !wide {
                Button(action: onOpenQueue) {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 15))
                        .foregroundStyle(OrzTheme.muted)
                        .frame(width: 38, height: 42)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("播放队列")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, wide ? 12 : 8)
    }

    private func transport(playSize: CGFloat) -> some View {
        HStack(spacing: 12) {
            Button {
                model.playPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(OrzTheme.text)
            .disabled(!model.queue.hasPrevious)
            .opacity(model.queue.hasPrevious ? 1 : 0.35)
            .accessibilityLabel("上一首")

            playButton(size: playSize)

            Button {
                model.playNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(OrzTheme.text)
            .disabled(!model.queue.hasNext)
            .opacity(model.queue.hasNext ? 1 : 0.35)
            .accessibilityLabel("下一首")
        }
    }

    /// 与 Web `.main-play` / 正在播放一致的「黑底 + 薄荷描边 + 光晕」。
    private func playButton(size: CGFloat) -> some View {
        Button {
            model.togglePlayback()
        } label: {
            ZStack {
                Circle().fill(OrzTheme.bg.opacity(0.55))
                Circle().strokeBorder(OrzTheme.accent, lineWidth: 2)
                if model.isPreparing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(OrzTheme.text)
                } else {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: size * 0.34, weight: .bold))
                        .foregroundStyle(OrzTheme.text)
                }
            }
            .frame(width: size, height: size)
            .contentShape(.circle)
            .shadow(color: OrzTheme.accent.opacity(0.24), radius: 12)
        }
        .buttonStyle(.plain)
        .disabled(model.isPreparing)
        .accessibilityLabel(model.isPreparing ? "正在解码" : (model.isPlaying ? "暂停" : "播放"))
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 播放坞顶部的细进度条：点击/拖动都能 seek，外观与 Web `.seek-wrap` 对齐。
private struct DockProgress: View {
    let progress: Double
    let enabled: Bool
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { proxy in
            // 2.5pt 胶囊：之前是 8pt 的整块矩形，视觉上像一条"粗横杠"。
            // 细条 + 透明的 10pt 触摸区域，观感轻、手感不变。
            ZStack(alignment: .leading) {
                Capsule().fill(OrzTheme.line)
                Capsule()
                    .fill(OrzTheme.accent)
                    .frame(width: max(0, proxy.size.width * clamped))
            }
            .frame(height: 2.5)
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard enabled else { return }
                        seek(value: value.location.x, width: proxy.size.width)
                    }
                    .onEnded { value in
                        guard enabled else { return }
                        seek(value: value.location.x, width: proxy.size.width)
                    }
            )
        }
        .frame(height: 10)
        .accessibilityElement()
        .accessibilityLabel("播放进度")
        .accessibilityValue("\(Int(clamped * 100))%")
        .accessibilityAdjustableAction { direction in
            guard enabled, let current = modelValue else { return }
            let step = 0.02
            switch direction {
            case .increment: onSeek(min(1, current + step))
            case .decrement: onSeek(max(0, current - step))
            @unknown default: break
            }
        }
    }

    private var modelValue: Double? { enabled ? clamped : nil }
    private var clamped: Double { min(1, max(0, progress)) }

    private func seek(value x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        onSeek(min(1, max(0, Double(x / width))))
    }
}
