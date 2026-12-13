import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 外链分享页（issue #19）：
 *
 *   `/s/:id`    分享页，服务端渲染 OG/Twitter 元数据；
 *   `/embed/:id` iframe 嵌入版；
 *   `share.js`  只管播放/拖动/复制，解码全部交给 player.js 的 OrzAudioPlayer。
 *
 * 这里既钉模板（元数据、引用、不写 twitter:player），也钉 share.js 的运行时行为
 * （播放、切换、seek、复制、X intent），避免以后改样式时把交互改坏。
 */

const view = await readFile(new URL('../../Resources/Views/share.leaf', import.meta.url), 'utf8');
const script = await readFile(new URL('../../Resources/Public/audio/share.js', import.meta.url), 'utf8');
const controller = await readFile(new URL('../../Sources/App/Controllers/ShareController.swift', import.meta.url), 'utf8');

function fakeElement(extra = {}) {
    const element = {
        hidden: false,
        textContent: '',
        dataset: {},
        style: {},
        attributes: {},
        handlers: {},
        classes: new Set(),
        setAttribute(name, value) { this.attributes[name] = value; },
        addEventListener(type, handler) { (this.handlers[type] ||= []).push(handler); },
        querySelector() { return fakeElement(); },
        getBoundingClientRect: () => ({ left: 0, width: 200 }),
        setPointerCapture() {},
    };
    // 让 classList 真正读写同一个 Set，测试才能断言类开关
    element.classList = {
        toggle: (name, force) => {
            const on = force === undefined ? !element.classes.has(name) : Boolean(force);
            if (on) element.classes.add(name); else element.classes.delete(name);
            return on;
        },
        add: (name) => element.classes.add(name),
        remove: (name) => element.classes.delete(name),
        contains: (name) => element.classes.has(name),
    };
    return Object.assign(element, extra);
}

/** 跑一遍 share.js，返回可断言的句柄。 */
async function bootSharePage({ search = '/s/song-1', shareTitle = 'Ocean Loader', mode = 'once' } = {}) {
    const elements = {
        sharePlay: fakeElement(),
        shareSeek: fakeElement(),
        shareSeekFill: fakeElement(),
        shareClock: fakeElement(),
        shareTime: fakeElement(),
        shareStatus: fakeElement(),
        shareMode: fakeElement(),
        shareModeLabel: fakeElement(),
    };
    elements.sharePlay.querySelector = () => fakeElement();

    const actions = {
        'copy-link': fakeElement(),
        'share-native': fakeElement({ hidden: true }),
        'copy-embed': fakeElement(),
    };

    const copied = [];
    const calls = { play: [], toggle: [], seek: [], initWasm: 0 };

    // 行为对齐 player.js：`_setPlaying` 会回调 onPlaybackStateChange
    class FakePlayer {
        constructor() {
            this.isPlaying = false;
            this.currentTime = 0;
            this.duration = 0;
            this.currentSong = null;
            FakePlayer.last = this;
        }
        async initWasm() { calls.initWasm += 1; }
        async play(song) {
            calls.play.push(song);
            this.currentSong = song;
            this.duration = song.duration || 0;
            this.isPlaying = true;
            this.onPlaybackStateChange?.(true);
        }
        async togglePlay() {
            calls.toggle.push(true);
            this.isPlaying = !this.isPlaying;
            this.onPlaybackStateChange?.(this.isPlaying);
            return this.isPlaying;
        }
        seek(ratio) { calls.seek.push(ratio); }
    }

    const document = {
        readyState: 'complete',
        title: `${shareTitle} · OrzMusic`,
        body: fakeElement({ dataset: {
            shareUrl: 'https://music.example.com' + search,
            embedUrl: 'https://music.example.com/embed/song-1',
            canonicalUrl: 'https://music.example.com/s/song-1',
            mode,
        } }),
        getElementById: (id) => elements[id] || null,
        querySelector: (selector) => {
            const match = selector.match(/^\[data-action="(.+)"\]$/);
            if (match) return actions[match[1]] || null;
            return null;
        },
        addEventListener() {},
    };

    const location = { origin: 'https://music.example.com', pathname: search,
                       href: 'https://music.example.com' + search };
    const navigator = { clipboard: { writeText: async (text) => { copied.push(text); } } };
    const fetch = async () => ({
        ok: true,
        json: async () => ({ id: 'song-1', title: shareTitle, artist: { name: 'Rob Hubbard' }, duration: 100 }),
    });
    const history = { replaced: [], replaceState(_state, _title, url) { this.replaced.push(url); } };

    const factory = new Function(
        'document', 'location', 'navigator', 'fetch', 'OrzAudioPlayer', 'history',
        `${script}`
    );
    factory(document, location, navigator, fetch, FakePlayer, history);
    // boot() 是异步的：让 fetch/await 的微任务跑完
    await new Promise((resolve) => setTimeout(resolve, 0));

    const click = (element, type = 'click', event = {}) => {
        for (const handler of element.handlers[type] || []) handler(event);
    };

    return { elements, actions, copied, calls, click, history, player: FakePlayer.last };
}

