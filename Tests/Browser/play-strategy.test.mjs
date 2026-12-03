import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * `playStrategy` 的语义（W-1，2026-12-03）。
 *
 * 服务端返回的 `serverDecode` 只是「我可以转码」的**能力提示**，不是命令：
 * 本机 WASM 能解就本地解（保 subsong / 样本级 seek，也省服务端 CPU 与 WAV 缓存）；
 * 本地试过失败才回落服务端流，并在本次会话里记住，避免每次切歌都先失败一次。
 *
 * 背景：`sc68` 以前被标成 serverDecode，理由是「68K 模拟在 WASM 里极慢」。实测
 * （`Docs/backlog/streaming-roadmap.md` 的 W-1）WASM 侧是「open 时一次性解码、
 * 之后近乎零成本」，open 100–230ms —— 那个理由已经过期。
 */
const source = await readFile(new URL('../../Resources/Public/audio/player.js', import.meta.url), 'utf8');

test('serverDecode tries the local WASM decoder first', () => {
    const branch = source.match(/case 'serverDecode':([\s\S]*?)case 'wasmDecode':/);
    assert.ok(branch, 'serverDecode 分支必须存在');
    assert.match(branch[1], /_wasmCanDecode\(song\.fileFormat\)/, '要先判断本地能不能解');
    assert.match(branch[1], /await this\._playWasm\(song\.rawUrl \|\| song\.streamUrl/, '能解就走本地 WASM，且必须用 rawUrl（streamUrl 是服务端 WAV）');
    assert.match(branch[1], /await this\._playDirect\(/, '本地失败/不能解才回落服务端流');
});

test('a format that failed locally is remembered for the session', () => {
    assert.match(source, /_markWasmUnusable\(song\.fileFormat\)/);
    assert.match(source, /_markWasmUnusable\(format\) \{[\s\S]*?_wasmUnusable\.add\(fmt\)/);
});

test('wasm capability comes from the shipped manifest, not a guess', () => {
    const checker = source.match(/_wasmCanDecode\(format\) \{([\s\S]*?)\n    \}/);
    assert.ok(checker, '_wasmCanDecode 必须存在');
    assert.match(checker[1], /ORZ_DECODER_FORMATS/, '以随包发布的 SDK 清单为准');
    assert.match(checker[1], /_wasmUnusable\.has\(fmt\)/, '会话内失败过的格式要跳过');
    // 清单缺失时必须保守（不猜），否则老缓存页面会白等一次 WASM 失败。
    assert.match(checker[1], /return false;/);
});

test('WASM manifest ships sc68 so the local-first path can serve it', async () => {
    const manifest = await readFile(
        new URL('../../Resources/Public/audio/decoder-manifest.generated.js', import.meta.url),
        'utf8'
    );
    assert.match(manifest, /"id":"sc68"/, 'sc68 必须在 WASM 格式清单里');
});
