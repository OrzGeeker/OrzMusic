import SwiftUI
import OrzMusicCore

/// 宽屏侧栏：与 Web `.sidebar` / Android 左侧格式导航同一信息架构。
/// 品牌、全部分组、具体格式、底部服务器与设置。
struct FormatSidebar: View {
    @Environment(AppModel.self) private var model
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    var onCollapseSidebar: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    OrzBrandLockup()
                    Spacer(minLength: 4)
                    if let onCollapseSidebar {
                        Button(action: onCollapseSidebar) {
                            Image(systemName: "sidebar.left")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(OrzTheme.muted)
                                .frame(width: 28, height: 28)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("收起格式侧栏")
                    }
                }
                HStack(spacing: 6) {
                    Eyebrow(text: "音乐资料库")
                    Spacer(minLength: 4)
                    Text("\(model.stats?.totalSongs ?? model.total)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(OrzTheme.mutedDim)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    SidebarRow(
                        title: "全部曲目",
                        count: model.stats?.totalSongs ?? model.total,
                        selected: model.selectedGroup == nil && model.selectedFormat == nil,
                        dot: OrzTheme.accent
                    ) {
                        model.resetFilters()
                    }
                    .padding(.bottom, 8)

                    ForEach(model.formatGroups) { group in
                        Text(group.label)
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(OrzTheme.mutedDim)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)
                            .padding(.bottom, 3)

                        ForEach(group.items) { meta in
                            SidebarRow(
                                title: meta.label,
                                count: meta.count,
                                selected: model.selectedFormat == meta.id,
                                dot: OrzTheme.formatColor(meta.group),
                                indented: true
                            ) {
                                model.selectFormat(model.selectedFormat == meta.id ? nil : meta.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)

            Divider().overlay(OrzTheme.line)

            VStack(alignment: .leading, spacing: 9) {
                ServerStatusLabel(online: model.isServerOnline, text: model.statusLabel)

                HStack(spacing: 6) {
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

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(HeaderPillStyle())
                    .accessibilityLabel("设置")

                    Spacer(minLength: 0)

                    Button {
                        Task { await model.reloadAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(HeaderPillStyle())
                    .disabled(model.isLoading)
                    .accessibilityLabel("刷新曲库")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(OrzTheme.bg.opacity(0.55))
    }
}

private struct SidebarRow: View {
    let title: String
    let count: Int
    let selected: Bool
    var dot: Color = OrzTheme.mutedDim
    var indented = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle()
                    .fill(selected ? OrzTheme.accent : dot)
                    .frame(width: 5, height: 5)
                    .opacity(selected || indented ? 1 : 0.45)
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? OrzTheme.text : OrzTheme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)")
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(selected ? OrzTheme.accent : OrzTheme.mutedDim)
            }
            .padding(.horizontal, 10)
            .padding(.leading, indented ? 4 : 0)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? OrzTheme.accentSoft : Color.clear)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
