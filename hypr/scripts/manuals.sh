#!/usr/bin/env bash
# ==============================================================================
# Selector y visor de guías de ayuda (docs/manuales/*.md).
#
# Uso:
#   manuals.sh                 # selector interactivo (Fuzzel) y abre con glow
#   manuals.sh menu            # igual que sin argumentos
#   manuals.sh list            # listado id<TAB>título para menús (Rofi/Fuzzel)
#   manuals.sh open <id|ruta>  # abre un manual concreto en kitty flotante
#
# Cualquier archivo .md nuevo en docs/manuales/ aparece automáticamente en el
# selector y en la pestaña Ayuda del Centro Unificado.
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MANUALS_DIR="${MANUALS_DIR:-$REPO_DIR/docs/manuales}"

die() { echo "Error: $*" >&2; exit 1; }

manual_id() {
    local name
    name="$(basename -- "$1")"
    printf '%s\n' "${name%.md}"
}

manual_title() {
    local file="$1" first
    first="$(awk 'NF { print; exit }' "$file" 2>/dev/null || true)"
    first="${first#\#\#\# }"
    first="${first#\#\# }"
    first="${first#\# }"
    first="${first%$'\r'}"
    if [ -n "$first" ]; then
        printf '%s\n' "$first"
    else
        manual_id "$file"
    fi
}

find_manual() {
    local wanted="${1%.md}" file
    wanted="${wanted##*/}"
    if [ -f "$1" ]; then
        printf '%s\n' "$1"
        return 0
    fi
    for file in "$MANUALS_DIR"/*.md; do
        [ -f "$file" ] || continue
        if [ "$(manual_id "$file")" = "$wanted" ]; then
            printf '%s\n' "$file"
            return 0
        fi
    done
    return 1
}

list_manuals() {
    local file
    [ -d "$MANUALS_DIR" ] || die "No existe el directorio de guías: $MANUALS_DIR"
    for file in "$MANUALS_DIR"/*.md; do
        [ -f "$file" ] || continue
        printf '%s\t%s\n' "$(manual_id "$file")" "$(manual_title "$file")"
    done | sort -f
}

open_manual() {
    local file="$1" id
    if [ ! -f "$file" ]; then
        file="$(find_manual "$file")" || die "Guía no encontrada: $1"
    fi
    file="$(readlink -f "$file")"
    id="$(manual_id "$file")"

    local polarity="dark" glow_style="dark" bat_theme="Nord"
    if [ -r "$SCRIPT_DIR/lib-desktop.sh" ]; then
        # shellcheck source=hypr/scripts/lib-desktop.sh
        source "$SCRIPT_DIR/lib-desktop.sh"
        polarity="$(desktop_theme_polarity 2>/dev/null || printf 'dark')"
    fi
    if [ -r "$SCRIPT_DIR/../themes/active/glow.json" ]; then
        glow_style="$(readlink -f "$SCRIPT_DIR/../themes/active/glow.json")"
    elif [ "$polarity" = "light" ]; then
        glow_style="light"
    fi
    [ "$polarity" = "light" ] && bat_theme="GitHub"

    local -a viewer
    if command -v glow >/dev/null 2>&1; then
        viewer=(glow -s "$glow_style" -p "$file")
    elif command -v less >/dev/null 2>&1; then
        viewer=(less -R "$file")
    elif command -v batcat >/dev/null 2>&1; then
        viewer=(batcat --theme="$bat_theme" --paging=always --style=plain "$file")
    else
        die "No se encontró glow, less ni batcat para abrir el manual."
    fi

    TUI_FLOAT_TITLE="Ayuda: $id" TUI_FLOAT_PCT="${TUI_FLOAT_PCT:-90}" \
        setsid -f "$SCRIPT_DIR/tui-float.sh" "${viewer[@]}" \
        >/dev/null 2>&1 </dev/null
}

menu_manuals() {
    command -v fuzzel >/dev/null 2>&1 || die "fuzzel no está instalado."

    local -a labels=() files=()
    local file title
    for file in "$MANUALS_DIR"/*.md; do
        [ -f "$file" ] || continue
        title="$(manual_title "$file")"
        files+=("$file")
        labels+=("󰈙  $title")
    done
    [ "${#labels[@]}" -gt 0 ] || die "No hay guías en $MANUALS_DIR"

    local lines="${#labels[@]}"
    (( lines > 12 )) && lines=12

    local choice
    choice="$(printf '%s\n' "${labels[@]}" | fuzzel --dmenu \
        --prompt 'Menú · Ayuda: ' \
        --width 74 \
        --lines "$lines" 2>/dev/null || true)"
    [ -n "$choice" ] || exit 0

    local i
    for i in "${!labels[@]}"; do
        if [ "${labels[$i]}" = "$choice" ]; then
            open_manual "${files[$i]}"
            exit 0
        fi
    done
}

case "${1:-menu}" in
    menu)
        menu_manuals
        ;;
    list)
        list_manuals
        ;;
    open)
        [ "$#" -ge 2 ] || die "Uso: $0 open <id|ruta>"
        open_manual "$2"
        ;;
    -h|--help|help)
        sed -n '2,14p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
        ;;
    *)
        die "Uso: $0 [menu|list|open <id|ruta>]"
        ;;
esac
