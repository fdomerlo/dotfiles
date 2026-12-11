#!/usr/bin/env bash
# Inicia Waybar cuando los sockets IPC de Hyprland ya existen.
#
# `exec-once` puede lanzar Waybar antes de que Hyprland cree
# $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/{.socket.sock,.socket2.sock}.
# En esa carrera los módulos hyprland/* no conectan y, según el timing, Waybar
# puede no llegar a mostrarse. Esperar ambos sockets hace el arranque estable.

set -u

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
SIG="${HYPRLAND_INSTANCE_SIGNATURE:-}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

if [ -r "$SCRIPT_DIR/lib-desktop.sh" ]; then
    # shellcheck source=hypr/scripts/lib-desktop.sh
    source "$SCRIPT_DIR/lib-desktop.sh"
fi

if [ -z "$SIG" ]; then
    echo "start-waybar: HYPRLAND_INSTANCE_SIGNATURE no está definido" >&2
    exit 1
fi

SOCK_DIR="$RUNTIME/hypr/$SIG"

# Espera hasta 5 s a que existan el socket de comandos y el de eventos.
for _ in $(seq 1 100); do
    if [ -S "$SOCK_DIR/.socket.sock" ] && [ -S "$SOCK_DIR/.socket2.sock" ]; then
        break
    fi
    sleep 0.05
done

if [ ! -S "$SOCK_DIR/.socket.sock" ] || [ ! -S "$SOCK_DIR/.socket2.sock" ]; then
    echo "start-waybar: los sockets IPC de Hyprland no aparecieron en $SOCK_DIR" >&2
fi

# Reparar el arranque de audio antes de que Waybar conecte el módulo
# pulseaudio: si WirePlumber dejó solo Dummy Output, se reinicia una vez.
"$CONFIG_HOME/hypr/scripts/audio-init.sh" || true

# Si systemd u otra instancia ya lo arrancó, no duplicar la barra.
if pgrep -x waybar >/dev/null 2>&1; then
    exit 0
fi

# Al matar Waybar, sus suscripciones continuas pueden quedar huérfanas (PPID 1).
# Limpiarlas evita acumular procesos por cada reinicio.
for pattern in '^swaync-client -swb$' '^playerctl -F metadata '; do
    for pid in $(pgrep -f "$pattern" 2>/dev/null); do
        [ "$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')" = "1" ] && kill "$pid" 2>/dev/null || true
    done
done

# En modo "isla" (Smart Gaps desactivadas), conservar la barra en estilo isla
# flotante incluso con una sola ventana (.solo), manteniendo .fullscreen acoplada.
SG_MODE=0
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch) SG_MODE=1 ;;
    esac
fi

FONT_SCALE="1.00"
NEEDS_FONT_SCALE=0
if declare -F desktop_font_scale >/dev/null 2>&1; then
    FONT_SCALE="$(desktop_font_scale)"
    if desktop_font_scale_active "$FONT_SCALE"; then
        NEEDS_FONT_SCALE=1
    fi
fi

USE_RUNTIME=0
if [ "$SG_MODE" -eq 1 ] || [ "$NEEDS_FONT_SCALE" -eq 1 ]; then
    USE_RUNTIME=1
fi

if [ "$USE_RUNTIME" -eq 1 ] && [ -r "$CONFIG_HOME/waybar/style.css" ]; then
    RUNTIME_CSS="$CONFIG_HOME/waybar/runtime-style.css"
    desktop_scale_css_stream "$FONT_SCALE" "$SG_MODE" <"$CONFIG_HOME/waybar/style.css" >"$RUNTIME_CSS"
    exec waybar -s "$RUNTIME_CSS" "$@"
fi

# Escala 1.00x (o sin modo isla): la barra usa el CSS fuente y no debe quedar
# un runtime-style.css huérfano de una escala anterior.
if [ -e "$CONFIG_HOME/waybar/runtime-style.css" ]; then
    rm -f "$CONFIG_HOME/waybar/runtime-style.css"
fi

exec waybar "$@"
