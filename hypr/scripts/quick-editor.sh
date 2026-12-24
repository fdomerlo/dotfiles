#!/usr/bin/env bash
# ==============================================================================
# Lanza un editor ligero flotante para notas rápidas (buffer limpio por defecto).
#
# Usa `micro` en Kitty flotante (atajos estándar: Ctrl+S, Ctrl+C/V, Ctrl+Q).
# Si `micro` no está instalado, cae en Neovim sin plugins en modo inserción.
#
# Uso:
#   quick-editor.sh              # buffer en blanco
#   quick-editor.sh archivo.md   # abre un archivo puntual
# ==============================================================================
set -euo pipefail

if ! command -v kitty >/dev/null 2>&1; then
    exit 1
fi

if command -v micro >/dev/null 2>&1; then
    exec kitty --class=quick-editor --title="◈ NOTAS" -- micro "$@"
fi

if command -v nvim >/dev/null 2>&1; then
    exec kitty --class=quick-editor --title="◈ NOTAS" -- \
        nvim --clean -c "set wrap linebreak clipboard+=unnamedplus" -c "startinsert" "$@"
fi

if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Notas rápidas" -u critical "Sin editor disponible" \
        "Instalá micro (paquete en packages/apt-hyprland.txt) o nvim." 2>/dev/null || true
fi
exit 1
