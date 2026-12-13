import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 播放模式（顺序 / 列表循环 / 单曲循环 / 随机）。
 *
 * 背景：以前 `player.onEnded` 无条件调 `next()`，而且 `next()` 在列表末尾什么都不做 ——
 * 也就是「播到最后一首就停，要再点一次」。现在由模式决定播完之后去哪，
 * 手动「下一首」和播完自动切歌是两套规则（单曲循环下手动下一首仍要前进）。
 */

const app = await readFile(new URL('../../Resources/Public/audio/app.js', import.meta.url), 'utf8');
const view = await readFile(new URL('../../Resources/Views/player.leaf', import.meta.url), 'utf8');
const css = await readFile(new URL('../../Resources/Public/audio/app.css', import.meta.url), 'utf8');

const SONGS = [{ id: 'a' }, { id: 'b' }, { id: 'c' }];

function makeStore() {
    const data = new Map();
    return {
        getItem: (key) => (data.has(key) ? data.get(key) : null),
        setItem: (key, value) => data.set(key, String(value)),
        _data: data,
    };
}

/** 起一个播放器状态机，`playSong` 换成记录器，避免真的取音频。 */
function makeState({ mode = 'sequential', songs = SONGS, currentId = 'b', localStorage = makeStore() } = {}) {
    const factory = new Function(
        'globalThis', 'document', 'window', 'module', 'localStorage',
        `${app}\nreturn globalThis.playerApp;`
    );
    const state = factory({}, { addEventListener() {} }, { addEventListener() {} }, undefined, localStorage)();

    const played = [];
    state.songs = songs;
    state.queue = [];
    state.currentSong = songs.find((song) => song.id === currentId) || null;
    state.duration = 100;
    state.currentTime = 50;
    state.isPlaying = true;
    state.playMode = mode;
    state.playSong = (song) => { played.push(song.id); state.currentSong = song; };
    state.notify = () => {};
    return { state, played, localStorage };
}

test('play mode control exists in the dock and is styled', () => {
    assert.match(view, /class="play-mode-btn"/);
    assert.match(view, /@click="cyclePlayMode"/);
    // 纯图标：四个形态各自 x-show，文字只进 title/aria-label，不再占常驻空间
    for (const mode of ['sequential', 'repeatAll', 'repeatOne', 'shuffle']) {
        assert.match(view, new RegExp(`x-show="playMode==='${mode}'"`), `缺少 ${mode} 图标`);
    }
    assert.match(view, /:aria-label="`播放模式：\$\{playModeLabel\}，点击切换`"/);
    assert.match(view, /:title="`\$\{playModeLabel\} · \$\{playModeHint\}（点击切换）`"/);
        // 分享与模式共用同一套「28px 图标按钮」样式（选择器是并列的）
    const rule = css.match(/\.transport \.play-mode-btn,\.transport \.share-link-btn\{[^}]*\}/);
    assert.ok(rule, '.transport .play-mode-btn / .share-link-btn 必须有样式');
    assert.match(rule[0], /display:inline-flex/);
    assert.match(rule[0], /width:28px/, '图标按钮要小，不能带文字块宽度');
    assert.match(rule[0], /background:transparent/, '默认不画底色，只有非默认模式才高亮');
    // 不能放进 .volume-control：那块在 ≤1000px 会 display:none，模式按钮会跟着消失
    const volume = view.match(/<div class="volume-control">[\s\S]*?<\/div>\s*<\/div>/);
    assert.ok(volume, 'volume-control 必须存在');
    assert.doesNotMatch(volume[0], /play-mode-btn/, '模式按钮不能在 volume-control 里');
    // 非默认模式才高亮：顺序播放是默认值，不该跳出来抢注意力
    assert.match(view, /:class="\{'is-active':playModePrimary\}"/);
});

test('sequential stops after the last song instead of doing nothing silently', () => {
    const last = makeState({ mode: 'sequential', currentId: 'c' });
    last.state.handleEnded();
    assert.deepEqual(last.played, [], '最后一首播完不应切歌');
    assert.equal(last.state.isPlaying, false);
    assert.equal(last.state.progressPercent, 100);

    const middle = makeState({ mode: 'sequential', currentId: 'b' });
    middle.state.handleEnded();
    assert.deepEqual(middle.played, ['c'], '中间曲目播完顺序前进');
});

test('repeatAll wraps from the last song to the first', () => {
    const { state, played } = makeState({ mode: 'repeatAll', currentId: 'c' });
    assert.equal(state.canNext, true, '列表循环下最后一首也要允许下一首');
    state.handleEnded();
    assert.deepEqual(played, ['a'], '播完最后一首回到第一首');

    const mid = makeState({ mode: 'repeatAll', currentId: 'a' });
    mid.state.prev();
    assert.deepEqual(mid.played, ['c'], '第一首的上一首要绕到最后一首');
});

test('repeatOne re-plays the same song on end but manual next still advances', () => {
    const auto = makeState({ mode: 'repeatOne', currentId: 'b' });
    auto.state.handleEnded();
    assert.deepEqual(auto.played, ['b'], '播完重复当前曲目');

    const manual = makeState({ mode: 'repeatOne', currentId: 'b' });
    manual.state.next();
    assert.deepEqual(manual.played, ['c'], '手动下一首在单曲循环下也要前进');
});

