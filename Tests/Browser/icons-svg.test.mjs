import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

/**
 * 图标一律用内联 SVG（2026-12-13）。
 *
 * 以前关闭/菜单/搜索/上传/折叠这些按钮直接用文字字形（✕ ☰ ⌕ ▼ ▸ × ▶）。
 * 它们由系统字体渲染：macOS / Windows / Android / Linux 的字形、字宽、基线都不一样，
 * 同一个按钮在别的平台会突然变大、变细或偏一格 —— 用 SVG 才能锁定形状。
 *
 * 键盘提示里的 ←/→/↑/↓/⌘K 是「按键名」不是图标，保留文字。
 */

const assets = {
    'player.leaf': new URL('../../Resources/Views/player.leaf', import.meta.url),
    'share.leaf': new URL('../../Resources/Views/share.leaf', import.meta.url),
    'app.css': new URL('../../Resources/Public/audio/app.css', import.meta.url),
    'app.js': new URL('../../Resources/Public/audio/app.js', import.meta.url),
    'share.css': new URL('../../Resources/Public/audio/share.css', import.meta.url),
    'share.js': new URL('../../Resources/Public/audio/share.js', import.meta.url),
};

/** 当图标用的字形（不含键盘键名）。 */
const ICON_GLYPHS = ['✕', '✖', '☰', '⌕', '▼', '▸', '▶', '×', '★', '☆', '⚙', '✚', '⌄', '⋯'];

/** CSS 注释和 JS 行注释里出现这些字符不算（说明文字，不参与渲染）。 */
function stripComments(source, kind) {
    if (kind === 'css') return source.replace(/\/\*[\s\S]*?\*\//g, '');
    return source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|\s)\/\/[^\n]*/g, '$1');
}

for (const [name, url] of Object.entries(assets)) {
    const kind = name.endsWith('.css') ? 'css' : name.endsWith('.js') ? 'js' : 'html';
    const source = stripComments(await readFile(url, 'utf8'), kind);
    test(`${name} uses no font-glyph icons`, () => {
        const found = ICON_GLYPHS.filter((glyph) => source.includes(glyph));
        assert.deepEqual(found, [], `${name} 里还有文字字形图标：${found.join(' ')}`);
    });
}

const view = await readFile(assets['player.leaf'], 'utf8');
const css = await readFile(assets['app.css'], 'utf8');

test('dock and panel icon buttons carry real SVG', () => {
    // 关闭类按钮：标记后必须紧跟 <svg>，不能再是裸字符
    for (const label of ['关闭格式分类', '打开格式分类', '关闭播放队列', '关闭目录导入', '关闭快捷键说明', '删除播放列表', '关闭提示']) {
        const pattern = new RegExp(`aria-label="${label}"[^>]*>\\s*<svg`);
        assert.match(view, pattern, `${label} 按钮必须使用内联 SVG`);
    }
    assert.match(view, /折叠 \(V\)">\s*<svg/);
    assert.match(view, /全息声场 \(V\)">\s*<svg/);
    assert.match(view, /class="import-trigger-icon"[^>]*>\s*<svg/);
    assert.match(view, /class="search-icon"[^>]*>\s*<svg/);
});

test('no icon relies on <text> inside SVG', () => {
    // 单曲循环原本用 <text>1</text> 画数字：那仍然是字体渲染，跨平台字宽/基线会跑。
    // 数字类标记必须画成 path。
    const svgText = view.match(/<svg[\s\S]*?<\/svg>/g) || [];
    for (const svg of svgText) {
        assert.doesNotMatch(svg, /<text[\s>]/, 'SVG 里不要用 <text>，改用 path');
    }
});

test('list-row play state draws its triangle with a mask, not a glyph', () => {
    const rule = css.match(/\.row-play-state::before\{[^}]*\}/);
    assert.ok(rule, '.row-play-state::before 必须存在');
    assert.match(rule[0], /content:""/, 'content 必须留空，图形交给 mask');
    assert.doesNotMatch(rule[0], /content:"[^"]/, '不能再把字符塞进 content');
    assert.match(rule[0], /-webkit-mask:url\("data:image\/svg\+xml/);
    assert.match(rule[0], /background-color:currentColor/, 'mask 方案才能继承文字颜色');
});

test('buttons hosting SVG keep their layout rules', () => {
    assert.match(css, /\.icon-btn\{[^}]*display:grid;place-items:center/, '.icon-btn 要用 grid 居中 SVG');
    assert.match(css, /\.viz-toggle\{[^}]*display:inline-flex;align-items:center/, '.viz-toggle 里有图标+文字');
    assert.match(css, /\.viz-expand-btn\{[^}]*display:inline-flex;align-items:center/);
});
