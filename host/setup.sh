#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root (e.g. sudo bash host/setup.sh)"; exit 1; }

TARGET_USER="${SUDO_USER:-$(logname)}"
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=scripts/lib/packages.sh
source "$REPO_DIR/scripts/lib/packages.sh"
# shellcheck source=scripts/lib/debian.sh
source "$REPO_DIR/scripts/lib/debian.sh"

echo "================================================================="
echo "==> [Debian Testing] Configuración de Sistema y Paquetes Base"
echo "================================================================="

echo "==> Higiene APT previa (fuentes Docker, duplicados, reparaciones)..."
bash "$REPO_DIR/scripts/apt-maintenance.sh"

# ------------------------------------------------------------------------------
# 1. Validación de Debian Testing rolling (sin Backports)
# ------------------------------------------------------------------------------
echo "==> Verificando suite Debian Testing (rolling, sin Backports)..."

BACKPORTS_FILE="/etc/apt/sources.list.d/debian-backports.sources"
if [ -f "$BACKPORTS_FILE" ]; then
    rm -f "$BACKPORTS_FILE"
    echo "  ✔ Eliminado $BACKPORTS_FILE (no aplica en Debian Testing)."
fi

if debian_is_testing; then
    echo "  ✔ Debian Testing detectado (paquetes desde main)."
    if ! debian_sources_tracks_testing; then
        echo "  ⚠️ Tus fuentes APT no usan explícitamente 'Suites: testing'."
        echo "     Para mantener el sistema en Testing rolling permanente (sin congelarse en un"
        echo "     codename), usá 'Suites: testing' en /etc/apt/sources.list.d/debian.sources."
    fi
else
    echo "  ⚠️ No se detectó el archive 'testing' de Debian en apt-cache policy."
    echo "     Este repositorio está orientado a estaciones Debian Testing (rolling); continúo con precaución."
fi

echo "==> Actualizando índices APT (las actualizaciones del sistema corren vía 'devctl update')..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y

# ------------------------------------------------------------------------------
# 2. Soporte para AppImage (FUSE 2 nativo / Fallback Auto-extraíble)
# ------------------------------------------------------------------------------
APPIMAGE_FUSE_PKGS=()
FUSE2_DISPONIBLE=false

# Devuelve 0 si el paquete tiene un candidato de instalación real.
has_apt_candidate() {
    local candidate
    candidate=$(LC_ALL=C apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
    [ -n "$candidate" ] && [ "$candidate" != "(none)" ]
}

# 1. Comprobar si existe un candidato de instalación real para FUSE 2
for fpkg in libfuse2t64 libfuse2; do
    if has_apt_candidate "$fpkg"; then
        APPIMAGE_FUSE_PKGS+=("$fpkg")
        FUSE2_DISPONIBLE=true
        break
    fi
done

# 2. Si no hay FUSE 2, dependemos de fuse3 y del fallback de extracción
if [ "$FUSE2_DISPONIBLE" = false ]; then
    if has_apt_candidate "fuse3"; then
        APPIMAGE_FUSE_PKGS+=("fuse3")
    fi

    # Configurar el fallback global para AppImages en sistemas sin FUSE 2
    if ! grep -q "APPIMAGE_EXTRACT_AND_RUN" /etc/environment 2>/dev/null; then
        echo "Configurando fallback de extracción para AppImages..."
        echo "APPIMAGE_EXTRACT_AND_RUN=1" | tee -a /etc/environment > /dev/null
    fi
fi

echo "==> Preconfigurando Tshark (wireshark-common) para captura de paquetes sin root..."
echo "wireshark-common wireshark-common/install-setuid boolean true" | debconf-set-selections

BASE_APT_PKGS=()
read_manifest "$REPO_DIR/packages/apt-base.txt" BASE_APT_PKGS

echo "==> Instalando paquetes base, CLI moderna, sysadmin, Flatpak, AppImage y Podman..."
apt-get install -y "${BASE_APT_PKGS[@]}" "${APPIMAGE_FUSE_PKGS[@]}"

if getent group wireshark >/dev/null 2>&1; then
    usermod -aG wireshark "$TARGET_USER" || true
fi

# ------------------------------------------------------------------------------
# 3. Configuración de Flathub para Aplicaciones de Escritorio
# ------------------------------------------------------------------------------
echo "==> Configurando repositorio Flathub (aplicaciones de escritorio)..."
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || \
  echo "  ⚠️ No se pudo registrar Flathub en este momento (verifica conexión de red)."

# ------------------------------------------------------------------------------
# 4. Directorio Dedicado para AppImages y Herramientas Portables
# ------------------------------------------------------------------------------
APPIMAGE_DIR="$USER_HOME/Aplicaciones"
mkdir -p "$APPIMAGE_DIR"
chown "$TARGET_USER:$TARGET_USER" "$APPIMAGE_DIR"
chmod 755 "$APPIMAGE_DIR"

# ------------------------------------------------------------------------------
# 5. Podman Rootless: rangos subuid/subgid y systemd linger
# ------------------------------------------------------------------------------
echo "==> Verificando rangos subuid y subgid para $TARGET_USER..."
if ! grep -q "^${TARGET_USER}:" /etc/subuid 2>/dev/null; then
    echo "${TARGET_USER}:100000:65536" >> /etc/subuid
fi
if ! grep -q "^${TARGET_USER}:" /etc/subgid 2>/dev/null; then
    echo "${TARGET_USER}:100000:65536" >> /etc/subgid
fi

echo "==> Habilitando systemd linger para $TARGET_USER..."
loginctl enable-linger "$TARGET_USER"

echo "================================================================="
echo "✔ Host setup completado (Debian Testing + Flatpak + AppImage + Podman Rootless)."
echo "  💡 Política de energía (solo suspensión a RAM): make power"
echo "================================================================="
