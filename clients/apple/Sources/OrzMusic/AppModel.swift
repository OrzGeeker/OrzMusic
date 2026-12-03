import Foundation
import Observation
import OrzMusicCore
import OrzMusicNative

/// 界面状态 + 业务编排（对齐 Android `AppViewModel` + `MusicRepository`）。
///
/// 刻意不做「格式白名单」「队列逻辑」「播放策略」：那些在 `OrzMusicCore`，
/// 保持与 Android / Web 同一套语义。此层负责 HTTP 编排、队列快照、播放器控制、
/// 媒体会话与界面状态。
///
/// 用 `@Observable` 而不是 `ObservableObject`：按属性粒度失效，列表行不会因为
/// 进度条每 0.3s 变化而整屏重算。
@MainActor
@Observable
final class AppModel {
    // 服务器 / 曲库
    private(set) var serverURL: String
    private(set) var health: Health?
    private(set) var stats: Stats?
    private(set) var formatCounts: [FormatCount] = []
    private(set) var songs: [Song] = []
    private(set) var searchResults: [Song] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var isSearchingRemote = false
    var errorText: String?
    var noticeText: String?

    // 浏览筛选
    var searchText = ""
    /// 格式与分组二选一的规则在 `BrowseFilter` 里，这里只存一个值。
    var browse = BrowseFilter()
    var selectedGroup: String? { browse.group }
    var selectedFormat: String? { browse.format }

    // 队列 / 播放
    private(set) var queue = PlaybackQueue()
    private(set) var isPlaying = false
    private(set) var isPreparing = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    var volume: Double = 1 {
        didSet {
            player.volume = Float(volume)
            nativePlayer.volume = Float(volume)
        }
    }

    // 歌单
    private(set) var playlists: [Playlist] = []
    private(set) var isLoadingPlaylists = false

    @ObservationIgnored private let transport: URLSessionTransport
    @ObservationIgnored private let player: AVPlayerAudioPlayer
    @ObservationIgnored private let nativePlayer: NativePCMPlayer
    @ObservationIgnored private let mediaSession = MediaSessionController()
    @ObservationIgnored private var useNativePlayer = false
    /// 声场数据：只有声场视图观察它，30 Hz 更新不会牵动列表。
    let spectrum = SpectrumModel()
    /// 设置里的「声场动画」开关（关闭后不装 tap，省一点解码线程开销）。
    var visualizerEnabled: Bool = AppSettings.visualizerEnabled {
        didSet {
            AppSettings.visualizerEnabled = visualizerEnabled
            applyVisualizerSetting()
        }
    }
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var nativePreparation: Task<URL, Error>?
    @ObservationIgnored private var nativeTask: Task<Void, Never>?
    @ObservationIgnored private var stressTask: Task<Void, Never>?
    @ObservationIgnored private var didBootstrap = false

    init() {
        let saved = AppSettings.serverURL
        serverURL = saved
        transport = URLSessionTransport(baseUrl: saved)
        player = AVPlayerAudioPlayer()
        nativePlayer = NativePCMPlayer()

        player.volume = Float(volume)
        nativePlayer.volume = Float(volume)
        wirePlayers()
        wireMediaSession()
        startTicker()
    }

    private var activePlayer: any OrzAudioPlayer {
        useNativePlayer ? nativePlayer : player
    }

    // MARK: - 派生状态

    var displayedSongs: [Song] {
        isSearching ? searchResults : songs
    }

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isServerOnline: Bool { health?.isReady == true }

    var canSeek: Bool { activePlayer.canSeek }

    /// 多曲文件（NSF/SID/SC68/D00…）的子歌列表；单曲或 AVPlayer 路径为空。
    var subsongs: [SubsongInfo] { activePlayer.subsongs }

    func selectSubsong(_ index: Int) {
        activePlayer.selectSubsong(index)
    }

    var statusLabel: String {
        if isLoading && health == nil { return "Connecting" }
        return isServerOnline ? "Online" : "Offline"
    }

    var libraryCountText: String {
        let count = isSearching ? searchResults.count : total
        return count == 1 ? "1 track" : "\(count) tracks"
    }

