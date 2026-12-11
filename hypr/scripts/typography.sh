#!/usr/bin/env bash
# ==============================================================================
# Escala tipográfica local por estación (~/.config/hypr/typography.json).
#
# Permite ajustar el tamaño de fuente por máquina sin tocar el repositorio:
#   - GTK3/GTK4, GSettings/portales y Qt5/Qt6 (partiendo de FONT_UI_PT del tema)
#   - Kitty (~/.config/kitty/local.conf + SIGUSR1 en vivo)
#   - Waybar y SwayNC (runtime-style.css generado al vuelo sin romper symlinks)
#   - Widgets de escritorio Bento GTK4 (SIGUSR1 en vivo)
#
# Referencia de estación:
#   La base 1.00x es el diseño canónico (10 pt de UI en un panel ~100 PPI a
#   escala 1). FONT_UI_PT del tema ya incluye esa base; este factor es solo una
#   desviación de legibilidad: las alturas de layout no se escalan y las
#   escalas extremas pueden recortar contenido.
#
# Uso:
#   typography.sh [status]
#   typography.sh set <normal|large|small|FACTOR|+|-|Npt> [--no-reload]
#   typography.sh apply [--no-reload]
#   typography.sh menu
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TYPO_FILE="$CONFIG_HOME/hypr/typography.json"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

base_pt_for_active_theme() {
    local theme
    theme="$(desktop_active_theme)"
    desktop_theme_prop "FONT_UI_PT" "$theme" "10"
}

kitty_base_for_active_theme() {
    local theme kitty_conf base=""
    theme="$(desktop_active_theme)"
    kitty_conf="$HYPR_DIR/themes/$theme/kitty/kitty.conf"
    if [ -r "$kitty_conf" ]; then
        base="$(awk '/^[[:space:]]*font_size[[:space:]]+/ { print $2; exit }' "$kitty_conf" 2>/dev/null || true)"
    fi
    printf '%s\n' "${base:-10.0}"
}

read_preset_name() {
    local scale preset=""
    scale="$(desktop_font_scale)"
    if [ -r "$TYPO_FILE" ]; then
        if command -v jq >/dev/null 2>&1; then
            preset="$(jq -r '.preset // empty' "$TYPO_FILE" 2>/dev/null || true)"
        else
            preset="$(sed -nE 's/.*"preset"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$TYPO_FILE" | head -n1 || true)"
        fi
    fi
    if [ -z "$preset" ]; then
        preset="$(desktop_preset_label "$scale")"
    fi
    printf '%s\n' "$preset"
}

write_typography_cfg() {
    local scale="$1"
    local preset="$2"
    local tmp
    mkdir -p "$(dirname "$TYPO_FILE")"
    tmp="${TYPO_FILE}.tmp.$$"
    LC_ALL=C printf '{\n  "fontScale": %.2f,\n  "preset": "%s",\n  "scaleVersion": 2\n}\n' "$scale" "$preset" >"$tmp"
    mv -f "$tmp" "$TYPO_FILE"
}

