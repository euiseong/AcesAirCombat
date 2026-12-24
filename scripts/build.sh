#!/bin/bash
# Usage: scripts/build.sh [release|debug] [extra swift build arguments]
#
# With only the Command Line Tools installed, SwiftPM's default build system
# fails to start, so the older "native" one is used until Xcode is available.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
if [ $# -gt 0 ]; then shift; fi

ARGS=(-c "$CONFIG")
if ! xcodebuild -version >/dev/null 2>&1; then
    ARGS+=(--build-system native)
fi
swift build "${ARGS[@]}" "$@"
