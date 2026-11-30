import SwiftUI
import OrzMusicCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    @State private var queueOpen = false
    @State private var settingsOpen = false
    @State private var showNowPlaying = false

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 840

            Group {
                if wide {
                    wideShell
                } else {
                    compactShell
                }
            }
            .background(OrzTheme.bg)
        }
        .preferredColorScheme(.dark)
        .task {
            await model.bootstrap()
            applyAutomationArguments()
            if ProcessInfo.processInfo.arguments.contains("-OrzOpenNowPlaying"),
               model.queue.current != nil {
                showNowPlaying = true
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
        NavigationSplitView {
            FormatSidebar(
                onOpenQueue: { queueOpen = true },
                onOpenSettings: { settingsOpen = true }
            )
            .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 280)
        } detail: {
            VStack(spacing: 0) {
                LibraryScreen(
                    wide: true,
                    onOpenQueue: { queueOpen = true },
                    onOpenSettings: { settingsOpen = true }
                )
                PlayerDock(
                    wide: true,
                    onOpenQueue: { queueOpen = true },
                    onOpenNowPlaying: { showNowPlaying = true }
                )
            }
            .background(OrzTheme.bg)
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
