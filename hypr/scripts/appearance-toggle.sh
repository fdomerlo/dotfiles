#!/usr/bin/env bash
# ==============================================================================
# Alterna el menú de apariencia heredando el estilo del tema activo (Rofi 2.0).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

if [ -x "$SCRIPT_DIR/toggle-menu.sh" ]; then
    exec "$SCRIPT_DIR/toggle-menu.sh" 'Apariencia' "$SCRIPT_DIR/appearance-menu.sh"
fi
exec "$SCRIPT_DIR/appearance-menu.sh"
