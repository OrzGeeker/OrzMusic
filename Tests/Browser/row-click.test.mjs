import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 列表行单击即播放（2026-12-03 反馈）。
 *
 * 以前是「单击选中 + 双击播放」：网页上没有可见提示，首次使用的人不会想到要双击；
 * Android / Apple 都是点一下就开始，三端行为不一致。
 */
const view = await readFile(new URL('../../Resources/Views/player.leaf', import.meta.url), 'utf8');
const source = await readFile(new URL('../../Resources/Public/audio/app.js', import.meta.url), 'utf8');

test('song row plays on a single click', () => {
    const row = view.match(/<div class="song-row"[^>]*>/);
    assert.ok(row, 'song-row 必须存在');
    assert.match(row[0], /@click="rowAction\(song\)"/);
});

test('tapping the current row toggles playback', () => {
    const app = source;
    assert.match(app, /async rowAction\(song\)\{/);
    assert.match(app, /if\(this\.currentSong\?\.id===song\.id\)\{await this\.togglePlay\(\);return\}/);
});

test('row state slot renders five bars for playing and paused', () => {
    const slot = view.match(/<span class="row-play-state"[\s\S]*?<\/span>/);
    assert.ok(slot, 'row-play-state 必须存在');
    assert.equal((slot[0].match(/<i><\/i>/g) || []).length, 5);
    assert.match(slot[0], /'is-playing':/);
    assert.match(slot[0], /'is-paused':/);
});

test('song row no longer requires a double click', () => {
    assert.doesNotMatch(view, /@dblclick="playSong/);
});
