#!/usr/bin/env bash
# ==============================================================================
# Emisor JSON one-shot para el botón de tema/apariencia en Waybar (signal 14).
# Sin polling ni loops: solo corre al inicio de Waybar o al recibir RTMIN+14.
# ==============================================================================
set -euo pipefail

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ACTIVE_LINK="$HYPR_DIR/themes/active"
MODE_FILE="$CONFIG_HOME/hypr/smart-gaps.mode"

theme="desconocido"
if [ -L "$ACTIVE_LINK" ]; then
    theme="$(basename "$(readlink "$ACTIVE_LINK")")"
fi

case "$theme" in
    *light*) polarity="light"; polarity_label="Claro" ;;
    *)       polarity="dark";  polarity_label="Oscuro" ;;
esac

sg_mode="auto"
sg_label="Automático (Smart Gaps)"
if [ -f "$MODE_FILE" ]; then
    case "$(tr -d '[:space:]' <"$MODE_FILE" 2>/dev/null || true)" in
        isla|islands|island|notch|off|false|0)
            sg_mode="isla"
            sg_label="Siempre Isla"
            ;;
        fija|fijo|fixed|dock)
            sg_mode="fija"
            sg_label="Siempre Fija"
            ;;
    esac
fi

tooltip="Tema: ${theme} (${polarity_label})\nBordes y barra: ${sg_label}\n\nClick izq.: Menú de apariencia y gaps\nClick der.: Alternar Claro / Oscuro\nClick medio: Alternar Auto / Isla / Fija"

printf '{"text":"󰔎","class":["%s","mode-%s"],"tooltip":"%s"}\n' \
    "$polarity" "$sg_mode" "$tooltip"
