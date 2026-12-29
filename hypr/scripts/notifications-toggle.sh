#!/usr/bin/env bash
# ==============================================================================
# Alterna el centro de notificaciones o No Molestar (DND) vía Quickshell IPC.
#
# Uso:
#   notifications-toggle.sh          # abre o cierra el panel de notificaciones
#   notifications-toggle.sh toggle   # ídem
#   notifications-toggle.sh dnd      # alterna No Molestar (Do Not Disturb)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
action="${1:-toggle}"

command -v qs >/dev/null 2>&1 || exit 0

qs_call() {
    case "$action" in
        dnd) qs ipc call notifications toggleDnd >/dev/null 2>&1 ;;
        *)   qs ipc call notifications toggle >/dev/null 2>&1 ;;
    esac
}

if qs_call; then
    exit 0
fi

if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
    setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
    for _ in $(seq 1 30); do
        if qs_call; then
            exit 0
        fi
        sleep 0.1
    done
fi
