#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/_common.sh"
note "swift build ($APP_NAME $VERSION)"
xcrun swift build
