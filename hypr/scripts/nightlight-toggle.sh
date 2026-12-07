#!/usr/bin/env bash
# ==============================================================================
# Luz nocturna (filtro de luz azul) con `hyprsunset` bajo demanda.
#
# Uso:
#   nightlight-toggle.sh    # alterna entre 4000K (cálido) y apagado (neutro)
#
# `hyprsunset` se lanza solo al activar la luz nocturna y se cierra al
# desactivarla, evitando mantener un shader CTM permanente sobre el compositor.
# El estado real queda en $XDG_RUNTIME_DIR/hypr-nightlight.state.
# ==============================================================================
set -euo pipefail

RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
STATE="$RUNTIME/hypr-nightlight.state"
WARM=4000

notify() {
    command -v notify-send >/dev/null 2>&1 &&
        notify-send -a Hyprland "$@" 2>/dev/null || true
}

signal_bars() {
    pkill -RTMIN+12 waybar 2>/dev/null || true
}

if ! command -v hyprsunset >/dev/null 2>&1; then
    notify "Luz nocturna" "Falta hyprsunset"
    exit 1
fi

if [ -f "$STATE" ] || pgrep -x hyprsunset >/dev/null 2>&1; then
    pkill -x hyprsunset 2>/dev/null || true
    rm -f "$STATE"
    signal_bars
    notify "Luz nocturna desactivada" "Neutro"
else
    setsid hyprsunset -t "$WARM" >/dev/null 2>&1 </dev/null &
    for _ in $(seq 1 20); do
        pgrep -x hyprsunset >/dev/null 2>&1 && break
        sleep 0.05
    done
    : >"$STATE"
    signal_bars
    notify "Luz nocturna activada" "${WARM}K"
fi
