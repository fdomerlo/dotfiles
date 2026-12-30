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
    DEBIAN_SOURCES="/etc/apt/sources.list.d/debian.sources"
    LEGACY_SOURCES="/etc/apt/sources.list"
    DEBIAN_SOURCES_CANONICAL=$(cat <<'EOF'
Types: deb
URIs: http://deb.debian.org/debian/
Suites: testing
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://security.debian.org/debian-security/
Suites: testing-security
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
)
    NEED_SOURCES_FIX=0
    if ! debian_sources_tracks_testing; then
        NEED_SOURCES_FIX=1
    elif [ ! -r "$DEBIAN_SOURCES" ]; then
        NEED_SOURCES_FIX=1
    else
        for comp in main contrib non-free non-free-firmware; do
            if ! grep -vE '^[[:space:]]*(#|$)' "$DEBIAN_SOURCES" | grep -qE "^Components:.*\b${comp}\b"; then
                NEED_SOURCES_FIX=1
                break
            fi
        done
    fi

    if [ "$NEED_SOURCES_FIX" -eq 1 ]; then
        SRC_STAMP="$(date +%Y%m%d%H%M%S)"
        if [ -f "$DEBIAN_SOURCES" ]; then
            cp -a "$DEBIAN_SOURCES" "${DEBIAN_SOURCES}.bak.${SRC_STAMP}"
            echo "  ℹ️ Backup creado: ${DEBIAN_SOURCES}.bak.${SRC_STAMP}"
        fi
        if [ -f "$LEGACY_SOURCES" ] && grep -vE '^[[:space:]]*(#|$)' "$LEGACY_SOURCES" >/dev/null 2>&1; then
            mv "$LEGACY_SOURCES" "${LEGACY_SOURCES}.bak.${SRC_STAMP}"
            echo "  ℹ️ Backup creado y retirado: ${LEGACY_SOURCES}.bak.${SRC_STAMP}"
        fi
        mkdir -p "$(dirname "$DEBIAN_SOURCES")"
        printf '%s\n' "$DEBIAN_SOURCES_CANONICAL" > "$DEBIAN_SOURCES"
        echo "  ✔ Fuentes APT normalizadas a DEB822 (testing + main contrib non-free non-free-firmware)."
    else
        echo "  ✔ Fuentes APT ya siguen 'testing' con main contrib non-free non-free-firmware."
    fi
else
    echo "  ⚠️ No se detectó el archive 'testing' de Debian en apt-cache policy."
    echo "     Este repositorio está orientado a estaciones Debian Testing (rolling); continúo con precaución."
    echo "     Para migrar desde Stable, consultá docs/stable-to-testing-runbook.md."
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

echo "==> Preconfigurando GDM3 como display manager por defecto..."
echo "gdm3 shared/default-x-display-manager select gdm3" | debconf-set-selections

BASE_APT_PKGS=()
read_manifest "$REPO_DIR/packages/apt-base.txt" BASE_APT_PKGS

echo "==> Instalando paquetes base, GNOME fallback (gdm3), CLI moderna, sysadmin, Flatpak, AppImage y Podman..."
apt-get install -y "${BASE_APT_PKGS[@]}" "${APPIMAGE_FUSE_PKGS[@]}"

