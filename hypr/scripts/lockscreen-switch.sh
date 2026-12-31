#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/lockscreen-switch.sh - Gestor de pantalla de bloqueo por tema
#
# Asigna el symlink ~/.config/hypr/hyprlock.conf según el tema activo:
#   - retro              -> retro-lock  (hypr/themes/retro/hyprlock.conf)
#   - hud-dark / hud-light -> hud-lock  (terminal HUD central con telemetría)
#   - notch-dark / notch-light -> notch-lock (composición editorial adaptada al tema)
#
# Uso:
#   lockscreen-switch.sh              # muestra el preset activo
#   lockscreen-switch.sh current      # ídem
#   lockscreen-switch.sh current-id   # solo el id (retro-lock, hud-lock, notch-lock)
#   lockscreen-switch.sh list         # lista los presets disponibles
#   lockscreen-switch.sh sync-theme [tema] # enlaza el lockscreen asignado al tema
#   lockscreen-switch.sh sync-colors  # actualiza editorial.colors.conf
#   lockscreen-switch.sh menu         # selector interactivo con fuzzel
#   lockscreen-switch.sh <preset>     # aplica un preset manualmente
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

normalize_preset() {
    case "${1%.conf}" in
        retro-lock|theme|retro)        printf 'retro-lock' ;;
        hud-lock|login-panel|hud)      printf 'hud-lock' ;;
        notch-lock|editorial|notch-*|qs-*) printf 'notch-lock' ;;
        *)                             printf '%s' "${1%.conf}" ;;
    esac
}

preset_for_theme() {
    case "$1" in
        retro|retro-light|retro-dark|sage*|olive*) printf 'retro-lock' ;;
        hud|hud-*|init-dark|init*)                 printf 'hud-lock' ;;
        *)                                         printf 'notch-lock' ;;
    esac
}

preset_label() {
    case "$(normalize_preset "$1")" in
        retro-lock)  printf 'retro-lock (Retro LCD)' ;;
        hud-lock)    printf 'hud-lock (Login Panel HUD con telemetría)' ;;
        notch-lock)  printf 'notch-lock (Editorial adaptada a Notch)' ;;
        *)           printf '%s' "$1" ;;
    esac
}

list_presets() {
    printf 'retro-lock\nhud-lock\nnotch-lock\n'
}

sync_editorial_colors() {
    local theme="${1:-}"
    local dst="$CONFIG_HOME/hypr/editorial.colors.conf"
    local src=""
    if [ -n "$theme" ] && [ -f "$HYPR_DIR/themes/$theme/editorial.colors.conf" ]; then
        src="$HYPR_DIR/themes/$theme/editorial.colors.conf"
    elif [ -f "$HYPR_DIR/themes/active/editorial.colors.conf" ]; then
        src="$HYPR_DIR/themes/active/editorial.colors.conf"
    else
        src="$PRESETS_DIR/editorial.colors.conf"
    fi
    [ -f "$src" ] || return 0
    mkdir -p "$(dirname "$dst")"
    ln -sfn "$src" "$dst"
}

current_preset() {
    if [ ! -L "$TARGET_LINK" ] && [ ! -e "$TARGET_LINK" ]; then
        printf 'notch-lock'
        return 0
    fi
    local raw resolved
    raw="$(readlink "$TARGET_LINK" 2>/dev/null || true)"
    if [[ "$raw" == "$PRESETS_DIR/"*.conf ]]; then
        normalize_preset "$(basename "$raw" .conf)"
        return 0
    fi
    resolved="$(readlink -f "$TARGET_LINK" 2>/dev/null || true)"
    if [[ "$resolved" == "$PRESETS_DIR/"*.conf ]]; then
        normalize_preset "$(basename "$resolved" .conf)"
    elif [[ "$resolved" == *"/themes/retro"*"/hyprlock.conf" ]]; then
        printf 'retro-lock'
    else
        printf 'notch-lock'
    fi
}

apply_preset() {
    local name src quiet="${2:-0}"
    name="$(normalize_preset "$1")"
    src="$PRESETS_DIR/${name}.conf"
    if [ ! -e "$src" ]; then
        if [ "$name" = "retro-lock" ] && [ -e "$THEME_DEFAULT" ]; then
            src="$THEME_DEFAULT"
        else
            die "No existe el preset '$name' ($src)"
        fi
    fi

    mkdir -p "$(dirname "$TARGET_LINK")"
    if [ -e "$TARGET_LINK" ] && [ ! -L "$TARGET_LINK" ]; then
        mv "$TARGET_LINK" "$TARGET_LINK.bak.$(date +%Y%m%d%H%M%S)"
    fi
    sync_editorial_colors "${3:-}"
    ln -sfn "$src" "$TARGET_LINK"

    if [ "$quiet" != "1" ]; then
        notify "Pantalla de bloqueo" "Estilo aplicado: $(preset_label "$name")"
        printf 'Lockscreen activo: %s (%s)\n' "$name" "$src"
    fi
}

sync_for_theme() {
    local theme="${1:-}"
    if [ -z "$theme" ] && [ -L "$HYPR_DIR/themes/active" ]; then
        theme="$(basename "$(readlink "$HYPR_DIR/themes/active")")"
    fi
    [ -n "$theme" ] || theme="hud-dark"
    apply_preset "$(preset_for_theme "$theme")" 1 "$theme"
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
    sync-theme)
        sync_for_theme "${2:-}"
        ;;
    sync-colors)
        sync_editorial_colors "${2:-}"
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
        sed -n '2,19p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
        ;;
    *)
        apply_preset "$1"
        ;;
esac
