import SwiftUI
import OrzMusicCore

struct LibraryScreen: View {
    @Environment(AppModel.self) private var model
    let wide: Bool
    /// 窗口 ≥1000pt 时才显示专辑/大小列，与 Web/Android 的列降级口径一致。
    var showSecondaryColumns: Bool = true
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    /// 宽屏侧栏被收起后，顶栏给一个重新展开的入口（非 nil 才显示）。
    var onShowSidebar: (() -> Void)? = nil
    /// 窄屏：打开分类抽屉（侧栏）。与宽屏的侧栏是同一个 `FormatSidebar`。
    var onOpenSidebar: (() -> Void)? = nil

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
                onOpenSidebar: onOpenSidebar,
                onRefresh: { Task { await model.reloadAll() } }
            )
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
                    TableHeaderRow(showsAlbumAndSize: showSecondaryColumns)
                        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 2, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                ForEach(model.displayedSongs, id: \.id) { song in
                    Button {
                        model.playOrToggle(song)
                    } label: {
                        SongRow(
                            song: song,
                            isCurrent: model.queue.current?.id == song.id,
                            isPlaying: model.isPlaying,
                            wide: wide,
                            showsAlbumAndSize: showSecondaryColumns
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
        // 滚到接近底部自动加载下一页（Web `onScroll` 的 240px 阈值同款）。
        // 之前只有底部「加载更多」按钮，滑到底不会自己加载 —— 真机反馈。
        .onScrollGeometryChange(for: Bool.self) { geometry in
            let distance = geometry.contentSize.height - geometry.containerSize.height - geometry.contentOffset.y
            return distance < 240
        } action: { _, nearBottom in
            guard nearBottom, !model.isSearching else { return }
            Task { await model.loadMore() }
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
    var onOpenSidebar: (() -> Void)? = nil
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
                    .focusEffectDisabled()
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
            // 一行搞定：汉堡（打开分类抽屉）+ 品牌字标 + 当前筛选 + 队列。
            // 设置与刷新移到抽屉底部（和宽屏侧栏同一位置），顶栏只留浏览相关的入口，
            // 小屏上标题能多拿到约 60pt 宽度。
            HStack(spacing: 8) {
                if let onOpenSidebar {
                    Button(action: onOpenSidebar) {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(OrzTheme.muted)
                            .frame(width: 30, height: 30)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("打开分类侧栏")
                }
                OrzBrandLockup()
                Text(model.activeFilterTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrzTheme.muted)
                    .lineLimit(1)
                    .layoutPriority(-1)
                    .accessibilityLabel("当前筛选：\(model.activeFilterTitle)")
                Spacer(minLength: 4)
                // 队列入口只保留播放坞里那个（常驻、离拇指近），
                // 顶栏不再重复放「队列 N」按钮。
            }
            .frame(height: 36)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if !wide {
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
            .accessibilityLabel("设置")
        }

        // 宽屏侧栏展开时，侧栏底部已经有刷新入口；顶栏只在侧栏收起后补一个，
        // 避免同一屏出现两个重复的刷新按钮。
        if !wide || onShowSidebar != nil {
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
            .disabled(model.isLoading)
            .accessibilityLabel("刷新曲库")
        }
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

private struct TableHeaderRow: View {
    var showsAlbumAndSize = true

    var body: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 40)
            Text("标题")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("艺术家")
                .frame(width: 160, alignment: .leading)
            if showsAlbumAndSize {
                Text("专辑")
                    .frame(width: 120, alignment: .leading)
                Text("大小")
                    .frame(width: 60, alignment: .trailing)
            }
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