apply_typography() {
    local reload="${1:-1}"
    if [ -x "$SCRIPT_DIR/theme-switch.sh" ]; then
        "$SCRIPT_DIR/theme-switch.sh" sync-apps >/dev/null 2>&1 || true
    fi
    if [ -x "$SCRIPT_DIR/session-gsettings.sh" ]; then
        "$SCRIPT_DIR/session-gsettings.sh" apply >/dev/null 2>&1 || true
    fi
    if [ "$reload" = "1" ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        pkill -USR1 -x kitty 2>/dev/null || true
        if [ -x "$SCRIPT_DIR/ui-stack-sync.sh" ]; then
            "$SCRIPT_DIR/ui-stack-sync.sh" --reload-fonts >/dev/null 2>&1 || true
        fi
    fi
}

resolve_target_scale_and_preset() {
    local arg="$1"
    local cur base_pt scale preset

    cur="$(desktop_font_scale)"
    base_pt="$(base_pt_for_active_theme)"

    case "${arg,,}" in
        normal|theme|base|default|reset|compact|comodo|cómodo)
            scale="1.00"
            preset="normal"
            ;;
        large|grande|gnome|adwaita)
            scale="1.10"
            preset="large"
            ;;
        small|pequena|pequeña|chico|chica)
            scale="0.90"
            preset="small"
            ;;
        xl|extra|grande+)
            scale="1.20"
            preset="custom"
            ;;
        +|up|inc)
            scale="$(LC_ALL=C awk -v c="$cur" 'BEGIN {
                v = c + 0.05
                if (v > 1.60) v = 1.60
                printf "%.2f", v
            }')"
            preset="$(desktop_preset_label "$scale")"
            ;;
        -|down|dec)
            scale="$(LC_ALL=C awk -v c="$cur" 'BEGIN {
                v = c - 0.05
                if (v < 0.80) v = 0.80
                printf "%.2f", v
            }')"
            preset="$(desktop_preset_label "$scale")"
            ;;
        *pt)
            local pt_num="${arg%pt}"
            pt_num="${pt_num%PT}"
            [[ "$pt_num" =~ ^[0-9]+([.][0-9]+)?$ ]] || die "tamaño inválido: '$arg'"
            scale="$(LC_ALL=C awk -v target="$pt_num" -v base="$base_pt" 'BEGIN {
                v = (target + 0) / (base + 0)
                if (v < 0.80) v = 0.80
                if (v > 1.60) v = 1.60
                printf "%.2f", v
            }')"
            preset="$(desktop_preset_label "$scale")"
            ;;
        *)
            [[ "$arg" =~ ^[0-9]+([.][0-9]+)?$ ]] || die "valor desconocido: '$arg' (usá normal|large|small|+|-|1.10|11pt)"
            scale="$(LC_ALL=C awk -v raw="$arg" 'BEGIN {
                v = raw + 0
                if (v < 0.80) v = 0.80
                if (v > 1.60) v = 1.60
                printf "%.2f", v
            }')"
            preset="$(desktop_preset_label "$scale")"
            ;;
    esac

    printf '%s %s\n' "$scale" "$preset"
}

cmd_set() {
    local target="${1:-}"
    local reload="${2:-1}"
    [ -n "$target" ] || die "falta el valor (normal|large|small|+|-|1.10|11pt)"

    local scale preset base_pt eff_pt
    read -r scale preset < <(resolve_target_scale_and_preset "$target")
    write_typography_cfg "$scale" "$preset"
    apply_typography "$reload"

    base_pt="$(base_pt_for_active_theme)"
    eff_pt="$(desktop_scaled_pt "$base_pt" "$scale")"
    if [ "$reload" = "1" ] && command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Tipografía" -t 2400 \
            "Escala tipográfica: ${scale}x (${preset})" \
            "UI ${eff_pt} pt · solo fuentes (GTK/Qt, Kitty, Waybar, SwayNC y widgets)" >/dev/null 2>&1 || true
    fi
    printf 'Escala tipográfica activa: %sx (%s · UI %s pt)\n' "$scale" "$preset" "$eff_pt"
}

