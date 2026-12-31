#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Ejecutá este script como usuario normal (sin sudo)." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=scripts/lib/packages.sh
source "$REPO_DIR/scripts/lib/packages.sh"
# shellcheck source=scripts/lib/downloads.sh
source "$REPO_DIR/scripts/lib/downloads.sh"
# shellcheck source=scripts/lib/yazi.sh
source "$REPO_DIR/scripts/lib/yazi.sh"

export PATH="$HOME/.local/bin:$HOME/.local/share/fnm:$HOME/.cargo/bin:$PATH"

echo "================================================================="
echo "==> Instalando DevManagers (gh, uv, fnm, sdkman, go, rustup, yazi, mc, lazydocker)..."
echo "================================================================="

if ! command -v gh &> /dev/null; then
    echo "Instalando GitHub CLI (gh vía binario oficial)..."
    
    # 1. Crear directorio local de binarios si no existe
    mkdir -p "$HOME/.local/bin"
    
    # 2. Detectar arquitectura del procesador
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then 
        ARCH="amd64"
    elif [ "$DET_ARCH" = "arm64" ]; then 
        ARCH="arm64"
    else
        ARCH="386"
    fi
    
    # 3. Obtener la última etiqueta de versión limpia (ej. v2.40.0) vía redirección HTTP (sin rate-limit de API)
    GH_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/cli/cli/releases/latest)
    GH_VERSION="${GH_LATEST_URL##*/}"
    # Quitarle la 'v' inicial para que coincida con el nombre de las carpetas internas
    VERSION_NUM="${GH_VERSION#v}"
    
    # 4. Descargar a disco, verificar SHA256 y extraer el binario
    TMP_DIR=$(mktemp -d)
    GH_ASSET="gh_${VERSION_NUM}_linux_${ARCH}.tar.gz"
    curl -fsSL "https://github.com/cli/cli/releases/download/${GH_VERSION}/${GH_ASSET}" -o "$TMP_DIR/$GH_ASSET"
    verify_sha256_url "$TMP_DIR/$GH_ASSET" "$GH_ASSET" \
        "https://github.com/cli/cli/releases/download/${GH_VERSION}/gh_${VERSION_NUM}_checksums.txt" || {
        rm -rf "$TMP_DIR"
        exit 1
    }
    tar -xzf "$TMP_DIR/$GH_ASSET" -C "$TMP_DIR" --strip-components=1
    
    mv "$TMP_DIR/bin/gh" "$HOME/.local/bin/gh"
    chmod +x "$HOME/.local/bin/gh"
    rm -rf "$TMP_DIR"
    
    echo "✔ gh instalado correctamente en ~/.local/bin/gh"
else
    echo "✔ gh ya está instalado"
fi

if ! command -v uv &> /dev/null && [ ! -f "$HOME/.local/bin/uv" ]; then
    echo "Instalando uv (Astral Python Package Manager)..."
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
else
    echo "✔ uv ya está instalado"
fi

if ! command -v fnm &> /dev/null && [ ! -d "$HOME/.local/share/fnm" ]; then
    echo "Instalando fnm (Fast Node Manager)..."
    curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
else
    echo "✔ fnm ya está instalado"
fi

if [ ! -d "$HOME/.sdkman" ]; then
    echo "Instalando sdkman..."
    if ! command -v unzip &> /dev/null || ! command -v zip &> /dev/null; then
        if sudo -n true 2>/dev/null || [ -t 0 ]; then
            sudo apt-get install -y zip unzip
        else
            echo "  ⚠️ Faltan zip/unzip y no hay sudo disponible; ejecuta 'make host' antes de instalar sdkman."
        fi
    fi
    if command -v unzip &> /dev/null && command -v zip &> /dev/null; then
        export SDKMAN_DIR="$HOME/.sdkman"
        curl -fsSL "https://get.sdkman.io?rcupdate=false" | bash
    fi
else
    echo "✔ sdkman ya está instalado"
fi

