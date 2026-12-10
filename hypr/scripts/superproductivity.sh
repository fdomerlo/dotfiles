#!/usr/bin/env bash
# ==============================================================================
# Lanza SuperProductivity (Flatpak oficial de Flathub o binario nativo).
# ==============================================================================
set -euo pipefail

if command -v flatpak >/dev/null 2>&1 && flatpak info com.super_productivity.SuperProductivity >/dev/null 2>&1; then
    exec flatpak run com.super_productivity.SuperProductivity "$@"
elif command -v superproductivity >/dev/null 2>&1; then
    exec superproductivity "$@"
fi

command -v notify-send >/dev/null 2>&1 && \
    notify-send -a "SuperProductivity" -t 4500 \
        "SuperProductivity no está instalado" \
        "Instalalo con 'make tooling' o 'flatpak install flathub com.super_productivity.SuperProductivity'." || true
exit 1
