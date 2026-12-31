#!/usr/bin/env bash
# ==============================================================================
# Menú rápido de Apariencia en Rofi 2.0 (hereda theme.rasi del tema activo).
#
# Reúne en un solo paso:
#   - Alternar Claro ↔ Oscuro en la familia activa
#   - Modo de Smart Gaps (Automático / Siempre Isla / Siempre Fija)
#   - Siguiente wallpaper, estilo de pantalla de bloqueo y luz nocturna
#   - Widgets flotantes opcionales bajo demanda y editor Bento
#   - Selector directo de todos los temas disponibles (stack Waybar)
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
current_pol="$(desktop_theme_polarity "$current_theme")"

if [ "$current_pol" = "light" ]; then
    polarity_action="Cambiar a modo Oscuro"
    active_col="#006c7f"
else
    polarity_action="Cambiar a modo Claro"
    active_col="#2de2e6"
fi

sg_mode="auto"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch|off|false|0) sg_mode="isla" ;;
        fija|fijo|fixed|dock)                  sg_mode="fija" ;;
    esac
fi

mark_auto="○"
mark_isla="○"
mark_fija="○"
case "$sg_mode" in
    isla)
        mark_isla="●"
        sg_short="Isla"
        ;;
    fija)
        mark_fija="●"
        sg_short="Fija"
        ;;
    *)
        mark_auto="●"
        sg_short="Auto"
        ;;
esac

nl_state="${XDG_RUNTIME_DIR:-/tmp}/hypr-nightlight.state"
if [ -f "$nl_state" ] && grep -qx 'on' "$nl_state" 2>/dev/null; then
    nl_label="Desactivar luz nocturna (4000K)"
    nl_short="ON"
else
    nl_label="Activar luz nocturna (4000K)"
    nl_short="OFF"
fi

w_short="OFF"
w_label="Mostrar widgets de escritorio (opcional)"
if [ -x "$SCRIPT_DIR/widgets-toggle.sh" ]; then
    w_json="$("$SCRIPT_DIR/widgets-toggle.sh" status 2>/dev/null || true)"
    if printf '%s' "$w_json" | grep -qE '"visible"[[:space:]]*:[[:space:]]*true'; then
        w_short="ON"
        w_label="Ocultar widgets de escritorio"
    fi
fi

lock_cur="auto"
if [ -x "$SCRIPT_DIR/lockscreen-switch.sh" ]; then
    lock_cur="$("$SCRIPT_DIR/lockscreen-switch.sh" current-id 2>/dev/null || echo "auto")"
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
add_row "󰘸  ${mark_fija} Barra: Siempre Fija   <span alpha='55%' size='small'>[pegada al borde]</span>" "sg_fija"
add_row "󰸨  Siguiente wallpaper   <span alpha='55%' size='small'>[Super+W]</span>" "wall_next"
if [ -x "$SCRIPT_DIR/lockscreen-switch.sh" ]; then
    add_row "󰌾  Pantalla de bloqueo   <span alpha='55%' size='small'>[${lock_cur}]</span>" "lock_menu"
fi
add_row "󰖔  ${nl_label}   <span alpha='55%' size='small'>[Super+Ctrl+N]</span>" "nightlight"
add_row "󰕮  ${w_label}   <span alpha='55%' size='small'>[${w_short}]</span>" "widgets_toggle"
if [ -x "$SCRIPT_DIR/widgets-toggle.sh" ]; then
    add_row "󰙵  Editar distribución de widgets   <span alpha='55%' size='small'>[Bento FUI]</span>" "widgets_edit"
fi

while IFS='|' read -r t _ _ label _; do
    [ -n "$t" ] || continue
    if [ "$t" = "$current_theme" ]; then
        if [ "$current_theme" = "hud-dark" ] || [ "$current_theme" = "hud-light" ]; then
            add_row "󰏘  ● Tema: ${t}   <span alpha='60%' size='small'>[${label}]</span>   <span foreground='${active_col}' size='small'>[ACTIVO]</span>" "theme:${t}"
        else
            add_row "󰏘  ● Tema: ${t}   <span alpha='60%' size='small'>[${label}]</span>   <span alpha='65%' size='small'>[activo]</span>" "theme:${t}"
        fi
    else
        add_row "󰏘  ○ Tema: ${t}   <span alpha='55%' size='small'>[${label}]</span>" "theme:${t}"
    fi
done < <("$SCRIPT_DIR/theme-switch.sh" list-meta)

case "$current_theme" in
    hud-dark|hud-light)
        header_tag="◈ HUD // APPEARANCE_CFG  ::  THEME [ ${current_theme^^} ]  ::  GAPS [ ${sg_short^^} ]"
        mesg_text="<span size='small'>SECTOR: <b>VISUAL_SYS</b>  //  GAPS: <b>${sg_short^^}</b>  //  NIGHTLIGHT: <b>${nl_short}</b></span>"
        theme_override="window { width: 640px; height: 660px; }
mainbox { children: [ \"textbox-header\", \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; }
textbox-header { content: \"${header_tag}\"; }
entry { placeholder: \"FILTER // TEMA · SMART GAPS · LOCKSCREEN · WALLPAPER...\"; }
listview { lines: 13; fixed-height: true; dynamic: false; }
textbox-hints { content: \"◈ [ ↑/↓ ] SELECT   //   [ ENTER ] APPLY   //   [ ESC ] ABORT\"; }"
        ;;
    retro-*)
        mesg_text="<b>Apariencia</b> · Tema: ${current_theme} · Gaps: ${sg_short} · Luz nocturna: ${nl_short}"
        theme_override="window { location: south east; anchor: south east; x-offset: -14px; y-offset: -4px; width: 620px; height: 700px; } mainbox { children: [ \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; } entry { placeholder: \"Filtrar tema, polaridad, lockscreen, gaps o wallpaper...\"; } listview { lines: 13; fixed-height: true; dynamic: false; } textbox-hints { content: \"↑ / ↓ elegir   ·   Enter aplicar   ·   Esc cerrar\"; }"
        ;;
    *)
        mesg_text="<b>Apariencia</b> · Tema: ${current_theme} · Gaps: ${sg_short} · Luz nocturna: ${nl_short}"
        theme_override="window { width: 620px; height: 700px; } mainbox { children: [ \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; } entry { placeholder: \"Filtrar tema, polaridad, lockscreen, gaps o wallpaper...\"; } listview { lines: 13; fixed-height: true; dynamic: false; } textbox-hints { content: \"↑ / ↓ elegir   ·   Enter aplicar   ·   Esc cerrar\"; }"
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
    sg_fija)
        exec "$SCRIPT_DIR/smart-gaps-sync.sh" fija
        ;;
    wall_next)
        exec "$SCRIPT_DIR/wallpaper.sh" --next
        ;;
    lock_menu)
        exec "$SCRIPT_DIR/lockscreen-switch.sh" menu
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
    theme:*)
        exec "$SCRIPT_DIR/theme-switch.sh" "${action#theme:}"
        ;;
esac