cmd_status() {
    local scale preset theme base_pt eff_pt k_base k_eff w_eff cfg_state
    scale="$(desktop_font_scale)"
    preset="$(read_preset_name)"
    theme="$(desktop_active_theme)"
    base_pt="$(base_pt_for_active_theme)"
    eff_pt="$(desktop_scaled_pt "$base_pt" "$scale")"
    k_base="$(kitty_base_for_active_theme)"
    k_eff="$(LC_ALL=C awk -v b="$k_base" -v s="$scale" 'BEGIN { printf "%.1f", int((b + 0) * (s + 0) * 2.0 + 0.5) / 2.0 }')"
    w_eff="$(desktop_scaled_px 13 "$scale")"

    if [ -r "$TYPO_FILE" ]; then
        cfg_state="$TYPO_FILE (v$(desktop_typography_scale_version))"
    else
        cfg_state="sin archivo local (usando 1.00x = base del diseño)"
    fi

    echo "================================================================="
    echo "  Escala tipográfica de estación"
    echo "================================================================="
    printf '  %-16s %s\n' "Config local:" "$cfg_state"
    printf '  %-16s %sx (%s)\n' "Factor:" "$scale" "$preset"
    printf '  %-16s %s (base %s pt -> GTK/Qt %s pt)\n' "Tema activo:" "$theme" "$base_pt" "$eff_pt"
    printf '  %-16s Kitty %s · Waybar/SwayNC %spx · Widgets %sx\n' "Superficies:" "$k_eff" "$w_eff" "$scale"
    printf '  %-16s fijo (bento, menús y modales no escalan)\n' "Layout:"
    if [ "$preset" != "normal" ]; then
        printf '  %-16s %s\n' "Aviso:" "una escala distinta de 1.00x puede recortar contenido"
    fi

    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        echo ""
        echo "  Monitores activos:"
        hyprctl monitors -j 2>/dev/null | jq -r '
            .[] |
            (if ((.physicalWidth // 0) > 0) and ((.physicalHeight // 0) > 0) then
                (((.width * .width) + (.height * .height)) | sqrt) /
                (((((.physicalWidth * .physicalWidth) + (.physicalHeight * .physicalHeight)) | sqrt) / 25.4))
             else 0 end) as $ppi |
            "    - \(.name): \(.width)x\(.height) @ scale \(.scale) (\($ppi * 10 | round / 10) PPI físico)"
        ' 2>/dev/null || true
    fi
}

cmd_menu() {
    command -v fuzzel >/dev/null 2>&1 || die "fuzzel no está instalado"

    local cur preset base_pt eff_pt choice key
    cur="$(desktop_font_scale)"
    preset="$(read_preset_name)"
    base_pt="$(base_pt_for_active_theme)"
    eff_pt="$(desktop_scaled_pt "$base_pt" "$cur")"

    local -a rows=(
        "normal    [1.00x · Normal 10pt · base de diseño]"
        "large     [1.10x · Grande 11pt · ≈ GNOME Adwaita 11]"
        "small     [0.90x · Pequeña 9pt]"
        "+         [+0.05 · Aumentar tamaño]"
        "-         [-0.05 · Reducir tamaño]"
        "monitors  [Calcular scale de monitores para local.lua]"
    )

    choice="$(printf '%s\n' "${rows[@]}" | fuzzel --dmenu --prompt "Tipografía (${cur}x · ${preset} · ${eff_pt}pt): " --width 54 --lines "${#rows[@]}" 2>/dev/null || true)"
    [ -n "$choice" ] || exit 0
    key="${choice%%[[:space:]]*}"

    if [ "$key" = "monitors" ]; then
        if command -v kitty >/dev/null 2>&1 && [ -x "$SCRIPT_DIR/monitor-scale.sh" ]; then
            setsid kitty --class=tui-float --title="◈ Escala de monitores (local.lua)" -- bash -lc \
                "\"$SCRIPT_DIR/monitor-scale.sh\" --lua; echo; echo 'Tip: para igualar 101.6 PPI de escritorio en una laptop usá: monitor-scale.sh --logical-ppi 101.6 --lua'; echo; read -n 1 -s -r -p 'Presioná cualquier tecla para cerrar...'" \
                >/dev/null 2>&1 </dev/null &
        else
            "$SCRIPT_DIR/monitor-scale.sh" --lua
        fi
        exit 0
    fi

    cmd_set "$key" 1
}

reload=1
args=()
for arg in "$@"; do
    case "$arg" in
        --no-reload) reload=0 ;;
        *) args+=("$arg") ;;
    esac
done
set -- "${args[@]}"

case "${1:-status}" in
    status)
        cmd_status
        ;;
    set)
        shift
        cmd_set "${1:-}" "$reload"
        ;;
    apply)
        apply_typography "$reload"
        ;;
    menu)
        cmd_menu
        ;;
    -h|--help)
        sed -n '2,23p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
        ;;
    *)
        cmd_set "$1" "$reload"
        ;;
esac
