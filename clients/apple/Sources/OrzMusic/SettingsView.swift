import SwiftUI
import OrzMusicCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var serverDraft = ""
    @State private var probeMessage: String?
    @State private var probeFailed = false
    @State private var isProbing = false
    @State private var isApplying = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                serverSection
                playbackSection
                aboutSection
            }
            // 正文统一 13pt：之前用 Form 默认 body（17pt），比曲库列表（13pt）
            // 和播放坞（12.5pt）明显大一号，看着不协调。
            .font(.system(size: 13))
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(OrzTheme.bg)
            .tint(OrzTheme.accent)
            .contentMargins(.bottom, 16, for: .scrollContent)
        }
        .background(OrzTheme.bg)
        .task { serverDraft = model.serverURL }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                OrzBrandLockup()
                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(HeaderPillStyle())
.focusEffectDisabled()
                .accessibilityLabel("关闭设置")
            }

            VStack(alignment: .leading, spacing: 2) {
                Eyebrow(text: "设置")
                Text("服务器与解码")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(OrzTheme.text)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var serverSection: some View {
        Section {
            LabeledContent("服务器地址") {
                TextField("服务器地址", text: $serverDraft, prompt: Text("https://music.jokerhub.cn"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .textContentType(.URL)
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .submitLabel(.done)
            }

            LabeledContent("状态") {
                ServerStatusLabel(online: model.isServerOnline, text: model.statusLabel)
            }

            HStack(spacing: 10) {
                Button {
                    Task {
                        isApplying = true
                        await model.applyServer(serverDraft)
                        serverDraft = model.serverURL
                        isApplying = false
                    }
                } label: {
                    Label("保存并重连", systemImage: "checkmark.circle")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(OrzTheme.bg)
                        .padding(.horizontal, 13)
                        .frame(height: 36)
                        .background(Capsule().fill(OrzTheme.accent))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(isApplying)

                Button {
                    Task { await probe() }
                } label: {
                    Label("测试连接", systemImage: "bolt.horizontal")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(OrzTheme.text)
                        .padding(.horizontal, 13)
                        .frame(height: 36)
                        .background(Capsule().fill(OrzTheme.panel3))
                        .overlay(Capsule().strokeBorder(OrzTheme.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(isProbing)

                if isApplying || isProbing {
                    ProgressView().controlSize(.small)
                }
            }

            if let probeMessage {
                Label(probeMessage, systemImage: probeFailed ? "xmark.octagon.fill" : "checkmark.seal.fill")
                    .font(.footnote)
                    .foregroundStyle(probeFailed ? .red : .secondary)
            }
        } header: {
            sectionHeader("服务器")
        } footer: {
            sectionFooter("默认连接官方实例。自建服务可填域名或局域网地址；局域网明文调试已在 Info.plist 放行。")
        }
    }

    private var playbackSection: some View {
        Section {
            LabeledContent("解码能力") {
                Text(model.decoderStatusText)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("容器音频", value: "AVPlayer")
            LabeledContent("模块音频", value: "OrzAudioCore 1.6.1 full")
            Toggle("声场动画", isOn: Binding(
                get: { model.visualizerEnabled },
                set: { model.visualizerEnabled = $0 }
            ))
            .tint(OrzTheme.accent)
        } header: {
            sectionHeader("播放与解码")
        } footer: {
            sectionFooter("directFile / serverDecode 直接交给 AVPlayer；模块/芯片格式由 OrzAudioCore 流式解码为 PCM，经 AVAudioEngine 输出。首次播放只需等首块解码。声场从播放管线取 PCM 算 FFT，关闭后不装音频 tap。")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("客户端版本", value: model.appVersion)
            LabeledContent("服务端版本", value: model.health?.version ?? "--")
            LabeledContent("曲库", value: "\(model.stats?.totalSongs ?? model.total) 首")
            if let stats = model.stats {
                LabeledContent("艺术家", value: "\(stats.totalArtists)")
            }
            Link(destination: URL(string: "https://github.com/OrzGeeker/OrzAudioCore/tree/v1.6.1")!) {
                Label("OrzAudioCore 1.6.1（GPL-3.0-or-later）", systemImage: "arrow.up.right.square")
            }
            Link(destination: URL(string: "https://github.com/OrzGeeker/OrzMusic")!) {
                Label("OrzMusic 上游仓库", systemImage: "arrow.up.right.square")
            }
        } header: {
            sectionHeader("关于")
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .tracking(1.2)
            .textCase(.uppercase)
            .foregroundStyle(OrzTheme.mutedDim)
    }

    private func sectionFooter(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(OrzTheme.mutedDim)
    }

    private func probe() async {
        isProbing = true
        defer { isProbing = false }

        switch await model.probeServer(serverDraft) {
        case let .success(health):
            probeFailed = false
            probeMessage = "连接成功：\(health.status) · v\(health.version) · 数据库 \(health.database)"
        case let .failure(error):
            probeFailed = true
            probeMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