test('share page carries Open Graph and player-facing metadata', () => {
    for (const property of ['og:type', 'og:site_name', 'og:title', 'og:description', 'og:url',
                            'og:image', 'og:audio', 'og:audio:type']) {
        assert.match(view, new RegExp(`property="${property}"`), `缺少 ${property}`);
    }
    // og:audio 必须被条件包住：wasmDecode 格式没有可播地址，不能撒谎
    assert.match(view, /#if\(hasPlayableAudio\):[\s\S]*?og:audio[\s\S]*?#endif/);
    assert.match(view, /property="og:type" content="music.song"/);
    assert.match(view, /name="twitter:card" content="summary_large_image"/);
    // X 的 Player Card 文档已下线，写了也不保证渲染，别再引入
    assert.doesNotMatch(view, /twitter:player/);
    // 页面必须加载主播放器内核，不能自带一套解码
    assert.match(view, /src="\/audio\/player\.js/);
    assert.match(view, /src="\/audio\/share\.js/);
    assert.doesNotMatch(view, /orz-decoder-worker\.js/);
});

test('share routes are registered and derive og:audio from play strategy', () => {
    assert.match(controller, /routes\.get\("s", ":id", use: page\)/);
    assert.match(controller, /routes\.get\("embed", ":id", use: embed\)/);
    assert.match(controller, /let hasPlayableAudio = strategy == "directFile" \|\| strategy == "serverDecode"/);
    assert.match(controller, /PUBLIC_BASE_URL/);
});

test('playing the share page starts the track, second tap pauses', async () => {
    const page = await bootSharePage();
    assert.equal(page.calls.initWasm, 1, 'WASM 预热要触发一次');

    page.click(page.elements.sharePlay);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(page.calls.play.length, 1);
    assert.equal(page.calls.play[0].title, 'Ocean Loader');
    assert.equal(page.elements.sharePlay.classes.has('is-playing'), true,
        '播放中要打上 is-playing，靠 CSS 切图标');
    assert.equal(page.elements.sharePlay.attributes['aria-label'], '暂停');

    page.click(page.elements.sharePlay);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(page.calls.toggle.length, 1, '已开始播放后走 togglePlay');
    assert.equal(page.calls.play.length, 1, '不能重复 play 同一首');
    assert.equal(page.elements.sharePlay.classes.has('is-playing'), false, '暂停后要摘掉 is-playing');
});

test('time updates paint the clock, fill and aria value', async () => {
    const page = await bootSharePage();
    assert.equal(page.elements.shareClock.textContent, '0:00', '加载完先显示 0:00');

    page.player.onTimeUpdate(50, 100);
    assert.equal(page.elements.shareClock.textContent, '0:50');
    assert.equal(page.elements.shareSeekFill.style.width, '50%');
    assert.equal(page.elements.shareSeek.attributes['aria-valuenow'], 50);
    assert.match(page.elements.shareTime.textContent, /1:40/, '时长跟着填入');

    // 长曲目：秒数补零
    page.player.onTimeUpdate(65, 754);
    assert.equal(page.elements.shareClock.textContent, '1:05');
});

test('dragging the seek bar seeks by ratio and does not fight the ticker', async () => {
    const page = await bootSharePage();
    page.click(page.elements.sharePlay);
    await new Promise((resolve) => setTimeout(resolve, 0));

    // 按下 → 立刻按指针位置 seek（rect 宽 200，left 0）
    page.click(page.elements.shareSeek, 'pointerdown', { clientX: 150, pointerId: 1 });
    assert.deepEqual(page.calls.seek, [0.75], '拖到 150/200 应 seek 到 0.75');
    assert.equal(page.elements.shareSeekFill.style.width, '75%');

    // 拖动期间 ticker 不能把填充弹回旧位置
    page.player.onTimeUpdate(1, 100);
    assert.equal(page.elements.shareSeekFill.style.width, '75%', '拖动中不接受 tick 覆盖');

    // 抬手后恢复正常
    page.click(page.elements.shareSeek, 'pointerup', {});
    page.player.onTimeUpdate(10, 100);
    assert.equal(page.elements.shareSeekFill.style.width, '10%');
});

test('play/pause icons are switched by a CSS class, not the hidden attribute', async () => {
    const css = await readFile(new URL('../../Resources/Public/audio/share.css', import.meta.url), 'utf8');
    const squashed = css.replace(/\s+/g, ' ');

    // 2026-12-13 实测：`hidden` 写在 SVG <path> 上不生效（UA 样式只作用于 HTML 元素），
    // 三角形和暂停条会叠在一起 —— 这里钉死必须用类切换。
    assert.match(squashed, /\.share-play \.share-icon-pause \{ display: none; \}/);
    assert.match(squashed, /\.share-play\.is-playing \.share-icon-play \{ display: none; \}/);
    assert.match(squashed, /\.share-play\.is-playing \.share-icon-pause \{ display: block; \}/);

    const glyph = view.match(/<button[^>]*class="share-play"[\s\S]*?<\/button>/);
    assert.ok(glyph, 'play 按钮必须存在');
    assert.match(glyph[0], /class="share-icon-play"/);
    assert.match(glyph[0], /class="share-icon-pause"/);
    assert.doesNotMatch(glyph[0], /<path[^>]*\shidden/, 'hidden 属性对 SVG path 无效，别再写回去');

    // 脚本侧也不能再直接操作图标元素
    assert.doesNotMatch(script, /playIcon|pauseIcon/);
    assert.match(script, /playButton\.classList\.toggle\('is-playing'/);
});

test('share actions copy the canonical link and the embed snippet', async () => {
    const page = await bootSharePage();
    page.click(page.actions['copy-link']);
    page.click(page.actions['copy-embed']);
    await new Promise((resolve) => setTimeout(resolve, 0));

    // 单次播放是默认值：分享出去的地址保持干净，不带参数
    assert.equal(page.copied[0], 'https://music.example.com/s/song-1');
    assert.match(page.copied[1], /<iframe src="https:\/\/music\.example\.com\/embed\/song-1"/);
    assert.equal(page.elements.shareStatus.textContent, '嵌入代码已复制');
});

test('mode toggle switches to loop and carries the mode into links', async () => {
    const page = await bootSharePage();
    assert.equal(page.elements.shareModeLabel.textContent, '单次播放');
    assert.equal(page.elements.shareMode.attributes['aria-pressed'], 'false');

    page.click(page.elements.shareMode);
    assert.equal(page.elements.shareModeLabel.textContent, '单曲循环');
    assert.equal(page.elements.shareMode.attributes['aria-pressed'], 'true');
    assert.equal(page.history.replaced.at(-1), 'https://music.example.com/s/song-1?mode=loop');

    page.click(page.actions['copy-link']);
    page.click(page.actions['copy-embed']);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(page.copied.at(-2), 'https://music.example.com/s/song-1?mode=loop');
    assert.match(page.copied.at(-1), /\/embed\/song-1\?mode=loop/);

    // 再切回来要能恢复干净链接
    page.click(page.elements.shareMode);
    assert.equal(page.elements.shareModeLabel.textContent, '单次播放');
    page.click(page.actions['copy-link']);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(page.copied.at(-1), 'https://music.example.com/s/song-1');
});

test('a link shared with ?mode=loop starts in loop mode', async () => {
    const page = await bootSharePage({ mode: 'loop' });
    assert.equal(page.elements.shareModeLabel.textContent, '单曲循环');
    assert.equal(page.elements.shareMode.attributes['aria-pressed'], 'true');
    page.click(page.actions['copy-embed']);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.match(page.copied.at(-1), /\/embed\/song-1\?mode=loop/);
});

test('loop mode replays on end, once mode stops', async () => {
    const looped = await bootSharePage({ mode: 'loop' });
    looped.click(looped.elements.sharePlay);
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(looped.calls.play.length, 1);

    looped.player.onEnded();
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(looped.calls.play.length, 2, '循环模式下播完要自动重播同一首');
    assert.equal(looped.calls.play[1].id, 'song-1');

    const once = await bootSharePage({ mode: 'once' });
    once.click(once.elements.sharePlay);
    await new Promise((resolve) => setTimeout(resolve, 0));
    once.player.onEnded();
    await new Promise((resolve) => setTimeout(resolve, 0));
    assert.equal(once.calls.play.length, 1, '单次模式下播完不再自动播');
    assert.equal(once.elements.sharePlay.classes.has('is-playing'), false);
});

test('actions sit in the header in a fixed order, and no embed code is shown', () => {
    // 页面只给听众看：嵌入代码不再展示，点「复制嵌入代码」直接进剪贴板。
    assert.doesNotMatch(view, /<details/, '不要再把 iframe 代码摊在页面上');
    assert.doesNotMatch(view, /shareEmbedSnippet/, '容器元素已删除');

    const head = view.match(/<div class="share-head">([\s\S]*?)<div class="share-track">/);
    assert.ok(head, '.share-head 必须包含品牌与动作区');
    assert.match(head[1], /class="share-brand"/);
    assert.match(head[1], /class="share-actions"/);

    const order = [...head[1].matchAll(/data-action="([a-z-]+)"/g)].map((m) => m[1]);
    assert.deepEqual(order, ['copy-link', 'copy-embed', 'share-native'],
        '按钮顺序：复制链接 → 复制嵌入代码 → 分享…');

    // 图标按钮不能只剩一个没有文字说明的方块
    for (const action of ['copy-link', 'copy-embed', 'share-native']) {
        const button = head[1].match(new RegExp(`<button[^>]*data-action="${action}"[\\s\\S]*?</button>`));
        assert.ok(button, `${action} 按钮缺失`);
        assert.match(button[0], /aria-label="/, `${action} 需要 aria-label`);
        assert.match(button[0], /<svg/, `${action} 要用内联 SVG 图标`);
    }
});

test('footer and status share one row, and embed mode fits 360×120', async () => {
    const css = await readFile(new URL('../../Resources/Public/audio/share.css', import.meta.url), 'utf8');
    const flat = css.replace(/\s+/g, ' ');

    // 状态行并入署名行：复制/报错时不顶动布局，也不在中间留空洞
    const bottom = view.match(/<div class="share-bottom">([\s\S]*?)<\/div>/);
    assert.ok(bottom, '.share-bottom 必须存在');
    assert.match(bottom[1], /class="share-foot"/);
    assert.match(bottom[1], /id="shareStatus"/);
    assert.match(flat, /\.share-bottom \{ display: flex; align-items: baseline; justify-content: space-between/);
    assert.match(flat, /\.share-status \{ margin: 0; min-height: 0; text-align: right/);

    // 嵌入版必须真的放得下：grid 的 place-items:center 会让卡片按 max-content 撑宽，
    // 实测 360 的 iframe 里卡片会变成 405，所以这里钉住 display:block 与紧凑尺寸。
    assert.match(flat, /\.is-embed \{ display: block; padding: 0; \}/);
    assert.match(flat, /\.is-embed \.share-card \{[^}]*padding: 10px 12px/);
    assert.match(flat, /\.is-embed \.share-play \{ width: 30px; height: 30px/);
    assert.match(flat, /\.is-embed \.share-bottom \{ display: none; \}/);
});

test('there is no platform-specific share button — copy link covers every platform', () => {
    // 2026-12-13：删掉了「分享到 X」。没有平台支持站内播放，专用按钮只省一次粘贴，
    // 却暗示了一个我们做不到的能力；复制链接 + 系统分享已经覆盖全部场景。
    assert.doesNotMatch(view, /share-x/);
    assert.doesNotMatch(script, /x\.com\/intent/);
    assert.match(view, /data-action="copy-link"/);
    assert.match(view, /data-action="copy-embed"/);
    assert.match(view, /data-action="share-native"/);
});

test('a missing song id fails loudly instead of silently', async () => {
    const page = await bootSharePage({ search: '/', shareTitle: 'placeholder' });
    assert.equal(page.calls.play.length, 0, '没有 id 不应尝试播放');
    assert.match(page.elements.shareStatus.textContent, /曲目 ID|加载失败/);
});
