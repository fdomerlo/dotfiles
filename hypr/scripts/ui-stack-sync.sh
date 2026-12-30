#!/usr/bin/env bash
# ==============================================================================
# Orquesta el stack visual de Hyprland (Waybar + Rofi + Fuzzel + SwayNC + SwayOSD).
#
# Los widgets flotantes de escritorio (desktop-widgets-gtk.py) son estrictamente
# opcionales bajo demanda: nunca se arrancan al iniciar sesión y solo se recargan
# en --restart si el usuario ya los había activado previamente.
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
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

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

gtk_widgets_running() {
    pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' >/dev/null 2>&1
}

stop_gtk_widgets() {
    local runtime pid
    runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    if [ -r "$runtime/hypr-desktop-widgets.pid" ]; then
        pid="$(tr -d '[:space:]' <"$runtime/hypr-desktop-widgets.pid" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" >/dev/null 2>&1 || true
        fi
        rm -f "$runtime/hypr-desktop-widgets.pid"
    fi
    for pid in $(pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' 2>/dev/null || true); do
        [ -n "$pid" ] && kill "$pid" >/dev/null 2>&1 || true
    done
}

wait_swaync_ready() {
    local i
    command -v swaync-client >/dev/null 2>&1 || return 0
    for ((i = 0; i < 30; i++)); do
        if timeout 0.2 swaync-client -swb >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.05
    done
    return 0
}

station_has_backlight() {
    compgen -G "/sys/class/backlight/*" >/dev/null 2>&1
}

build_swaync_desktop_config() {
    local src="$1" dst="$2"
    python3 - "$src" "$dst" <<'PY'
import json
import os
import sys

src, dst = sys.argv[1], sys.argv[2]
with open(src, "r", encoding="utf-8") as f:
    data = json.load(f)

widgets = data.get("widgets")
if isinstance(widgets, list):
    data["widgets"] = [w for w in widgets if w != "backlight"]

wcfg = data.get("widget-config")
if isinstance(wcfg, dict) and "backlight" in wcfg:
    del wcfg["backlight"]

rendered = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
try:
    with open(dst, "r", encoding="utf-8") as f:
        if f.read() == rendered:
            print("unchanged")
            sys.exit(0)
except OSError:
    pass

os.makedirs(os.path.dirname(dst), exist_ok=True)
tmp = f"{dst}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as f:
    f.write(rendered)
os.replace(tmp, dst)
print("changed")
PY
}

sync_swaync_stack() {
    local mode="${1:-start}" started_swaync=0
    command -v swaync >/dev/null 2>&1 || return 0

    local pid
    local swaync_cfg swaync_runtime_cfg wants_runtime_cfg=0 has_runtime_cfg=0 has_legacy_css=0 cfg_changed=0

    # Limpiar runtime-style.css legado si quedó de una versión anterior.
    rm -f "$CONFIG_HOME/swaync/runtime-style.css"

    swaync_cfg="$CONFIG_HOME/swaync/config.json"
    swaync_runtime_cfg="$CONFIG_HOME/swaync/runtime-config.json"
    if ! station_has_backlight && [ -r "$swaync_cfg" ]; then
        if [ "$(build_swaync_desktop_config "$swaync_cfg" "$swaync_runtime_cfg")" = "changed" ]; then
            cfg_changed=1
        fi
        wants_runtime_cfg=1
    elif [ -e "$swaync_runtime_cfg" ]; then
        rm -f "$swaync_runtime_cfg"
    fi

    if pgrep -x swaync >/dev/null 2>&1; then
        local cmdline
        for pid in $(pgrep -x swaync 2>/dev/null || true); do
            cmdline="$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null || true)"
            if grep -Fq -- "runtime-style.css" <<<"$cmdline"; then
                has_legacy_css=1
            fi
            if grep -Fq -- "runtime-config.json" <<<"$cmdline"; then
                has_runtime_cfg=1
            fi
        done
        if [ "$has_legacy_css" -eq 1 ] || [ "$wants_runtime_cfg" -ne "$has_runtime_cfg" ]; then
            pkill -x swaync >/dev/null 2>&1 || true
            wait_proc_gone swaync
        elif { [ "$mode" = "restart" ] || [ "$cfg_changed" -eq 1 ]; } && command -v swaync-client >/dev/null 2>&1; then
            swaync-client -R >/dev/null 2>&1 || true
            swaync-client -rs >/dev/null 2>&1 || true
        fi
    fi

    if ! pgrep -x swaync >/dev/null 2>&1; then
        local -a swaync_args=()
        [ "$wants_runtime_cfg" -eq 1 ] && swaync_args+=(-c "$swaync_runtime_cfg")
        setsid swaync "${swaync_args[@]}" >/dev/null 2>&1 </dev/null &
        started_swaync=1
    fi

    if [ "$started_swaync" = "1" ]; then
        wait_swaync_ready
    fi
}

start_waybar_stack() {
    local mode="${1:-start}"
    has_hypr_session || return 0

    if [ -x "$SCRIPT_DIR/smart-gaps-sync.sh" ]; then
        "$SCRIPT_DIR/smart-gaps-sync.sh" --no-reload sync >/dev/null 2>&1 || true
    fi

    if [ "$mode" = "restart" ]; then
        pkill -x waybar >/dev/null 2>&1 || true
        wait_proc_gone waybar
    fi
    if [ -x "$SCRIPT_DIR/start-waybar.sh" ] && ! pgrep -x waybar >/dev/null 2>&1; then
        setsid "$SCRIPT_DIR/start-waybar.sh" >/dev/null 2>&1 </dev/null &
    fi

    sync_swaync_stack "$mode"

    if [ -x "$SCRIPT_DIR/swaync-state.sh" ] && ! pgrep -f '[s]waync-state.sh' >/dev/null 2>&1; then
        setsid "$SCRIPT_DIR/swaync-state.sh" >/dev/null 2>&1 </dev/null &
    fi

    if command -v swayosd-server >/dev/null 2>&1; then
        if [ "$mode" = "restart" ] && pgrep -x swayosd-server >/dev/null 2>&1; then
            pkill -x swayosd-server >/dev/null 2>&1 || true
            wait_proc_gone swayosd-server
        fi
        if ! pgrep -x swayosd-server >/dev/null 2>&1; then
            setsid swayosd-server >/dev/null 2>&1 </dev/null &
        fi
    fi

    # Widgets GTK4 son estrictamente bajo demanda: nunca arrancar en --start.
    # Solo recargar paleta/geometría si ya estaban activos antes de --restart.
    if [ "$mode" = "restart" ] && [ -x "$SCRIPT_DIR/desktop-widgets-gtk.py" ] && gtk_widgets_running; then
        stop_gtk_widgets
        sleep 0.15
        setsid "$SCRIPT_DIR/desktop-widgets-gtk.py" >/dev/null 2>&1 </dev/null &
    fi
}

cmd_start() {
    has_hypr_session || exit 0
    start_waybar_stack "start"
}

cmd_restart() {
    has_hypr_session || exit 0
    start_waybar_stack "restart"
}

cmd_switch() {
    has_hypr_session || exit 0
    start_waybar_stack "restart"
}

cmd_status() {
    local theme active_proc="ninguno" widgets_state="off"
    theme="$(desktop_active_theme)"
    if pgrep -x waybar >/dev/null 2>&1; then
        active_proc="waybar"
    fi
    if gtk_widgets_running; then
        widgets_state="on"
    fi
    printf 'theme=%s stack=waybar running=%s widgets=%s config=%s\n' "$theme" "$active_proc" "$widgets_state" "$CONFIG_HOME"
}

case "${1:-}" in
    --start)
        cmd_start
        ;;
    --restart)
        cmd_restart
        ;;
    --switch)
        cmd_switch
        ;;
    --status)
        cmd_status
        ;;
    *)
        echo "Uso: $(basename "$0") {--start|--restart|--switch|--status}" >&2
        exit 2
        ;;
esac
