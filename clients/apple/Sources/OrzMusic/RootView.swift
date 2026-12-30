import SwiftUI
import OrzMusicCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    @State private var queueOpen = false
    @State private var visualizerOpen = AppSettings.visualizerEnabled
    @State private var settingsOpen = false
    @State private var showNowPlaying = false

    /// 宽度用 `onGeometryChange` 拿，不再把 `NavigationSplitView` 塞进 `GeometryReader`：
    /// 后者在 iPad 上会渲染成空窗口（2026-12-02 真机/模拟器复现），而且会给顶部多加
    /// 一层没有内容的导航栏安全区。
    @State private var width: CGFloat = 0
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    /// 窄屏的分类抽屉：与宽屏共用同一个 `FormatSidebar`，只是套在抽屉里。
    /// 这样小屏和大屏是**同一套信息架构**，小屏也不用再挤一行分类 chip。
    @State private var drawerOpen = false

    var body: some View {
        Group {
            if width >= 840 {
                wideShell
            } else {
                compactShell
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrzTheme.bg)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newValue in
            width = newValue
            // 旋转到宽屏时抽屉没有意义，直接收起，避免回来时还浮在上面。
            if newValue >= 840 { drawerOpen = false }
        }
        .preferredColorScheme(.dark)
        .task {
            await model.bootstrap()
            applyAutomationArguments()
            if ProcessInfo.processInfo.arguments.contains("-OrzOpenNowPlaying") {
                // 自动化起播是异步的（换筛选 / 下载 raw），等队列就位再打开。
                for _ in 0..<40 where model.queue.current == nil {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                showNowPlaying = model.queue.current != nil
            }
        }
        .sheet(isPresented: $queueOpen) {
            QueueView()
                .environment(model)
                .modifier(SheetChrome())
        }
        .sheet(isPresented: $settingsOpen) {
            SettingsView()
                .environment(model)
                .modifier(SheetChrome())
        }
        .sheet(isPresented: $showNowPlaying) {
            NowPlayingView()
                .environment(model)
        }
        .alert("提示", isPresented: noticeBinding) {
            Button("好") { model.noticeText = nil }
            if isUnsupportedNotice {
                Button("在网页播放器打开") {
                    model.noticeText = nil
                    openURL(URL(string: model.serverURL) ?? URL(string: "https://music.jokerhub.cn")!)
                }
            }
        } message: {
            Text(model.noticeText ?? "")
        }
    }

    /// 宽屏：左侧格式导航 + 右侧顶栏/表格/播放坞，对齐 Web 与 Android 宽屏布局。
    private var wideShell: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            FormatSidebar(
                onOpenQueue: { queueOpen = true },
                onOpenSettings: { settingsOpen = true },
                onCollapseSidebar: { columnVisibility = .detailOnly }
            )
            .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 280)
            // 系统导航栏在 iPadOS 上会占掉一整条高度、又没有任何内容
            // （2026-12-02 反馈：「顶部空白区域较多」）。侧栏开关改由我们自己画。
            .modifier(HideNavigationBar())
            #if os(macOS)
            .toolbar(removing: .sidebarToggle)
            #endif
        } detail: {
            VStack(spacing: 0) {
                LibraryScreen(
                    wide: true,
                    showSecondaryColumns: width >= 1000,
                    onOpenQueue: { queueOpen = true },
                    onOpenSettings: { settingsOpen = true },
                    onShowSidebar: columnVisibility == .all ? nil : { columnVisibility = .all }
                )
                VisualizerSection(compact: false, open: $visualizerOpen)
                PlayerDock(
                    wide: true,
                    onOpenQueue: { queueOpen = true },
                    onOpenNowPlaying: { showNowPlaying = true }
                )
            }
            .background(OrzTheme.bg)
            .modifier(HideNavigationBar())
            #if os(macOS)
            .toolbar(removing: .sidebarToggle)
            #endif
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// 窄屏：顶栏（汉堡 + 标题 + 队列）+ 列表 + 播放坞；分类走从左侧滑出的抽屉。
    ///
    /// 之前是「顶栏 + 一行分类 chip + 一行格式菜单」，垂直方向吃掉约 44pt、
    /// 横向还被 chips 挤占；换成抽屉后列表可用高度和宽度都变多，
    /// 而且和 iPad 的侧栏是同一个组件、同一套选中态。
    private var compactShell: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                LibraryScreen(
                    wide: false,
                    showSecondaryColumns: false,
                    onOpenQueue: { queueOpen = true },
                    onOpenSettings: { settingsOpen = true },
                    onOpenSidebar: openDrawer
                )
                VisualizerSection(compact: true, open: $visualizerOpen)
                PlayerDock(
                    wide: false,
                    onOpenQueue: { queueOpen = true },
                    onOpenNowPlaying: { showNowPlaying = true }
                )
            }
            .background(OrzTheme.bg)
            // 左缘右滑打开分类侧栏：手机上汉堡按钮离拇指远，手势更顺手。
            //
            // 早先用 `simultaneousGesture` 挂在内容上：手势打开的同时，触摸还会
            // 传给下面的列表行 → 松手被当成点击，直接播放/切歌（2026-12-03 反馈）。
            // 改成**只覆盖左缘 18pt 的一条透明区域**并独占手势：范围之外的列表
            // 行为完全不变，条形区域内不再有"点一下顺带播放"。
            .overlay(alignment: .leading) {
                if !drawerOpen {
                    Color.clear
                        .frame(width: 18)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(edgeSwipeOpen)
                        .accessibilityHidden(true)
                }
            }

            if drawerOpen {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture { closeDrawer() }
                    .accessibilityLabel("关闭分类侧栏")
                    .accessibilityAddTraits(.isButton)

                FormatSidebar(
                    onOpenQueue: {
                        closeDrawer()
                        queueOpen = true
                    },
                    onOpenSettings: {
                        closeDrawer()
                        settingsOpen = true
                    },
                    onNavigate: closeDrawer
                )
                .frame(width: 276)
                .frame(maxHeight: .infinity)
                .background(OrzTheme.bg)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(OrzTheme.line).frame(width: 1)
                }
                // 只延到屏幕底部（播放坞后面），顶部必须让出状态栏——
                // 否则抽屉里的品牌字标会和状态栏时间叠在一起。
                .ignoresSafeArea(edges: .bottom)
                .transition(.move(edge: .leading))
                // 左滑关闭：抽屉在左侧，负向位移才是「收回」。
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onEnded { value in
                            if DrawerGesture.shouldClose(translation: value.translation) {
                                closeDrawer()
                            }
                        }
                )
                .accessibilityAddTraits(.isModal)
            }
        }
        .animation(.snappy(duration: 0.22), value: drawerOpen)
    }

    /// 左缘右滑打开抽屉。判定逻辑在 `OrzMusicCore.DrawerGesture`（可测）。
    /// 手势只挂在左缘 18pt 的覆盖条上，避免与列表行的点击冲突。
    private var edgeSwipeOpen: some Gesture {
        DragGesture(minimumDistance: 12)
            .onEnded { value in
                guard !drawerOpen else { return }
                guard DrawerGesture.shouldOpen(
                    startX: value.startLocation.x,
                    translation: value.translation
                ) else { return }
                openDrawer()
            }
    }

    private func openDrawer() {
        withAnimation(.snappy(duration: 0.22)) { drawerOpen = true }
    }

    private func closeDrawer() {
        withAnimation(.snappy(duration: 0.22)) { drawerOpen = false }
    }

    private func applyAutomationArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        // 抽屉打开态也能自动化：截图验收小屏侧栏用。
        if arguments.contains("-OrzOpenSidebar") {
            drawerOpen = true
        }
        if let flag = arguments.firstIndex(of: "-OrzOpenTab"),
           arguments.indices.contains(flag + 1) {
            switch arguments[flag + 1] {
            case "queue": queueOpen = true
            case "settings": settingsOpen = true
            default: break
            }
        }
    }

    private var noticeBinding: Binding<Bool> {
        Binding(
            get: { model.noticeText != nil },
            set: { if !$0 { model.noticeText = nil } }
        )
    }

    private var isUnsupportedNotice: Bool {
        (model.noticeText ?? "").contains("网页播放器")
    }
}

/// 声场区：有曲目时显示面板或收起入口，没有曲目时让位给列表。
private struct VisualizerSection: View {
    @Environment(AppModel.self) private var model
    let compact: Bool
    @Binding var open: Bool

    var body: some View {
        if model.queue.current != nil, model.visualizerEnabled {
            if open {
                VisualizerPanel(compact: compact) {
                    withAnimation(.snappy(duration: 0.2)) { open = false }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                HStack {
                    VisualizerExpandButton {
                        withAnimation(.snappy(duration: 0.2)) { open = true }
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial)
            }
        }
    }
}

/// `.toolbar(.hidden, for: .navigationBar)` 只在 iOS 上存在，macOS 直接透传。
private struct HideNavigationBar: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar(.hidden, for: .navigationBar)
        #else
        content
        #endif
    }
}

private struct SheetChrome: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationBackground { OrzTheme.bg }
        #else
        content
        #endif
    }
}
