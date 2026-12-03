import CoreGraphics
import Foundation

/// 窄屏抽屉的「右滑打开」判定。
///
/// 放到 `OrzMusicCore` 里是为了能测：手势回调本身在模拟器/CI 上没法注入触摸，
/// 但**判定逻辑**可以，回归时至少能保证「边缘 + 横向 + 足够长」三个条件没被改坏。
///
/// 三条约束同时成立才打开：
/// 1. 起点在左缘 `edgeWidth` 内（否则会跟列表里的横向操作、系统返回手势打架）；
/// 2. 横向位移超过 `minDistance`（太短的拖拽多半是想点的点击）；
/// 3. 纵向位移不能太大（斜着划更像是滚动列表）。
public enum DrawerGesture {

    /// 手势区域宽度：只盖住列表最左侧的留白，不压到封面/播放按钮。
    public static let edgeWidth: CGFloat = 18
    public static let minTranslation: CGFloat = 40
    public static let maxVerticalDrift: CGFloat = 90

    public static func shouldOpen(
        startX: CGFloat,
        translation: CGSize,
        edgeWidth: CGFloat = edgeWidth,
        minTranslation: CGFloat = minTranslation,
        maxVerticalDrift: CGFloat = maxVerticalDrift
    ) -> Bool {
        guard startX <= edgeWidth else { return false }
        guard translation.width > minTranslation else { return false }
        return abs(translation.height) < maxVerticalDrift
    }

    /// 抽屉已经打开时的关闭判定：向左划足够远。
    public static func shouldClose(
        translation: CGSize,
        minTranslation: CGFloat = minTranslation,
        maxVerticalDrift: CGFloat = maxVerticalDrift
    ) -> Bool {
        guard translation.width < -minTranslation else { return false }
        return abs(translation.height) < maxVerticalDrift
    }
}
