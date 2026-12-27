#!/usr/bin/env bash
# ==============================================================================
# Controla los widgets flotantes de escritorio y alertas para el stack activo
# (Waybar/GTK4 o Quickshell) manteniendo ambos stacks desacoplados.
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

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

action="${1:-toggle}"
stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    case "$action" in
        toggle)      exec qs ipc call widgets toggle ;;
        show)        exec qs ipc call widgets show ;;
        hide)        exec qs ipc call widgets hide ;;
        status)      exec qs ipc call widgets status ;;
        alerts-test) exec qs ipc call alerts test ;;
        edit)
            command -v notify-send >/dev/null 2>&1 && \
                notify-send -a Sistema -t 4500 \
                    "Editor Bento no disponible en Quickshell" \
                    "La edición visual de tarjetas aplica a temas GTK4/Waybar (init-dark)." || true
            exit 0
            ;;
    esac
fi

update_gtk_cfg() {
    local mode="$1"
    python3 - "$WIDGETS_CFG" "$mode" <<'PY'
import json
import os
import sys

path, mode = sys.argv[1], sys.argv[2]
data = {
    "showDesktopWidgets": True,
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

if mode == "toggle":
    data["showDesktopWidgets"] = not bool(data.get("showDesktopWidgets", True))
elif mode == "show":
    data["showDesktopWidgets"] = True
elif mode == "hide":
    data["showDesktopWidgets"] = False
elif mode == "status":
    print(json.dumps({
        "visible": bool(data.get("showDesktopWidgets", True)),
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

case "$action" in
    status)
        update_gtk_cfg status
        ;;
    edit)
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
                    "SwayNC listo (daemon de widgets aún no iniciado)." || true
        fi
        ;;
    toggle|show|hide)
        update_gtk_cfg "$action"
        if ! signal_daemon USR1; then
            if [ -x "$SCRIPT_DIR/desktop-widgets-gtk.py" ]; then
                setsid "$SCRIPT_DIR/desktop-widgets-gtk.py" >/dev/null 2>&1 </dev/null &
            fi
        fi
        ;;
    *)
        echo "Uso: $(basename "$0") {toggle|show|hide|status|alerts-test|edit}" >&2
        exit 2
        ;;
esac
