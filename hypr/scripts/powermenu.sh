#!/usr/bin/env bash
# ==============================================================================
# Menú visual de sesión y energía para Hyprland (Rofi 2.0)
#
# Muestra 5 botones horizontales con iconos (Bloquear, Cerrar sesión, Suspender,
# Reiniciar en amarillo/ámbar y Apagar en rojo) y exige confirmación explícita
# antes de ejecutar cualquier acción.
# ==============================================================================
set -euo pipefail

command -v rofi >/dev/null 2>&1 || exit 1

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ACTIVE_LINK="$(cd "$SCRIPT_DIR/.." && pwd)/themes/active"
THEME="${XDG_CONFIG_HOME:-$HOME/.config}/rofi/powermenu.rasi"

# Cerrar fuzzel si estuviera abierto y alternar si este powermenu ya está visible.
pkill -x fuzzel 2>/dev/null || true
if pids="$(pgrep -x rofi 2>/dev/null)"; then
    was_powermenu=0
    for pid in $pids; do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "powermenu.rasi"; then
            was_powermenu=1
        fi
        kill "$pid" 2>/dev/null || true
    done
    [ "$was_powermenu" -eq 1 ] && exit 0
fi

read -r HOST_NAME </proc/sys/kernel/hostname 2>/dev/null || HOST_NAME="workstation"
HOST_NAME="${HOST_NAME%%.*}"

active_theme=""
if [ -L "$ACTIVE_LINK" ]; then
    active_theme="$(basename "$(readlink "$ACTIVE_LINK")")"
fi
case "$active_theme" in
    init-hud)
        LABEL_FONT="JetBrains Mono 12px"
        ;;
    folio-dark|folio-light|soft-dark|soft-light)
        LABEL_FONT="Atkinson Hyperlegible 14px"
        ;;
    *)
        LABEL_FONT="Inter 13px"
        ;;
esac

card_markup() {
    local glyph="$1" label="$2"
    printf "<span font_desc='Symbols Nerd Font 26'>%s</span>\n<span font_desc='%s' weight='bold'>%s</span>" \
        "$glyph" "$LABEL_FONT" "$label"
}

run_rofi_grid() {
    rofi \
        -no-config \
        -dmenu \
        -i \
        -no-custom \
        -markup-rows \
        -format i \
        -sep '|' \
        -kb-move-char-back "Control+b" \
        -kb-move-char-forward "Control+f" \
        -kb-row-left "Left,ISO_Left_Tab" \
        -kb-row-right "Right,Tab" \
        -kb-mode-next "" \
        -kb-mode-previous "" \
        -kb-row-tab "" \
        -kb-element-next "" \
        -kb-element-prev "" \
        -hover-select \
        -me-select-entry "" \
        -me-accept-entry "MousePrimary" \
        -theme "$THEME" \
        "$@"
}

show_main_menu() {
    local header options
    header="<b>Sesión y energía · ${HOST_NAME}</b>"$'\n'"<span size='small' alpha='72%'>← / → elegir · Enter confirmar · Esc cerrar</span>"
    options="$(printf '%s|%s|%s|%s|%s' \
        "$(card_markup '󰌾' 'Bloquear')" \
        "$(card_markup '󰍃' 'Cerrar sesión')" \
        "$(card_markup '󰤄' 'Suspender')" \
        "$(card_markup '󰑐' 'Reiniciar')" \
        "$(card_markup '󰐥' 'Apagar')")"

    printf '%s' "$options" | run_rofi_grid \
        -p "Sesión" \
        -mesg "$header" \
        -selected-row 0 \
        -a 3 \
        -u 4 || true
}

confirm_action() {
    local title="$1" subtitle="$2" confirm_label="$3" confirm_glyph="$4" tone="${5:-normal}"
    local header options idx
    local -a tone_args=()

    case "$tone" in
        urgent) tone_args=(-u 1) ;;
        active) tone_args=(-a 1) ;;
    esac

    header="<b>${title}</b>"$'\n'"<span size='small' alpha='72%'>${subtitle}</span>"
    options="$(printf '%s|%s' \
        "$(card_markup '󰜺' 'Cancelar')" \
        "$(card_markup "$confirm_glyph" "$confirm_label")")"

    idx="$(printf '%s' "$options" | run_rofi_grid \
        -p "Confirmar" \
        -mesg "$header" \
        -selected-row 0 \
        -theme-str 'window { width: 420px; } listview { columns: 2; lines: 1; }' \
        "${tone_args[@]}" || true)"

    [ "$idx" = "1" ]
}

choice="$(show_main_menu)"
[ -n "$choice" ] || exit 0

case "$choice" in
    0)
        if confirm_action "¿Bloquear pantalla?" "La sesión seguirá activa bajo llave." "Bloquear" "󰌾" "normal"; then
            pidof hyprlock || exec hyprlock
        fi
        ;;
    1)
        if confirm_action "¿Cerrar sesión de Hyprland?" "Se cerrarán todas las ventanas abiertas." "Cerrar sesión" "󰍃" "normal"; then
            hyprctl dispatch 'hl.dsp.exit()'
        fi
        ;;
    2)
        if confirm_action "¿Suspender el equipo?" "Se guardará la sesión en RAM." "Suspender" "󰤄" "normal"; then
            systemctl suspend
        fi
        ;;
    3)
        if confirm_action "¿Reiniciar el equipo?" "Se cerrará la sesión actual y se reiniciará el sistema." "Reiniciar" "󰑐" "active"; then
            systemctl reboot
        fi
        ;;
    4)
        if confirm_action "¿Apagar el equipo?" "Se cerrará la sesión actual y se apagará el sistema." "Apagar" "󰐥" "urgent"; then
            systemctl poweroff
        fi
        ;;
esac
