#!/usr/bin/env bash
# ==============================================================================
# Menú rápido de Apariencia estilo Quickshell (Fuzzel, 0 MB en reposo).
#
# Reúne en un solo paso:
#   - Alternar Claro ↔ Oscuro en la familia activa
#   - Modo de Smart Gaps (Automático vs Siempre Isla)
#   - Siguiente wallpaper y luz nocturna
#   - Selector directo de todos los temas disponibles
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
THEMES_DIR="$HYPR_DIR/themes"
ACTIVE_LINK="$THEMES_DIR/active"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"

command -v fuzzel >/dev/null 2>&1 || {
    echo "Error: fuzzel no está instalado" >&2
    exit 1
}

current_theme="atlas-dark"
if [ -L "$ACTIVE_LINK" ]; then
    current_theme="$(basename "$(readlink "$ACTIVE_LINK")")"
fi

case "$current_theme" in
    *light*) polarity_action="Cambiar a modo Oscuro" ;;
    *)       polarity_action="Cambiar a modo Claro" ;;
esac

sg_mode="auto"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch) sg_mode="isla" ;;
    esac
fi

if [ "$sg_mode" = "isla" ]; then
    mark_auto="○"
    mark_isla="●"
else
    mark_auto="●"
    mark_isla="○"
fi

nl_state="${XDG_RUNTIME_DIR:-/tmp}/hypr-nightlight.state"
if [ -f "$nl_state" ] && grep -qx 'on' "$nl_state" 2>/dev/null; then
    nl_label="Desactivar luz nocturna (4000K)"
else
    nl_label="Activar luz nocturna (4000K)"
fi

menu_items() {
    printf '󰔎  %s (%s)\n' "$polarity_action" "$current_theme"
    printf '󰕮  %s Smart Gaps: Automático (1 ventana sin márgenes)\n' "$mark_auto"
    printf '󰝘  %s Smart Gaps: Siempre Isla (gaps y barra flotante)\n' "$mark_isla"
    printf '󰸨  Siguiente wallpaper (Super+W)\n'
    printf '󰖔  %s\n' "$nl_label"
    while IFS= read -r t; do
        [ -n "$t" ] || continue
        if [ "$t" = "$current_theme" ]; then
            printf '󰏘  ● Tema: %s (activo)\n' "$t"
        else
            printf '󰏘  ○ Tema: %s\n' "$t"
        fi
    done < <(find "$THEMES_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort)
}

choice="$(menu_items | fuzzel --dmenu --prompt "Apariencia (${current_theme}): " --width 54 --lines 14 2>/dev/null || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰔎  "*)
        exec "$SCRIPT_DIR/theme-switch.sh" toggle-polarity
        ;;
    *"Smart Gaps: Automático"*)
        exec "$SCRIPT_DIR/smart-gaps-sync.sh" auto
        ;;
    *"Smart Gaps: Siempre Isla"*)
        exec "$SCRIPT_DIR/smart-gaps-sync.sh" isla
        ;;
    "󰸨  "*)
        exec "$SCRIPT_DIR/wallpaper.sh" --next
        ;;
    "󰖔  "*)
        exec "$SCRIPT_DIR/nightlight-toggle.sh"
        ;;
    "󰏘  "*"Tema: "*)
        selected="${choice#*Tema: }"
        selected="${selected% (activo)}"
        exec "$SCRIPT_DIR/theme-switch.sh" "$selected"
        ;;
esac
