import SwiftUI
import OrzMusicCore

struct QueueView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                queueSection
                playlistsSection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(OrzTheme.bg)
            .listRowSeparatorTint(OrzTheme.line)
            .modifier(EditModeBinding(editing: editing))
            .contentMargins(.bottom, 16, for: .scrollContent)
        }
        .background(OrzTheme.bg)
        .task { await model.loadPlaylists() }
        #if os(macOS)
        // macOS sheet 没有手机 detent，不加尺寸时会被内容压成只有 header 的一条窄窗。
        .frame(minWidth: 540, minHeight: 520)
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                OrzBrandLockup()
                Spacer(minLength: 4)

                Button {
                    Task { await model.saveQueueAsPlaylist() }
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
                .disabled(model.queue.items.isEmpty)
                .accessibilityLabel("保存当前队列")

                #if os(iOS)
                Button(editing ? "完成" : "编辑") {
                    editing.toggle()
                }
                .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
                .disabled(model.queue.items.isEmpty)
                #endif

                Menu {
                    Button(role: .destructive) {
                        model.clearQueue()
                    } label: {
                        Label("清空队列", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
                .accessibilityLabel("队列更多操作")

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
                .accessibilityLabel("关闭播放队列")
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "接下来播放")
                    Text("播放队列")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(OrzTheme.text)
                }
                Spacer(minLength: 4)
                Text("\(model.queue.count) 首")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(OrzTheme.mutedDim)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var queueSection: some View {
        if model.queue.items.isEmpty {
            ContentUnavailableView {
                Label("队列是空的", systemImage: "music.note.list")
            } description: {
                Text("在曲库里点一首歌开始播放。")
            }
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(Array(model.queue.items.enumerated()), id: \.element.id) { index, song in
                    Button {
                        model.play(song)
                    } label: {
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundStyle(OrzTheme.mutedDim)
                                .frame(width: 18, alignment: .trailing)
                            SongRow(
                                song: song,
                                isCurrent: model.queue.current?.id == song.id,
                                isPlaying: model.isPlaying,
                                wide: false
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 1, leading: 10, bottom: 1, trailing: 10))
                    .listRowBackground(Color.clear)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            model.removeFromQueue(songId: song.id)
                        } label: {
                            Label("移除", systemImage: "trash")
                        }
                    }
                }
                .onMove { source, destination in
                    model.moveQueue(from: source, to: destination)
                }
                .onDelete { offsets in
                    model.removeQueue(at: offsets)
                }
            } header: {
                queueSectionHeader
            }
        }
    }

    private var queueSectionHeader: some View {
        HStack(spacing: 6) {
            Text("队列")
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(OrzTheme.mutedDim)
            Spacer()
            Text(model.queue.hasNext ? "还有下一首" : "队列末尾")
                .font(.system(size: 9.5))
                .foregroundStyle(OrzTheme.mutedDim)
        }
        .textCase(nil)
    }

    @ViewBuilder
    private var playlistsSection: some View {
        Section {
            if model.isLoadingPlaylists, model.playlists.isEmpty {
                ProgressView().controlSize(.small).tint(OrzTheme.accent)
            } else if model.playlists.isEmpty {
                Text("还没有保存的歌单。点右上角保存当前队列。")
                    .font(.footnote)
                    .foregroundStyle(OrzTheme.muted)
            } else {
                ForEach(model.playlists, id: \.id) { playlist in
                    Button {
                        Task { await model.loadPlaylist(id: playlist.id) }
                    } label: {
                        LabeledContent {
                            Text("\(playlist.songCount ?? playlist.songs?.count ?? 0) 首")
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(OrzTheme.muted)
                        } label: {
                            Label(playlist.name, systemImage: "music.note.list")
                                .foregroundStyle(OrzTheme.text)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { await model.deletePlaylist(id: playlist.id) }
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
        } header: {
            Text("已保存的歌单")
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(OrzTheme.mutedDim)
                .textCase(nil)
        }
    }
}

private struct EditModeBinding: ViewModifier {
    let editing: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content.environment(\.editMode, .constant(editing ? .active : .inactive))
        #else
        content
        #endif
    }
}
