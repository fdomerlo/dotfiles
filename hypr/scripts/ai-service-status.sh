#!/usr/bin/env bash
# ==============================================================================
# Estado del asistente IA (OpenCode + servicio de fondo) para Waybar.
#
# El indicador queda siempre visible: activo cuando el servicio de fondo de
# OpenCode está corriendo y atenuado cuando trabaja en modo independiente.
# Tooltip informa el backend y las acciones de los 3 botones del mouse.
# ==============================================================================
set -euo pipefail

motor_line="Motor IA: OpenCode"

pid="$(pgrep -u "$USER" -f '(^|/)opencode[[:space:]]+serve[[:space:]]+--service([[:space:]]|$)' 2>/dev/null | head -n1 || true)"

text="󰚩 IA"

if [ -n "$pid" ]; then
    rss_kb="$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
    rss_mb=""
    if [[ "${rss_kb:-}" =~ ^[0-9]+$ ]]; then
        rss_mb="$(( (rss_kb + 512) / 1024 ))"
    fi

    state_file="${XDG_STATE_HOME:-$HOME/.local/state}/opencode/service.json"
    url=""
    if [ -r "$state_file" ] && command -v jq >/dev/null 2>&1; then
        url="$(jq -r '.url // empty' "$state_file" 2>/dev/null || true)"
    fi

    if [ -n "$url" ] && [ -n "$rss_mb" ]; then
        detail="$url · ${rss_mb} MiB RAM"
    elif [ -n "$url" ]; then
        detail="$url"
    elif [ -n "$rss_mb" ]; then
        detail="${rss_mb} MiB RAM"
    else
        detail="PID $pid"
    fi

    class="active"
    svc_line="Servicio OpenCode: activo (${detail})"
else
    class="idle"
    svc_line="Servicio OpenCode: apagado (modo independiente)"
fi

tooltip="${motor_line}"$'\n'"${svc_line}"$'\n'"Click izq.: Menú IA · Click medio: TUI completa · Click der.: TUI mini"
tooltip_pango="${tooltip//&/&amp;}"
tooltip_pango="${tooltip_pango//</&lt;}"
tooltip_pango="${tooltip_pango//>/&gt;}"

if command -v jq >/dev/null 2>&1; then
    jq -nc --arg text "$text" --arg cls "$class" --arg tip "$tooltip_pango" \
        '{text: $text, class: $cls, tooltip: $tip}'
else
    escaped_tooltip="${tooltip_pango//$'\n'/\\n}"
    printf '{"text": "%s", "class": "%s", "tooltip": "%s"}\n' \
        "$text" "$class" "$escaped_tooltip"
fi
