#!/usr/bin/env bash
# ==============================================================================
# Orquesta el stack único de escritorio de Hyprland (Quickshell).
#
# Uso:
#   ui-stack-sync.sh --start
#   ui-stack-sync.sh --restart
#   ui-stack-sync.sh --switch [prev_stack] [new_stack]
#   ui-stack-sync.sh --status
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

has_hypr_session() {
    [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1
}

wait_proc_gone() {
    local name="$1" i
    for ((i = 0; i < 40; i++)); do
        pgrep -x "$name" >/dev/null 2>&1 || return 0
        sleep 0.05
    done
    pkill -KILL -x "$name" >/dev/null 2>&1 || true
    for ((i = 0; i < 10; i++)); do
        pgrep -x "$name" >/dev/null 2>&1 || return 0
        sleep 0.05
    done
}

qs_mode_for_theme() {
    local theme="$1" qs_theme
    qs_theme="$(desktop_theme_prop "QS_THEME" "$theme" "")"
    if [ -n "$qs_theme" ]; then
        printf '%s\n' "$qs_theme"
        return 0
    fi
    case "$theme" in
        *light*) printf 'light\n' ;;
        *)       printf 'dark\n' ;;
    esac
}

stop_quickshell_stack() {
    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        "$SCRIPT_DIR/start-quickshell.sh" --stop >/dev/null 2>&1 || true
    else
        command -v qs >/dev/null 2>&1 && qs kill >/dev/null 2>&1 || true
        pkill -x qs 2>/dev/null || true
        pkill -x quickshell 2>/dev/null || true
    fi
    wait_proc_gone qs
    wait_proc_gone quickshell
}

apply_qs_ipc_mode() {
    local qs_mode="$1" i
    command -v qs >/dev/null 2>&1 || return 1
    for ((i = 0; i < 40; i++)); do
        if qs ipc call theme setMode "$qs_mode" >/dev/null 2>&1; then
            qs ipc call system refresh >/dev/null 2>&1 || true
            return 0
        fi
        sleep 0.1
    done
    return 1
}

start_quickshell() {
    local mode="${1:-start}" theme qs_mode
    theme="$(desktop_active_theme)"
    qs_mode="$(qs_mode_for_theme "$theme")"

    if [ "$mode" = "restart" ]; then
        stop_quickshell_stack
    elif pgrep -x qs >/dev/null 2>&1 || pgrep -x quickshell >/dev/null 2>&1; then
        apply_qs_ipc_mode "$qs_mode" || true
        return 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
    elif command -v qs >/dev/null 2>&1; then
        setsid qs >/dev/null 2>&1 </dev/null &
    fi
    apply_qs_ipc_mode "$qs_mode" || true
}

ACTION="${1:---start}"
case "$ACTION" in
    --start)
        has_hypr_session || exit 0
        start_quickshell start
        ;;
    --restart)
        has_hypr_session || exit 0
        start_quickshell restart
        ;;
    --switch)
        has_hypr_session || exit 0
        start_quickshell start
        ;;
    --status)
        theme="$(desktop_active_theme)"
        printf 'theme=%s stack=quickshell\n' "$theme"
        ;;
    *)
        echo "Uso: $0 [--start|--restart|--switch|--status]" >&2
        exit 2
        ;;
esac
