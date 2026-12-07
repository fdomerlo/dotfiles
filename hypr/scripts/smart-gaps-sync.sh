#!/usr/bin/env bash
# ==============================================================================
# Sincroniza ~/.config/hypr/conf/smart-gaps.lua y el modo de barra (auto | isla)
# entre Waybar y Quickshell (`bar` | `notch` | `auto`).
#
# Modos:
#   auto / bar   : Smart Gaps activas (w[tv1] y f[1] sin gaps, bordes ni redondeo;
#                  en Waybar barra acoplada .solo/.fullscreen; en QS modo bar/auto)
#   isla / notch : Smart Gaps desactivadas (ventanas conservan gaps, borde y
#                  redondeo; barra flotante o notch superior siempre visible)
#
# Uso:
#   smart-gaps-sync.sh [--no-reload] [sync|status|toggle|auto|isla|bar|notch|islands]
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
                echo "Uso: $0 [--no-reload] [sync|status|toggle|auto|isla|bar|notch|islands]" >&2
                exit 2
            fi
            ;;
    esac
done

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"
QS_LOCAL_JSON="$CONFIG_HOME/quickshell/local.json"
SMART_GAPS_LUA="$CONFIG_HOME/hypr/conf/smart-gaps.lua"
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

STACK="$(desktop_active_stack)"

normalize_mode() {
    case "${1,,}" in
        isla|islands|island|notch|off|false|0) printf 'isla' ;;
        *)                                     printf 'auto' ;;
    esac
}

read_qs_bar_style() {
    [ -f "$QS_LOCAL_JSON" ] || return 0
    if command -v jq >/dev/null 2>&1; then
        jq -r '.barStyle // empty' "$QS_LOCAL_JSON" 2>/dev/null || true
    elif command -v python3 >/dev/null 2>&1; then
        python3 -c '
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        d = json.load(f)
    if isinstance(d, dict) and isinstance(d.get("barStyle"), str):
        print(d["barStyle"])
except Exception:
    pass
' "$QS_LOCAL_JSON" 2>/dev/null || true
    fi
}

write_qs_bar_style() {
    local val="$1"
    [ -f "$QS_LOCAL_JSON" ] || return 0
    command -v python3 >/dev/null 2>&1 || return 0
    python3 - "$QS_LOCAL_JSON" "$val" <<'PY'
import json, os, sys
p, val = sys.argv[1], sys.argv[2]
try:
    with open(p, encoding="utf-8") as f:
        d = json.load(f)
    if not isinstance(d, dict):
        d = {}
except Exception:
    d = {}
if d.get("barStyle") == val:
    raise SystemExit(0)
d["barStyle"] = val
tmp = p + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
os.replace(tmp, p)
PY
}

read_mode_file() {
    if [ -f "$MODE_FILE" ]; then
        normalize_mode "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)"
    else
        printf 'auto'
    fi
}

read_mode() {
    if [ "$STACK" = "quickshell" ] && [ -f "$QS_LOCAL_JSON" ]; then
        local qs_style
        qs_style="$(read_qs_bar_style)"
        if [ -n "$qs_style" ]; then
            normalize_mode "$qs_style"
            return 0
        fi
    fi
    read_mode_file
}

CURRENT_MODE="$(read_mode)"

case "${ACTION:-sync}" in
    status)
        printf '%s\n' "$CURRENT_MODE"
        exit 0
        ;;
    sync)
        TARGET_MODE="$CURRENT_MODE"
        ;;
    toggle)
        if [ "$CURRENT_MODE" = "isla" ]; then
            TARGET_MODE="auto"
        else
            TARGET_MODE="isla"
        fi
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

case "${ACTION:-sync}" in
    isla|islands|island|notch)
        write_qs_bar_style "notch"
        ;;
    bar)
        write_qs_bar_style "bar"
        ;;
    toggle)
        if [ "$TARGET_MODE" = "isla" ]; then
            write_qs_bar_style "notch"
        else
            write_qs_bar_style "bar"
        fi
        ;;
    auto)
        qs_cur="$(read_qs_bar_style)"
        if [ "$qs_cur" = "notch" ] || [ "$qs_cur" = "islands" ]; then
            write_qs_bar_style "bar"
        fi
        ;;
esac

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

if [ "$NO_RELOAD" = "0" ] && { [ "$MODE_CHANGED" = "1" ] || [ "$LUA_CHANGED" = "1" ] || [ "${ACTION:-}" = "auto" ] || [ "${ACTION:-}" = "isla" ] || [ "${ACTION:-}" = "toggle" ]; }; then
    if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true

        if [ "$STACK" = "waybar" ]; then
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

            if [ "$TARGET_MODE" = "isla" ]; then
                notify-send -a "Apariencia" -t 2000 "Modo Isla activo" "Gaps, redondeo y barra flotante siempre activos" >/dev/null 2>&1 || true
            else
                notify-send -a "Apariencia" -t 2000 "Smart Gaps automático" "Ventana única sin márgenes; múltiples ventanas en isla" >/dev/null 2>&1 || true
            fi
        fi
    fi
fi
