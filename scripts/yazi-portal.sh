#!/usr/bin/env bash
# ==============================================================================
# Compila e instala xdg-desktop-portal-termfilechooser (Debian Testing)
# para usar Yazi como selector nativo de archivos (Abrir / Guardar) en Hyprland,
# manteniendo GNOME fallback 100% limpio mediante hyprland-portals.conf.
#
# Uso:
#   make yazi-portal
#   bash scripts/yazi-portal.sh
# ==============================================================================
set -euo pipefail

if [ "$EUID" -eq 0 ]; then
    echo "ERROR: Ejecutá este script como usuario normal (usa sudo solo donde hace falta)." >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
PORTAL_DIR="$REPO_DIR/hypr/xdg-desktop-portal"
UPSTREAM_URL="https://github.com/boydaihungst/xdg-desktop-portal-termfilechooser.git"

command -v sudo >/dev/null 2>&1 || { echo "Falta sudo." >&2; exit 1; }
command -v apt-get >/dev/null 2>&1 || { echo "Este script requiere Debian/APT." >&2; exit 1; }

echo "================================================================="
echo "==> Instalando dependencias y portal termfilechooser (Yazi)"
echo "================================================================="

sudo -v

BUILD_DEPS=(meson ninja-build pkg-config libsystemd-dev libinih-dev scdoc git)
RUNTIME_EXTRAS=(udiskie imagemagick python3-gi gir1.2-gtk-4.0)

echo "==> Instalando dependencias de compilación y utilidades de Yazi..."
sudo apt-get update -y
sudo apt-get install -y "${BUILD_DEPS[@]}" "${RUNTIME_EXTRAS[@]}"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Clonando $UPSTREAM_URL..."
git clone --depth=1 "$UPSTREAM_URL" "$TMP_DIR/termfilechooser"

echo "==> Compilando con Meson + Ninja..."
cd "$TMP_DIR/termfilechooser"
meson setup build --prefix=/usr
ninja -C build

echo "==> Instalando xdg-desktop-portal-termfilechooser..."
sudo ninja -C build install

mkdir -p "$CONFIG_HOME/xdg-desktop-portal-termfilechooser" "$CONFIG_HOME/xdg-desktop-portal" "$CONFIG_HOME/yazi" "$HOME/.local/share/applications"
ln -sfn "$PORTAL_DIR/termfilechooser-config" "$CONFIG_HOME/xdg-desktop-portal-termfilechooser/config"
ln -sfn "$PORTAL_DIR/yazi-wrapper.sh" "$CONFIG_HOME/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh"
chmod +x "$PORTAL_DIR/yazi-wrapper.sh"

ln -sfn "$REPO_DIR/shell/yazi/package.toml" "$CONFIG_HOME/yazi/package.toml"
ln -sfn "$REPO_DIR/shell/yazi/yazi-actions.sh" "$CONFIG_HOME/yazi/yazi-actions.sh"
ln -sfn "$REPO_DIR/shell/yazi/yazi-drag.py" "$CONFIG_HOME/yazi/yazi-drag.py"
ln -sfn "$REPO_DIR/shell/yazi/yazi.desktop" "$HOME/.local/share/applications/yazi.desktop"

ln -sfn "$PORTAL_DIR/hyprland-portals-termfilechooser.conf" \
    "$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf"

if command -v xdg-mime >/dev/null 2>&1; then
    xdg-mime default yazi.desktop inode/directory 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal >/dev/null 2>&1 || \
        systemctl --user restart xdg-desktop-portal >/dev/null 2>&1 || true
fi

echo "✔ xdg-desktop-portal-termfilechooser instalado y activado para Hyprland."
echo "  (GNOME sigue usando su selector estándar al cerrar Hyprland.)"
