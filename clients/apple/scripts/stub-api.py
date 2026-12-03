#!/usr/bin/env python3
"""iOS 压测用的本地假后端（hermetic）。

为什么需要它：快速切歌门禁如果打生产实例，CI 的网络抖动/限流会让门禁随机超时
（2026-12-03 实测：runner 上 `OrzStressSwitch armed` 之后卡在拉探针，420s 超时）。
这里用仓库里的 `keygenmusic/` 子模块当曲库，本地起一个和 OrzMusic 后端同形状的
API，让压测完全不依赖外网。

用法：
    python3 scripts/stub-api.py --root ../../keygenmusic --port 8097
"""
from __future__ import annotations

import argparse
import json
import mimetypes
import os
import pathlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

# 与 decoder-manifest.json 的分组一致；端上只会用到 formats/groups 计数。
GROUPS = {
    "modules": ["xm", "mod", "it", "s3m", "mo3", "mtm", "fc13", "fc14"],
    "retro": ["nsf", "spc", "sid", "sc68", "ym", "sap", "ahx", "thx"],
    "synth": ["mid", "v2m", "bp", "rad", "d00", "hsc", "amd"],
    "standard": ["mp3", "ogg", "flac", "wav", "m4a", "aac"],
}
# 这些格式本机没有 raw 解码能力，走 directFile（AVPlayer）。
DIRECT = {"mp3", "ogg", "flac", "wav", "m4a", "aac"}


KNOWN = {fmt for items in GROUPS.values() for fmt in items}


def scan(root: pathlib.Path) -> dict[str, pathlib.Path]:
    """扫一遍子模块，每种**已知格式**取一个文件（忽略 .jpg/.nfo 之类）。"""
    found: dict[str, pathlib.Path] = {}
    for dirpath, _, filenames in os.walk(root):
        for name in filenames:
            ext = name.rsplit(".", 1)[-1].lower() if "." in name else ""
            if ext in KNOWN and ext not in found:
                found[ext] = pathlib.Path(dirpath) / name
    return found


class Handler(BaseHTTPRequestHandler):
    files: dict[str, pathlib.Path] = {}

    def log_message(self, *_args):  # 静音
        pass

    def _json(self, payload, status=200):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _bytes(self, path: pathlib.Path):
        data = path.read_bytes()
        ctype = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    # ---- SongResponse 形状（与 Sources/App/Models/DTOs/SongResponse.swift 对齐）----
    def _song(self, fmt: str, path: pathlib.Path):
        strategy = "directFile" if fmt in DIRECT else "wasmDecode"
        return {
            "id": f"stub-{fmt}",
            "title": f"Stub {fmt.upper()}",
            "artist": {"id": "stub-artist", "name": "Stub Artist"},
            "album": None,
            "fileFormat": fmt,
            "sha256": "",
            "fileSize": path.stat().st_size,
            "duration": 30.0,
            "streamUrl": f"/api/songs/stub-{fmt}/stream",
            "rawUrl": f"/api/songs/stub-{fmt}/raw",
            "playStrategy": strategy,
        }

    def do_GET(self):
        url = urlparse(self.path)
        query = {k: v[0] for k, v in parse_qs(url.query).items()}
        path = url.path

        if path == "/api/health":
            return self._json({
                "status": "ready", "version": "stub", "commit": "stub",
                "database": "healthy", "cas": "healthy", "adminApi": "enabled",
            })
        if path == "/api/stats":
            return self._json({
                "totalSongs": len(self.files), "totalArtists": 1, "totalAlbums": 0,
                "totalPlaylists": 0, "totalFileSize": 0,
            })
        if path == "/api/songs/formats":
            formats = []
            for fmt, file in sorted(self.files.items()):
                group = next((g for g, items in GROUPS.items() if fmt in items), None)
                formats.append({"format": fmt, "count": 1, "group": group})
            return self._json({"total": len(formats), "formats": formats, "groups": GROUPS})
        if path == "/api/songs":
            fmt = query.get("format", "").lower()
            items = []
            if fmt:
                if fmt in self.files:
                    items = [self._song(fmt, self.files[fmt])]
            else:
                items = [self._song(f, p) for f, p in sorted(self.files.items())]
            page = int(query.get("page", 1))
            per = int(query.get("per", 50))
            start = (page - 1) * per
            return self._json({
                "items": items[start:start + per],
                "metadata": {"page": page, "per": per, "total": len(items)},
            })
        if path == "/api/songs/search":
            return self._json([])
        if path == "/api/playlists":
            return self._json([])
        if path.endswith("/raw") or path.endswith("/stream"):
            song_id = path.split("/")[-2]
            fmt = song_id.removeprefix("stub-")
            if fmt in self.files:
                return self._bytes(self.files[fmt])
        return self._json({"error": "not_found"}, 404)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", required=True)
    parser.add_argument("--port", type=int, default=8097)
    args = parser.parse_args()

    root = pathlib.Path(args.root).resolve()
    files = scan(root)
    if not files:
        raise SystemExit(f"在 {root} 下没找到任何文件（子模块没初始化？）")
    Handler.files = files
    print(f"stub-api: {len(files)} 个格式 {sorted(files)}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", args.port), Handler).serve_forever()


if __name__ == "__main__":
    main()
