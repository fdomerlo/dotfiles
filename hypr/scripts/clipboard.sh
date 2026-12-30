#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/clipboard.sh - Gestor de portapapeles (fuzzel + cliphist).
#
# Uso:
#   clipboard.sh              # alterna selector dmenu en fuzzel
#   clipboard.sh --fuzzel     # selector dmenu clásico con fuzzel
#   clipboard.sh --copy <id>  # copia la entrada <id> al portapapeles (wl-copy)
#   clipboard.sh --delete <id># elimina la entrada <id> de cliphist
#   clipboard.sh --wipe       # vacía todo el historial
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"

notify_clip() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Hyprland" -t 2200 "Portapapeles" "$1" 2>/dev/null || true
    fi
}

require_cliphist() {
    if ! command -v cliphist >/dev/null 2>&1; then
        notify_clip "Falta cliphist"
        exit 1
    fi
}

run_fuzzel_menu() {
    require_cliphist
    if ! command -v fuzzel >/dev/null 2>&1; then
        notify_clip "Falta fuzzel"
        exit 1
    fi

    local wipe_label="󰃢  Limpiar historial"
    local items selection
    items="$(cliphist list || true)"
    [ -n "$items" ] || exit 0

    selection="$(printf '%s\n%s\n' "$items" "$wipe_label" | fuzzel --dmenu --prompt 'Portapapeles: ' --width 70)" || exit 0
    [ -n "$selection" ] || exit 0

    if [ "$selection" = "$wipe_label" ]; then
        cliphist wipe
        notify_clip "Historial vaciado"
        exit 0
    fi

    printf '%s\n' "$selection" | cliphist decode | wl-copy
}

case "${1:-}" in
    "")
        if [ -x "$SCRIPT_DIR/toggle-menu.sh" ]; then
            exec "$SCRIPT_DIR/toggle-menu.sh" 'Portapapeles' "$SCRIPT_PATH" --fuzzel
        fi
        run_fuzzel_menu
        ;;
    --fuzzel)
        run_fuzzel_menu
        ;;
    --copy)
        require_cliphist
        id="${2:-}"
        [[ "$id" =~ ^[0-9]+$ ]] || exit 1
        printf '%s\t\n' "$id" | cliphist decode | wl-copy
        ;;
    --delete)
        require_cliphist
        id="${2:-}"
        [[ "$id" =~ ^[0-9]+$ ]] || exit 1
        printf '%s\t\n' "$id" | cliphist delete
        ;;
    --wipe)
        require_cliphist
        cliphist wipe
        notify_clip "Historial vaciado"
        ;;
    *)
        echo "Uso: $(basename "$0") [--fuzzel|--copy <id>|--delete <id>|--wipe]" >&2
        exit 2
        ;;
esac
