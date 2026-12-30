#!/usr/bin/env bash
# ==============================================================================
# Abre o cierra el Lanzador / Centro Unificado vía Quickshell IPC
# (con fallback a manuals.sh menu para la pestaña Ayuda si aplica).
#
# Uso:
#   launcher-toggle.sh              # alterna en la pestaña global Todo / Apps
#   launcher-toggle.sh todo|apps|dev|capturar|estilo|sistema|manuales|ventanas
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
tab="${1:-todo}"

if [ "$tab" = "ventanas" ]; then
    exec "$SCRIPT_DIR/overview-toggle.sh"
fi

if [ "$tab" = "manuales" ] && [ -x "$SCRIPT_DIR/manuals.sh" ]; then
    exec "$SCRIPT_DIR/manuals.sh" menu
fi

command -v qs >/dev/null 2>&1 || exit 0
# Cerrar un fuzzel abierto sin bloquear el camino crítico de apertura.
pkill -x fuzzel >/dev/null 2>&1 &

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
