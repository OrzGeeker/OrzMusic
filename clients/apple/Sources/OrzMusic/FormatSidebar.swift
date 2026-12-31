import SwiftUI
import OrzMusicCore

/// 宽屏侧栏：与 Web `.sidebar` / Android 左侧格式导航同一信息架构。
/// 品牌、全部分组、具体格式、底部服务器与设置。
struct FormatSidebar: View {
    @Environment(AppModel.self) private var model
    let onOpenQueue: () -> Void
    let onOpenSettings: () -> Void
    var onCollapseSidebar: (() -> Void)? = nil
    /// 窄屏把侧栏当抽屉时，选中任意一项后自动收起（宽屏传 nil）。
    var onNavigate: (() -> Void)? = nil
    /// 侧栏被用户拖窄时按可用宽度降级品牌/底部操作，避免字标逐字换行。
    @State private var headerWidth: CGFloat = 0
    @State private var footerWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    sidebarBrand(for: headerWidth)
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
                        .focusEffectDisabled()
                        .accessibilityLabel("收起格式侧栏")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { headerWidth = $0 }
                HStack(spacing: 6) {
                    Eyebrow(text: "音乐资料库")
                    Spacer(minLength: 4)
                    Text("\(model.stats?.totalSongs ?? model.total)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(OrzTheme.mutedDim)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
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
                        onNavigate?()
                    }
                    .padding(.bottom, 8)

                    ForEach(model.formatGroups) { group in
                        // 分组标题本身就是筛选项（模块音乐 / 复古主机 / 芯片与合成）。
                        // 以前它只是 Text 标签，导致「点分类没反应」。
                        SidebarGroupHeader(
                            title: group.label,
                            count: group.count,
                            selected: model.selectedGroup == group.id && model.selectedFormat == nil,
                            tint: OrzTheme.formatColor(group.id)
                        ) {
                            // 只有「已选中整组」时再点才取消；选中组内某个格式时
                            // 点分组 = 看整组（清掉格式），不是取消。
                            let next: String? =
                                (model.selectedGroup == group.id && model.selectedFormat == nil)
                                ? nil : group.id
                            model.selectGroup(next)
                            onNavigate?()
                        }

                        ForEach(group.items) { meta in
                            SidebarRow(
                                title: meta.label,
                                count: meta.count,
                                selected: model.selectedFormat == meta.id,
                                dot: OrzTheme.formatColor(meta.group),
                                indented: true
                            ) {
                                model.selectFormat(model.selectedFormat == meta.id ? nil : meta.id)
                                onNavigate?()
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

                Group {
                    if footerWidth > 0, footerWidth < 132 {
                        VStack(alignment: .leading, spacing: 6) {
                            queueButton
                            HStack(spacing: 6) {
                                settingsButton
                                refreshButton
                                Spacer(minLength: 0)
                            }
                        }
                    } else {
                        HStack(spacing: 6) {
                            queueButton
                            settingsButton
                            Spacer(minLength: 0)
                            refreshButton
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { footerWidth = $0 }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(OrzTheme.bg.opacity(0.55))
    }

    @ViewBuilder
    private func sidebarBrand(for width: CGFloat) -> some View {
        if width >= 172 {
            OrzBrandLockup()
        } else if width >= 140 {
            OrzBrandLockup(compact: true)
        } else {
            OrzMark(size: 24)
        }
    }

    private var queueButton: some View {
        Button(action: onOpenQueue) {
            HStack(spacing: 4) {
                Image(systemName: "list.bullet")
                Text("\(model.queue.count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(OrzTheme.accent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .buttonStyle(HeaderPillStyle())
        .focusEffectDisabled()
        .accessibilityLabel("播放队列，\(model.queue.count) 首")
    }

    private var settingsButton: some View {
        Button(action: onOpenSettings) {
            Image(systemName: "gearshape")
        }
        .buttonStyle(HeaderPillStyle())
        .focusEffectDisabled()
        .accessibilityLabel("设置")
    }

    private var refreshButton: some View {
        Button {
            Task { await model.reloadAll() }
        } label: {
            Image(systemName: "arrow.clockwise")
        }
        .buttonStyle(HeaderPillStyle())
        .focusEffectDisabled()
        .disabled(model.isLoading)
        .accessibilityLabel("刷新曲库")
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
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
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

/// 分组标题行：小号大写标签 + 曲目数，可点击筛选整组。
/// 与格式行区分开（不缩进、无圆点、字号更小），但点上去是同一套选中态。
private struct SidebarGroupHeader: View {
    let title: String
    let count: Int
    let selected: Bool
    var tint: Color = OrzTheme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.1)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)")
                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(selected ? tint : OrzTheme.mutedDim)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)分类，\(count) 首")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}
