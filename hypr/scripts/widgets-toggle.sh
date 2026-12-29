#!/usr/bin/env bash
# ==============================================================================
# Controla los widgets flotantes de escritorio y alertas vía Quickshell IPC.
#
# Uso:
#   widgets-toggle.sh [toggle|show|hide|status|alerts-test]
# ==============================================================================
set -euo pipefail

action="${1:-toggle}"
command -v qs >/dev/null 2>&1 || exit 0

case "$action" in
    toggle)      exec qs ipc call widgets toggle ;;
    show)        exec qs ipc call widgets show ;;
    hide)        exec qs ipc call widgets hide ;;
    status)      exec qs ipc call widgets status ;;
    alerts-test) exec qs ipc call alerts test ;;
    *)
        echo "Uso: $(basename "$0") {toggle|show|hide|status|alerts-test}" >&2
        exit 2
        ;;
esac