if ! command -v go &> /dev/null && [ ! -x "$HOME/.local/share/go/bin/go" ] && [ ! -f "$HOME/.local/bin/go" ]; then
    echo "Instalando Go (tarball oficial user-space)..."
    mkdir -p "$HOME/.local/bin" "$HOME/.local/share"
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        GO_ARCH="amd64"
    elif [ "$DET_ARCH" = "arm64" ]; then
        GO_ARCH="arm64"
    else
        GO_ARCH=""
    fi

    if [ -n "$GO_ARCH" ]; then
        GO_VERSION=$(curl -fsSL "https://go.dev/VERSION?m=text" 2>/dev/null | head -n1 | tr -d '[:space:]' || true)
        if [[ "$GO_VERSION" =~ ^go[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
            GO_ASSET="${GO_VERSION}.linux-${GO_ARCH}.tar.gz"
            TMP_DIR=$(mktemp -d)
            curl -fsSL "https://dl.google.com/go/${GO_ASSET}" -o "$TMP_DIR/$GO_ASSET"
            verify_sha256_url "$TMP_DIR/$GO_ASSET" "$GO_ASSET" \
                "https://dl.google.com/go/${GO_ASSET}.sha256" || {
                rm -rf "$TMP_DIR"
                exit 1
            }
            tar -xzf "$TMP_DIR/$GO_ASSET" -C "$TMP_DIR"
            rm -rf "$HOME/.local/share/go"
            mv "$TMP_DIR/go" "$HOME/.local/share/go"
            ln -sf "$HOME/.local/share/go/bin/go" "$HOME/.local/bin/go"
            [ -x "$HOME/.local/share/go/bin/gofmt" ] && ln -sf "$HOME/.local/share/go/bin/gofmt" "$HOME/.local/bin/gofmt"
            rm -rf "$TMP_DIR"
            echo "✔ Go ($GO_VERSION) instalado correctamente en ~/.local/share/go"
        else
            echo "⚠️ No se pudo determinar la última versión estable de Go"
        fi
    else
        echo "⚠️ Arquitectura $DET_ARCH no soportada para binario oficial de Go"
    fi
else
    if [ -x "$HOME/.local/share/go/bin/go" ]; then
        mkdir -p "$HOME/.local/bin"
        ln -sf "$HOME/.local/share/go/bin/go" "$HOME/.local/bin/go"
        [ -x "$HOME/.local/share/go/bin/gofmt" ] && ln -sf "$HOME/.local/share/go/bin/gofmt" "$HOME/.local/bin/gofmt"
    fi
    echo "✔ go ya está instalado"
fi

if ! command -v rustup &> /dev/null && [ ! -x "$HOME/.cargo/bin/rustup" ]; then
    echo "Instalando rustup (Rust toolchain manager)..."
    export RUSTUP_HOME="$HOME/.rustup"
    export CARGO_HOME="$HOME/.cargo"
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
    echo "✔ rustup instalado correctamente en ~/.cargo/bin"
else
    echo "✔ rustup ya está instalado"
fi

# t3: CLI/TUI task tracker & time tracker (compilado con CGO_ENABLED=0 si Go está disponible,
# o binario precompilado desde GitHub Releases como respaldo).
mkdir -p "$HOME/.local/bin" "$HOME/.go/bin"
if [ -x "$HOME/.go/bin/t3" ] && [ ! -e "$HOME/.local/bin/t3" ]; then
    ln -sf "$HOME/.go/bin/t3" "$HOME/.local/bin/t3"
fi
if ! command -v t3 &> /dev/null && [ ! -x "$HOME/.local/bin/t3" ]; then
    echo "Instalando t3 (Task & Time Tracker)..."
    T3_GO_BIN=""
    if [ -x "$HOME/.local/share/go/bin/go" ]; then
        T3_GO_BIN="$HOME/.local/share/go/bin/go"
    elif command -v go &> /dev/null; then
        T3_GO_BIN="$(command -v go)"
    fi

    if [ -n "$T3_GO_BIN" ]; then
        CGO_ENABLED=0 GOPATH="$HOME/.go" GOBIN="$HOME/.go/bin" \
            "$T3_GO_BIN" install -trimpath "github.com/fdomerlo/t3/cmd/t3@latest"
        if [ -x "$HOME/.go/bin/t3" ]; then
            ln -sf "$HOME/.go/bin/t3" "$HOME/.local/bin/t3"
            echo "✔ t3 compilado (CGO_ENABLED=0) y enlazado en ~/.local/bin/t3"
        else
            echo "⚠️ La compilación de t3 finalizó sin generar ~/.go/bin/t3"
        fi
    else
        DET_ARCH=$(dpkg --print-architecture)
        if [ "$DET_ARCH" = "amd64" ]; then
            T3_ARCH="amd64"
        elif [ "$DET_ARCH" = "arm64" ]; then
            T3_ARCH="arm64"
        else
            T3_ARCH=""
        fi
        if [ -n "$T3_ARCH" ]; then
            T3_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/fdomerlo/t3/releases/latest 2>/dev/null || echo "")
            T3_VERSION="${T3_LATEST_URL##*/}"
            if [ -n "$T3_VERSION" ] && [ "$T3_VERSION" != "latest" ]; then
                T3_VER_NUM="${T3_VERSION#v}"
                T3_ASSET="t3_${T3_VER_NUM}_linux_${T3_ARCH}.tar.gz"
                TMP_DIR=$(mktemp -d)
                if curl -fsSL "https://github.com/fdomerlo/t3/releases/download/${T3_VERSION}/${T3_ASSET}" -o "$TMP_DIR/$T3_ASSET" \
                    && verify_sha256_url "$TMP_DIR/$T3_ASSET" "$T3_ASSET" \
                        "https://github.com/fdomerlo/t3/releases/download/${T3_VERSION}/checksums.txt" \
                    && tar -xzf "$TMP_DIR/$T3_ASSET" -C "$TMP_DIR" \
                    && [ -f "$TMP_DIR/t3" ]; then
                    mv "$TMP_DIR/t3" "$HOME/.local/bin/t3"
                    chmod +x "$HOME/.local/bin/t3"
                    echo "✔ t3 ($T3_VERSION) instalado en ~/.local/bin/t3"
                else
                    echo "⚠️ No se pudo descargar o verificar t3 sin Go disponible"
                fi
                rm -rf "$TMP_DIR"
            else
                echo "⚠️ No se encontró release precompilado de t3 y Go no está disponible"
            fi
        else
            echo "⚠️ Arquitectura $DET_ARCH no soportada para descarga directa de t3"
        fi
    fi
else
    echo "✔ t3 ya está instalado"
fi

if ! command -v yazi &> /dev/null && [ ! -f "$HOME/.local/bin/yazi" ]; then
    echo "Instalando Yazi (Terminal File Manager)..."
    mkdir -p "$HOME/.local/bin"
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        YAZI_TARGET="x86_64-unknown-linux-gnu"
    elif [ "$DET_ARCH" = "arm64" ]; then
        YAZI_TARGET="aarch64-unknown-linux-gnu"
    else
        YAZI_TARGET=""
    fi

    if [ -n "$YAZI_TARGET" ]; then
        YAZI_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/sxyazi/yazi/releases/latest)
        YAZI_VERSION="${YAZI_LATEST_URL##*/}"
        YAZI_ASSET="yazi-${YAZI_TARGET}.zip"
        TMP_DIR=$(mktemp -d)
        curl -fsSL -o "$TMP_DIR/$YAZI_ASSET" "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/${YAZI_ASSET}"
        verify_sha256_url "$TMP_DIR/$YAZI_ASSET" "$YAZI_ASSET" \
            "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/checksums.txt" \
            "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/${YAZI_ASSET}.sha256" || {
            rm -rf "$TMP_DIR"
            exit 1
        }
        unzip -q "$TMP_DIR/$YAZI_ASSET" -d "$TMP_DIR"
        mv "$TMP_DIR/yazi-${YAZI_TARGET}/yazi" "$HOME/.local/bin/yazi"
        if [ -f "$TMP_DIR/yazi-${YAZI_TARGET}/ya" ]; then
            mv "$TMP_DIR/yazi-${YAZI_TARGET}/ya" "$HOME/.local/bin/ya"
            chmod +x "$HOME/.local/bin/ya"
        fi
        chmod +x "$HOME/.local/bin/yazi"
        rm -rf "$TMP_DIR"
        echo "✔ yazi instalado correctamente en ~/.local/bin/yazi"
    else
        echo "⚠️ Arquitectura $DET_ARCH no soportada para binario precompilado de Yazi"
    fi
else
    echo "✔ yazi ya está instalado"
fi

# Plugins de Yazi declarados en shell/yazi/package.toml (mount, chmod, smart-paste).
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/yazi"
[ -e "${XDG_CONFIG_HOME:-$HOME/.config}/yazi/package.toml" ] || \
    ln -sf "$REPO_DIR/shell/yazi/package.toml" "${XDG_CONFIG_HOME:-$HOME/.config}/yazi/package.toml"
if yazi_sync_plugins; then
    echo "✔ plugins de Yazi sincronizados (package.toml)"
else
    echo "  ⚠️ No se pudieron instalar los plugins de Yazi (ejecutá 'ya pkg install' con conexión)."
fi

# Yazi busca `fd` (Debian lo instala como `fdfind`).
if ! command -v fd &> /dev/null && [ -x /usr/bin/fdfind ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf /usr/bin/fdfind "$HOME/.local/bin/fd"
    echo "✔ fd enlazado a /usr/bin/fdfind"
fi

# Dependencias de previews de Yazi: video (ffmpeg), comprimidos (7zip) e imágenes en Kitty (chafa).
YAZI_DEPS=()
command -v ffmpeg &> /dev/null || YAZI_DEPS+=(ffmpeg)
command -v chafa &> /dev/null || YAZI_DEPS+=(chafa)
if ! command -v 7z &> /dev/null && ! command -v 7zz &> /dev/null; then
    YAZI_DEPS+=(7zip)
fi
if [ ${#YAZI_DEPS[@]} -gt 0 ]; then
    if sudo -n true 2>/dev/null || [ -t 0 ]; then
        echo "Instalando dependencias de Yazi: ${YAZI_DEPS[*]}..."
        sudo apt-get install -y "${YAZI_DEPS[@]}"
    else
        echo "  (Pendiente sudo apt install ${YAZI_DEPS[*]} para previews extendidos de Yazi)"
    fi
else
    echo "✔ dependencias de previews de Yazi ya están instaladas"
fi

# ripgrep-all (rga): en Debian Testing vive directo en main.
if ! dpkg -s ripgrep-all &> /dev/null; then
    if sudo -n true 2>/dev/null || [ -t 0 ]; then
        echo "Instalando ripgrep-all (rga)..."
        sudo apt-get install -y ripgrep-all
    else
        echo "  (Pendiente: sudo apt install ripgrep-all o ejecutar 'make host')"
    fi
else
    echo "✔ ripgrep-all (rga) ya está instalado"
fi

# Midnight Commander: alternativa TUI a Yazi, con skin Nord propio.
if ! command -v mc &> /dev/null; then
    if sudo -n true 2>/dev/null || [ -t 0 ]; then
        echo "Instalando Midnight Commander (mc)..."
        sudo apt-get install -y mc
    else
        echo "  (Pendiente sudo apt install mc)"
    fi
else
    echo "✔ mc ya está instalado"
fi

# Lazydocker: TUI para gestión de contenedores Podman/Docker.
if ! command -v lazydocker &> /dev/null && [ ! -f "$HOME/.local/bin/lazydocker" ]; then
    echo "Instalando Lazydocker (TUI para Podman/Docker)..."
    mkdir -p "$HOME/.local/bin"
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        LZD_ARCH="x86_64"
    elif [ "$DET_ARCH" = "arm64" ]; then
        LZD_ARCH="arm64"
    else
        LZD_ARCH=""
    fi

    if [ -n "$LZD_ARCH" ]; then
        LZD_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/jesseduffield/lazydocker/releases/latest)
        LZD_VERSION="${LZD_LATEST_URL##*/}"
        LZD_VER_NUM="${LZD_VERSION#v}"
        LZD_ASSET="lazydocker_${LZD_VER_NUM}_Linux_${LZD_ARCH}.tar.gz"
        TMP_DIR=$(mktemp -d)
        curl -fsSL "https://github.com/jesseduffield/lazydocker/releases/download/${LZD_VERSION}/${LZD_ASSET}" -o "$TMP_DIR/$LZD_ASSET"
        verify_sha256_url "$TMP_DIR/$LZD_ASSET" "$LZD_ASSET" \
            "https://github.com/jesseduffield/lazydocker/releases/download/${LZD_VERSION}/checksums.txt" || {
            rm -rf "$TMP_DIR"
            exit 1
        }
        tar -xzf "$TMP_DIR/$LZD_ASSET" -C "$TMP_DIR"
        mv "$TMP_DIR/lazydocker" "$HOME/.local/bin/lazydocker"
        chmod +x "$HOME/.local/bin/lazydocker"
        rm -rf "$TMP_DIR"
        echo "✔ lazydocker ($LZD_VERSION) instalado correctamente en ~/.local/bin/lazydocker"
    else
        echo "⚠️ Arquitectura $DET_ARCH no soportada para binario de Lazydocker"
    fi
else
    echo "✔ lazydocker ya está instalado"
fi

# Starship: prompt cross-shell (binario oficial musl; removido temporalmente de Debian Testing).
if ! command -v starship &> /dev/null && [ ! -f "$HOME/.local/bin/starship" ]; then
    echo "Instalando Starship (prompt oficial user-space)..."
    mkdir -p "$HOME/.local/bin"
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        STARSHIP_TARGET="x86_64-unknown-linux-musl"
    elif [ "$DET_ARCH" = "arm64" ]; then
        STARSHIP_TARGET="aarch64-unknown-linux-musl"
    else
        STARSHIP_TARGET=""
    fi

    if [ -n "$STARSHIP_TARGET" ]; then
        STARSHIP_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/starship/starship/releases/latest)
        STARSHIP_VERSION="${STARSHIP_LATEST_URL##*/}"
        STARSHIP_ASSET="starship-${STARSHIP_TARGET}.tar.gz"
        TMP_DIR=$(mktemp -d)
        curl -fsSL -o "$TMP_DIR/$STARSHIP_ASSET" "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/${STARSHIP_ASSET}"
        verify_sha256_url "$TMP_DIR/$STARSHIP_ASSET" "$STARSHIP_ASSET" \
            "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/${STARSHIP_ASSET}.sha256" || {
            rm -rf "$TMP_DIR"
            exit 1
        }
        tar -xzf "$TMP_DIR/$STARSHIP_ASSET" -C "$TMP_DIR"
        mv "$TMP_DIR/starship" "$HOME/.local/bin/starship"
        chmod +x "$HOME/.local/bin/starship"
        rm -rf "$TMP_DIR"
        echo "✔ starship ($STARSHIP_VERSION) instalado correctamente en ~/.local/bin/starship"
    else
        echo "⚠️ Arquitectura $DET_ARCH no soportada para binario oficial de Starship"
    fi
else
    echo "✔ starship ya está instalado"
fi

# Atuin: historial de shell en SQLite (binario oficial musl; removido temporalmente de Debian Testing).
if ! command -v atuin &> /dev/null && [ ! -f "$HOME/.local/bin/atuin" ]; then
    echo "Instalando Atuin (historial oficial user-space)..."
    mkdir -p "$HOME/.local/bin"
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        ATUIN_TARGET="x86_64-unknown-linux-musl"
    elif [ "$DET_ARCH" = "arm64" ]; then
        ATUIN_TARGET="aarch64-unknown-linux-musl"
    else
        ATUIN_TARGET=""
    fi

    if [ -n "$ATUIN_TARGET" ]; then
        ATUIN_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/atuinsh/atuin/releases/latest)
        ATUIN_VERSION="${ATUIN_LATEST_URL##*/}"
        ATUIN_ASSET="atuin-${ATUIN_TARGET}.tar.gz"
        TMP_DIR=$(mktemp -d)
        curl -fsSL -o "$TMP_DIR/$ATUIN_ASSET" "https://github.com/atuinsh/atuin/releases/download/${ATUIN_VERSION}/${ATUIN_ASSET}"
        verify_sha256_url "$TMP_DIR/$ATUIN_ASSET" "$ATUIN_ASSET" \
            "https://github.com/atuinsh/atuin/releases/download/${ATUIN_VERSION}/${ATUIN_ASSET}.sha256" || {
            rm -rf "$TMP_DIR"
            exit 1
        }
        tar -xzf "$TMP_DIR/$ATUIN_ASSET" -C "$TMP_DIR" --strip-components=1
        mv "$TMP_DIR/atuin" "$HOME/.local/bin/atuin"
        chmod +x "$HOME/.local/bin/atuin"
        rm -rf "$TMP_DIR"
        echo "✔ atuin ($ATUIN_VERSION) instalado correctamente en ~/.local/bin/atuin"
    else
        echo "⚠️ Arquitectura $DET_ARCH no soportada para binario oficial de Atuin"
    fi
else
    echo "✔ atuin ya está instalado"
fi

# Enlazar wrapper de imv si el paquete de Debian está instalado
if [ -x /usr/libexec/imv/imv ] && [ ! -e "$HOME/.local/bin/imv" ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf /usr/libexec/imv/imv "$HOME/.local/bin/imv"
    echo "✔ imv enlazado a /usr/libexec/imv/imv"
fi

echo "✔ DevManagers listos."
