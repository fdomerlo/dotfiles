#!/usr/bin/env bash
# ==============================================================================
# Alterna el Centro Unificado en Rofi 2.0 (pestaña Todo).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
exec "$SCRIPT_DIR/launcher-toggle.sh" todo
