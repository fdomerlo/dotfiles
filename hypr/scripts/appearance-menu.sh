#!/usr/bin/env bash
# ==============================================================================
# Menú rápido de Apariencia en Rofi 2.0 (hereda theme.rasi del tema activo).
#
# Reúne en un solo paso:
#   - Alternar Claro ↔ Oscuro en la familia activa
#   - Modo de Smart Gaps (Automático vs Siempre Isla)
#   - Siguiente wallpaper y luz nocturna
#   - Selector directo de todos los temas disponibles (Waybar y Quickshell)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"
ROFI_THEME="$CONFIG_HOME/rofi/theme.rasi"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

command -v rofi >/dev/null 2>&1 || {
    echo "Error: rofi no está instalado" >&2
    exit 1
}

# Cerrar fuzzel u otro menú de rofi previo para evitar solapamientos de foco.
pkill -x fuzzel 2>/dev/null || true
if pids="$(pgrep -x rofi 2>/dev/null)"; then
    was_appearance=0
    for pid in $pids; do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "Apariencia"; then
            was_appearance=1
        fi
        kill "$pid" 2>/dev/null || true
    done
    [ "$was_appearance" -eq 1 ] && exit 0
fi

current_theme="$(desktop_active_theme)"
current_stack="$(desktop_active_stack)"
current_pol="$(desktop_theme_polarity "$current_theme")"
font_scale="$(desktop_font_scale)"
base_pt="$(desktop_theme_prop "FONT_UI_PT" "$current_theme" "9.75")"
eff_pt="$(desktop_scaled_pt "$base_pt" "$font_scale")"

if [ "$current_pol" = "light" ]; then
    polarity_action="Cambiar a modo Oscuro"
    active_col="#00768a"
else
    polarity_action="Cambiar a modo Claro"
    active_col="#2de2e6"
fi

sg_mode="auto"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch) sg_mode="isla" ;;
    esac
fi

if [ "$sg_mode" = "isla" ]; then
    mark_auto="○"
    mark_isla="●"
    sg_short="Isla"
else
    mark_auto="●"
    mark_isla="○"
    sg_short="Auto"
fi

nl_state="${XDG_RUNTIME_DIR:-/tmp}/hypr-nightlight.state"
if [ -f "$nl_state" ] && grep -qx 'on' "$nl_state" 2>/dev/null; then
    nl_label="Desactivar luz nocturna (4000K)"
    nl_short="ON"
else
    nl_label="Activar luz nocturna (4000K)"
    nl_short="OFF"
fi

w_short="ON"
w_label="Ocultar widgets de escritorio"
if [ -x "$SCRIPT_DIR/widgets-toggle.sh" ]; then
    w_json="$("$SCRIPT_DIR/widgets-toggle.sh" status 2>/dev/null || true)"
    if printf '%s' "$w_json" | grep -qE '"visible"[[:space:]]*:[[:space:]]*false'; then
        w_short="OFF"
        w_label="Mostrar widgets de escritorio"
    fi
fi

declare -a ROW_LABELS=()
declare -a ROW_ACTIONS=()

add_row() {
    ROW_LABELS+=("$1")
    ROW_ACTIONS+=("$2")
}

add_row "󰔎  ${polarity_action}   <span alpha='55%' size='small'>[${current_theme}]</span>" "toggle_polarity"
add_row "󰕮  ${mark_auto} Smart Gaps: Automático   <span alpha='55%' size='small'>[1 ventana sin márgenes]</span>" "sg_auto"
add_row "󰝘  ${mark_isla} Smart Gaps: Siempre Isla   <span alpha='55%' size='small'>[gaps y barra flotante]</span>" "sg_isla"
add_row "󰸨  Siguiente wallpaper   <span alpha='55%' size='small'>[Super+W]</span>" "wall_next"
add_row "󰖔  ${nl_label}   <span alpha='55%' size='small'>[Super+Ctrl+N]</span>" "nightlight"
add_row "󰕮  ${w_label}   <span alpha='55%' size='small'>[${w_short}]</span>" "widgets_toggle"
if [ "$current_stack" != "quickshell" ] && [ -x "$SCRIPT_DIR/widgets-toggle.sh" ]; then
    add_row "󰙵  Editar distribución de widgets   <span alpha='55%' size='small'>[Bento FUI]</span>" "widgets_edit"
fi
if [ -x "$SCRIPT_DIR/typography.sh" ]; then
    add_row "󰛖  Escala tipográfica de estación   <span alpha='55%' size='small'>[${font_scale}x · ${eff_pt}pt]</span>" "typography_menu"
fi

