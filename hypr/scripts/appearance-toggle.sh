#!/usr/bin/env bash
# ==============================================================================
# Alterna el menú/popout de Apariencia según el stack visual activo
# (AppearancePopup en Quickshell o appearance-menu.sh en Rofi 2.0).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    pkill -x fuzzel 2>/dev/null || true
    pkill -x rofi 2>/dev/null || true

    if qs ipc call appearance toggle >/dev/null 2>&1; then
        exit 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        for _ in $(seq 1 30); do
            if qs ipc call appearance toggle >/dev/null 2>&1; then
                exit 0
            fi
            sleep 0.1
        done
    fi
fi

if [ -x "$SCRIPT_DIR/toggle-menu.sh" ]; then
    exec "$SCRIPT_DIR/toggle-menu.sh" 'Apariencia' "$SCRIPT_DIR/appearance-menu.sh"
fi
exec "$SCRIPT_DIR/appearance-menu.sh"
