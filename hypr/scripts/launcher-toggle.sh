#!/usr/bin/env bash
# ==============================================================================
# Abre o cierra el Lanzador / Centro Unificado según el stack visual activo
# (Quickshell IPC o Rofi 2.0 Wayland nativo).
#
# Uso:
#   launcher-toggle.sh              # alterna en la pestaña global Todo / Apps
#   launcher-toggle.sh todo         # abre o alterna en Todo / Dashboard
#   launcher-toggle.sh apps         # abre o alterna en Apps
#   launcher-toggle.sh dev          # abre en Dev & IA
#   launcher-toggle.sh capturar     # abre en Capturar / Media
#   launcher-toggle.sh estilo       # abre en Estilo / Apariencia
#   launcher-toggle.sh sistema      # abre en Sistema
#   launcher-toggle.sh ventanas     # delega en overview-toggle.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

tab="${1:-todo}"

if [ "$tab" = "ventanas" ]; then
    exec "$SCRIPT_DIR/overview-toggle.sh"
fi

stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ]; then
    pkill -x fuzzel 2>/dev/null || true
    pkill -x rofi 2>/dev/null || true

    qs_dispatch_tab() {
        case "$tab" in
            ""|todo|all)
                qs ipc call launcher toggle >/dev/null 2>&1
                ;;
            apps|drun)
                qs ipc call launcher openTab apps >/dev/null 2>&1
                ;;
            dev|capturar|estilo|sistema)
                qs ipc call launcher openTab "$tab" >/dev/null 2>&1
                ;;
            *)
                qs ipc call launcher toggle >/dev/null 2>&1
                ;;
        esac
    }

    if qs_dispatch_tab; then
        exit 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        for _ in $(seq 1 30); do
            if qs_dispatch_tab; then
                exit 0
            fi
            sleep 0.1
        done
    fi
fi

command -v rofi >/dev/null 2>&1 || exit 0

# Cerrar fuzzel si hubiera algún submenú abierto para evitar superposición de foco.
pkill -x fuzzel 2>/dev/null || true

# Si Rofi ya está abierto, cerrarlo (comportamiento toggle de la tecla Super).
if pgrep -x rofi >/dev/null 2>&1; then
    pkill -x rofi 2>/dev/null || true
    exit 0
fi

case "$tab" in
    todo|all|"") mode="todo" ;;
    apps|drun) mode="apps" ;;
    dev|capturar|estilo|sistema) mode="$tab" ;;
    *) mode="todo" ;;
esac

exec rofi -show "$mode"
