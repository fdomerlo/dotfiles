#!/usr/bin/env bash
# ==============================================================================
# Gestión del perfil de energía (power-profiles-daemon) para SwayNC y Rofi.
#
# Uso:
#   power-profile.sh current        # Imprime el perfil activo (balanced, ...)
#   power-profile.sh label [prof]   # Etiqueta en español (Equilibrado, ...)
#   power-profile.sh glyph [prof]   # Glifo Nerd Font
#   power-profile.sh cycle          # Alterna al siguiente perfil y envía toast
#   power-profile.sh set <perfil>   # Fija un perfil específico y envía toast
# ==============================================================================
set -euo pipefail

has_ppd() {
    command -v powerprofilesctl >/dev/null 2>&1
}

get_current() {
    local raw=""
    if command -v busctl >/dev/null 2>&1; then
        raw="$(busctl get-property org.freedesktop.UPower.PowerProfiles \
            /org/freedesktop/UPower/PowerProfiles \
            org.freedesktop.UPower.PowerProfiles ActiveProfile 2>/dev/null || true)"
        if [[ "$raw" == s\ \"*\" ]]; then
            raw="${raw#s \"}"
            raw="${raw%\"}"
            printf '%s\n' "$raw"
            return 0
        fi
    fi
    if ! has_ppd; then
        printf 'n/d\n'
        return 1
    fi
    powerprofilesctl get 2>/dev/null || {
        printf 'n/d\n'
        return 1
    }
}

list_available() {
    has_ppd || return 0
    powerprofilesctl list 2>/dev/null | awk '
        /^[[:space:]]*\*?[[:space:]]*(performance|balanced|power-saver):/ {
            gsub(/[*[:space:]:]/, "", $0)
            print $0
        }
    '
}

profile_label() {
    case "${1:-}" in
        performance) printf 'Rendimiento\n' ;;
        balanced)    printf 'Equilibrado\n' ;;
        power-saver) printf 'Ahorro\n' ;;
        *)           printf '%s\n' "${1:-n/d}" ;;
    esac
}

profile_glyph() {
    case "${1:-}" in
        performance) printf '󰓅\n' ;;
        balanced)    printf '󰾅\n' ;;
        power-saver) printf '󰌪\n' ;;
        *)           printf '󰾅\n' ;;
    esac
}

notify_profile() {
    local prof="$1"
    local lbl glyph
    lbl="$(profile_label "$prof")"
    glyph="$(profile_glyph "$prof")"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Energía" -t 2500 -h string:x-canonical-private-synchronous:power-profile \
            "Perfil de energía" "${glyph}  ${lbl} (${prof})" >/dev/null 2>&1 || true
    fi
}

cmd="${1:-current}"
case "$cmd" in
    current)
        get_current || true
        ;;
    label)
        prof="${2:-$(get_current 2>/dev/null || echo n/d)}"
        profile_label "$prof"
        ;;
    glyph)
        prof="${2:-$(get_current 2>/dev/null || echo n/d)}"
        profile_glyph "$prof"
        ;;
    set)
        target="${2:-}"
        [ -n "$target" ] || { echo "Falta especificar perfil" >&2; exit 2; }
        if ! has_ppd; then
            notify-send -u critical -a "Energía" "Perfil de energía" "powerprofilesctl no disponible" >/dev/null 2>&1 || true
            exit 1
        fi
        powerprofilesctl set "$target"
        notify_profile "$target"
        ;;
    cycle)
        if ! has_ppd; then
            notify-send -u critical -a "Energía" "Perfil de energía" "powerprofilesctl no disponible" >/dev/null 2>&1 || true
            exit 1
        fi
        current="$(get_current 2>/dev/null || echo balanced)"
        mapfile -t avail < <(list_available)
        if [ "${#avail[@]}" -eq 0 ]; then
            avail=(balanced performance power-saver)
        fi
        # Orden preferido: balanced -> performance -> power-saver
        ordered=()
        for p in balanced performance power-saver; do
            for a in "${avail[@]}"; do
                [ "$a" = "$p" ] && ordered+=("$p")
            done
        done
        [ "${#ordered[@]}" -eq 0 ] && ordered=("${avail[@]}")

        next="${ordered[0]}"
        for i in "${!ordered[@]}"; do
            if [ "${ordered[$i]}" = "$current" ]; then
                next_idx=$(( (i + 1) % ${#ordered[@]} ))
                next="${ordered[$next_idx]}"
                break
            fi
        done
        powerprofilesctl set "$next"
        notify_profile "$next"
        ;;
    *)
        echo "Uso: $0 {current|label [perfil]|glyph [perfil]|cycle|set <perfil>}" >&2
        exit 2
        ;;
esac
