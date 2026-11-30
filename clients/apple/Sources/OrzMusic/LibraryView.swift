import SwiftUI
import OrzMusicCore

struct LibraryScreen: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            LibraryHeader(
                wide: wide,
                searchText: $model.searchText,
                onOpenQueue: onOpenQueue,
                onOpenSettings: onOpenSettings,
                onRefresh: { Task { await model.reloadAll() } }
            )
            if !wide {
                FormatFilterRail()
            }
            content
        }
        .background(OrzTheme.bg)
        .onChange(of: model.searchText) {
            model.scheduleSearch()
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.displayedSongs.isEmpty, model.isLoading {
            ProgressView("正在加载曲库…")
                .tint(OrzTheme.accent)
                .foregroundStyle(OrzTheme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.displayedSongs.isEmpty, let error = model.errorText {
            LoadFailureView(message: error) {
                Task { await model.reloadAll() }
            }
        } else if model.displayedSongs.isEmpty {
            ContentUnavailableView {
                Label(
                    model.isSearching ? "没有找到曲目" : "曲库是空的",
                    systemImage: model.isSearching ? "magnifyingglass" : "music.note.list"
                )
            } description: {
                Text(model.isSearching ? "试试更换关键词或格式。" : "检查服务器地址，或稍后刷新。")
            } actions: {
                Button(model.isSearching ? "清除搜索" : "刷新") {
                    if model.isSearching {
                        model.clearSearch()
                    } else {
                        Task { await model.reloadAll() }
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(OrzTheme.accent)
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(OrzTheme.danger)
                }
            }

            Section {
                if wide {
                    TableHeaderRow()
                        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 2, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                ForEach(model.displayedSongs, id: \.id) { song in
                    Button {
                        model.play(song)
                    } label: {
                        SongRow(
                            song: song,
                            isCurrent: model.queue.current?.id == song.id,
                            isPlaying: model.isPlaying,
                            wide: wide
                        )
                    }
                    .buttonStyle(.plain)
                }

                if !model.isSearching, model.songs.count < model.total {
                    LoadMoreRow(
                        isLoading: model.isLoadingMore,
                        loaded: model.songs.count,
                        total: model.total
                    ) {
                        Task { await model.loadMore() }
                    }
                }
            } header: {
                HStack(spacing: 8) {
                    Text("Tracks")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(OrzTheme.mutedDim)
                    Text(model.librarySummaryText)
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(OrzTheme.mutedDim)
                    Spacer()
                    ServerStatusLabel(online: model.isServerOnline, text: model.statusLabel)
                }
                .textCase(nil)
            } footer: {
                HStack {
                    Text(model.librarySummaryText)
                    Spacer()
                    Text(model.totalSizeText)
                }
                .font(.system(size: 9.5).monospacedDigit())
                .foregroundStyle(OrzTheme.mutedDim)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(OrzTheme.bg)
        .listRowSeparatorTint(OrzTheme.line)
        .contentMargins(.bottom, 8, for: .scrollContent)
        .refreshable { await model.reloadAll() }
    }
}

/// Web `topbar` / Android 顶栏的 Apple 版：品牌、当前筛选、搜索、队列。
/// 不用系统 large title，是因为品牌字标 + 中文标题在 iOS 26 的工具栏里会被裁切。
private struct LibraryHeader: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    @Binding var searchText: String
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    let onRefresh: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            if !wide {
                HStack(spacing: 8) {
                    OrzBrandLockup()
                    Spacer(minLength: 4)
                    actionButtons
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "音乐资料库")
                    Text(model.activeFilterTitle)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(OrzTheme.text)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if wide {
                    actionButtons
                }
            }

            searchField
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button(action: onOpenQueue) {
            HStack(spacing: 4) {
                Image(systemName: "list.bullet")
                Text("\(model.queue.count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(OrzTheme.accent)
            }
        }
        .buttonStyle(HeaderPillStyle())
        .accessibilityLabel("播放队列，\(model.queue.count) 首")

        if !wide {
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(HeaderPillStyle())
            .accessibilityLabel("设置")
        }

        Button(action: onRefresh) {
            Image(systemName: "arrow.clockwise")
        }
        .buttonStyle(HeaderPillStyle())
        .disabled(model.isLoading)
        .accessibilityLabel("刷新曲库")
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(searchFocused ? OrzTheme.accent : OrzTheme.mutedDim)

            TextField("搜索曲目或艺术家", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(OrzTheme.text)
                .focused($searchFocused)
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(OrzTheme.mutedDim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 10).fill(OrzTheme.panel2))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(searchFocused ? OrzTheme.accent.opacity(0.5) : OrzTheme.line, lineWidth: 1)
        )
        .contentShape(.rect)
        .onTapGesture { searchFocused = true }
    }
}

/// 与 Web 侧栏 / Android 格式导航同一套分组。水平两行是 iPhone 上的紧凑适配；
/// 宽屏仍保持同一层级，避免 iPad/Mac 变成另一套信息架构。
private struct FormatFilterRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    FilterChip(
                        title: "全部曲目",
                        count: "\(model.stats?.totalSongs ?? model.total)",
                        selected: model.selectedGroup == nil && model.selectedFormat == nil
                    ) {
                        model.resetFilters()
                    }

                    ForEach(model.formatGroups) { group in
                        FilterChip(
                            title: group.label,
                            count: "\(group.count)",
                            selected: model.selectedGroup == group.id,
                            tint: OrzTheme.formatColor(group.id)
                        ) {
                            if model.selectedGroup == group.id {
                                model.selectGroup(nil)
                            } else {
                                model.selectGroup(group.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)

            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    FilterChip(
                        title: "全部格式",
                        selected: model.selectedFormat == nil
                    ) {
                        model.selectFormat(nil)
                    }

                    ForEach(model.visibleFormats) { meta in
                        FilterChip(
                            title: meta.label,
                            count: "\(meta.count)",
                            selected: model.selectedFormat == meta.id,
                            tint: OrzTheme.formatColor(meta.group)
                        ) {
                            model.selectFormat(model.selectedFormat == meta.id ? nil : meta.id)
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 6)
        .background(OrzTheme.bg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
        }
    }
}

private struct TableHeaderRow: View {
    var body: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 40)
            Text("标题")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("艺术家")
                .frame(width: 160, alignment: .leading)
            Text("专辑")
                .frame(width: 120, alignment: .leading)
            Text("大小")
                .frame(width: 60, alignment: .trailing)
            Text("格式")
                .frame(width: 40, alignment: .leading)
            Text("时长")
                .frame(width: 38, alignment: .trailing)
            Color.clear.frame(width: 12)
        }
        .font(.system(size: 9, weight: .bold))
        .tracking(0.8)
        .foregroundStyle(OrzTheme.mutedDim)
        .accessibilityHidden(true)
    }
}
