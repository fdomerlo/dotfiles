#!/usr/bin/env bash
# ==============================================================================
# Abre una pestaña concreta del Centro Unificado (Rofi 2.0).
#   0 Apps · 1 Dev & IA · 2 Dashboard/Todo · 3 Media/Capturar · 4 Sistema
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

tab="${1:-2}"
case "$tab" in
    0) mode="apps" ;;
    1) mode="dev" ;;
    3) mode="capturar" ;;
    4) mode="sistema" ;;
    *) mode="todo" ;;
esac
exec "$SCRIPT_DIR/launcher-toggle.sh" "$mode"
