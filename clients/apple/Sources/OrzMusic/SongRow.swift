import SwiftUI
import OrzMusicCore

struct SongRow: View {
    let song: Song
    let isCurrent: Bool
    let isPlaying: Bool
    let wide: Bool
    /// 宽屏表格里是否显示专辑与大小两列（窗口 ≥1000pt，见 `Docs/responsive.md`）。
    var showsAlbumAndSize: Bool = true

    var body: some View {
        HStack(spacing: 8) {
            // 正在播放的波动条压在封面正中：以前放在行尾，右侧被它顶得不对齐，
            // 而且"状态"和"哪首歌"隔了整行。
            CoverArt(format: song.fileFormat, seed: song.id, size: 40)
                .overlay {
                    if isCurrent {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(OrzTheme.bg.opacity(0.62))
                            PlayingBars(active: isPlaying)
                        }
                    }
                }

            if wide {
                Text(song.title)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                    .foregroundStyle(isCurrent ? OrzTheme.accent : OrzTheme.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(song.artistName)
                    .font(.system(size: 11))
                    .foregroundStyle(OrzTheme.muted)
                    .lineLimit(1)
                    .frame(width: 160, alignment: .leading)

                if showsAlbumAndSize {
                    Text(song.album?.title ?? "—")
                        .font(.system(size: 11))
                        .foregroundStyle(OrzTheme.muted)
                        .lineLimit(1)
                        .frame(width: 120, alignment: .leading)

                    Text(song.sizeText)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(OrzTheme.mutedDim)
                        .frame(width: 60, alignment: .trailing)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                        .foregroundStyle(isCurrent ? OrzTheme.accent : OrzTheme.text)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        Text(song.artistName)
                            .lineLimit(1)
                        if let album = song.album?.title, !album.isEmpty, album != song.artistName {
                            Text("·")
                            Text(album).lineLimit(1)
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(OrzTheme.muted)
                }

                Spacer(minLength: 6)
            }

            FormatBadge(format: song.fileFormat)
                .frame(width: 40, alignment: .leading)

            Text(song.durationText)
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(OrzTheme.muted)
                .frame(width: 38, alignment: .trailing)

        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCurrent ? AnyShapeStyle(activeGradient) : AnyShapeStyle(Color.clear))
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(song.title)，\(song.artistName)，\(FormatCatalog.meta(format: song.fileFormat).label)，\(song.durationText)"
        )
        .accessibilityValue(isCurrent ? (isPlaying ? "正在播放" : "已暂停") : "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var activeGradient: LinearGradient {
        LinearGradient(
            colors: [OrzTheme.accentSoft, .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

struct LoadMoreRow: View {
    let isLoading: Bool
    let loaded: Int
    let total: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().controlSize(.small).tint(OrzTheme.accent)
                }
                Text(isLoading ? "加载中…" : "加载更多（\(loaded)/\(total)）")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .foregroundStyle(OrzTheme.accent)
        .disabled(isLoading)
        .accessibilityLabel(isLoading ? "正在加载更多曲目" : "加载更多曲目")
    }
}
