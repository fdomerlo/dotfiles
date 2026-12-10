#!/usr/bin/env bash
# ==============================================================================
# Lanza un TUI en kitty flotante, centrado y al 85% del monitor enfocado.
#
# Uso:
#   tui-float.sh <comando> [args...]
#
# Hyprland aplica float/center/dim_around mediante la clase «tui-float». Para
# garantizar el tamaño inicial desde el primer frame (de forma portable entre
# estaciones), se calcula el porcentaje del monitor enfocado y se pasa con
# -o initial_window_width/height.
#
# El porcentaje se puede ajustar por invocación con TUI_FLOAT_PCT.
# La etiqueta de la barra Init-HUD se puede fijar con TUI_FLOAT_TITLE; por
# defecto se usa el nombre del comando en mayúsculas.
# ==============================================================================
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: $0 <comando> [args...]" >&2
    exit 2
fi

pct="${TUI_FLOAT_PCT:-85}"
label="${TUI_FLOAT_TITLE:-$(basename -- "$1")}"
mw=""
mh=""
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    read -r mw mh <<<"$(hyprctl monitors -j |
        jq -r '.[] | select(.focused) | "\(.width) \(.height)"' | head -n1)"
fi

args=(--class=tui-float --title="◈ ${label^^}")
if [[ "${mw:-}" =~ ^[0-9]+$ ]] && [[ "${mh:-}" =~ ^[0-9]+$ ]]; then
    args+=(
        -o remember_window_size=no
        -o "initial_window_width=$((mw * pct / 100))"
        -o "initial_window_height=$((mh * pct / 100))"
    )
fi

exec "${TUI_FLOAT_TERMINAL:-kitty}" "${args[@]}" -- "$@"
