#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "[-] Error: Este script debe ejecutarse como usuario normal (SIN sudo)."
    exit 1
fi

echo "================================================================="
echo "==> Configurando Podman en modo Rootless para el usuario: $USER"
echo "================================================================="

if ! command -v podman &> /dev/null; then
    echo "[-] Error: No se encontró podman en el sistema."
    echo "    Asegúrate de ejecutar 'sudo bash host/setup.sh' primero."
    exit 1
fi

echo "==> Deshabilitando servicios previos de Docker Rootless si existen..."
systemctl --user disable --now docker.service docker.socket 2>/dev/null || true

echo "==> Verificando runtime OCI (crun) de Podman..."
CUR_RUNTIME="$(podman info --format '{{.Host.OCIRuntime.Name}}' 2>/dev/null || true)"
if command -v crun &> /dev/null; then
    if [ "$CUR_RUNTIME" != "crun" ]; then
        podman system migrate --new-runtime crun
        echo "  ✔ Podman migrado al runtime crun."
    else
        echo "  ✔ Podman ya usa el runtime crun."
    fi
elif [ -z "$CUR_RUNTIME" ]; then
    podman system migrate
fi

echo "==> Configurando optimizaciones de red Rootless (pasta/passt)..."
mkdir -p "$HOME/.config/containers"
if [ ! -f "$HOME/.config/containers/containers.conf" ]; then
    cat <<'EOF' > "$HOME/.config/containers/containers.conf"
[network]
default_rootless_network_cmd = "pasta"
EOF
    echo "  ✔ containers.conf configurado con backend de red pasta."
fi

echo "==> Configurando registros de contenedores (Docker Hub, Quay, GHCR)..."
if [ ! -f "$HOME/.config/containers/registries.conf" ]; then
    cat <<'EOF' > "$HOME/.config/containers/registries.conf"
unqualified-search-registries = ["docker.io", "quay.io", "ghcr.io"]
EOF
    echo "  ✔ registries.conf configurado."
fi

echo "==> Verificando servicio de usuario systemd podman.socket..."
if ! systemctl --user is-enabled --quiet podman.socket 2>/dev/null || ! systemctl --user is-active --quiet podman.socket 2>/dev/null; then
    systemctl --user daemon-reload
    systemctl --user enable --now podman.socket
else
    echo "  ✔ podman.socket ya está habilitado y activo."
fi

echo "==> Verificando estado de Podman Rootless..."
if [ "$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" = "true" ]; then
    echo "✔ Podman Rootless está activo y respondiendo correctamente."
    echo "  Versión: $(podman --version)"
    echo "  Runtime: $(podman info --format '{{.Host.OCIRuntime.Name}}' 2>/dev/null || echo 'crun')"
    echo "  Socket:  ${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock"
else
    echo "⚠️ Advertencia: Podman info no reporta modo Rootless activo."
fi

echo "================================================================="
echo "✔ Configuración de Podman Rootless completada."
echo "================================================================="
