#!/usr/bin/env bash
# ==============================================================================
# Inhibidor manual de reposo (systemd-inhibit) para SwayNC y Waybar.
#
# Uso:
#   idle-inhibit.sh status              # JSON para Waybar (vacío si inactivo)
#   idle-inhibit.sh on|off|toggle       # Cambia el estado y notifica a Waybar
#   idle-inhibit.sh swaync-toggle       # Lee SWAYNC_TOGGLE_STATE (buttons-grid)
#
# hypridle respeta los bloqueos idle de systemd (ignore_systemd_inhibit = false).
# ==============================================================================
set -euo pipefail

RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
PID_FILE="$RUNTIME/hypr-idle-inhibit.pid"
WHO="hypr-panel"
WHY="Reposo inhibido manualmente"

notify_waybar() {
    pkill -RTMIN+15 waybar 2>/dev/null || true
}

read_active_pid() {
    [ -r "$PID_FILE" ] || return 1
    local pid
    pid="$(<"$PID_FILE")"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    kill -0 "$pid" 2>/dev/null || return 1
    if [ -r "/proc/$pid/cmdline" ] && tr '\0' ' ' <"/proc/$pid/cmdline" | grep -q "systemd-inhibit"; then
        printf '%s\n' "$pid"
        return 0
    fi
    return 1
}

is_active() {
    read_active_pid >/dev/null 2>&1
}

enable_inhibit() {
    if is_active; then
        notify_waybar
        return 0
    fi
    if ! command -v systemd-inhibit >/dev/null 2>&1; then
        notify-send -u critical -a "Energía" "Inhibidor no disponible" "Falta systemd-inhibit" >/dev/null 2>&1 || true
        return 1
    fi

    rm -f "$PID_FILE"
    setsid systemd-inhibit --what=idle --who="$WHO" --why="$WHY" --mode=block sleep infinity \
        </dev/null >/dev/null 2>&1 &
    local pid=$!

    sleep 0.05
    if kill -0 "$pid" 2>/dev/null; then
        printf '%s\n' "$pid" >"$PID_FILE"
    fi
    notify_waybar
}

disable_inhibit() {
    local sync_swaync="${1:-0}"
    local pid=""
    if pid="$(read_active_pid 2>/dev/null)"; then
        pkill -P "$pid" 2>/dev/null || true
        kill "$pid" 2>/dev/null || true
    fi
    rm -f "$PID_FILE"
    notify_waybar

    if [ "$sync_swaync" = "1" ] && command -v swaync-client >/dev/null 2>&1; then
        swaync-client -R >/dev/null 2>&1 || true
    fi
}

cmd="${1:-status}"
shift || true

case "$cmd" in
    status)
        if is_active; then
            printf '{"text": "󰅶", "class": "active", "tooltip": "Inhibidor de reposo: ACTIVO\\nEl equipo no se bloqueará ni suspenderá automáticamente\\nClick para permitir reposo"}\n'
        else
            printf '{"text": "", "class": "idle"}\n'
        fi
        ;;
    on)
        enable_inhibit
        ;;
    off)
        sync=0
        [ "${1:-}" = "--sync-swaync" ] && sync=1
        disable_inhibit "$sync"
        ;;
    toggle)
        if is_active; then
            disable_inhibit 0
        else
            enable_inhibit
        fi
        ;;
    swaync-toggle)
        case "${SWAYNC_TOGGLE_STATE:-}" in
            true)  enable_inhibit ;;
            false) disable_inhibit 0 ;;
            *)
                if is_active; then
                    disable_inhibit 0
                else
                    enable_inhibit
                fi
                ;;
        esac
        ;;
    *)
        echo "Uso: $0 {status|on|off [--sync-swaync]|toggle|swaync-toggle}" >&2
        exit 2
        ;;
esac
