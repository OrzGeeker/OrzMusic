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
        } detail: {
            VStack(spacing: 0) {
                LibraryScreen(
                    wide: true,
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
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// 窄屏：顶栏 + 两行格式导航 + 列表 + 播放坞；队列/设置是 sheet。
    private var compactShell: some View {
        VStack(spacing: 0) {
            LibraryScreen(
                wide: false,
                onOpenQueue: { queueOpen = true },
                onOpenSettings: { settingsOpen = true }
            )
            VisualizerSection(compact: true, open: $visualizerOpen)
            PlayerDock(
                wide: false,
                onOpenQueue: { queueOpen = true },
                onOpenNowPlaying: { showNowPlaying = true }
            )
        }
        .background(OrzTheme.bg)
    }

    private func applyAutomationArguments() {
        let arguments = ProcessInfo.processInfo.arguments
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
