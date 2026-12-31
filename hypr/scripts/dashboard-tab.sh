#!/usr/bin/env bash
# ==============================================================================
# Abre el Centro Unificado (Rofi 2.0) en una pestaña concreta (0–4):
#   0 Apps · 1 Dev & IA · 2 Media/Capturar · 3 Todo · 4 Sistema
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

tab="${1:-3}"
case "$tab" in
    0) mode="apps" ;;
    1) mode="dev" ;;
    2) mode="capturar" ;;
    4) mode="sistema" ;;
    *) mode="todo" ;;
esac
exec "$SCRIPT_DIR/launcher-toggle.sh" "$mode"
