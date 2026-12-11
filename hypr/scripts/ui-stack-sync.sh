#!/usr/bin/env bash
# ==============================================================================
# Orquesta el stack visual activo de Hyprland (waybar | quickshell).
#
# SwayNC y Quickshell reclaman ambos `org.freedesktop.Notifications` en D-Bus,
# por lo que este script garantiza exclusión mutua y handoff limpio al arrancar,
# recargar o cambiar de tema entre stacks.
#
# Uso:
#   ui-stack-sync.sh --start
#   ui-stack-sync.sh --restart
#   ui-stack-sync.sh --switch <prev_stack> <new_stack>
#   ui-stack-sync.sh --reload-fonts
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

stop_gtk_widgets() {
    local runtime pid
    runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    if [ -r "$runtime/hypr-desktop-widgets.pid" ]; then
        pid="$(tr -d '[:space:]' <"$runtime/hypr-desktop-widgets.pid" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" >/dev/null 2>&1 || true
        fi
    fi
    for pid in $(pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' 2>/dev/null || true); do
        [ -n "$pid" ] && kill "$pid" >/dev/null 2>&1 || true
    done
}

stop_waybar_stack() {
    local pattern pid
    pkill -f '[s]waync-state.sh' >/dev/null 2>&1 || true
    stop_gtk_widgets
    pkill -x waybar >/dev/null 2>&1 || true
    pkill -x swaync >/dev/null 2>&1 || true
    pkill -x swayosd-server >/dev/null 2>&1 || true
    pkill -x rofi >/dev/null 2>&1 || true

    wait_proc_gone waybar
    wait_proc_gone swaync
    wait_proc_gone swayosd-server

    for pattern in '^swaync-client -swb$' '^playerctl -F metadata '; do
        for pid in $(pgrep -f "$pattern" 2>/dev/null || true); do
            [ -n "$pid" ] && kill "$pid" >/dev/null 2>&1 || true
        done
    done
}

stop_quickshell_stack() {
    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        "$SCRIPT_DIR/start-quickshell.sh" --stop >/dev/null 2>&1 || true
    else
        command -v qs >/dev/null 2>&1 && qs kill >/dev/null 2>&1 || true
        pkill -x qs >/dev/null 2>&1 || true
        pkill -x quickshell >/dev/null 2>&1 || true
    fi
    wait_proc_gone qs
    wait_proc_gone quickshell
}

qs_mode_for_theme() {
    local theme="$1" val pol
    val="$(desktop_theme_prop "QS_THEME" "$theme" "")"
    if [ -n "$val" ]; then
        printf '%s\n' "$val"
        return 0
    fi
    pol="$(desktop_theme_polarity "$theme")"
    if [ "$pol" = "light" ]; then
        printf 'light\n'
    else
        printf 'dark\n'
    fi
}

apply_qs_ipc_mode() {
    local mode="$1" i
    command -v qs >/dev/null 2>&1 || return 1
    for ((i = 0; i < 40; i++)); do
        if qs ipc call theme setMode "$mode" >/dev/null 2>&1; then
            qs ipc call system refresh >/dev/null 2>&1 || true
            return 0
        fi
        sleep 0.1
    done
    return 1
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
    local profile="desktop"
    if [ -x "$SCRIPT_DIR/station-profile.sh" ]; then
        profile="$("$SCRIPT_DIR/station-profile.sh" detect 2>/dev/null || echo desktop)"
    fi
    [ "$profile" = "laptop" ] && compgen -G "/sys/class/backlight/*" >/dev/null 2>&1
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

    local font_scale swaync_css swaync_runtime wants_runtime=0 has_runtime=0 pid
    local swaync_cfg swaync_runtime_cfg wants_runtime_cfg=0 has_runtime_cfg=0 cfg_changed=0
    font_scale="$(desktop_font_scale)"
    swaync_css="$CONFIG_HOME/swaync/style.css"
    swaync_runtime="$CONFIG_HOME/swaync/runtime-style.css"
    if desktop_font_scale_active "$font_scale" && [ -r "$swaync_css" ]; then
        desktop_scale_css_stream "$font_scale" 0 <"$swaync_css" >"$swaync_runtime"
        wants_runtime=1
    fi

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
                has_runtime=1
            fi
            if grep -Fq -- "runtime-config.json" <<<"$cmdline"; then
                has_runtime_cfg=1
            fi
        done
        if [ "$wants_runtime" -ne "$has_runtime" ] || [ "$wants_runtime_cfg" -ne "$has_runtime_cfg" ]; then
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
        [ "$wants_runtime" -eq 1 ] && swaync_args+=(-s "$swaync_runtime")
        setsid swaync "${swaync_args[@]}" >/dev/null 2>&1 </dev/null &
        started_swaync=1
    fi

    if [ "$wants_runtime" -eq 0 ] && [ -e "$swaync_runtime" ]; then
        rm -f "$swaync_runtime"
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

    if [ -x "$SCRIPT_DIR/desktop-widgets-gtk.py" ]; then
        if [ "$mode" = "restart" ]; then
            stop_gtk_widgets
            sleep 0.15
        fi
        if ! pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' >/dev/null 2>&1; then
            setsid "$SCRIPT_DIR/desktop-widgets-gtk.py" >/dev/null 2>&1 </dev/null &
        fi
    fi
}

start_quickshell_stack() {
    local theme="$1" mode="${2:-start}" qs_mode
    has_hypr_session || return 0
    command -v qs >/dev/null 2>&1 || return 1

    if [ -x "$SCRIPT_DIR/smart-gaps-sync.sh" ]; then
        "$SCRIPT_DIR/smart-gaps-sync.sh" --no-reload sync >/dev/null 2>&1 || true
    fi

    qs_mode="$(qs_mode_for_theme "$theme")"

    if [ "$mode" = "restart" ]; then
        stop_quickshell_stack
    fi
    if ! pgrep -x qs >/dev/null 2>&1 && ! pgrep -x quickshell >/dev/null 2>&1; then
        if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
            setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        else
            setsid qs -n >/dev/null 2>&1 </dev/null &
        fi
    fi

    apply_qs_ipc_mode "$qs_mode" || true
}

cmd_start() {
    local theme stack
    theme="$(desktop_active_theme)"
    stack="$(desktop_theme_stack "$theme")"
    has_hypr_session || exit 0

    if [ "$stack" = "quickshell" ]; then
        stop_waybar_stack
        start_quickshell_stack "$theme" "start"
    else
        stop_quickshell_stack
        start_waybar_stack "start"
    fi
}

cmd_restart() {
    local theme stack
    theme="$(desktop_active_theme)"
    stack="$(desktop_theme_stack "$theme")"
    has_hypr_session || exit 0

    if [ "$stack" = "quickshell" ]; then
        stop_waybar_stack
        start_quickshell_stack "$theme" "restart"
    else
        stop_quickshell_stack
        start_waybar_stack "restart"
    fi
}

cmd_switch() {
    local prev_stack="${1:-}" new_stack="${2:-}" theme qs_mode
    theme="$(desktop_active_theme)"
    [ -n "$new_stack" ] || new_stack="$(desktop_theme_stack "$theme")"
    [ -n "$prev_stack" ] || prev_stack="$new_stack"
    has_hypr_session || exit 0

    if [ "$prev_stack" = "$new_stack" ]; then
        if [ "$new_stack" = "quickshell" ]; then
            qs_mode="$(qs_mode_for_theme "$theme")"
            if pgrep -x qs >/dev/null 2>&1 && apply_qs_ipc_mode "$qs_mode"; then
                return 0
            fi
            start_quickshell_stack "$theme" "start"
        else
            start_waybar_stack "restart"
        fi
        return 0
    fi

    if [ "$new_stack" = "quickshell" ]; then
        stop_waybar_stack
        start_quickshell_stack "$theme" "start"
    else
        stop_quickshell_stack
        start_waybar_stack "start"
    fi
}

cmd_reload_fonts() {
    local theme stack pid runtime
    theme="$(desktop_active_theme)"
    stack="$(desktop_theme_stack "$theme")"
    has_hypr_session || exit 0

    if [ "$stack" = "quickshell" ]; then
        if pgrep -x qs >/dev/null 2>&1 && command -v qs >/dev/null 2>&1; then
            qs ipc call system refresh >/dev/null 2>&1 || true
        fi
        return 0
    fi

    pkill -x waybar >/dev/null 2>&1 || true
    wait_proc_gone waybar
    if [ -x "$SCRIPT_DIR/start-waybar.sh" ]; then
        setsid "$SCRIPT_DIR/start-waybar.sh" >/dev/null 2>&1 </dev/null &
    fi

    sync_swaync_stack "restart"

    runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    if [ -r "$runtime/hypr-desktop-widgets.pid" ]; then
        pid="$(tr -d '[:space:]' <"$runtime/hypr-desktop-widgets.pid" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill -USR1 "$pid" >/dev/null 2>&1 || true
        fi
    fi
}

cmd_status() {
    local theme stack active_proc="ninguno"
    theme="$(desktop_active_theme)"
    stack="$(desktop_theme_stack "$theme")"
    if pgrep -x qs >/dev/null 2>&1 || pgrep -x quickshell >/dev/null 2>&1; then
        active_proc="quickshell"
    elif pgrep -x waybar >/dev/null 2>&1; then
        active_proc="waybar"
    fi
    printf 'theme=%s stack=%s running=%s config=%s\n' "$theme" "$stack" "$active_proc" "$CONFIG_HOME"
}

case "${1:-}" in
    --start)
        cmd_start
        ;;
    --restart)
        cmd_restart
        ;;
    --switch)
        shift
        cmd_switch "${1:-}" "${2:-}"
        ;;
    --reload-fonts)
        cmd_reload_fonts
        ;;
    --status)
        cmd_status
        ;;
    *)
        echo "Uso: $(basename "$0") {--start|--restart|--switch <prev> <new>|--reload-fonts|--status}" >&2
        exit 2
        ;;
esac