# Microcode, firmware y aceleración de video (filtrados por hardware cuando es posible).
if [ -r "$REPO_DIR/packages/apt-firmware.txt" ]; then
    RAW_FW_PKGS=()
    read_manifest "$REPO_DIR/packages/apt-firmware.txt" RAW_FW_PKGS

    HAS_AMD_CPU=false
    HAS_INTEL_CPU=false
    if [ -r /proc/cpuinfo ]; then
        grep -q "AuthenticAMD" /proc/cpuinfo && HAS_AMD_CPU=true
        grep -q "GenuineIntel" /proc/cpuinfo && HAS_INTEL_CPU=true
    fi

    HAS_LSPCI=false
    PCI_GPU=""
    if command -v lspci >/dev/null 2>&1; then
        HAS_LSPCI=true
        PCI_GPU="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' || true)"
    fi

    FW_TO_INSTALL=()
    for pkg in "${RAW_FW_PKGS[@]}"; do
        case "$pkg" in
            amd64-microcode)
                [ "$HAS_AMD_CPU" = true ] || continue ;;
            intel-microcode)
                [ "$HAS_INTEL_CPU" = true ] || continue ;;
            firmware-amd-graphics)
                if [ "$HAS_LSPCI" = true ] && ! grep -qiE 'amd|ati|radeon' <<<"$PCI_GPU"; then
                    continue
                fi ;;
            firmware-intel-graphics|intel-media-va-driver)
                if [ "$HAS_LSPCI" = true ] && ! grep -qi 'intel' <<<"$PCI_GPU"; then
                    continue
                fi ;;
        esac
        if has_apt_candidate "$pkg"; then
            FW_TO_INSTALL+=("$pkg")
        fi
    done

    if [ "${#FW_TO_INSTALL[@]}" -gt 0 ]; then
        echo "==> Instalando microcode/firmware/aceleración detectados (${FW_TO_INSTALL[*]})..."
        apt-get install -y "${FW_TO_INSTALL[@]}"
    fi
fi

# Habilitar NetworkManager si está instalado (sin reiniciar en caliente para no cortar SSH).
if systemctl list-unit-files NetworkManager.service >/dev/null 2>&1; then
    if ! systemctl is-enabled --quiet NetworkManager.service 2>/dev/null; then
        systemctl enable NetworkManager.service >/dev/null 2>&1 || true
        echo "  ✔ NetworkManager.service habilitado (activo tras el próximo reinicio)."
    fi
fi

# Habilitar GDM3 como display manager estándar (deshabilitando greetd si quedó de una prueba previa).
if systemctl list-unit-files greetd.service >/dev/null 2>&1 && systemctl is-enabled --quiet greetd.service 2>/dev/null; then
    systemctl disable greetd.service >/dev/null 2>&1 || true
    echo "  ✔ greetd.service deshabilitado para ceder el inicio de sesión a gdm3."
fi
if systemctl list-unit-files gdm3.service >/dev/null 2>&1; then
    systemctl enable gdm3.service >/dev/null 2>&1 || true
    systemctl set-default graphical.target >/dev/null 2>&1 || true
    echo "  ✔ gdm3.service habilitado (graphical.target)."
elif systemctl list-unit-files gdm.service >/dev/null 2>&1; then
    systemctl enable gdm.service >/dev/null 2>&1 || true
    systemctl set-default graphical.target >/dev/null 2>&1 || true
    echo "  ✔ gdm.service habilitado (graphical.target)."
fi

# TRIM periódico en SSD/NVMe (no-op en HDD) y opción noatime en / ext4.
if systemctl list-unit-files fstrim.timer >/dev/null 2>&1; then
    if ! systemctl is-enabled --quiet fstrim.timer 2>/dev/null; then
        systemctl enable fstrim.timer >/dev/null 2>&1 || true
        echo "  ✔ fstrim.timer habilitado."
    fi
fi
if [ -r /etc/fstab ] && awk '$2=="/" && $3=="ext4" {found=1} END {exit !found}' /etc/fstab; then
    if ! awk '$1 !~ /^#/ && $2=="/" && $3=="ext4" && $4 ~ /(^|,)noatime(,|$)/ {found=1} END {exit !found}' /etc/fstab; then
        FSTAB_STAMP="$(date +%Y%m%d%H%M%S)"
        cp -a /etc/fstab "/etc/fstab.bak.${FSTAB_STAMP}"
        echo "  ℹ️ Backup creado: /etc/fstab.bak.${FSTAB_STAMP}"
        sed -i -E '/^[[:space:]]*[^#[:space:]]+[[:space:]]+\/[[:space:]]+ext4[[:space:]]+/ {
            s/errors=remount-ro/noatime,errors=remount-ro/
            t
            s/([[:space:]]+ext4[[:space:]]+)([^[:space:]]+)/\1noatime,\2/
        }' /etc/fstab
        echo "  ✔ Agregada opción 'noatime' a / (ext4) en /etc/fstab."
    fi
fi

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
