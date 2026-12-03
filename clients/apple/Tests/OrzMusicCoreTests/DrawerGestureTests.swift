import Foundation
import Testing
@testable import OrzMusicCore

/// 抽屉手势的判定（`DrawerGesture`）。
///
/// 手势本身在 CI 上没法注入，但「什么时候算打开/关闭」是纯函数，必须锁住：
/// 判错一次用户就会觉得"手势不灵"或者"划一下就乱开"。
struct DrawerGestureTests {

    private let size = CGSize(width: 240, height: 900)

    @Test func `edge right swipe opens`() {
        #expect(DrawerGesture.shouldOpen(startX: 0, translation: CGSize(width: 80, height: 10)))
        #expect(DrawerGesture.shouldOpen(startX: 12, translation: CGSize(width: 60, height: -20)))
    }

    @Test func `swipe starting mid-screen does not open`() {
        #expect(!DrawerGesture.shouldOpen(startX: 120, translation: CGSize(width: 200, height: 0)))
    }

    @Test func `short swipe does not open`() {
        #expect(!DrawerGesture.shouldOpen(startX: 10, translation: CGSize(width: 30, height: 0)))
    }

    /// 手势区只有左缘 18pt：从更里面开始划不算（否则会跟列表里的横向操作打架）。
    @Test func `drag starting outside the edge band does not open`() {
        #expect(!DrawerGesture.shouldOpen(startX: 30, translation: CGSize(width: 120, height: 0)))
    }

    @Test func `mostly vertical drag does not open`() {
        #expect(!DrawerGesture.shouldOpen(startX: 10, translation: CGSize(width: 90, height: 200)))
    }

    @Test func `leftward edge drag does not open`() {
        #expect(!DrawerGesture.shouldOpen(startX: 10, translation: CGSize(width: -80, height: 0)))
    }

    @Test func `left swipe closes the drawer`() {
        #expect(DrawerGesture.shouldClose(translation: CGSize(width: -90, height: 15)))
    }

    @Test func `rightward or vertical drag does not close`() {
        #expect(!DrawerGesture.shouldClose(translation: CGSize(width: 90, height: 0)))
        #expect(!DrawerGesture.shouldClose(translation: CGSize(width: -90, height: 300)))
        #expect(!DrawerGesture.shouldClose(translation: CGSize(width: -20, height: 0)))
    }
}
