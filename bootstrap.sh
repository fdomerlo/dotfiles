#!/usr/bin/env bash
# ==============================================================================
# bootstrap.sh - Preparación mínima tras una netinstall de Debian Testing.
#
# Instalar herramientas mínimas para clonar/aprovisionar ~/.dotfiles y asegurar
# que el usuario normal tenga privilegios sudo (en caso de haber definido
# contraseña de root durante el instalador de Debian).
#
# Uso (como root o con sudo):
#   su -c "bash bootstrap.sh <usuario>"
#   sudo bash bootstrap.sh
# ==============================================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Ejecutá este script como root (ej: su -c 'bash bootstrap.sh <usuario>' o sudo bash bootstrap.sh)." >&2
    exit 1
fi

TARGET_USER="${1:-${SUDO_USER:-}}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
    # Si se ejecutó vía `su -` sin argumento, intentar detectar el usuario normal con UID 1000+.
    if id -un 1000 >/dev/null 2>&1; then
        TARGET_USER="$(id -un 1000)"
    else
        echo "ERROR: Indicá el usuario normal: bash bootstrap.sh <usuario>" >&2
        exit 1
    fi
fi

if ! id "$TARGET_USER" >/dev/null 2>&1; then
    echo "ERROR: El usuario '$TARGET_USER' no existe." >&2
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Instalando prerrequisitos mínimos (sudo, git, curl, make, ca-certificates)..."
apt-get update -y
apt-get install -y sudo git curl make ca-certificates

if ! id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx "sudo"; then
    echo "==> Agregando '$TARGET_USER' al grupo sudo..."
    usermod -aG sudo "$TARGET_USER"
    echo "  ⚠ Cerrá sesión y volvé a entrar (o ejecutá 'su - $TARGET_USER') para activar el grupo sudo."
else
    echo "  ✔ '$TARGET_USER' ya pertenece al grupo sudo."
fi

echo "✔ Bootstrap completado. Como '$TARGET_USER', cloná ~/.dotfiles y ejecutá 'make install'."
