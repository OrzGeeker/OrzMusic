import Foundation

/// 平台无关的播放队列。
///
/// 对齐 Web 端 `app.js` 的 `queue` / `queueIndex` / `activeList`，语义与 Android
/// `core/playback/PlaybackQueue.kt` 一致：播放器本身不拥有队列，队列属于客户端核心。
public struct PlaybackQueue: Sendable {
    public private(set) var items: [Song]
    public private(set) var index: Int

    public init(initial: [Song] = [], startIndex: Int = -1) {
        items = initial
        index = startIndex
    }

    public var current: Song? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    public var hasNext: Bool { index >= 0 && index + 1 < items.count }
    public var hasPrevious: Bool { index > 0 }
    public var count: Int { items.count }

    /// 用当前列表 + 目标歌曲重置队列；目标不在列表里就追加。
    public mutating func setFrom(_ list: [Song], song: Song) {
        items = list
        if let found = items.firstIndex(where: { $0.id == song.id }) {
            index = found
        } else {
            items.append(song)
            index = items.count - 1
        }
    }

    @discardableResult
    public mutating func select(_ song: Song) -> Bool {
        guard let found = items.firstIndex(where: { $0.id == song.id }) else { return false }
        index = found
        return true
    }

    /// 只看下一首，不移动游标（预热用）。
    public var peekNext: Song? {
        guard hasNext else { return nil }
        return items[index + 1]
    }

    /// 往后看 [count] 首，不移动游标。预热多首时用（下一首往往还没播完就已落盘）。
    public func peekUpcoming(_ count: Int) -> [Song] {
        guard count > 0, index >= 0, index + 1 < items.count else { return [] }
        let end = min(items.count, index + 1 + count)
        return Array(items[(index + 1)..<end])
    }

    public mutating func next() -> Song? {
        guard hasNext else { return nil }
        index += 1
        return current
    }

    public mutating func previous() -> Song? {
        guard hasPrevious else { return nil }
        index -= 1
        return current
    }

    public mutating func enqueue(_ song: Song) {
        guard !items.contains(where: { $0.id == song.id }) else { return }
        items.append(song)
    }

    public mutating func remove(songId: String) {
        guard let i = items.firstIndex(where: { $0.id == songId }) else { return }
        items.remove(at: i)
        if items.isEmpty {
            index = -1
        } else if i < index {
            index -= 1
        } else if i == index {
            index = min(index, items.count - 1)
        }
    }

    /// Web 端的 `activeList`：队列为空时回落到当前列表。
    public func activeList(fallback: [Song]) -> [Song] {
        items.isEmpty ? fallback : items
    }

    public mutating func clear() {
        items.removeAll()
        index = -1
    }

    /// 队列重排（对应 SwiftUI `List.onMove`）。当前曲目按 id 跟随，不按旧下标。
    ///
    /// 语义与 `MutableCollection.move(fromOffsets:toOffset:)` 一致，但 Core 不 import SwiftUI。
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard !source.isEmpty else { return }
        let currentId = current?.id

        var moving: [Song] = []
        var remaining: [Song] = []
        for (offset, song) in items.enumerated() {
            if source.contains(offset) {
                moving.append(song)
            } else {
                remaining.append(song)
            }
        }
        let removedBeforeDestination = source.filter { $0 < destination }.count
        let target = min(max(0, destination - removedBeforeDestination), remaining.count)
        remaining.insert(contentsOf: moving, at: target)
        items = remaining

        if let currentId, let found = items.firstIndex(where: { $0.id == currentId }) {
            index = found
        }
    }
}
