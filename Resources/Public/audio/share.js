/**
 * 外链分享页 / 嵌入页的最小控制器（issue #19）。
 *
 * 刻意不依赖 Alpine、不复制解码逻辑：声音全部交给 player.js 的
 * `OrzAudioPlayer`，这里只做「点播放 / 拖进度 / 复制链接」三件事。
 */
(function () {
    'use strict';

    const body = document.body;
    const songId = location.pathname.split('/').filter(Boolean).pop() || '';
    const isEmbedPage = location.pathname.startsWith('/embed/');

    // 分享链接的模式由 `?mode=loop` 携带。canonical 永远不带参数（内容相同），
    // 复制出来的地址才带 —— 分享者想让人循环听，才写进链接。
    const canonicalURL = body.dataset.canonicalUrl
        || (location.origin + (isEmbedPage ? `/embed/${songId}` : `/s/${songId}`));
    const embedBase = canonicalURL.replace('/s/', '/embed/');
    const MODES = {
        once: { label: '单次播放', title: '播完停止（点击改为循环）' },
        loop: { label: '单曲循环', title: '循环播放（点击改为单次）' },
    };
    let mode = MODES[body.dataset.mode] ? body.dataset.mode : 'once';

    const shareURLFor = (value) => canonicalURL + (value === 'loop' ? '?mode=loop' : '');
    const embedURLFor = (value) => embedBase + (value === 'loop' ? '?mode=loop' : '');
    const embedSnippet = () => `<iframe src="${embedURLFor(mode)}" width="360" height="120" `
        + `style="border:0;border-radius:16px" title="${document.title}"></iframe>`;

    const playButton = document.getElementById('sharePlay');
    const seekBar = document.getElementById('shareSeek');
    const seekFill = document.getElementById('shareSeekFill');
    const clock = document.getElementById('shareClock');
    const timeLabel = document.getElementById('shareTime');
    const status = document.getElementById('shareStatus');
    const modeButton = document.getElementById('shareMode');
    const modeLabel = document.getElementById('shareModeLabel');

    const player = new OrzAudioPlayer();
    let song = null;
    let started = false;
    let seeking = false;

    function setStatus(message, isError) {
        if (!status) return;
        status.textContent = message || '';
        status.classList.toggle('is-error', Boolean(isError));
    }

    async function restart() {
        try {
            await player.play(song);
            paint(player.isPlaying, 0, player.duration);
        } catch (error) {
            started = false;
            setStatus(`无法播放：${error?.message || '未知错误'}`, true);
        }
    }

    /** 模式切换：按钮状态 + 地址栏 + 复制用的链接与嵌入代码一起更新。 */
    function renderMode() {
        const info = MODES[mode];
        if (modeButton) {
            modeButton.setAttribute('aria-pressed', mode === 'loop' ? 'true' : 'false');
            modeButton.title = info.title;
        }
        if (modeLabel) modeLabel.textContent = info.label;
        const pre = document.getElementById('shareEmbedSnippet');
        if (pre) pre.textContent = embedSnippet();
        try {
            // 让地址栏里的链接直接可以被复制；replaceState 不新增历史记录。
            history.replaceState(null, '', isEmbedPage ? embedURLFor(mode) : shareURLFor(mode));
        } catch (error) {
            // file:// 预览等场景不允许改历史，忽略
        }
    }

    function formatClock(seconds) {
        if (!Number.isFinite(seconds) || seconds < 0) return '0:00';
        const total = Math.floor(seconds);
        return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
    }

    function paint(isPlaying, currentTime, duration) {
        // 图标靠按钮上的 `is-playing` 类切换，不用 `hidden` 属性：
        // `[hidden]{display:none}` 只管 HTML 元素，对 SVG `<path>` 无效，
        // 写在那里会让三角形和暂停条叠成一团。
        if (playButton) {
            playButton.classList.toggle('is-playing', Boolean(isPlaying));
            playButton.setAttribute('aria-label', isPlaying ? '暂停' : '播放');
        }
        if (clock) clock.textContent = formatClock(currentTime || 0);
        if (timeLabel && duration > 0) {
            timeLabel.hidden = false;
            timeLabel.textContent = ` / ${formatClock(duration)}`;
        }
        const ratio = duration > 0 ? Math.min(1, Math.max(0, (currentTime || 0) / duration)) : 0;
        if (!seeking && seekFill) seekFill.style.width = `${ratio * 100}%`;
        if (seekBar) seekBar.setAttribute('aria-valuenow', Math.round(ratio * 100));
    }

    function wireTransport() {
        player.onTimeUpdate = (currentTime, duration) => paint(player.isPlaying, currentTime, duration);
        player.onPlaybackStateChange = (isPlaying) => paint(isPlaying, player.currentTime, player.duration);
        player.onEnded = () => {
            if (mode === 'loop' && song) { void restart(); return; }
            started = false;
            paint(false, player.duration, player.duration);
        };
        player.onError = (error) => {
            started = false;
            paint(false, 0, 0);
            setStatus(`无法播放：${error?.message || '未知错误'}`, true);
        };

        playButton?.addEventListener('click', async () => {
            if (!song) return;
            try {
                if (!started) {
                    started = true;
                    setStatus('正在解码…');
                    await player.play(song);
                    setStatus('');
                } else {
                    await player.togglePlay();
                }
            } catch (error) {
                started = false;
                setStatus(`无法播放：${error?.message || '未知错误'}`, true);
            }
        });

        const seekTo = (event) => {
            if (!started || !seekBar) return;
            const rect = seekBar.getBoundingClientRect();
            if (rect.width <= 0) return;
            const ratio = Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width));
            if (seekFill) seekFill.style.width = `${ratio * 100}%`;
            player.seek(ratio);
        };

        seekBar?.addEventListener('pointerdown', (event) => {
            seeking = true;
            seekBar.setPointerCapture?.(event.pointerId);
            seekTo(event);
        });
        seekBar?.addEventListener('pointermove', (event) => { if (seeking) seekTo(event); });
        seekBar?.addEventListener('pointerup', () => { seeking = false; });
        seekBar?.addEventListener('keydown', (event) => {
            if (!started) return;
            const step = event.key === 'ArrowRight' ? 0.05 : event.key === 'ArrowLeft' ? -0.05 : 0;
            if (!step) return;
            event.preventDefault();
            const duration = player.duration || 0;
            const next = Math.min(1, Math.max(0, (player.currentTime + duration * step) / (duration || 1)));
            player.seek(next);
        });
    }

    async function copy(text, doneMessage) {
        try {
            await navigator.clipboard.writeText(text);
            setStatus(doneMessage);
        } catch (error) {
            setStatus('复制失败，请手动选择文本', true);
        }
    }

    function wireActions() {
        renderMode();
        modeButton?.addEventListener('click', () => {
            mode = mode === 'loop' ? 'once' : 'loop';
            renderMode();
            setStatus(`播放模式：${MODES[mode].label}`);
        });

        const nativeButton = document.querySelector('[data-action="share-native"]');
        if (nativeButton && navigator.share) {
            nativeButton.hidden = false;
            nativeButton.addEventListener('click', () => {
                navigator.share({ title: document.title, url: shareURLFor(mode) }).catch(() => {});
            });
        }

        document.querySelector('[data-action="copy-link"]')?.addEventListener('click',
            () => copy(shareURLFor(mode), '链接已复制'));
        document.querySelector('[data-action="copy-embed"]')?.addEventListener('click',
            () => copy(embedSnippet(), '嵌入代码已复制'));
    }

    async function boot() {
        wireTransport();
        wireActions();

        if (!songId) {
            setStatus('缺少曲目 ID', true);
            return;
        }

        try {
            const response = await fetch(`/api/songs/${encodeURIComponent(songId)}`);
            if (!response.ok) throw new Error(`HTTP ${response.status}`);
            song = await response.json();
            body.dataset.ready = 'true';
            void player.initWasm();
            paint(false, 0, song.duration || 0);
        } catch (error) {
            setStatus(`曲目加载失败：${error?.message || '未知错误'}`, true);
        }
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }
})();
