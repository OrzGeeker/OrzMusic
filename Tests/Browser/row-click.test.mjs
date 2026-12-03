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

test('song row plays on a single click', () => {
    const row = view.match(/<div class="song-row"[^>]*>/);
    assert.ok(row, 'song-row 必须存在');
    assert.match(row[0], /@click="playSong\(song\);/);
});

test('song row no longer requires a double click', () => {
    assert.doesNotMatch(view, /@dblclick="playSong/);
});
