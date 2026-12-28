#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/lockscreen-switch.sh - Selector de estilo de pantalla de bloqueo
#
# Cambia el symlink ~/.config/hypr/hyprlock.conf entre los presets:
#   - Login Panel: terminal HUD central con reloj y telemetría (bajo consumo)
#   - Editorial: composición luminosa y tipográfica, sin telemetría
#
# Uso:
#   lockscreen-switch.sh              # muestra el preset activo
#   lockscreen-switch.sh current      # ídem
#   lockscreen-switch.sh current-id   # solo el id (theme, editorial, login-panel)
#   lockscreen-switch.sh list         # lista los presets disponibles
#   lockscreen-switch.sh menu         # selector interactivo con fuzzel
#   lockscreen-switch.sh <preset>     # aplica un preset (theme, editorial, login-panel)
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PRESETS_DIR="$HYPR_DIR/lockscreens"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TARGET_LINK="$CONFIG_HOME/hypr/hyprlock.conf"
THEME_DEFAULT="$HYPR_DIR/hyprlock.conf"

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Hyprlock" -t 2500 "$@" 2>/dev/null || true
    fi
}

preset_label() {
    case "$1" in
        theme)        printf 'Tema activo (SOC Console en qs-* / Init-HUD en init-*)' ;;
        editorial)    printf 'Editorial (composición tipográfica adaptada al tema)' ;;
        login-panel)  printf 'Login Panel (terminal HUD central con telemetría, bajo consumo)' ;;
        *)            printf '%s' "$1" ;;
    esac
}

list_presets() {
    printf 'theme\neditorial\nlogin-panel\n'
}

sync_editorial_colors() {
    local dst="$CONFIG_HOME/hypr/editorial.colors.conf"
    local src="$HYPR_DIR/themes/active/editorial.colors.conf"
    if [ ! -f "$src" ]; then
        src="$PRESETS_DIR/editorial.colors.conf"
    fi
    [ -f "$src" ] || return 0
    mkdir -p "$(dirname "$dst")"
    ln -sfn "$src" "$dst"
}

current_preset() {
    if [ ! -L "$TARGET_LINK" ] && [ ! -e "$TARGET_LINK" ]; then
        printf 'theme'
        return 0
    fi
    local resolved
    resolved="$(readlink -f "$TARGET_LINK" 2>/dev/null || true)"
    if [[ "$resolved" == "$PRESETS_DIR/"*.conf ]]; then
        basename "$resolved" .conf
    else
        printf 'theme'
    fi
}

apply_preset() {
    local name="${1%.conf}" src
    if [ "$name" = "theme" ]; then
        src="$THEME_DEFAULT"
    else
        src="$PRESETS_DIR/${name}.conf"
    fi

    [ -e "$src" ] || die "No existe el preset '$name' ($src)"

    mkdir -p "$(dirname "$TARGET_LINK")"
    if [ -e "$TARGET_LINK" ] && [ ! -L "$TARGET_LINK" ]; then
        mv "$TARGET_LINK" "$TARGET_LINK.bak.$(date +%Y%m%d%H%M%S)"
    fi
    sync_editorial_colors
    ln -sfn "$src" "$TARGET_LINK"

    notify "Pantalla de bloqueo" "Estilo aplicado: $(preset_label "$name")"
    printf 'Lockscreen activo: %s (%s)\n' "$name" "$src"
}

show_menu() {
    command -v fuzzel >/dev/null 2>&1 || die "fuzzel no está instalado"
    local cur p lbl
    cur="$(current_preset)"
    local -a opts=()

    while IFS= read -r p; do
        [ -n "$p" ] || continue
        lbl="$(preset_label "$p")"
        if [ "$p" = "$cur" ]; then
            opts+=("✔  [$p] $lbl")
        else
            opts+=("   [$p] $lbl")
        fi
    done < <(list_presets)

    local choice
    choice="$(printf '%s\n' "${opts[@]}" | fuzzel --dmenu \
        --prompt "Lockscreen (actual: $cur): " \
        --width 58 \
        --lines "${#opts[@]}" 2>/dev/null || true)"
    [ -n "$choice" ] || exit 0

    local chosen
    chosen="$(sed -E 's/^[^[]*\[([^]]+)\].*$/\1/' <<<"$choice")"
    [ -n "$chosen" ] || exit 0
    apply_preset "$chosen"
}

case "${1:-current}" in
    ""|current)
        cur="$(current_preset)"
        printf '%s (%s)\n' "$cur" "$(preset_label "$cur")"
        ;;
    current-id)
        current_preset
        printf '\n'
        ;;
    sync-colors)
        sync_editorial_colors
        ;;
    list)
        list_presets
        ;;
    menu)
        show_menu
        ;;
    set)
        [ -n "${2:-}" ] || die "Uso: $0 set <preset>"
        apply_preset "$2"
        ;;
    -h|--help)
        sed -n '2,18p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
        ;;
    *)
        apply_preset "$1"
        ;;
esac
