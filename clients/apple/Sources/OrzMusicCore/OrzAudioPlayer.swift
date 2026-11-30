import Foundation

/// 播放源。元数据用于锁屏/正在播放界面；客户端可以不填。
public enum AudioSource: Equatable, Sendable {
    case remote(url: String, id: String = "", title: String = "", artist: String = "", format: String = "", durationMs: Int = 0)
    case local(path: String, id: String = "", title: String = "", artist: String = "", format: String = "", durationMs: Int = 0)

    public var itemId: String {
        switch self {
        case let .remote(_, id, _, _, _, _): return id
        case let .local(_, id, _, _, _, _): return id
        }
    }
}

/// 平台播放器抽象。
///
/// Apple：`AVPlayer`（容器音频 / 服务端转码 WAV），后续接 `AVAudioEngine`
/// 播放 OrzAudioCore 解出的 PCM。
/// 播放器**不拥有队列，也不决定策略** —— 那两层在 `PlaybackQueue` / `PlaybackPolicy`。
public protocol OrzAudioPlayer: AnyObject {
    var onPlayingChanged: ((Bool) -> Void)? { get set }
    var onEnded: (() -> Void)? { get set }
    var onError: ((String) -> Void)? { get set }

    var isPlaying: Bool { get }
    /// 毫秒；未知时为 0。
    var positionMs: Int { get }
    /// 毫秒；未知时为 0。
    var durationMs: Int { get }

    /// 当前格式/实现是否支持 seek；SC68/NSF 等部分原生格式不声明。
    var canSeek: Bool { get }

    /// 播放器当前真正在播的那一项的 id（没有就是 nil）。
    /// 换歌瞬间 `positionMs` 可能还是上一首的，界面据此判断归属。
    var currentItemId: String? { get }

    /// 0…1；平台播放器自己保存，UI 只读写这个值。
    var volume: Float { get set }

    func play(source: AudioSource)
    func toggle()
    func pause()
    func stop()
    func seek(toMs: Int)
    func release()
}
