#!/usr/bin/env bash
# ==============================================================================
# Menú rápido de IA en Rofi 2.0 (hereda theme.rasi del tema activo).
#
# Acceso independiente desde el indicador IA de Waybar. Contiene las acciones
# propias de IA que no viven en la pestaña global Dev & IA, más los accesos
# compartidos de pregunta, apertura, motor y modelo.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
ROFI_THEME="$CONFIG_HOME/rofi/theme.rasi"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

command -v rofi >/dev/null 2>&1 || {
    echo "Error: rofi no está instalado" >&2
    exit 1
}

detach() {
    setsid -f "$@" >/dev/null 2>&1 </dev/null
}

detach_delayed() {
    local delay="$1"
    shift
    setsid -f bash -c 'sleep "$1"; shift; exec "$@"' _ "$delay" "$@" >/dev/null 2>&1 </dev/null
}

# Cerrar fuzzel u otro menú de rofi previo para evitar solapamientos de foco.
pkill -x fuzzel 2>/dev/null || true
if pids="$(pgrep -x rofi 2>/dev/null)"; then
    was_ai=0
    for pid in $pids; do
        if tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "Asistente IA"; then
            was_ai=1
        fi
        kill "$pid" 2>/dev/null || true
    done
    [ "$was_ai" -eq 1 ] && exit 0
fi

backend="${AI_BACKEND:-}" model="${AI_AGY_MODEL:-}"
cfg="$CONFIG_HOME/opencode/ai-backend.json"
if [ -f "$cfg" ] && { [ -z "$backend" ] || [ -z "$model" ]; } && command -v jq >/dev/null 2>&1; then
    jq_b="" jq_m=""
    IFS=$'\t' read -r jq_b jq_m < <(jq -r '[(.aiBackend // ""), (.aiAgyModel // "")] | @tsv' "$cfg" 2>/dev/null || true)
    [ -z "$backend" ] && backend="$jq_b"
    [ -z "$model" ] && model="$jq_m"
fi

backend_label="OpenCode" open_title="Abrir OpenCode"
case "${backend,,}" in
    agy|antigravity)
        backend_label="Antigravity"
        open_title="Abrir Antigravity"
        ;;
esac

model_label="Hydrogen (auto)"
case "${model,,}" in
    hydrogen-low|low|flash-low|gemini-4-hydrogen-low)
        model_label="Hydrogen Low" ;;
    hydrogen-medium|hydrogen-med|medium|med|flash-medium|flash-med|gemini-4-hydrogen-medium)
        model_label="Hydrogen Med" ;;
    hydrogen-high|high|flash-high|gemini-4-hydrogen-high)
        model_label="Hydrogen High" ;;
    default|pro)
        model_label="Default (Pro)" ;;
esac

declare -a ROW_LABELS=()
declare -a ROW_ACTIONS=()

add_row() {
    ROW_LABELS+=("$1")
    ROW_ACTIONS+=("$2")
}

add_row "󰚩  Preguntar a la IA (prompt rápido)" "ai-ask"
add_row "󰭹  Preguntar a la IA (TUI rápida)" "ai-ask-tui"
add_row "󰆍  ${open_title}   <span alpha='55%' size='small'>[Super+Shift+I]</span>" "ai-open"
add_row "󰆧  IA: Explicar texto (selección / clip)   <span alpha='55%' size='small'>[Super+Ctrl+I]</span>" "ai-explain"
add_row "󰀪  IA: Explicar error (portapapeles)" "ai-error"
add_row "󰈈  IA: Analizar ventana activa" "ai-window"
add_row "󰋩  IA: Analizar imagen del portapapeles" "ai-image"
add_row "󰊄  IA: Resumir portapapeles" "ai-summarize"
add_row "󰗊  IA: Traducir portapapeles (ES ↔ EN)" "ai-translate"
add_row "󰊢  IA: Revisar cambios Git (repo activo)" "ai-diff"
add_row "󰜘  IA: Generar mensaje de commit" "ai-commit"
add_row "󰔡  Cambiar motor IA   <span alpha='55%' size='small'>[${backend_label}]</span>" "ai-backend"
if [ "$backend_label" = "Antigravity" ]; then
    add_row "󰓅  Modelo Antigravity   <span alpha='55%' size='small'>[${model_label}]</span>" "ai-model"
fi

current_theme="$(desktop_active_theme)"
case "$current_theme" in
    init-hud|init-hud-light)
        header_tag="◈ INIT // AI_ASSIST  ::  MOTOR [ ${backend_label^^} ]  ::  MODELO [ ${model_label^^} ]"
        mesg_text="<span size='small'>MOTOR: <b>${backend_label}</b>  //  MODELO: <b>${model_label}</b></span>"
        theme_override="window { width: 640px; height: 780px; }
mainbox { children: [ \"textbox-header\", \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; }
textbox-header { content: \"${header_tag}\"; }
entry { placeholder: \"FILTER // IA · PREGUNTAR · EXPLICAR · RESUMIR · TRADUCIR...\"; }
listview { lines: 12; fixed-height: true; dynamic: false; }
textbox-hints { content: \"◈ [ ↑/↓ ] SELECT   //   [ ENTER ] EXEC   //   [ ESC ] ABORT\"; }"
        ;;
    *)
        mesg_text="<b>IA</b> · Motor: ${backend_label} · Modelo: ${model_label}"
        theme_override="window { width: 620px; height: 700px; } mainbox { children: [ \"inputbar\", \"message\", \"listview\", \"textbox-hints\" ]; } entry { placeholder: \"Filtrar acciones IA...\"; } listview { lines: 12; fixed-height: true; dynamic: false; } textbox-hints { content: \"↑ / ↓ elegir   ·   Enter ejecutar   ·   Esc cerrar\"; }"
        ;;
esac

idx="$(
    rofi \
        -no-config \
        -dmenu \
        -i \
        -markup-rows \
        -format i \
        -p "Asistente IA" \
        -mesg "$mesg_text" \
        -hover-select \
        -me-select-entry "" \
        -me-accept-entry "MousePrimary" \
        -kb-row-up "Up,Control+p" \
        -kb-row-down "Down,Control+n" \
        -theme "$ROFI_THEME" \
        -theme-str "$theme_override" \
        < <(printf '%s\n' "${ROW_LABELS[@]}") 2>/dev/null &
    rpid=$!
    if [ -x "$SCRIPT_DIR/rofi-focus-guard.py" ]; then
        "$SCRIPT_DIR/rofi-focus-guard.py" "$rpid" >/dev/null 2>&1 </dev/null &
    fi
    wait "$rpid" 2>/dev/null || true
)"

[ -n "$idx" ] || exit 0
action="${ROW_ACTIONS[$idx]:-}"
[ -n "$action" ] || exit 0

case "$action" in
    ai-window)
        detach_delayed 0.22 "$SCRIPT_DIR/ai.sh" window
        ;;
    ai-backend)
        detach "$SCRIPT_DIR/ai.sh" backend toggle
        ;;
    ai-model)
        detach "$SCRIPT_DIR/ai.sh" model next
        ;;
    ai-*)
        detach "$SCRIPT_DIR/ai.sh" "${action#ai-}"
        ;;
esac
