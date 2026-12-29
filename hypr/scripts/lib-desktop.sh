#!/usr/bin/env bash
# ==============================================================================
# Utilidades compartidas para resolver el tema activo, sus metadatos (theme.env)
# y el stack de interfaz activo (waybar | quickshell).
# Pensado para ser cargado con `source` desde hypr/scripts/*.sh.
# ==============================================================================

_LIB_DESKTOP_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
_LIB_HYPR_DIR="${HYPR_DIR:-$(cd "$_LIB_DESKTOP_DIR/.." && pwd)}"
_LIB_THEMES_DIR="${THEMES_DIR:-$_LIB_HYPR_DIR/themes}"
_LIB_ACTIVE_LINK="${ACTIVE_LINK:-$_LIB_THEMES_DIR/active}"

desktop_active_theme() {
    local resolved
    if [ -L "$_LIB_ACTIVE_LINK" ] || [ -d "$_LIB_ACTIVE_LINK" ]; then
        resolved="$(basename "$(readlink "$_LIB_ACTIVE_LINK" 2>/dev/null || printf '%s' "$_LIB_ACTIVE_LINK")")"
        if [ -n "$resolved" ] && [ -r "$_LIB_THEMES_DIR/$resolved/theme.env" ] && [ -r "$_LIB_THEMES_DIR/$resolved/theme.lua" ]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    fi
    if [ -r "$_LIB_THEMES_DIR/hud/theme.env" ]; then
        printf 'hud\n'
    elif [ -r "$_LIB_THEMES_DIR/notch-dark/theme.env" ]; then
        printf 'notch-dark\n'
    else
        find "$_LIB_THEMES_DIR" -mindepth 1 -maxdepth 1 -type d ! -name 'active' -exec test -r '{}/theme.env' \; -printf '%f\n' 2>/dev/null | sort | head -n1
    fi
}

desktop_theme_env_file() {
    local theme="${1:-$(desktop_active_theme)}"
    printf '%s/%s/theme.env\n' "$_LIB_THEMES_DIR" "$theme"
}

desktop_theme_prop() {
    local key="$1"
    local theme="${2:-$(desktop_active_theme)}"
    local default="${3:-}"
    local env_file line val=""

    env_file="$(desktop_theme_env_file "$theme")"
    if [ -r "$env_file" ]; then
        line="$(grep -E "^[[:space:]]*${key}=" "$env_file" | head -n1 || true)"
        if [ -n "$line" ]; then
            val="${line#*=}"
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            case "$val" in
                \"*\") val="${val#\"}"; val="${val%\"}" ;;
                \'*\') val="${val#\'}"; val="${val%\'}" ;;
            esac
        fi
    fi

    if [ -n "$val" ]; then
        printf '%s\n' "$val"
    else
        printf '%s\n' "$default"
    fi
}

desktop_theme_stack() {
    local theme="${1:-$(desktop_active_theme)}"
    local stack
    stack="$(desktop_theme_prop "UI_STACK" "$theme" "waybar")"
    case "$stack" in
        quickshell)
            if command -v qs >/dev/null 2>&1; then
                printf 'quickshell\n'
            else
                printf 'waybar\n'
            fi
            ;;
        *)
            printf 'waybar\n'
            ;;
    esac
}

desktop_active_stack() {
    desktop_theme_stack "$(desktop_active_theme)"
}

desktop_theme_polarity() {
    local theme="${1:-$(desktop_active_theme)}"
    local pol
    pol="$(desktop_theme_prop "POLARITY" "$theme" "")"
    if [ "$pol" = "light" ] || [ "$pol" = "dark" ]; then
        printf '%s\n' "$pol"
        return 0
    fi
    case "$theme" in
        *light*) printf 'light\n' ;;
        *)       printf 'dark\n' ;;
    esac
}

desktop_theme_family() {
    local theme="${1:-$(desktop_active_theme)}"
    local fam
    fam="$(desktop_theme_prop "FAMILY" "$theme" "")"
    if [ -n "$fam" ]; then
        printf '%s\n' "$fam"
        return 0
    fi
    fam="${theme#qs-}"
    fam="${fam%-dark}"
    fam="${fam%-light}"
    printf '%s\n' "$fam"
}

desktop_theme_label() {
    local theme="${1:-$(desktop_active_theme)}"
    desktop_theme_prop "LABEL" "$theme" "$theme"
}

desktop_list_themes() {
    local d name
    for d in "$_LIB_THEMES_DIR"/*/; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        [ "$name" = "active" ] && continue
        # Los directorios residuales o incompletos no son temas seleccionables.
        [ -r "$d/theme.env" ] || continue
        printf '%s\n' "$name"
    done | sort
}