    /// 顶栏标题：与 Web/Android 的「音乐资料库 / 全部曲目 / 某格式」同一层级。
    var activeFilterTitle: String {
        if isSearching { return "搜索结果" }
        if let selectedFormat { return FormatCatalog.meta(format: selectedFormat).label }
        if let selectedGroup { return FormatCatalog.groupLabel(selectedGroup) }
        return "全部曲目"
    }

    var librarySummaryText: String {
        let count = isSearching ? searchResults.count : total
        if isSearching { return "\(count) 条结果" }
        if selectedFormat != nil || selectedGroup != nil { return "\(count) 首" }
        let artists = stats?.totalArtists ?? 0
        return "\(count) 首 · \(artists) 位艺术家"
    }

    var totalSizeText: String {
        guard let stats, stats.totalFileSize > 0 else { return "--" }
        return Song(id: "stats", fileSize: stats.totalFileSize).sizeText
    }

    var formatGroups: [FormatGroup] {
        FormatCatalog.groups(counts: formatCounts)
    }

    var visibleFormats: [FormatMeta] {
        guard let selectedGroup,
              let group = formatGroups.first(where: { $0.id == selectedGroup })
        else { return formatGroups.flatMap(\.items) }
        return group.items
    }

    var filterSummary: String {
        if let selectedFormat {
            return FormatCatalog.meta(format: selectedFormat).label
        }
        if let selectedGroup {
            return FormatCatalog.groupLabel(selectedGroup)
        }
        return "All formats"
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, position / duration))
    }

    var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "--"
    }

    var decoderStatusText: String {
        RuntimeDecoderManifest.shared.summary
    }

    // MARK: - 启动 / 刷新

    /// 关闭声场就把 tap 拆掉；重新打开时下一次播放会自动装上。
    private func applyVisualizerSetting() {
        if visualizerEnabled {
            player.onSpectrum = { [weak self] levels in self?.spectrum.update(levels) }
            nativePlayer.onSpectrum = { [weak self] levels in self?.spectrum.update(levels) }
        } else {
            player.onSpectrum = nil
            nativePlayer.onSpectrum = nil
            spectrum.reset()
        }
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        await reloadAll()
        await applyAutomationArgumentsIfNeeded()
    }

    /// CLI/CI 验收钩子（`scripts/run-sim.sh` 无法注入触摸事件时用）。
    ///
    ///   -OrzAutoPlayFormat mp3   先按格式筛选，再播放第一条结果
    ///   -OrzSelectGroup retro    按分类筛选（只筛选，不播放）
    ///   -OrzOpenSidebar          由 RootView 读取，窄屏启动时直接展开分类抽屉
    ///   -OrzOpenNowPlaying       由 RootView 读取，启动后直接打开「正在播放」
    ///
    /// 只在模拟器/CI 上方便验收，不改变正常启动行为。
    private func applyAutomationArgumentsIfNeeded() async {
        let arguments = ProcessInfo.processInfo.arguments

        // 分类筛选的验收入口：`-OrzSelectGroup retro`。
        // 与 `-OrzAutoPlayFormat` 同一套用法 —— simctl 不能注入点击，
        // 没有这条就只能靠手点验证「点分类列表有没有变」。
        if let flag = arguments.firstIndex(of: "-OrzSelectGroup"),
           arguments.indices.contains(flag + 1) {
            browse.selectGroup(arguments[flag + 1])
            // bootstrap 已经加载过一次全库，这里必须重新拉 —— 否则截图里是"筛选了
            // 但列表没变"，正是这个 bug 的表现，会把人骗过去。
            await loadFirstPage()
        }

        // 快速切歌压测：遍历 23 个格式各取一首，来回快速切换。
        // 2026-12-03 真机反馈：OGG 播放中快速切歌会崩溃（tap 生命周期问题）。
        if arguments.contains("-OrzStressSwitch") {
            // `-OrzStressSwitchRounds N` 可覆盖轮数（CI 门禁用 3 轮 ≈ 66 次快速切歌）。
            var rounds = 2
            if let flag = arguments.firstIndex(of: "-OrzStressSwitchRounds"),
               arguments.indices.contains(flag + 1),
               let value = Int(arguments[flag + 1]), value > 0 {
                rounds = value
            }
            runStressSwitch(rounds: rounds)
        }

        guard let flag = arguments.firstIndex(of: "-OrzAutoPlayFormat"),
              arguments.indices.contains(flag + 1)
        else { return }

        let format = arguments[flag + 1]
        browse.reset()
        browse.selectFormat(format)
        await loadFirstPage()
        if let first = songs.first {
            play(first)
        }
        if arguments.contains("-OrzStressSeek") {
            runStressSeek()
        }
    }

    /// 快速切歌压测：23 个格式各取一首，按顺序快速切换（每首只播 250ms）。
    ///
    /// 目的不是听，而是**制造重叠**：`play()` 会换 AVPlayerItem / 重建 PCM 流，
    /// 上一个 item 的 MTAudioProcessingTap 可能还在回调。真机上 OGG 快速切歌
    /// 崩溃就是这个场景。
    private func runStressSwitch(rounds: Int) {
        stressTask?.cancel()
        stressTask = Task { [weak self] in
            guard let self else { return }
            NSLog("OrzStressSwitch armed rounds=%d", rounds)
            var probes: [Song] = []
            for format in DecoderManifest.formats {
                if Task.isCancelled { return }
                if let page = try? await self.transport.songs(
                    page: 1, per: 1, format: format.id, group: nil
                ), let song = page.items.first {
                    probes.append(song)
                }
            }
            NSLog("OrzStressSwitch probes=%d", probes.count)
            guard !probes.isEmpty else { return }
            var latencies: [Double] = []
            for round in 0..<rounds {
                for (index, song) in probes.enumerated() {
                    if Task.isCancelled { return }
                    let started = CFAbsoluteTimeGetCurrent()
                    self.play(song, in: probes)
                    // 计入"开始出声"的时刻：`isPlaying` 由播放器回调置位。
                    var waited = 0.0
                    while self.isPlaying == false, waited < 2.0 {
                        try? await Task.sleep(nanoseconds: 20_000_000)
                        waited += 0.02
                    }
                    let latency = (CFAbsoluteTimeGetCurrent() - started) * 1000
                    latencies.append(latency)
                    NSLog(
                        "OrzStressSwitch round=%d step=%d format=%@ latency=%.0fms title=%@",
                        round, index, song.fileFormat, latency, song.title
                    )
                    // 剩下的时间用来"听"一点点，然后立刻切走制造重叠。
                    let remaining = max(0.0, 0.25 - (CFAbsoluteTimeGetCurrent() - started))
                    if remaining > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
                    }
                }
            }
            if !latencies.isEmpty {
                let sorted = latencies.sorted()
                let median = sorted[sorted.count / 2]
                NSLog(
                    "OrzStressSwitch stats count=%d min=%.0fms median=%.0fms max=%.0fms avg=%.0fms",
                    sorted.count, sorted.first ?? 0, median, sorted.last ?? 0,
                    sorted.reduce(0, +) / Double(sorted.count)
                )
            }
            NSLog("OrzStressSwitch done rounds=%d probes=%d", rounds, probes.count)
        }
    }

    /// 模拟器压测钩子：对当前原生流播放反复 seek/pause/resume，最后打印诊断指标。
    /// 仅配合 `-OrzAutoPlayFormat mod|sc68` 使用；不改变正常启动。
    private func runStressSeek() {
        stressTask?.cancel()
        stressTask = Task { [weak self] in
            NSLog("OrzStressSeek armed")
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self, !Task.isCancelled else { NSLog("OrzStressSeek cancelled before start"); return }
            NSLog("OrzStressSeek start duration=%.1f", self.duration)
            let span = max(3.0, self.duration - 1.0)
            for index in 0..<12 {
                guard !Task.isCancelled else { return }
                let target = min(span, 1.0 + span * Double((index * 3) % 9) / 9.0)
                NSLog("OrzStressSeek tick=%d target=%.1f", index, target)
                self.seek(to: target)
                if index % 4 == 0 {
                    self.pause()
                } else if index % 4 == 1 {
                    self.togglePlayback()
                }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            NSLog("OrzStressSeek done: decoded=%lld rendered=%lld underruns=%d seeks=%d maxBuffered=%d", self.nativePlayer.diagnostics.decodedFrames, self.nativePlayer.diagnostics.renderedFrames, self.nativePlayer.diagnostics.underrunCount, self.nativePlayer.diagnostics.seekCount, self.nativePlayer.diagnostics.maxBufferedFrames)
        }
    }

    func reloadAll() async {
        isLoading = true
        errorText = nil
        do {
            async let healthTask = transport.health()
            async let statsTask = transport.stats()
            async let formatsTask = transport.formats()
            let (newHealth, newStats, newFormats) = try await (healthTask, statsTask, formatsTask)
            health = newHealth
            stats = newStats
            formatCounts = newFormats.formats
            await loadFirstPage()
            await loadPlaylists()
        } catch {
            health = nil
            errorText = friendly(error)
        }
        isLoading = false
        syncPlayer()
    }

    func loadFirstPage() async {
        do {
            let result = try await transport.songs(page: 1, per: 50, format: selectedFormat, group: activeGroup)
            songs = result.items
            total = result.metadata.total
            page = 1
            if isSearching {
                await runSearch(searchText)
            }
        } catch {
            errorText = friendly(error)
        }
    }

    func loadMore() async {
        guard !isLoadingMore, songs.count < total else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = page + 1
            let result = try await transport.songs(page: next, per: 50, format: selectedFormat, group: activeGroup)
            let existing = Set(songs.map(\.id))
            songs.append(contentsOf: result.items.filter { !existing.contains($0.id) })
            page = next
            total = result.metadata.total
        } catch {
            errorText = friendly(error)
        }
    }

    // MARK: - 搜索 / 筛选

    /// `.searchable` 绑定的是 `searchText`；文本变化后由这里做 300ms 防抖。
    func scheduleSearch() {
        searchTask?.cancel()

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = []
            return
        }

        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await self?.runSearch(query)
        }
    }

    func clearSearch() {
        searchTask?.cancel()
        searchText = ""
        searchResults = []
    }

    private func runSearch(_ query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearchingRemote = true
        defer { isSearchingRemote = false }
        do {
            let result = try await transport.search(query: trimmed, format: selectedFormat, group: activeGroup)
            guard !Task.isCancelled else { return }
            guard searchText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else { return }
            searchResults = result
        } catch {
            guard !Task.isCancelled else { return }
            errorText = friendly(error)
        }
    }

    /// 实际发给服务端的分类参数：`format` 只发格式，`group` 只发分组，二者只取一个。
    ///
    /// 为什么要分两个属性：`selectedGroup` 还兼任「格式菜单的作用域」
    /// （选中某组时菜单只列该组格式，见 `visibleFormats`），
    /// 所以选中格式后 `selectedGroup` 会被同步成它所属的组，但**查询只用 format**。
    private var activeGroup: String? { browse.queryGroup }

    /// 选一个分类（模块音乐 / 复古主机 …）。
    ///
    /// 2026-12-02 修复：这里以前只改 `selectedGroup` 不发请求，于是点分类时列表
    /// 纹丝不动（点格式却会更新）。现在与 `selectFormat` 走同一条加载路径。
    /// 只有**发给服务端的查询**变了才重新加载。
    ///
    /// `browse` 里 `group` 还会被 `selectFormat` 同步（为了收窄格式菜单），
    /// 那种情况下查询不变、不该多发一次请求。
    func selectGroup(_ group: String?) {
        let before = (browse.queryFormat, browse.queryGroup)
        browse.selectGroup(group)
        guard (browse.queryFormat, browse.queryGroup) != before else { return }
        Task { await loadFirstPage() }
    }

    func selectFormat(_ format: String?) {
        let before = (browse.queryFormat, browse.queryGroup)
        browse.selectFormat(format)
        guard (browse.queryFormat, browse.queryGroup) != before else { return }
        Task { await loadFirstPage() }
    }

    func resetFilters() {
        let before = (browse.queryFormat, browse.queryGroup)
        browse.reset()
        guard (browse.queryFormat, browse.queryGroup) != before else { return }
        Task { await loadFirstPage() }
    }

    // MARK: - 播放

    /// 指定队列播放（压测/自动化用）。
    func play(_ song: Song, in list: [Song]) {
        start(song, in: list)
    }

    func play(_ song: Song) {
        start(song, in: displayedSongs)
    }

    private func start(_ song: Song, in list: [Song]) {
        let route = PlaybackPolicy.route(
            song: song,
            transport: transport,
            manifest: RuntimeDecoderManifest.shared
        )

        switch route {
        case let .remote(url):
            cancelNativePreparation()
            useNativePlayer = false
            nativePlayer.stop()
            queue.setFrom(list, song: song)
            position = 0
            duration = song.duration ?? 0
            isPlaying = true
            player.play(source: .remote(
                url: url,
                id: song.id,
                title: song.title,
                artist: song.artistName,
                format: song.fileFormat,
                durationMs: Int((song.duration ?? 0) * 1000)
            ))
            updateMediaSession()

        case let .native(rawURL):
            startNative(song, in: list, rawURL: rawURL)

        case let .unsupported(format):
            noticeText = "本机没有 \(format.uppercased()) 解码器。服务端只给原始文件，请在网页播放器打开这条曲目。"
        }
    }

    func togglePlayback() {
        if isPreparing { return }
        if activePlayer.currentItemId == nil, let song = queue.current {
            start(song, in: queue.items)
            return
        }
        activePlayer.toggle()
        syncPlayer()
        updateMediaSession()
    }

    func pause() {
        spectrum.decay()
        activePlayer.pause()
        syncPlayer()
        updateMediaSession()
    }

    /// 预热下一首的 raw 文件（原生格式要先把整段文件下载下来才能开流）。
    ///
    /// 压测数据（2026-12-03，模拟器 66 次快速切歌）：不预热时首播延迟
    /// 最差 1060ms、中位 43ms；那几次最差几乎全是网络下载时间。
    /// 换歌时提前把下一首拉进本地缓存，切歌就只剩解码开销。
    private func prewarmNextTrack() {
        // 预热 2 首：模块文件几十 KB，多拉一首的代价远小于切歌时的等待；
        // 下载本身有 single-flight 合并，和真正的播放不会重复拉同一个文件。
        let upcoming = queue.peekUpcoming(Self.prewarmDepth)
        guard !upcoming.isEmpty else { return }
        // 先在主 actor 上算好路由：`transport` 是 main actor 隔离的，
        // 进了 detached 任务再读会报警告（Swift 6 下是错误）。
        let transport = self.transport
        let routable = upcoming.compactMap { song -> (Song, String)? in
            guard case let .native(rawURL) = PlaybackPolicy.route(
                song: song,
                transport: transport,
                manifest: RuntimeDecoderManifest.shared
            ) else { return nil }
            return (song, rawURL)
        }
        guard !routable.isEmpty else { return }
        Task.detached(priority: .utility) {
            for (index, (song, rawURL)) in routable.enumerated() {
                guard let local = try? await NativePlayback.download(song: song, rawURL: rawURL) else { continue }
                // 只给「下一首」预热解码器：open 才是首播的固定成本
                // （TV 上 xm 121ms / sc68 618ms），再往后的一首只下文件。
                if index == 0 {
                    PCMStreamWarmup.shared.prepare(path: local.path, format: song.fileFormat)
                }
            }
        }
    }

    /// 预热深度（下一首 + 再下一首）。
    static let prewarmDepth = 2

    /// 列表行点击：点当前曲目 = 播放/暂停，点别的曲目 = 切过去播放。
    /// 三端同一套交互（Web / Android 各自实现同样语义）。
    func playOrToggle(_ song: Song) {
        if queue.current?.id == song.id {
            togglePlayback()
        } else {
            play(song)
        }
    }

    func playNext() {
        guard let song = queue.next() else { return }
        start(song, in: queue.items)
    }

    func playPrevious() {
        guard let song = queue.previous() else { return }
        start(song, in: queue.items)
    }

    func seek(to seconds: Double) {
        guard duration > 0 else { return }
        let clamped = min(max(0, seconds), duration)
        position = clamped
        activePlayer.seek(toMs: Int(clamped * 1000))
        updateMediaSession()
    }

    func skip(by seconds: Double) {
        seek(to: position + seconds)
    }

    // MARK: - 原生解码（OrzAudioCore apple-full）

    private func startNative(_ song: Song, in list: [Song], rawURL: String) {
        defer { prewarmNextTrack() }
        cancelNativePreparation()
        useNativePlayer = true

        queue.setFrom(list, song: song)
        player.stop()
        nativePlayer.stop()
        isPlaying = false
        isPreparing = true
        position = 0
        duration = song.duration ?? 0
        updateMediaSession()

        let work = Task.detached(priority: .userInitiated) {
            try await NativePlayback.download(song: song, rawURL: rawURL)
        }
        nativePreparation = work

        nativeTask = Task { [weak self] in
            do {
                let localURL = try await work.value
                try Task.checkCancellation()
                guard let self, self.queue.current?.id == song.id else { return }
                self.nativePlayer.play(source: .local(
                    path: localURL.path,
                    id: song.id,
                    title: song.title,
                    artist: song.artistName,
                    format: song.fileFormat,
                    durationMs: Int((song.duration ?? 0) * 1000)
                ))
            } catch is CancellationError {
                self?.cancelNativeIfCurrent(song.id)
            } catch {
                self?.failNativePlayback(song: song, error: error)
            }
        }
    }

    private func failNativePlayback(song: Song, error: Error) {
        guard queue.current?.id == song.id else { return }
        isPreparing = false
        nativePlayer.stop()

        // serverDecode 的本机解码失败时，服务端还能转 PCM WAV —— 保留兜底。
        if song.strategy == .serverDecode {
            useNativePlayer = false
            let fallback = transport.absolute(song.streamUrl)
            isPlaying = true
            player.play(source: .remote(
                url: fallback,
                id: song.id,
                title: song.title,
                artist: song.artistName,
                format: song.fileFormat,
                durationMs: Int((song.duration ?? 0) * 1000)
            ))
            updateMediaSession()
            return
        }

        isPlaying = false
        let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        NSLog("OrzMusic native fallback %@: %@", song.fileFormat, reason)
        noticeText = "无法解码 \(song.fileFormat.uppercased())：\(reason)"
    }

    private func cancelNativeIfCurrent(_ songID: String) {
        guard queue.current?.id == songID else { return }
        isPreparing = false
    }

    private func cancelNativePreparation() {
        nativePreparation?.cancel()
        nativeTask?.cancel()
        nativePreparation = nil
        nativeTask = nil
        isPreparing = false
        nativePlayer.stop()
    }

    func removeFromQueue(songId: String) {
        let wasCurrent = queue.current?.id == songId
        queue.remove(songId: songId)
        guard wasCurrent else {
            updateMediaSession()
            return
        }

        if let current = queue.current {
            start(current, in: queue.items)
        } else {
            player.stop()
            nativePlayer.stop()
            isPlaying = false
            position = 0
            duration = 0
            updateMediaSession()
        }
    }

    func removeQueue(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where queue.items.indices.contains(index) {
            removeFromQueue(songId: queue.items[index].id)
        }
    }

    func moveQueue(from source: IndexSet, to destination: Int) {
        queue.move(fromOffsets: source, toOffset: destination)
        updateMediaSession()
    }

    func clearQueue() {
        cancelNativePreparation()
        queue.clear()
        player.stop()
        nativePlayer.stop()
        isPlaying = false
        position = 0
        duration = 0
        updateMediaSession()
    }

    private func advanceAfterEnd() {
        if let song = queue.next() {
            start(song, in: queue.items)
        } else {
            isPlaying = false
            position = duration
            updateMediaSession()
        }
    }

    private func syncPlayer() {
        let active = activePlayer
        isPlaying = active.isPlaying
        if !isPreparing {
            position = Double(active.positionMs) / 1000.0
        }
        let reported = Double(active.durationMs) / 1000.0
        if reported > 0 {
            duration = reported
        }
        updateMediaSession()
    }

    // MARK: - 歌单

    func loadPlaylists() async {
        isLoadingPlaylists = true
        defer { isLoadingPlaylists = false }
        do {
            playlists = try await transport.playlists()
        } catch {
            // 歌单不是首屏阻塞项：失败只影响队列页，不改全局错误。
            playlists = []
        }
    }

    func saveQueueAsPlaylist() async {
        guard !queue.items.isEmpty else {
            noticeText = "队列是空的，先播放几首再保存。"
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        let draft = PlaylistDraft(
            name: "队列 \(formatter.string(from: Date()))",
            songIds: queue.items.map(\.id)
        )
        do {
            _ = try await transport.createPlaylist(draft)
            await loadPlaylists()
            noticeText = "已保存当前队列。"
        } catch {
            errorText = friendly(error)
        }
    }

    func loadPlaylist(id: String) async {
        do {
            let playlist = try await transport.playlist(id: id)
            guard let songs = playlist.songs, !songs.isEmpty else {
                noticeText = "这个歌单里没有曲目。"
                return
            }
            queue.setFrom(songs, song: songs[0])
            start(songs[0], in: songs)
        } catch {
            errorText = friendly(error)
        }
    }

    func deletePlaylist(id: String) async {
        do {
            try await transport.deletePlaylist(id: id)
            await loadPlaylists()
        } catch {
            errorText = friendly(error)
        }
    }

    // MARK: - 服务器

    func applyServer(_ raw: String) async {
        let normalized = UrlResolver.normalizeBaseUrl(raw, fallback: URLSessionTransport.defaultServerURL)
        serverURL = normalized
        AppSettings.serverURL = normalized
        transport.updateBaseUrl(normalized)
        browse.reset()
        clearSearch()
        cancelNativePreparation()
        player.stop()
        nativePlayer.stop()
        isPlaying = false
        position = 0
        duration = 0
        queue.clear()
        updateMediaSession()
        await reloadAll()
    }

    func probeServer(_ raw: String) async -> Result<Health, Error> {
        do {
            return .success(try await URLSessionTransport.probe(raw))
        } catch {
            return .failure(error)
        }
    }

    func dismissError() {
        errorText = nil
    }

    // MARK: - 播放器 / 媒体会话接线

    private func wirePlayers() {
        player.onSpectrum = { [weak self] levels in
            self?.spectrum.update(levels)
        }
        nativePlayer.onSpectrum = { [weak self] levels in
            self?.spectrum.update(levels)
        }
        // 设置里关掉声场时不要装 tap（初始值不会触发 didSet）。
        if !visualizerEnabled { applyVisualizerSetting() }
        player.onEnded = { [weak self] in
            Task { @MainActor in
                guard let self, !self.useNativePlayer else { return }
                self.advanceAfterEnd()
            }
        }
        player.onError = { [weak self] message in
            Task { @MainActor in
                guard let self, !self.useNativePlayer else { return }
                self.errorText = message
                self.isPlaying = false
            }
        }
        player.onPlayingChanged = { [weak self] playing in
            Task { @MainActor in
                guard let self, !self.useNativePlayer else { return }
                self.isPlaying = playing
                self.updateMediaSession()
            }
        }

        nativePlayer.onEnded = { [weak self] in
            Task { @MainActor in
                guard let self, self.useNativePlayer else { return }
                self.advanceAfterEnd()
            }
        }
        nativePlayer.onError = { [weak self] message in
            Task { @MainActor in
                guard let self, self.useNativePlayer, let song = self.queue.current else { return }
                let error = NSError(
                    domain: "OrzMusic.Native",
                    code: 0,
                    userInfo: [NSLocalizedDescriptionKey: message]
                )
                self.failNativePlayback(song: song, error: error)
            }
        }
        nativePlayer.onPlayingChanged = { [weak self] playing in
            Task { @MainActor in
                guard let self, self.useNativePlayer else { return }
                self.isPlaying = playing
                if playing { self.isPreparing = false }
                self.updateMediaSession()
            }
        }
    }

    private func wireMediaSession() {
        mediaSession.onPlay = { [weak self] in self?.togglePlayback() }
        mediaSession.onPause = { [weak self] in self?.pause() }
        mediaSession.onNext = { [weak self] in self?.playNext() }
        mediaSession.onPrevious = { [weak self] in self?.playPrevious() }
        mediaSession.onSeek = { [weak self] seconds in self?.seek(to: seconds) }
        mediaSession.onSkip = { [weak self] seconds in self?.skip(by: seconds) }
        mediaSession.configure()
    }

    private func updateMediaSession() {
        mediaSession.update(
            song: queue.current,
            isPlaying: isPlaying,
            elapsed: position,
            duration: duration
        )
    }

    private func startTicker() {
        ticker = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.syncPlayer() }
        }
    }

    private func friendly(_ error: Error) -> String {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return "\(message)\n服务器：\(serverURL)"
    }
}
