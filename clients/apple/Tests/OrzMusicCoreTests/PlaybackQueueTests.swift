import Foundation
import Testing
@testable import OrzMusicCore

/// 与 Android `core/src/test/.../PlaybackQueueTest.kt` 对齐的一致性用例。
/// 队列语义是跨端契约，改动必须两边一起改。
struct PlaybackQueueTests {

    private func song(_ id: String) -> Song {
        Song(id: id, title: "song-\(id)", fileFormat: "mod")
    }

    private var a: Song { song("a") }
    private var b: Song { song("b") }
    private var c: Song { song("c") }

    @Test func `SetFrom selects target and keeps list`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: b)
        #expect(queue.index == 1)
        #expect(queue.current == b)
        #expect(queue.items.count == 3)
        #expect(queue.hasNext)
        #expect(queue.hasPrevious)
    }

    @Test func `SetFrom appends when target is missing`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b], song: c)
        #expect(queue.index == 2)
        #expect(queue.current == c)
        #expect(queue.items.count == 3)
    }

    @Test func `Next and previous walk the queue`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: a)
        #expect(queue.next() == b)
        #expect(queue.next() == c)
        #expect(queue.next() == nil)
        #expect(queue.previous() == b)
        #expect(queue.previous() == a)
        #expect(queue.previous() == nil)
    }

    @Test func `Removing before current keeps current`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: c)
        queue.remove(songId: "a")
        #expect(queue.current == c)
        #expect(queue.index == 1)
    }

    @Test func `Removing current moves to next or last`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: b)
        queue.remove(songId: "b")
        #expect(queue.current == c)
        queue.remove(songId: "c")
        #expect(queue.current == a)
    }

    @Test func `Active list falls back when queue is empty`() {
        var queue = PlaybackQueue()
        #expect(queue.activeList(fallback: [a, b]) == [a, b])
        queue.setFrom([a, b], song: a)
        #expect(queue.activeList(fallback: []).count == 2)
        queue.clear()
        #expect(!queue.hasNext)
        #expect(queue.current == nil)
        #expect(queue.index == -1)
    }

    @Test func `Move keeps current by ID`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: b)
        queue.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(queue.items.map(\.id) == ["c", "a", "b"])
        #expect(queue.current == b)
        #expect(queue.index == 2)
    }

    @Test func `Move to end`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: a)
        queue.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(queue.items.map(\.id) == ["b", "c", "a"])
        #expect(queue.current == a)
        #expect(queue.index == 2)
    }

    @Test func `Enqueue skips duplicates`() {
        var queue = PlaybackQueue(initial: [a])
        queue.enqueue(b)
        queue.enqueue(b)
        #expect(queue.items.map(\.id) == ["a", "b"])
    }
    @Test func `PeekUpcoming looks ahead without moving the cursor`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: a)
        #expect(queue.peekUpcoming(2).map(\.id) == ["b", "c"])
        #expect(queue.peekUpcoming(1).map(\.id) == ["b"])
        #expect(queue.peekUpcoming(0).isEmpty)
        #expect(queue.index == 0)
    }

    @Test func `PeekUpcoming stops at the end`() {
        var queue = PlaybackQueue()
        queue.setFrom([a, b, c], song: c)
        #expect(queue.peekUpcoming(2).isEmpty)
    }

}
