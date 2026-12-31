#!/usr/bin/env bash
# Inicia Waybar cuando los sockets IPC de Hyprland ya existen.
#
# `exec-once` puede lanzar Waybar antes de que Hyprland cree
# $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/{.socket.sock,.socket2.sock}.
# En esa carrera los módulos hyprland/* no conectan y, según el timing, Waybar
# puede no llegar a mostrarse. Esperar ambos sockets hace el arranque estable.

set -u

RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
SIG="${HYPRLAND_INSTANCE_SIGNATURE:-}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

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

# Limpiar runtime-style.css legado si quedó de una versión anterior.
rm -f "$CONFIG_HOME/waybar/runtime-style.css"

# Ajustar estilo de barra según smart-gaps.mode:
#   isla : conserva la barra flotante incluso con una sola ventana (.solo).
#   fija : mantiene la barra pegada al borde superior (estilo .solo) sin importar
#          cuántas ventanas haya en tiling.
SG_MODE="auto"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch|off|false|0) SG_MODE="isla" ;;
        fija|fijo|fixed|dock)                  SG_MODE="fija" ;;
    esac
fi

if [ "$SG_MODE" = "isla" ] && [ -r "$CONFIG_HOME/waybar/style.css" ]; then
    ISLAND_CSS="$CONFIG_HOME/waybar/island-style.css"
    rm -f "$CONFIG_HOME/waybar/fixed-style.css"
    sed 's/window#waybar\.solo > box/window#waybar.solo-disabled > box/g' \
        "$CONFIG_HOME/waybar/style.css" >"$ISLAND_CSS"
    exec waybar -s "$ISLAND_CSS" "$@"
elif [ "$SG_MODE" = "fija" ] && [ -r "$CONFIG_HOME/waybar/style.css" ]; then
    FIXED_CSS="$CONFIG_HOME/waybar/fixed-style.css"
    rm -f "$CONFIG_HOME/waybar/island-style.css"
    sed 's/window#waybar\.solo > box,/window#waybar > box,/g' \
        "$CONFIG_HOME/waybar/style.css" >"$FIXED_CSS"
    exec waybar -s "$FIXED_CSS" "$@"
fi

rm -f "$CONFIG_HOME/waybar/island-style.css" "$CONFIG_HOME/waybar/fixed-style.css"

exec waybar "$@"
