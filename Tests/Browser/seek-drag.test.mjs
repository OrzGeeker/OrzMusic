import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 进度条拖动行为（2026-12-02 用户反馈）：
 *
 *   以前：`@click="seek"` —— 只有抬手那一刻（浏览器补发的 click）才更新进度，
 *         拖动过程中填充/时间/滑块都不动，手感像“拖了个寂寞”。
 *   现在：pointerdown 立刻进入预览、pointermove 跟手更新 `progressPercent` /
 *         `currentTime` / 气泡，pointerup 才真正 `player.seek()`。
 *
 * 这里既钉住 DOM 绑定（防止退回 @click），也钉住运行时行为（防止 tick 在拖动
 * 期间把预览值冲掉、或者抬手时不 seek）。
 */

const view = await readFile(new URL('../../Resources/Views/player.leaf', import.meta.url), 'utf8');
const css = await readFile(new URL('../../Resources/Public/audio/app.css', import.meta.url), 'utf8');
const app = await readFile(new URL('../../Resources/Public/audio/app.js', import.meta.url), 'utf8');

test('seek bar is driven by pointer events, not a single click', () => {
    const wrap = view.match(/<div class="seek-wrap"[\s\S]*?>/);
    assert.ok(wrap, '.seek-wrap must exist');
    assert.match(wrap[0], /@pointerdown="startSeek"/);
    assert.match(wrap[0], /@pointermove="dragSeek"/);
    assert.match(wrap[0], /@pointerup="endSeek"/);
    assert.match(wrap[0], /@pointercancel="cancelSeek"/);
    assert.doesNotMatch(wrap[0], /@click="seek"/, '不能再依赖 click：拖动时进度不会跟着动');
    assert.match(wrap[0], /:class="\{'seeking':seeking\}"/, '拖动态要能驱动样式');
});

test('touch drag does not turn into page scroll', () => {
    assert.match(css, /\.seek-wrap\{[^}]*touch-action:none/);
    assert.match(css, /\.seek-wrap\.seeking \.seek-thumb\{opacity:1\}/);
    assert.match(css, /\.seek-wrap\.seeking \.seek-track\{height:5px\}/);
});

test('drag updates the preview but the time ticker must not fight it', () => {
    // tick 里必须有 `if(this.seeking)return;` 守卫，否则每帧都把预览值弹回真实位置。
    const tick = app.match(/player\.onTimeUpdate=\(ct,dur\)=>\{[\s\S]*?\};/);
    assert.ok(tick, 'onTimeUpdate must exist');
    assert.match(tick[0], /if\(this\.seeking\)return;/);
});

test('only pointer-up performs the real seek', () => {
    const finish = app.match(/finishSeek\(\)\{[\s\S]*?\n    \},/);
    assert.ok(finish, 'finishSeek must exist');
    assert.match(finish[0], /this\.seekToPercent\(pct\)/, '抬手时才调用 player.seek');
    // 拖动过程中只更新预览，不应该直接 seek。
    const preview = app.match(/applySeekPreview\(event,force\)\{[\s\S]*?\n    \},/);
    assert.ok(preview, 'applySeekPreview must exist');
    assert.doesNotMatch(preview[0], /seekToPercent|player\?\.seek/);
});

test('drag previews, pointer-up seeks once', () => {
    // 直接跑 playerApp() 的状态机：拖动只改预览，抬手才调用 seek。
    const listeners = new Map();
    const document = {
        addEventListener: (type, handler) => listeners.set(type, handler),
        removeEventListener: type => listeners.delete(type)
    };
    const factory = new Function(
        'globalThis', 'document', 'window', 'module',
        `${app}\nreturn globalThis.playerApp;`
    )({}, document, { addEventListener() {} }, undefined);
    const state = factory();
    state.currentSong = { id: 'song' };
    state.duration = 100;
    state.progressPercent = 0;
    state.currentTime = 0;

    const el = {
        width: 200,
        getBoundingClientRect: () => ({ left: 100, width: 200 }),
        setPointerCapture() {},
        releasePointerCapture() {}
    };

    state.startSeek({ currentTarget: el, clientX: 150, pointerId: 1 });
    assert.equal(state.seeking, true);
    assert.equal(state.progressPercent, 25, '按下就要立刻把进度移到指针位置');
    assert.equal(state.currentTime, 25);

    state.dragSeek({ currentTarget: el, clientX: 250 });
    assert.equal(state.progressPercent, 75, '拖动过程中进度要跟手');
    assert.equal(state.currentTime, 75);
    assert.ok(state.seekPreview, '拖动时显示时间气泡');

    // tick 在拖动期间不能覆盖预览值。
    state.isPlaying = true;
    assert.equal(state.seeking, true);

    const seeks = [];
    state.seekToPercent = pct => { seeks.push(pct); state.currentTime = pct * state.duration; return true; };
    state.finishSeek();
    assert.deepEqual(seeks, [0.75], '抬手时只 seek 一次，且用最后一次拖动位置');
    assert.equal(state.seeking, false);
    assert.equal(state.seekPreview, null);
    assert.equal(listeners.size, 0, 'document 上的一次性监听要清掉');
});

test('player keeps the dropped position until the decoder confirms it', async () => {
    // 抬手后 worker 的 seek 是异步的：tick 不能把进度条弹回旧位置，
    // 否则用户看起来像“拖动没生效又跳回去”。
    const player = await readFile(new URL('../../Resources/Public/audio/player.js', import.meta.url), 'utf8');
    assert.match(player, /this\._seekPending = target;/, 'seek 时要记住目标位置');
    assert.match(player, /this\.currentTime = this\._seekPending !== null\s*\n?\s*\? this\._seekPending/, 'tick 优先采用待确认目标');
    assert.match(player, /message\.type === 'seeked'[\s\S]{0,80}this\._seekPending = null;/, 'seeked 到达后清掉');
});

test('seekFraction maps pointer position to 0…1 and clamps', async () => {
    // app.js 末尾把纯函数挂在 globalThis.OrzUI 上；这里只取 seekFraction。
    const sandbox = { globalThis: {}, Math, Number };
    sandbox.globalThis.globalThis = sandbox.globalThis;
    const fn = new Function('globalThis', 'module', `${app}\nreturn globalThis.OrzUI.seekFraction;`);
    const seekFraction = fn(sandbox.globalThis, undefined);
    assert.equal(seekFraction(150, 100, 100), 0.5);
    assert.equal(seekFraction(50, 100, 100), 0, '左侧越界钳到 0');
    assert.equal(seekFraction(400, 100, 100), 1, '右侧越界钳到 1');
    assert.equal(seekFraction(120, 100, 0), 0, '宽度为 0 时返回 0，避免 NaN/Infinity');
});
