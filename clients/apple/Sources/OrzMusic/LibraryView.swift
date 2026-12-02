import SwiftUI
import OrzMusicCore

struct LibraryScreen: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    /// 宽屏侧栏被收起后，顶栏给一个重新展开的入口（非 nil 才显示）。
    var onShowSidebar: (() -> Void)? = nil

    /// 窄屏向下滚动时收起搜索行，把高度还给列表（iOS 上标题区原来占了近半屏）。
    @State private var scrolled = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            LibraryHeader(
                wide: wide,
                collapsed: scrolled,
                searchText: $model.searchText,
                onOpenQueue: onOpenQueue,
                onOpenSettings: onOpenSettings,
                onShowSidebar: onShowSidebar,
                onRefresh: { Task { await model.reloadAll() } }
            )
            if !wide {
                CompactFilterRail()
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
        .onScrollGeometryChange(for: Bool.self) { geometry in
            // 回弹到顶部时（y < 0）也视为“未滚动”，避免下拉刷新把搜索行弹走。
            geometry.contentOffset.y > 16
        } action: { _, newValue in
            guard !wide else { return }
            withAnimation(.snappy(duration: 0.22)) { scrolled = newValue }
        }
    }
}

/// Web `topbar` / Android 顶栏的 Apple 版：品牌、当前筛选、搜索、队列。
/// 窄屏只保留「品牌 + 筛选名 + 操作」一行，搜索行滚动时收起；
/// 宽屏仍是三段式，因为左右分栏不缺横向空间。
private struct LibraryHeader: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    let collapsed: Bool
    @Binding var searchText: String
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    var onShowSidebar: (() -> Void)? = nil
    let onRefresh: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: wide ? 10 : 6) {
            topRow
            if wide || !collapsed {
                searchField
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, wide ? 16 : 14)
        .padding(.top, wide ? 8 : 6)
        .padding(.bottom, wide ? 10 : 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
        }
        .onChange(of: collapsed) { _, isCollapsed in
            if isCollapsed { searchFocused = false }
        }
    }

    @ViewBuilder
    private var topRow: some View {
        if wide {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let onShowSidebar {
                    Button(action: onShowSidebar) {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(OrzTheme.muted)
                            .frame(width: 28, height: 28)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("展开格式侧栏")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "音乐资料库")
                    Text(model.activeFilterTitle)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(OrzTheme.text)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                actionButtons
            }
        } else {
            // 一行搞定：品牌字标 + 当前筛选（小号），右侧操作按钮。
            HStack(spacing: 8) {
                OrzBrandLockup()
                Text(model.activeFilterTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrzTheme.muted)
                    .lineLimit(1)
                    .layoutPriority(-1)
                    .accessibilityLabel("当前筛选：\(model.activeFilterTitle)")
                Spacer(minLength: 4)
                actionButtons
            }
            .frame(height: 36)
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
        .frame(height: wide ? 38 : 34)
        .background(RoundedRectangle(cornerRadius: 10).fill(OrzTheme.panel2))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(searchFocused ? OrzTheme.accent.opacity(0.5) : OrzTheme.line, lineWidth: 1)
        )
        .contentShape(.rect)
        .onTapGesture { searchFocused = true }
    }
}

/// 与 Web 侧栏 / Android 格式导航同一套分组。
/// 窄屏压成一行：分组 chip 横向滚动 + 固定在右侧的「格式」菜单，
/// 让列表拿到更多竖向空间；宽屏本来就有侧栏，不渲染这个控件。
private struct CompactFilterRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    FilterChip(
                        title: "全部",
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
                .padding(.leading, 14)
                .padding(.vertical, 5)
            }
            .scrollIndicators(.hidden)

            formatMenu
                .padding(.trailing, 14)
        }
        .background(OrzTheme.bg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrzTheme.line).frame(height: 1)
        }
    }

    /// 23 个格式放进菜单：省一行高度，选中态带勾。
    private var formatMenu: some View {
        Menu {
            Button {
                model.selectFormat(nil)
            } label: {
                if model.selectedFormat == nil {
                    Label("全部格式", systemImage: "checkmark")
                } else {
                    Text("全部格式")
                }
            }

            Divider()

            ForEach(model.visibleFormats) { meta in
                Button {
                    model.selectFormat(model.selectedFormat == meta.id ? nil : meta.id)
                } label: {
                    let title = "\(meta.label)  ·  \(meta.count)"
                    if model.selectedFormat == meta.id {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 9, weight: .bold))
                Text(model.selectedFormat.map { FormatCatalog.meta(format: $0).label } ?? "格式")
                    .font(.system(size: 11, weight: model.selectedFormat == nil ? .regular : .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(OrzTheme.mutedDim)
            }
            .foregroundStyle(model.selectedFormat == nil ? OrzTheme.muted : OrzTheme.text)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(
                Capsule().fill(model.selectedFormat == nil ? OrzTheme.panel2 : OrzTheme.accentSoft)
            )
            .overlay(
                Capsule().strokeBorder(
                    model.selectedFormat == nil ? OrzTheme.line : OrzTheme.accent.opacity(0.38),
                    lineWidth: 1
                )
            )
            .contentShape(.capsule)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("格式筛选")
        .accessibilityValue(model.selectedFormat.map { FormatCatalog.meta(format: $0).label } ?? "全部格式")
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
