#!/usr/bin/env bash
# scripts/setup_agy.sh - Instalación de Antigravity App vía repositorio APT oficial (componente opcional)
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Ejecutá este script como usuario normal (sin sudo)." >&2
    exit 1
fi

AGY_PKG="antigravity-app"
AGY_KEYRING="/etc/apt/keyrings/antigravity-repo-key.gpg"
AGY_KEY_URL="https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg"
AGY_REPO_URI="https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/"
AGY_SOURCES="/etc/apt/sources.list.d/antigravity-app.sources"
AGY_LIST="/etc/apt/sources.list.d/antigravity-app.list"

LEGACY_INSTALL_DIR="/opt/Antigravity-x64"
LEGACY_SYMLINK_BIN="/usr/local/bin/antigravity"
LEGACY_DESKTOP_FILE="/usr/share/applications/antigravity.desktop"

echo "================================================================="
echo "=== Instalación de Antigravity Desktop ($AGY_PKG via APT) ==="
echo "================================================================="

AGY_APT_DIRTY=0

# 1. Importar clave de firma del repositorio APT oficial
if [[ ! -f "$AGY_KEYRING" ]]; then
    echo "==> Importando clave oficial del repositorio APT de Antigravity..."
    tmp_key="$(mktemp)"
    trap 'rm -f "$tmp_key"' EXIT
    curl -fsSL "$AGY_KEY_URL" -o "$tmp_key"
    sudo install -d -m 0755 /etc/apt/keyrings
    sudo gpg --dearmor --yes -o "$AGY_KEYRING" < "$tmp_key"
    sudo chmod a+r "$AGY_KEYRING"
    rm -f "$tmp_key"
    trap - EXIT
    AGY_APT_DIRTY=1
fi

# 2. Configurar repositorio APT en formato canónico DEB822 (respetando .list si ya existe)
if [[ ! -f "$AGY_SOURCES" ]] && [[ ! -f "$AGY_LIST" ]]; then
    echo "==> Configurando repositorio oficial APT de Antigravity (DEB822)..."
    sudo tee "$AGY_SOURCES" >/dev/null <<EOF
Types: deb
URIs: $AGY_REPO_URI
Suites: antigravity-app-debian
Components: main
Signed-By: $AGY_KEYRING
EOF
    AGY_APT_DIRTY=1
fi

# 3. Instalar paquete antigravity-app si no está presente
if ! dpkg -s "$AGY_PKG" &>/dev/null; then
    echo "==> Instalando $AGY_PKG desde repositorio APT..."
    sudo apt-get update -y
    sudo apt-get install -y "$AGY_PKG"
    echo "✔ $AGY_PKG instalado correctamente."
else
    [[ "$AGY_APT_DIRTY" -eq 1 ]] && sudo apt-get update -y
    echo "✔ $AGY_PKG ya está instalado (gestionado por APT)."
fi

# 4. Limpiar integración legacy del instalador tar.gz (/opt/Antigravity-x64) si existía
if [[ -L "$LEGACY_SYMLINK_BIN" ]]; then
    legacy_target="$(readlink "$LEGACY_SYMLINK_BIN" 2>/dev/null || true)"
    if [[ "$legacy_target" == "$LEGACY_INSTALL_DIR/"* ]]; then
        echo "==> Eliminando symlink legacy $LEGACY_SYMLINK_BIN (-> $legacy_target)..."
        sudo rm -f "$LEGACY_SYMLINK_BIN"
    fi
fi

if [[ -f "$LEGACY_DESKTOP_FILE" ]] && grep -qx "Exec=$LEGACY_SYMLINK_BIN" "$LEGACY_DESKTOP_FILE" 2>/dev/null; then
    echo "==> Eliminando lanzador legacy $LEGACY_DESKTOP_FILE..."
    sudo rm -f "$LEGACY_DESKTOP_FILE"
    if command -v update-desktop-database &>/dev/null; then
        sudo update-desktop-database /usr/share/applications/
    fi
fi

if [[ -d "$LEGACY_INSTALL_DIR" ]]; then
    echo "  ⚠️ Se detectó instalación legacy en $LEGACY_INSTALL_DIR."
    echo "     Una vez verificado $AGY_PKG, podés eliminarla con: sudo rm -rf $LEGACY_INSTALL_DIR"
fi

echo "✔ Integración de Antigravity Desktop (APT) completada."
