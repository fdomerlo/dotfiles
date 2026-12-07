#!/usr/bin/env bash
# ==============================================================================
# Abre el Dashboard de Quickshell en una pestaña concreta (0–4) o la pestaña
# equivalente en el Centro Unificado (Rofi 2.0) si el stack activo es Waybar.
#   0 Apps · 1 Dev & IA · 2 Dashboard/Todo · 3 Media/Capturar · 4 Sistema
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

tab="${1:-2}"
case "$tab" in
    0|1|2|3|4) ;;
    *) tab=1 ;;
esac

stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    if qs ipc call dashboard showTab "$tab" >/dev/null 2>&1; then
        exit 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        for _ in $(seq 1 30); do
            if qs ipc call dashboard showTab "$tab" >/dev/null 2>&1; then
                exit 0
            fi
            sleep 0.1
        done
    fi
fi

case "$tab" in
    0) mode="apps" ;;
    1) mode="dev" ;;
    3) mode="capturar" ;;
    4) mode="sistema" ;;
    *) mode="todo" ;;
esac
exec "$SCRIPT_DIR/launcher-toggle.sh" "$mode"
