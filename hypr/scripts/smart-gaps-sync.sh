#!/usr/bin/env bash
# ==============================================================================
# Sincroniza ~/.config/hypr/conf/smart-gaps.lua y el modo de barra (auto | isla | fija).
#
# Modos:
#   auto / bar   : Smart Gaps activas (w[tv1] y f[1] sin gaps, bordes ni redondeo;
#                  barra acoplada .solo/.fullscreen)
#   isla / notch : Smart Gaps desactivadas (ventanas conservan gaps, borde y
#                  redondeo; barra flotante siempre visible)
#   fija / fixed : Modo compacto (barra siempre fija arriba; ventanas en tiling
#                  sin gaps ni redondeo en ningún workspace, manteniendo borde
#                  en 2+ ventanas para distinguir el foco)
#
# Uso:
#   smart-gaps-sync.sh [--no-reload] [sync|status|toggle|auto|isla|fija|bar|notch|islands|fixed|dock]
# ==============================================================================
set -euo pipefail

NO_RELOAD=0
ACTION=""

for arg in "$@"; do
    case "$arg" in
        --no-reload) NO_RELOAD=1 ;;
        -h|--help)
            sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            if [ -z "$ACTION" ]; then
                ACTION="$arg"
            else
                echo "Uso: $0 [--no-reload] [sync|status|toggle|auto|isla|fija|bar|notch|islands|fixed|dock]" >&2
                exit 2
            fi
            ;;
    esac
done

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"
SMART_GAPS_LUA="$CONFIG_HOME/hypr/conf/smart-gaps.lua"
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

normalize_mode() {
    case "${1,,}" in
        isla|islands|island|notch|off|false|0) printf 'isla' ;;
        fija|fijo|fixed|dock)                  printf 'fija' ;;
        *)                                     printf 'auto' ;;
    esac
}

read_mode_file() {
    if [ -f "$MODE_FILE" ]; then
        normalize_mode "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)"
    else
        printf 'auto'
    fi
}

CURRENT_MODE="$(read_mode_file)"

case "${ACTION:-sync}" in
    status)
        printf '%s\n' "$CURRENT_MODE"
        exit 0
        ;;
    sync)
        TARGET_MODE="$CURRENT_MODE"
        ;;
    toggle)
        case "$CURRENT_MODE" in
            auto) TARGET_MODE="isla" ;;
            isla) TARGET_MODE="fija" ;;
            *)    TARGET_MODE="auto" ;;
        esac
        ;;
    *)
        TARGET_MODE="$(normalize_mode "$ACTION")"
        ;;
esac

mkdir -p "$(dirname "$MODE_FILE")" "$(dirname "$SMART_GAPS_LUA")"

MODE_CHANGED=0
if [ ! -f "$MODE_FILE" ] || [ "$(read_mode_file)" != "$TARGET_MODE" ]; then
    printf '%s\n' "$TARGET_MODE" >"$MODE_FILE"
    MODE_CHANGED=1
fi

TMP_FILE="$(mktemp "${SMART_GAPS_LUA}.tmp.XXXXXX")"
trap 'rm -f "$TMP_FILE"' EXIT

if [ "$TARGET_MODE" = "isla" ]; then
    cat >"$TMP_FILE" <<'EOF'
-- Generado automáticamente por smart-gaps-sync.sh (modo: isla/notch).
-- Las ventanas únicas y maximizadas conservan gaps_out y redondeo (estilo isla),
-- pero sin borde de foco al no haber otras ventanas en el workspace.
hl.window_rule({
    name        = "island-no-border-wtv1",
    match       = { float = false, workspace = "w[tv1]" },
    border_size = 0,
})

hl.window_rule({
    name        = "island-no-border-f1",
    match       = { float = false, workspace = "f[1]" },
    border_size = 0,
})
EOF
elif [ "$TARGET_MODE" = "fija" ]; then
    cat >"$TMP_FILE" <<'EOF'
-- Generado automáticamente por smart-gaps-sync.sh (modo: fija/fixed).
-- Modo compacto: barra fija arriba y ventanas en tiling sin gaps ni redondeo
-- en ningún workspace. Mantiene border_size del tema con 2+ ventanas para
-- distinguir el foco; deja intactas las ventanas flotantes.
hl.config({
    general = {
        gaps_in  = 0,
        gaps_out = { top = 0, right = 0, bottom = 0, left = 0 },
    },
})

hl.window_rule({
    name     = "fixed-tiled-no-rounding",
    match    = { float = false },
    rounding = 0,
})

hl.window_rule({
    name        = "no-gaps-wtv1",
    match       = { float = false, workspace = "w[tv1]" },
    border_size = 0,
    rounding    = 0,
})

hl.window_rule({
    name        = "no-gaps-f1",
    match       = { float = false, workspace = "f[1]" },
    border_size = 0,
    rounding    = 0,
})
EOF
else
    cat >"$TMP_FILE" <<'EOF'
-- Generado automáticamente por smart-gaps-sync.sh (modo: auto/bar).
-- Smart Gaps ("no gaps when only"): cuando hay una sola ventana visible en
-- tiling (w[tv1]) o maximizada (f[1]), elimina márgenes, bordes y redondeo.
hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })

hl.window_rule({
    name        = "no-gaps-wtv1",
    match       = { float = false, workspace = "w[tv1]" },
    border_size = 0,
    rounding    = 0,
})

hl.window_rule({
    name        = "no-gaps-f1",
    match       = { float = false, workspace = "f[1]" },
    border_size = 0,
    rounding    = 0,
})
EOF
fi

LUA_CHANGED=0
if [ ! -f "$SMART_GAPS_LUA" ] || ! cmp -s "$TMP_FILE" "$SMART_GAPS_LUA"; then
    mv "$TMP_FILE" "$SMART_GAPS_LUA"
    LUA_CHANGED=1
fi

if [ "$NO_RELOAD" = "0" ] && { [ "$MODE_CHANGED" = "1" ] || [ "$LUA_CHANGED" = "1" ] || [ "${ACTION:-}" = "auto" ] || [ "${ACTION:-}" = "isla" ] || [ "${ACTION:-}" = "fija" ] || [ "${ACTION:-}" = "toggle" ]; }; then
    if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true

        # Reiniciar Waybar para aplicar/quitar estilo isla en ventanas únicas.
        if pgrep -x waybar >/dev/null 2>&1 && [ -x "$SCRIPT_DIR/start-waybar.sh" ]; then
            pkill -x waybar 2>/dev/null || true
            for _ in $(seq 1 40); do
                pgrep -x waybar >/dev/null 2>&1 || break
                sleep 0.05
            done
            pgrep -x waybar >/dev/null 2>&1 && pkill -KILL -x waybar 2>/dev/null || true
            setsid "$SCRIPT_DIR/start-waybar.sh" >/dev/null 2>&1 </dev/null &
        fi

        case "$TARGET_MODE" in
            isla)
                notify-send -a "Apariencia" -t 2000 "Modo Isla activo" "Gaps, redondeo y barra flotante siempre activos" >/dev/null 2>&1 || true
                ;;
            fija)
                notify-send -a "Apariencia" -t 2000 "Modo Fijo activo" "Barra fija arriba y ventanas en tiling sin gaps ni redondeo" >/dev/null 2>&1 || true
                ;;
            *)
                notify-send -a "Apariencia" -t 2000 "Smart Gaps automático" "Ventana única sin márgenes; múltiples ventanas en isla" >/dev/null 2>&1 || true
                ;;
        esac
    fi
fi
