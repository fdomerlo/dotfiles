#!/usr/bin/env bash
# ==============================================================================
# Alterna el panel central de indicadores (Dashboard en Quickshell o Centro
# Unificado en Rofi 2.0 si el tema activo usa Waybar).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    if qs ipc call dashboard toggle >/dev/null 2>&1; then
        exit 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        for _ in $(seq 1 30); do
            if qs ipc call dashboard toggle >/dev/null 2>&1; then
                exit 0
            fi
            sleep 0.1
        done
    fi
fi

exec "$SCRIPT_DIR/launcher-toggle.sh" todo
