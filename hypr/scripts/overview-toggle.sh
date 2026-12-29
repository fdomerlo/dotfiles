#!/usr/bin/env bash
# ==============================================================================
# Alterna el selector visual de ventanas y workspaces vía Quickshell (Overview).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

command -v qs >/dev/null 2>&1 || exit 0
pkill -x fuzzel 2>/dev/null || true

if qs ipc call overview toggle >/dev/null 2>&1; then
    exit 0
fi

if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
    setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
    for _ in $(seq 1 30); do
        if qs ipc call overview toggle >/dev/null 2>&1; then
            exit 0
        fi
        sleep 0.1
    done
fi
