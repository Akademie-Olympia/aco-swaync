#!/usr/bin/env bash
# The running notification daemon re-reads its stylesheet on request.
set -euo pipefail
command -v swaync-client >/dev/null || exit 0
pgrep -x swaync >/dev/null || exit 0
swaync-client --reload-css >/dev/null
