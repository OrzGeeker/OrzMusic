#!/usr/bin/env bash
# 把法律文档同步到 Resources/Legal（运行时只带 Resources，Docker 镜像里没有仓库其他目录）。
# 源头：clients/android/LICENSE（GPLv3 全文）、clients/apple/THIRD_PARTY_NOTICES.md、
#       Docs/compliance/privacy-policy.md、audio-core-sdk.lock.json（SDK tag）。
# 改了源头就跑一次本脚本；Tests/AppTests/LegalControllerTests 会检查是否同步。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/Resources/Legal"
mkdir -p "$OUT"
cp "$ROOT/clients/android/LICENSE" "$OUT/GPL-3.0.txt"
cp "$ROOT/clients/apple/THIRD_PARTY_NOTICES.md" "$OUT/THIRD_PARTY_NOTICES.md"
cp "$ROOT/Docs/compliance/privacy-policy.md" "$OUT/privacy-policy.md"
python3 - "$ROOT/audio-core-sdk.lock.json" "$OUT/OrzAudioCore.version" <<'PY'
import json, sys
lock = json.load(open(sys.argv[1]))
open(sys.argv[2], 'w').write((lock.get('tag') or ('v' + lock['version'])) + '\n')
PY
echo "synced -> Resources/Legal"
