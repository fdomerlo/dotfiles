#!/usr/bin/env bash
# ==============================================================================
# scripts/gnome-fallback.sh - Instala GNOME estándar como sesión de recuperación
#                             y cambia el display manager activo a gdm3.
#
# Uso:
#   make gnome-fallback
#   bash scripts/gnome-fallback.sh
# ==============================================================================
set -euo pipefail

if [ "$EUID" -eq 0 ]; then
    echo "ERROR: Ejecutá este script como usuario normal (sin sudo)." >&2
    exit 1
fi

command -v sudo >/dev/null 2>&1 || { echo "ERROR: sudo no está disponible." >&2; exit 1; }
sudo -v

echo "================================================================="
echo "==> Instalando GNOME fallback (gnome-core + gdm3)"
echo "================================================================="

export DEBIAN_FRONTEND=noninteractive
NEED_INSTALL=0
for pkg in gnome-core gdm3 gnome-software-plugin-flatpak; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
        NEED_INSTALL=1
        break
    fi
done

if [ "$NEED_INSTALL" -eq 1 ]; then
    echo "gdm3 shared/default-x-display-manager select gdm3" | sudo debconf-set-selections
    sudo apt-get update -y
    sudo apt-get install -y gnome-core gdm3 gnome-software-plugin-flatpak
else
    echo "  ✔ gnome-core, gdm3 y gnome-software-plugin-flatpak ya están instalados."
fi

if systemctl list-unit-files greetd.service >/dev/null 2>&1 && systemctl is-enabled --quiet greetd.service 2>/dev/null; then
    echo "==> Deshabilitando greetd.service para ceder display-manager.service a gdm3..."
    sudo systemctl disable greetd.service || true
fi

if systemctl list-unit-files gdm3.service >/dev/null 2>&1; then
    sudo systemctl enable gdm3.service
elif systemctl list-unit-files gdm.service >/dev/null 2>&1; then
    sudo systemctl enable gdm.service
fi
sudo systemctl set-default graphical.target

echo "================================================================="
echo "✔ GNOME fallback instalado y GDM3 habilitado."
echo "  Reiniciá el equipo (o ejecutá 'sudo systemctl restart display-manager')"
echo "  para elegir entre 'Hyprland' y 'GNOME' en GDM."
echo "================================================================="
