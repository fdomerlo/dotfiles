#!/usr/bin/env bash
# ==============================================================================
# Controla los widgets flotantes opcionales de escritorio (desktop-widgets-gtk.py).
#
# Por defecto los widgets están desactivados (0 MB en RAM al iniciar sesión).
# Al ocultarlos se termina el proceso daemon; al activarlos se lanza bajo demanda.
#
# Uso:
#   widgets-toggle.sh [toggle|show|hide|status|alerts-test|edit]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
WIDGETS_CFG="$CONFIG_HOME/hypr/widgets.json"
PID_FILE="$RUNTIME_DIR/hypr-desktop-widgets.pid"

action="${1:-toggle}"

is_daemon_running() {
    local pid=""
    if [ -r "$PID_FILE" ]; then
        pid="$(tr -d '[:space:]' <"$PID_FILE" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' >/dev/null 2>&1
}

stop_daemon() {
    local pid=""
    if [ -r "$PID_FILE" ]; then
        pid="$(tr -d '[:space:]' <"$PID_FILE" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
        fi
        rm -f "$PID_FILE"
    fi
    for pid in $(pgrep -f '^(/usr/bin/)?python3? [^ ]*desktop-widgets-gtk\.py' 2>/dev/null || true); do
        [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
    done
}

signal_daemon() {
    local sig="$1" pid=""
    if [ -r "$PID_FILE" ]; then
        pid="$(tr -d '[:space:]' <"$PID_FILE" 2>/dev/null || true)"
    fi
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        kill "-$sig" "$pid" 2>/dev/null || true
        return 0
    fi
    return 1
}

update_gtk_cfg() {
    local mode="$1" running_flag="${2:-0}"
    python3 - "$WIDGETS_CFG" "$mode" "$running_flag" <<'PY'
import json
import os
import sys

path, mode, running_flag = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
data = {
    "showDesktopWidgets": False,
    "desktopWidgetsMonitor": "secondary",
    "desktopWidgetsPosition": "right",
    "desktopWidgetsLayout": "bento",
    "alertsEnabled": True,
    "desktopWidgetsMarginX": 14,
    "desktopWidgetsMarginY": 60,
}
try:
    with open(path, "r", encoding="utf-8") as f:
        loaded = json.load(f)
    if isinstance(loaded, dict):
        data.update(loaded)
except Exception:
    pass

if mode == "show":
    data["showDesktopWidgets"] = True
elif mode == "hide":
    data["showDesktopWidgets"] = False
elif mode == "status":
    visible = bool(data.get("showDesktopWidgets", False)) and running_flag
    print(json.dumps({
        "visible": visible,
        "running": running_flag,
        "position": data.get("desktopWidgetsPosition", "right"),
        "layout": data.get("desktopWidgetsLayout", "bento"),
        "monitor": data.get("desktopWidgetsMonitor", "secondary"),
        "marginX": data.get("desktopWidgetsMarginX", 14),
        "marginY": data.get("desktopWidgetsMarginY", 60),
        "alertsEnabled": bool(data.get("alertsEnabled", True)),
    }))
    sys.exit(0)

os.makedirs(os.path.dirname(path), exist_ok=True)
tmp = f"{path}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
os.replace(tmp, path)
PY
}

ensure_layer_shell_available() {
    if python3 -c 'import gi; gi.require_version("Gtk4LayerShell", "1.0")' >/dev/null 2>&1; then
        return 0
    fi
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u normal -a Sistema -t 6000 \
            "Widgets opcionales no instalados" \
            "Instalá el paquete opcional: sudo apt install gir1.2-gtk4layershell-1.0" || true
    fi
    echo "Falta el paquete opcional gir1.2-gtk4layershell-1.0" >&2
    return 1
}

start_widgets() {
    ensure_layer_shell_available || exit 1
    update_gtk_cfg show 1
    if ! signal_daemon USR1; then
        if [ -x "$SCRIPT_DIR/desktop-widgets-gtk.py" ]; then
            setsid "$SCRIPT_DIR/desktop-widgets-gtk.py" >/dev/null 2>&1 </dev/null &
        else
            echo "No se encontró $SCRIPT_DIR/desktop-widgets-gtk.py" >&2
            exit 1
        fi
    fi
}

stop_widgets() {
    update_gtk_cfg hide 0
    stop_daemon
}

case "$action" in
    status)
        if is_daemon_running; then
            update_gtk_cfg status 1
        else
            update_gtk_cfg status 0
        fi
        ;;
    edit)
        ensure_layer_shell_available || exit 1
        if [ -x "$SCRIPT_DIR/desktop-widgets-gtk.py" ]; then
            setsid "$SCRIPT_DIR/desktop-widgets-gtk.py" --edit-layout >/dev/null 2>&1 </dev/null &
        else
            echo "No se encontró $SCRIPT_DIR/desktop-widgets-gtk.py" >&2
            exit 1
        fi
        ;;
    alerts-test)
        if ! signal_daemon USR2; then
            command -v notify-send >/dev/null 2>&1 && \
                notify-send -u critical -a Sistema -t 6000 \
                    "Prueba de alerta de telemetría" \
                    "SwayNC listo (widgets de escritorio desactivados)." || true
        fi
        ;;
    show)
        start_widgets
        ;;
    hide)
        stop_widgets
        ;;
    toggle)
        if is_daemon_running; then
            stop_widgets
        else
            start_widgets
        fi
        ;;
    *)
        echo "Uso: $(basename "$0") {toggle|show|hide|status|alerts-test|edit}" >&2
        exit 2
        ;;
esac
