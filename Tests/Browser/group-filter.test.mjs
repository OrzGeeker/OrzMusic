import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 侧栏「分组筛选」（2026-12-02）。
 *
 * 之前 Web 的分组标题只是 `<h2>` 文本，点它没有任何反应 —— 只有具体格式可筛。
 * 现在分组标题是按钮，点它发 `?group=modules|retro|synth|standard`，
 * 并且与 `?format=` 互斥（格式优先），与服务端和 Apple/Android 端同一套语义。
 *
 * 这里既钉住 DOM 绑定（防止退回纯文本），也钉住运行时行为（点击到底发了什么请求）。
 */

const view = await readFile(new URL('../../Resources/Views/player.leaf', import.meta.url), 'utf8');
const source = await readFile(new URL('../../Resources/Public/audio/app.js', import.meta.url), 'utf8');

// ── 静态：模板里分组标题必须是可点按钮 ──────────────────────────────────────
test('group headings are buttons bound to selectGroup', () => {
    const head = view.match(/<button[^>]*class="format-group-head"[\s\S]*?<\/button>/);
    assert.ok(head, '分组标题必须是 button.format-group-head');
    assert.match(head[0], /@click="selectGroup\(group\.id\)"/);
    assert.match(head[0], /:aria-pressed="groupFilter===group\.id && !formatFilter"/);
});

test('group heading shows the group track count', () => {
    const head = view.match(/<button[^>]*class="format-group-head"[\s\S]*?<\/button>/);
    assert.match(head[0], /x-text="group\.count"/);
});

test('selectFormat clears the group filter', () => {
    assert.match(source, /async selectFormat\(format\)\{this\.formatFilter=format;this\.groupFilter=''/);
});

// ── 运行时：点击后实际发出的请求 ────────────────────────────────────────────
// app.js 末尾把 playerApp 挂到 globalThis，所以可以在 node 里直接跑：
// 只 stub 网络与最小 DOM，其余逻辑是真实代码。
const requests = [];
globalThis.window = globalThis;
globalThis.document = {
    querySelector: () => null,
    querySelectorAll: () => [],
    addEventListener: () => {},
    documentElement: { style: {} },
};
globalThis.localStorage = { getItem: () => null, setItem: () => {} };
globalThis.fetch = async (url) => {
    requests.push(String(url));
    return {
        ok: true,
        json: async () => ({
            items: [],
            metadata: { page: 1, per: 50, total: 0 },
            total: 0,
            formats: [],
        }),
    };
};

await import(new URL('../../Resources/Public/audio/app.js', import.meta.url).href);
const ui = globalThis.playerApp();

const lastRequest = () => requests[requests.length - 1] ?? '';

test('selecting a group requests the group filter', async () => {
    await ui.selectGroup('retro');
    assert.match(lastRequest(), /\/api\/songs\?/, 'should hit the songs endpoint');
    assert.match(lastRequest(), /group=retro/);
    assert.doesNotMatch(lastRequest(), /format=/, 'group must not come with a format');
    assert.equal(ui.activeFormatLabel, '复古主机');
});

test('selecting a format switches to the format filter', async () => {
    await ui.selectFormat('xm');
    assert.match(lastRequest(), /format=xm/);
    assert.doesNotMatch(lastRequest(), /group=/, 'format must not come with a group');
    assert.equal(ui.groupFilter, '');
});

test('clicking the same group again clears the filter', async () => {
    await ui.selectGroup('retro');
    assert.match(lastRequest(), /group=retro/);
    await ui.selectGroup('retro');
    assert.doesNotMatch(lastRequest(), /group=|format=/, 'toggling off must send no filter');
    assert.equal(ui.activeFormatLabel, '全部曲目');
});

test('resetFilters clears both filters', async () => {
    await ui.selectGroup('synth');
    ui.searchQuery = '';
    await ui.resetFilters();
    assert.equal(ui.formatFilter, '');
    assert.equal(ui.groupFilter, '');
    assert.doesNotMatch(lastRequest(), /group=|format=/);
});

test('search keeps the active group filter', async () => {
    await ui.selectGroup('modules');
    ui.searchQuery = 'track';
    await ui.search();
    assert.match(lastRequest(), /\/api\/songs\/search\?/);
    assert.match(lastRequest(), /q=track/);
    assert.match(lastRequest(), /group=modules/);
    ui.searchQuery = '';
});