test('shuffle never picks the current song when there is a choice', () => {
    const { state, played } = makeState({ mode: 'shuffle', currentId: 'b' });
    for (let i = 0; i < 12; i += 1) {
        const before = state.currentSong.id;
        state.playMode = 'shuffle';
        state.currentSong = SONGS[1];
        const index = state.randomIndex();
        assert.notEqual(index, 1, `随机不应连续重复同一首（第 ${i + 1} 次）`);
        assert.ok(index >= 0 && index < SONGS.length);
        void before;
    }
    state.handleEnded();
    assert.equal(played.length, 1);
    assert.notEqual(played[0], 'b', '播完后随机切到别的曲目');

    // 只有一首时只能原地循环，不能死循环
    const single = makeState({ mode: 'shuffle', songs: [{ id: 'only' }], currentId: 'only' });
    assert.equal(single.state.randomIndex(), 0);
});

test('mode choice persists and falls back to sequential on bad input', () => {
    const localStorage = makeStore();
    const { state } = makeState({ localStorage });
    assert.equal(state.playMode, 'sequential', '默认保持原来的顺序播放');

    state.setPlayMode('repeatAll');
    assert.equal(localStorage.getItem('orz.playMode'), 'repeatAll');
    assert.equal(state.readPlayMode(), 'repeatAll');

    localStorage.setItem('orz.playMode', 'bogus');
    assert.equal(state.readPlayMode(), 'sequential', '无法识别的模式回落到顺序播放');

    state.setPlayMode('nope');
    assert.equal(state.playMode, 'repeatAll', '未知模式不应被写入');
});

test('cycling walks sequential → repeatAll → repeatOne → shuffle → sequential', () => {
    const { state } = makeState();
    const seen = [];
    for (let i = 0; i < 5; i += 1) {
        seen.push(state.playMode);
        state.cyclePlayMode();
    }
    assert.deepEqual(seen, ['sequential', 'repeatAll', 'repeatOne', 'shuffle', 'sequential']);
    // 循环 5 次后落在第 2 个模式（列表循环）
    assert.equal(state.playMode, 'repeatAll');
    assert.equal(state.playModeLabel, '列表循环');
    assert.match(state.playModeHint, /第一首/);
});

test('share and mode live in a secondary cluster so the controls stay centered', () => {
    // 主控制组（上一首/播放/下一首）必须保持视觉居中：时间 + 分享 + 模式
    // 三者作为 .transport-meta 绝对定位在右侧，而不是挤在按钮中间。
    const meta = view.match(/<div class="transport-meta">([\s\S]*?)<\/div>/);
    assert.ok(meta, '.transport-meta 必须存在');
    assert.match(meta[1], /dock-time/);
    assert.match(meta[1], /share-link-btn/);
    assert.match(meta[1], /play-mode-btn/);

    const transport = view.match(/<div class="transport">([\s\S]*?)<div class="transport-meta">/);
    assert.ok(transport);
    assert.doesNotMatch(transport[1], /dock-time|share-link-btn|play-mode-btn/,
        '主控制组里不能混入次级控件');

    const cssFlat = css.replace(/\s+/g, ' ');
    assert.match(cssFlat, /\.transport\{position:relative;display:flex;justify-content:center/);
    assert.match(cssFlat, /\.transport-meta\{position:absolute;right:0;top:50%;transform:translateY\(-50%\)/);
    // 窄屏必须回到文档流，否则绝对定位会压到播放按钮上
    assert.match(cssFlat, /\.transport-meta\{position:static;transform:none;margin-left:auto/);
});

test('responsive dock rules stay inside their breakpoints', () => {
    // 2026-12-13 踩过的坑：把 .dock-grid 的断点规则追加到文件末尾的另一个
    // @media(max-width:1000px) 里，结果覆盖了 840 的单列规则，宽屏正常、窄屏溢出。
    const flat = css.replace(/\s+/g, ' ');
    assert.match(flat, /\.dock-grid\{grid-template-columns:minmax\(0,1fr\);grid-template-rows:52px 50px/,
        '≤840 必须是单列，且用 minmax(0,1fr) 避免被内容撑宽');
    assert.match(flat, /\.dock-grid\{grid-template-columns:minmax\(0,1fr\) minmax\(320px,1\.4fr\) minmax\(0,1fr\)/,
        '≤1000 收起音量列后要用等宽空列，中间列才在窗口正中');
});

test('sharing carries the single-loop mode into the link', async () => {
    const factory = new Function(
        'globalThis', 'document', 'window', 'module', 'localStorage', 'navigator', 'location',
        `${app}\nreturn globalThis.playerApp;`
    );
    const copied = [];
    const state = factory({}, { addEventListener() {} }, { addEventListener() {} }, undefined, makeStore(),
        { clipboard: { writeText: async (text) => { copied.push(text); } } },
        { origin: 'https://music.example.com' })();
    state.notify = () => {};
    state.currentSong = { id: 'abc' };

    state.playMode = 'repeatOne';
    await state.copyShareLink();
    assert.equal(copied.at(-1), 'https://music.example.com/s/abc?mode=loop');

    for (const mode of ['sequential', 'repeatAll', 'shuffle']) {
        state.playMode = mode;
        await state.copyShareLink();
        assert.equal(copied.at(-1), 'https://music.example.com/s/abc',
            `${mode} 分享出去按「播完停止」，链接不带参数`);
    }
});

test('ended playback on a single-song list does not stall the UI', () => {
    const { state, played } = makeState({ mode: 'repeatOne', songs: [{ id: 'only' }], currentId: 'only' });
    state.handleEnded();
    assert.deepEqual(played, ['only']);

    const stopped = makeState({ mode: 'sequential', songs: [{ id: 'only' }], currentId: 'only' });
    stopped.state.handleEnded();
    assert.deepEqual(stopped.played, []);
    assert.equal(stopped.state.isPlaying, false, '单曲 + 顺序播完要显式停住');
});