while IFS='|' read -r t stack _ label _; do
    [ -n "$t" ] || continue
    if [ "$stack" = "quickshell" ]; then
        stack_tag="QS"
    else
        stack_tag="Waybar"
    fi
    if [ "$t" = "$current_theme" ]; then
        case "$current_theme" in
            init-hud|init-hud-light|qs-init-hud)
                add_row "󰏘  ● Tema: ${t}   <span alpha='60%' size='small'>[${stack_tag} · ${label}]</span>   <span foreground='${active_col}' size='small'>[ACTIVO]</span>" "theme:${t}"
                ;;
            *)
                add_row "󰏘  ● Tema: ${t}   <span alpha='60%' size='small'>[${stack_tag} · ${label}]</span>   <span alpha='65%' size='small'>[activo]</span>" "theme:${t}"
                ;;
        esac
    else
        add_row "󰏘  ○ Tema: ${t}   <span alpha='55%' size='small'>[${stack_tag} · ${label}]</span>" "theme:${t}"
    fi
done < <("$SCRIPT_DIR/theme-switch.sh" list-meta)

case "$current_theme" in
    init-hud|init-hud-light|qs-init-hud)
        header_tag="◈ INIT // APPEARANCE_CFG   ::   THEME [ ${current_theme^^} ]   ::   GAPS [ ${sg_short^^} ]"
        mesg_text="<span size='small'>SECTOR: <b>VISUAL_SYS</b>  //  GAPS: <b>${sg_short^^}</b>  //  NIGHTLIGHT: <b>${nl_short}</b></span>"
        theme_override="window { width: 640px; height: 700px; } mainbox { children: [ \"textbox-header\", \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; } textbox-header { content: \"${header_tag}\"; } entry { placeholder: \"FILTER // TEMA · SMART GAPS · WALLPAPER...\"; } listview { lines: 12; fixed-height: true; dynamic: false; } textbox-hints { content: \"◈ [ ↑/↓ ] SELECT   //   [ ENTER ] APPLY   //   [ ESC ] ABORT\"; }"
        ;;
    *)
        mesg_text="<b>Apariencia</b> · Tema: ${current_theme} · Gaps: ${sg_short} · Luz nocturna: ${nl_short}"
        theme_override="window { width: 620px; height: 700px; } mainbox { children: [ \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; } entry { placeholder: \"Filtrar tema, polaridad, gaps o wallpaper...\"; } listview { lines: 12; fixed-height: true; dynamic: false; } textbox-hints { content: \"↑ / ↓ elegir   ·   Enter aplicar   ·   Esc cerrar\"; }"
        ;;
esac

idx="$(
    rofi \
        -no-config \
        -dmenu \
        -i \
        -markup-rows \
        -format i \
        -p "Apariencia" \
        -mesg "$mesg_text" \
        -hover-select \
        -me-select-entry "" \
        -me-accept-entry "MousePrimary" \
        -kb-row-up "Up,Control+p" \
        -kb-row-down "Down,Control+n" \
        -theme "$ROFI_THEME" \
        -theme-str "$theme_override" \
        < <(printf '%s\n' "${ROW_LABELS[@]}") 2>/dev/null &
    rpid=$!
    if [ -x "$SCRIPT_DIR/rofi-focus-guard.py" ]; then
        "$SCRIPT_DIR/rofi-focus-guard.py" "$rpid" >/dev/null 2>&1 </dev/null &
    fi
    wait "$rpid" 2>/dev/null || true
)"

[ -n "$idx" ] || exit 0
action="${ROW_ACTIONS[$idx]:-}"
[ -n "$action" ] || exit 0

case "$action" in
    toggle_polarity)
        exec "$SCRIPT_DIR/theme-switch.sh" toggle-polarity
        ;;
    sg_auto)
        exec "$SCRIPT_DIR/smart-gaps-sync.sh" auto
        ;;
    sg_isla)
        exec "$SCRIPT_DIR/smart-gaps-sync.sh" isla
        ;;
    wall_next)
        exec "$SCRIPT_DIR/wallpaper.sh" --next
        ;;
    nightlight)
        exec "$SCRIPT_DIR/nightlight-toggle.sh"
        ;;
    widgets_toggle)
        exec "$SCRIPT_DIR/widgets-toggle.sh" toggle
        ;;
    widgets_edit)
        exec "$SCRIPT_DIR/widgets-toggle.sh" edit
        ;;
    typography_menu)
        exec "$SCRIPT_DIR/toggle-menu.sh" 'Tipografía' "$SCRIPT_DIR/typography.sh" menu
        ;;
    theme:*)
        exec "$SCRIPT_DIR/theme-switch.sh" "${action#theme:}"
        ;;
esac
