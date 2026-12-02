import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

/**
 * 端到端守 `orz-decoder-worker.js` 的 seek。
 *
 * 2026-12-02 的生产故障：worker 直接调 `wasm._orz_decoder_seek(decoder, position)`，
 * 而 ABI 1.1 的这个参数是 **uint64**；Emscripten（WASM_BIGINT）只接受 BigInt，
 * 传 Number 会抛 `Cannot convert 50000 to a BigInt`。worker 的 try/catch 把异常
 * 转成 `error` 消息，ring 停在空缓冲 —— 用户看到的就是「拖一下进度条后没声音」。
 *
 * 这里把真实的 worker 脚本装进 VM（shim `self` / `importScripts`），主线程照抄
 * `orz-audio-worklet.js` 的 ring 消费逻辑，断言 seek 之后
 *  - 收到 `seeked`
 *  - 没有 `error`
 *  - 继续有非静音 PCM
 *
 * 覆盖两条腿：
 *  - `mod`：解码器原生 seek（`orz_decoder_seek` 返回 OK）；
 *  - `sid`：不支持 seek，worker 会重建解码器并渲染丢弃（fallback 分支）。
 */
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const require = createRequire(import.meta.url);
const workerSource = fs.readFileSync(path.join(root, 'Resources/Public/audio/orz-decoder-worker.js'), 'utf8');

const fixtures = {
    mod: 'keygenmusic/KEYGENMUSiC MusicPack/MP2K/MP2K - UltraEdit11.x crk.mod',
    sid: 'keygenmusic/KEYGENMUSiC MusicPack/RU-BOARD/RU-BOARD - AOMEI Backupper Professinal 2.0 crk.sid',
    // nsf 走 SDK 的 `ORZ_CAP_SEEK_FAST_FORWARD`（C 层重建 + 渲染丢弃），
    // 和 mod 的原生 seek、sid 的 JS 兜底一起覆盖三条路。
    nsf: 'keygenmusic/KEYGENMUSiC MusicPack/RU-BOARD/Ru-Board - ACDSee Ultimate crk.nsf'
};

const modules = new Map();
function wasmFactory(bundle) {
    if (!modules.has(bundle)) {
        const create = require(path.join(root, `Resources/Public/audio/orz_audio${bundle === 'builtin' ? '_builtin' : ''}.js`));
        const binary = fs.readFileSync(path.join(root, `Resources/Public/audio/orz_audio${bundle === 'builtin' ? '_builtin' : ''}.wasm`));
        modules.set(bundle, { create, binary });
    }
    return modules.get(bundle);
}

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

/** 起一个“服务端 + AudioWorklet”的最小环境，返回驱动手柄。 */
function createStream(fixture, { generation = 1, seekMs = 40_000 } = {}) {
    const messages = [];
    const sandbox = {
        performance, console, setTimeout, clearTimeout, queueMicrotask,
        Atomics, SharedArrayBuffer, Int32Array, Uint32Array, Float32Array, Uint8Array,
        Math, Number, Error, Promise
    };
    sandbox.globalThis = sandbox;
    sandbox.self = { postMessage: message => messages.push(message) };
    sandbox.importScripts = () => {
        // worker 里的 `OrzAudioKit({ locateFile })` 直接用本地 WASM 文件。
        const bundle = fixture.endsWith('.sid') || fixture.endsWith('.d00') ? 'full' : 'full';
        const { create, binary } = wasmFactory(bundle);
        sandbox.OrzAudioKit = options => create({ ...options, wasmBinary: binary });
    };
    vm.createContext(sandbox);
    vm.runInContext(workerSource, sandbox, { filename: 'orz-decoder-worker.js' });

    const channels = 2;
    const capacityFrames = Math.ceil(44100 * 0.5) + 1;
    const controlBuffer = new SharedArrayBuffer(Int32Array.BYTES_PER_ELEMENT * 8);
    const sampleBuffer = new SharedArrayBuffer(Float32Array.BYTES_PER_ELEMENT * capacityFrames * channels);
    const control = new Int32Array(controlBuffer);
    const samples = new Float32Array(sampleBuffer);
    Atomics.store(control, 3, generation);

    const file = path.join(root, fixture);
    const data = fs.readFileSync(file);
    const format = path.extname(file).slice(1).toLowerCase();
    const copied = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
    sandbox.self.onmessage({
        data: {
            type: 'decode', generation, format, subsong: 0, moduleJs: '/audio/orz_audio.js',
            data: copied, control: controlBuffer, samples: sampleBuffer,
            capacityFrames, channels, startFrames: Math.ceil(44100 * 0.15)
        }
    });

    // ── AudioWorklet 消费者（照抄 orz-audio-worklet.js 的 process()）──
    let phase = 0;
    const quantum = new Float32Array(128);
    function consume() {
        const read = Atomics.load(control, 1);
        const write = Atomics.load(control, 0);
        const available = write >= read ? write - read : capacityFrames - read + write;
        const producible = Math.min(128, Math.floor(Math.max(0, available - 1)));
        quantum.fill(0);
        for (let frame = 0; frame < producible; frame++) {
            const sourceFrame = Math.floor(phase);
            const fraction = phase - sourceFrame;
            const source = ((read + sourceFrame) % capacityFrames) * channels;
            const next = ((read + sourceFrame + 1) % capacityFrames) * channels;
            for (let channel = 0; channel < channels; channel++) {
                const a = samples[source + channel];
                const b = samples[next + channel];
                quantum[frame] += a + (b - a) * fraction;
            }
            phase += 1;
        }
        const consumed = Math.floor(phase);
        phase -= consumed;
        Atomics.store(control, 1, (read + consumed) % capacityFrames);
        return producible;
    }

    /** 实时消费一段真实音频时间，返回这段时间的 RMS。 */
    async function listen(quanta) {
        let sum = 0, count = 0;
        for (let i = 0; i < quanta; i++) {
            const produced = consume();
            for (let frame = 0; frame < produced; frame++) { sum += quantum[frame] * quantum[frame]; count++; }
            await sleep(2.9); // 128 帧 @44.1kHz ≈ 2.9ms
        }
        return Math.sqrt(sum / Math.max(count, 1));
    }

    return {
        messages,
        listen,
        seek: positionMs => sandbox.self.onmessage({ data: { type: 'seek', generation, positionMs } }),
        // 让 worker 的 decode 循环退出，否则它的 setTimeout 会让 node --test 挂住。
        stop: () => sandbox.self.onmessage({ data: { type: 'stop', generation: generation + 1 } }),
        seekMs
    };
}

for (const [format, fixture] of Object.entries(fixtures)) {
    test(`worker keeps producing audio after a seek (${format})`, { timeout: 60_000 }, async () => {
        const stream = createStream(fixture);
        try {
            const before = await stream.listen(220); // ~0.64s
            assert.ok(before > 0.001, `${format} 起播就没声音（rms=${before}）`);

            stream.seek(stream.seekMs);
            const after = await stream.listen(420); // ~1.2s

            const errors = stream.messages.filter(message => message.type === 'error');
            assert.deepEqual(errors.map(message => message.message), [], `${format} seek 报错`);
            assert.ok(
                stream.messages.some(message => message.type === 'seeked' && message.positionMs === stream.seekMs),
                `${format} 没有收到 seeked（消息：${stream.messages.map(m => m.type).join(',')}）`
            );
            assert.ok(after > 0.001, `${format} seek 之后没有声音（rms=${after}）—— 检查 uint64 参数是否传了 BigInt`);
        } finally {
            stream.stop();
        }
    });
}
