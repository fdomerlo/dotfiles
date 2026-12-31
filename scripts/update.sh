#!/usr/bin/env bash
# scripts/update.sh - Actualización idempotente de la estación (sin reconfigurar SSH/identidad)
#
# Filosofía: NO rompe la idempotencia de install. Es seguro ejecutarlo N veces.
#   - `make install`  -> converge todo desde cero (re-ejecutable).
#   - `make update`   -> higiene APT (apt-maintenance.sh) + fast-forward:
#     APT only-upgrade (desde manifiestos en packages/) + self-updates user-space.
# No toca: claves SSH, `gh auth`,
#   shell por defecto (chsh), linger, ni registros de Podman.
set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/fnm:$HOME/.cargo/bin:/usr/local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ZSHRC_REPO="$REPO_DIR/shell/zshrc"

# shellcheck source=scripts/lib/packages.sh
source "$REPO_DIR/scripts/lib/packages.sh"
# shellcheck source=scripts/lib/debian.sh
source "$REPO_DIR/scripts/lib/debian.sh"
# shellcheck source=scripts/lib/downloads.sh
source "$REPO_DIR/scripts/lib/downloads.sh"
# shellcheck source=scripts/lib/yazi.sh
source "$REPO_DIR/scripts/lib/yazi.sh"

warn() { echo "  ⚠️ $1"; }
ok()   { echo "  ✔ $1"; }
step() { echo; echo "==> $1"; }

# Guarda para evitar que instaladores remotos ensucien shell/zshrc versionado
run_with_zshrc_guard() {
    local snapshot="" rc=0
    if [[ -f "$ZSHRC_REPO" ]]; then
        snapshot="$(mktemp)"
        cp "$ZSHRC_REPO" "$snapshot"
    fi

    "$@" || rc=$?

    if [[ -n "$snapshot" ]]; then
        if [[ -f "$ZSHRC_REPO" ]] && ! cmp -s "$snapshot" "$ZSHRC_REPO"; then
            cp "$snapshot" "$ZSHRC_REPO"
        fi
        rm -f "$snapshot"
    fi
    return "$rc"
}

# ------------------------------------------------------------------------------
# 0. Pre-vuelos (no fatal)
# ------------------------------------------------------------------------------
if [[ $EUID -eq 0 ]]; then
    echo "[-] Ejecuta sin sudo: bash scripts/update.sh (usará sudo solo para APT)."
    exit 1
fi

# ------------------------------------------------------------------------------
# 1. Higiene APT + only-upgrade de paquetes gestionados (no full-upgrade)
# ------------------------------------------------------------------------------
step "Higiene APT previa (fuentes Docker, duplicados, reparaciones)..."
sudo bash "$SCRIPT_DIR/apt-maintenance.sh" || warn "apt-maintenance falló, continúo."

step "Actualizando paquetes APT gestionados (--only-upgrade)..."
if command -v apt-get &>/dev/null; then
    sudo apt-get update -y || warn "apt-get update falló, continúo con caché local."

    BASE_APT_PKGS=()
    FW_APT_PKGS=()
    OPT_APT_PKGS=()
    read_manifest "$REPO_DIR/packages/apt-base.txt" BASE_APT_PKGS
    [ -r "$REPO_DIR/packages/apt-firmware.txt" ] && read_manifest "$REPO_DIR/packages/apt-firmware.txt" FW_APT_PKGS
    read_manifest "$REPO_DIR/packages/apt-optional.txt" OPT_APT_PKGS

    # Paquetes del escritorio Hyprland: compartidos con scripts/hyprland.sh.
    # shellcheck source=scripts/hyprland-packages.sh
    source "$SCRIPT_DIR/hyprland-packages.sh"

    CANDIDATES=(
        "${BASE_APT_PKGS[@]}"
        "${FW_APT_PKGS[@]}"
        "${OPT_APT_PKGS[@]}"
        "${HYPR_CORE_PKGS[@]}"
        "${HYPR_MAIN_PKGS[@]}"
    )

    # Deduplicar preservando el orden: hay paquetes compartidos entre manifiestos.
    mapfile -t CANDIDATES < <(printf '%s\n' "${CANDIDATES[@]}" | awk '!seen[$0]++')

    # Filtrar a paquetes realmente instalados (--only-upgrade no instala nuevos,
    # pero filtrar evita ruido y errores si el repo de un candidato falta).
    TO_UPGRADE=()
    for pkg in "${CANDIDATES[@]}"; do
        if [ "$pkg" = "code" ] && [ ! -f /etc/apt/sources.list.d/vscode.list ] && [ ! -f /etc/apt/sources.list.d/vscode.sources ]; then
            continue
        fi
        if { [ "$pkg" = "firefox" ] || [ "$pkg" = "firefox-l10n-es-ar" ]; } && [ ! -f /etc/apt/sources.list.d/mozilla.list ] && [ ! -f /etc/apt/sources.list.d/mozilla.sources ]; then
            continue
        fi
        if [ "$pkg" = "antigravity-app" ] && [ ! -f /etc/apt/sources.list.d/antigravity-app.list ] && [ ! -f /etc/apt/sources.list.d/antigravity-app.sources ]; then
            continue
        fi
        if dpkg -s "$pkg" &>/dev/null; then
            TO_UPGRADE+=("$pkg")
        fi
    done

    if [ "${#TO_UPGRADE[@]}" -gt 0 ]; then
        sudo apt-get install --only-upgrade -y "${TO_UPGRADE[@]}" || warn "APT only-upgrade parcial, revisa con 'sudo apt-get upgrade'."
        ok "APT actualizado: ${TO_UPGRADE[*]}"
    else
        ok "APT: nada que actualizar (ningún gestionado instalado)."
    fi

    # En Testing las transiciones de librerías pueden retener paquetes; avisar sin forzar full-upgrade.
    if debian_is_testing; then
        pending_upg=$(LC_ALL=C apt list --upgradable 2>/dev/null | grep -c '/' || true)
        if [ "${pending_upg:-0}" -gt 0 ]; then
            warn "Quedan ${pending_upg} paquete(s) APT actualizables/retenidos en Testing (revisá con 'sudo apt full-upgrade'; apt-listbugs validará bugs críticos)."
        fi
    fi
else
    warn "apt-get no disponible, omitiendo."
fi

# ------------------------------------------------------------------------------
# 2. Managers user-space: gh, uv, fnm, sdkman, go, rustup, yazi, lazydocker
# ------------------------------------------------------------------------------
step "Actualizando GitHub CLI (gh user-space)..."
if [ -x "$HOME/.local/bin/gh" ]; then
    DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
        GH_ARCH="amd64"
    elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
        GH_ARCH="arm64"
    else
        GH_ARCH=""
    fi
    if [ -n "$GH_ARCH" ]; then
        GH_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/cli/cli/releases/latest 2>/dev/null || echo "")
        GH_VERSION="${GH_LATEST_URL##*/}"
        GH_CUR_VER="$("$HOME/.local/bin/gh" --version 2>/dev/null | awk '/^gh version / {print $3; exit}' || true)"
        if [ -n "$GH_VERSION" ] && [ "$GH_VERSION" != "latest" ]; then
            if [ -n "$GH_CUR_VER" ] && [ "$GH_CUR_VER" = "${GH_VERSION#v}" ]; then
                ok "gh ya está al día ($GH_VERSION)."
            else
                TMP_DIR=$(mktemp -d)
                GH_VER_NUM="${GH_VERSION#v}"
                GH_ASSET="gh_${GH_VER_NUM}_linux_${GH_ARCH}.tar.gz"
                if curl -fsSL "https://github.com/cli/cli/releases/download/${GH_VERSION}/${GH_ASSET}" -o "$TMP_DIR/gh.tar.gz" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/gh.tar.gz" "$GH_ASSET" \
                        "https://github.com/cli/cli/releases/download/${GH_VERSION}/gh_${GH_VER_NUM}_checksums.txt" \
                    && tar -xzf "$TMP_DIR/gh.tar.gz" -C "$TMP_DIR" --strip-components=1 2>/dev/null \
                    && [ -f "$TMP_DIR/bin/gh" ]; then
                    mv "$TMP_DIR/bin/gh" "$HOME/.local/bin/gh"
                    chmod +x "$HOME/.local/bin/gh"
                    ok "gh actualizado ($GH_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de gh."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
elif command -v gh &>/dev/null; then
    ok "gh gestionado fuera de ~/.local/bin."
else
    warn "gh no instalado (ejecuta 'make devtools')."
fi

step "Actualizando uv (Python)..."
if command -v uv &>/dev/null || [ -x "$HOME/.local/bin/uv" ]; then
    (uv self update 2>/dev/null || curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh) || warn "no se pudo actualizar uv."
    ok "uv: $("$HOME/.local/bin/uv" --version 2>/dev/null || uv --version 2>/dev/null || echo presente)"
else
    warn "uv no instalado (ejecuta 'make devtools')."
fi

step "Actualizando fnm (Node)..."
if command -v fnm &>/dev/null || [ -d "$HOME/.local/share/fnm" ]; then
    curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell || warn "no se pudo actualizar fnm."
    ok "fnm actualizado."
else
    warn "fnm no instalado (ejecuta 'make devtools')."
fi

step "Actualizando sdkman (JVM)..."
if [ -d "$HOME/.sdkman" ]; then
    # shellcheck disable=SC1091
    (source "$HOME/.sdkman/bin/sdkman-init.sh" && sdk selfupdate) || warn "no se pudo auto-actualizar sdkman."
    ok "sdkman actualizado (candidatos java/node no se tocan)."
else
    warn "sdkman no instalado (ejecuta 'make devtools')."
fi

step "Actualizando Go (user-space)..."
if [ -d "$HOME/.local/share/go" ]; then
    DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
        GO_ARCH="amd64"
    elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
        GO_ARCH="arm64"
    else
        GO_ARCH=""
    fi
    if [ -n "$GO_ARCH" ]; then
        GO_VERSION=$(curl -fsSL "https://go.dev/VERSION?m=text" 2>/dev/null | head -n1 | tr -d '[:space:]' || true)
        GO_CUR_VER="$("$HOME/.local/share/go/bin/go" version 2>/dev/null | awk '{print $3; exit}' || true)"
        if [[ "$GO_VERSION" =~ ^go[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
            if [ -n "$GO_CUR_VER" ] && [ "$GO_CUR_VER" = "$GO_VERSION" ]; then
                mkdir -p "$HOME/.local/bin"
                ln -sf "$HOME/.local/share/go/bin/go" "$HOME/.local/bin/go"
                [ -x "$HOME/.local/share/go/bin/gofmt" ] && ln -sf "$HOME/.local/share/go/bin/gofmt" "$HOME/.local/bin/gofmt"
                ok "Go ya está al día ($GO_VERSION)."
            else
                GO_ASSET="${GO_VERSION}.linux-${GO_ARCH}.tar.gz"
                TMP_DIR=$(mktemp -d)
                if curl -fsSL "https://dl.google.com/go/${GO_ASSET}" -o "$TMP_DIR/$GO_ASSET" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/$GO_ASSET" "$GO_ASSET" \
                        "https://dl.google.com/go/${GO_ASSET}.sha256" \
                    && tar -xzf "$TMP_DIR/$GO_ASSET" -C "$TMP_DIR" 2>/dev/null \
                    && [ -x "$TMP_DIR/go/bin/go" ]; then
                    rm -rf "$HOME/.local/share/go"
                    mv "$TMP_DIR/go" "$HOME/.local/share/go"
                    mkdir -p "$HOME/.local/bin"
                    ln -sf "$HOME/.local/share/go/bin/go" "$HOME/.local/bin/go"
                    [ -x "$HOME/.local/share/go/bin/gofmt" ] && ln -sf "$HOME/.local/share/go/bin/gofmt" "$HOME/.local/bin/gofmt"
                    ok "Go actualizado ($GO_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de Go."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
elif command -v go &>/dev/null; then
    ok "Go gestionado fuera de ~/.local/share/go."
else
    warn "go no instalado (ejecuta 'make devtools')."
fi

step "Actualizando rustup (Rust)..."
if command -v rustup &>/dev/null || [ -x "$HOME/.cargo/bin/rustup" ]; then
    RUSTUP_BIN="$(command -v rustup || echo "$HOME/.cargo/bin/rustup")"
    "$RUSTUP_BIN" self update || warn "no se pudo auto-actualizar rustup."
    ok "rustup: $("$RUSTUP_BIN" --version 2>/dev/null | head -n1 || echo presente) (toolchains no se tocan; usá 'rustup update')."
else
    warn "rustup no instalado (ejecuta 'make devtools')."
fi

step "Actualizando Yazi (Terminal File Manager)..."
if command -v yazi &>/dev/null || [ -f "$HOME/.local/bin/yazi" ]; then
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        YAZI_TARGET="x86_64-unknown-linux-gnu"
    elif [ "$DET_ARCH" = "arm64" ]; then
        YAZI_TARGET="aarch64-unknown-linux-gnu"
    else
        YAZI_TARGET=""
    fi
    if [ -n "$YAZI_TARGET" ]; then
        YAZI_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/sxyazi/yazi/releases/latest 2>/dev/null || echo "")
        YAZI_VERSION="${YAZI_LATEST_URL##*/}"
        YAZI_CUR_VER="$(yazi --version 2>/dev/null | awk '/Version:/ {print $2; exit} /^Yazi [0-9]/ {print $2; exit}' || true)"
        if [ -n "$YAZI_VERSION" ] && [ "$YAZI_VERSION" != "latest" ]; then
            if [ -n "$YAZI_CUR_VER" ] && [ "$YAZI_CUR_VER" = "${YAZI_VERSION#v}" ]; then
                ok "Yazi ya está al día ($YAZI_VERSION)."
            else
                TMP_DIR=$(mktemp -d)
                YAZI_ASSET="yazi-${YAZI_TARGET}.zip"
                if curl -fsSL -o "$TMP_DIR/yazi.zip" "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/${YAZI_ASSET}" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/yazi.zip" "$YAZI_ASSET" \
                        "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/checksums.txt" \
                        "https://github.com/sxyazi/yazi/releases/download/${YAZI_VERSION}/${YAZI_ASSET}.sha256" \
                    && unzip -tq "$TMP_DIR/yazi.zip" >/dev/null 2>&1; then
                    unzip -q "$TMP_DIR/yazi.zip" -d "$TMP_DIR"
                    mv "$TMP_DIR/yazi-${YAZI_TARGET}/yazi" "$HOME/.local/bin/yazi"
                    [ -f "$TMP_DIR/yazi-${YAZI_TARGET}/ya" ] && mv "$TMP_DIR/yazi-${YAZI_TARGET}/ya" "$HOME/.local/bin/ya" && chmod +x "$HOME/.local/bin/ya"
                    chmod +x "$HOME/.local/bin/yazi"
                    ok "Yazi actualizado ($YAZI_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de Yazi."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
else
    warn "yazi no instalado (ejecuta 'make devtools')."
fi

step "Sincronizando plugins de Yazi (package.toml)..."
if command -v ya &>/dev/null || [ -x "$HOME/.local/bin/ya" ]; then
    if yazi_sync_plugins --force; then
        ok "Plugins de Yazi sincronizados (package.toml)."
    else
        warn "no se pudieron sincronizar los plugins de Yazi ('ya pkg install')."
    fi
else
    warn "ya no instalado (ejecuta 'make devtools')."
fi

step "Actualizando Lazydocker (TUI Contenedores)..."
if command -v lazydocker &>/dev/null || [ -f "$HOME/.local/bin/lazydocker" ]; then
    DET_ARCH=$(dpkg --print-architecture)
    if [ "$DET_ARCH" = "amd64" ]; then
        LZD_ARCH="x86_64"
    elif [ "$DET_ARCH" = "arm64" ]; then
        LZD_ARCH="arm64"
    else
        LZD_ARCH=""
    fi
    if [ -n "$LZD_ARCH" ]; then
        LZD_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/jesseduffield/lazydocker/releases/latest 2>/dev/null || echo "")
        LZD_VERSION="${LZD_LATEST_URL##*/}"
        LZD_CUR_VER="$(lazydocker --version 2>/dev/null | awk -F': ' '/^Version:/ {print $2; exit}' || true)"
        if [ -n "$LZD_VERSION" ] && [ "$LZD_VERSION" != "latest" ]; then
            if [ -n "$LZD_CUR_VER" ] && [ "$LZD_CUR_VER" = "${LZD_VERSION#v}" ]; then
                ok "Lazydocker ya está al día ($LZD_VERSION)."
            else
                LZD_VER_NUM="${LZD_VERSION#v}"
                LZD_ASSET="lazydocker_${LZD_VER_NUM}_Linux_${LZD_ARCH}.tar.gz"
                TMP_DIR=$(mktemp -d)
                if curl -fsSL "https://github.com/jesseduffield/lazydocker/releases/download/${LZD_VERSION}/${LZD_ASSET}" -o "$TMP_DIR/$LZD_ASSET" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/$LZD_ASSET" "$LZD_ASSET" \
                        "https://github.com/jesseduffield/lazydocker/releases/download/${LZD_VERSION}/checksums.txt" \
                    && tar -xzf "$TMP_DIR/$LZD_ASSET" -C "$TMP_DIR" 2>/dev/null \
                    && [ -f "$TMP_DIR/lazydocker" ]; then
                    mv "$TMP_DIR/lazydocker" "$HOME/.local/bin/lazydocker"
                    chmod +x "$HOME/.local/bin/lazydocker"
                    ok "Lazydocker actualizado ($LZD_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de Lazydocker."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
else
    warn "lazydocker no instalado (ejecuta 'make devtools')."
fi

step "Actualizando Starship (user-space)..."
if [ -x "$HOME/.local/bin/starship" ]; then
    DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
        STARSHIP_TARGET="x86_64-unknown-linux-musl"
    elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
        STARSHIP_TARGET="aarch64-unknown-linux-musl"
    else
        STARSHIP_TARGET=""
    fi
    if [ -n "$STARSHIP_TARGET" ]; then
        STARSHIP_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/starship/starship/releases/latest 2>/dev/null || echo "")
        STARSHIP_VERSION="${STARSHIP_LATEST_URL##*/}"
        STARSHIP_CUR_VER="$("$HOME/.local/bin/starship" --version 2>/dev/null | awk 'NR==1 {print $2; exit}' || true)"
        if [ -n "$STARSHIP_VERSION" ] && [ "$STARSHIP_VERSION" != "latest" ]; then
            if [ -n "$STARSHIP_CUR_VER" ] && [ "$STARSHIP_CUR_VER" = "${STARSHIP_VERSION#v}" ]; then
                ok "Starship ya está al día ($STARSHIP_VERSION)."
            else
                TMP_DIR=$(mktemp -d)
                STARSHIP_ASSET="starship-${STARSHIP_TARGET}.tar.gz"
                if curl -fsSL "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/${STARSHIP_ASSET}" -o "$TMP_DIR/$STARSHIP_ASSET" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/$STARSHIP_ASSET" "$STARSHIP_ASSET" \
                        "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/${STARSHIP_ASSET}.sha256" \
                    && tar -xzf "$TMP_DIR/$STARSHIP_ASSET" -C "$TMP_DIR" 2>/dev/null \
                    && [ -f "$TMP_DIR/starship" ]; then
                    mv "$TMP_DIR/starship" "$HOME/.local/bin/starship"
                    chmod +x "$HOME/.local/bin/starship"
                    ok "Starship actualizado ($STARSHIP_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de Starship."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
elif command -v starship &>/dev/null; then
    ok "Starship gestionado fuera de ~/.local/bin (p. ej. APT)."
else
    warn "starship no instalado (ejecuta 'make devtools')."
fi

step "Actualizando Atuin (user-space)..."
if [ -x "$HOME/.local/bin/atuin" ]; then
    DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
        ATUIN_TARGET="x86_64-unknown-linux-musl"
    elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
        ATUIN_TARGET="aarch64-unknown-linux-musl"
    else
        ATUIN_TARGET=""
    fi
    if [ -n "$ATUIN_TARGET" ]; then
        ATUIN_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/atuinsh/atuin/releases/latest 2>/dev/null || echo "")
        ATUIN_VERSION="${ATUIN_LATEST_URL##*/}"
        ATUIN_CUR_VER="$("$HOME/.local/bin/atuin" --version 2>/dev/null | awk 'NR==1 {print $2; exit}' || true)"
        if [ -n "$ATUIN_VERSION" ] && [ "$ATUIN_VERSION" != "latest" ]; then
            if [ -n "$ATUIN_CUR_VER" ] && [ "$ATUIN_CUR_VER" = "${ATUIN_VERSION#v}" ]; then
                ok "Atuin ya está al día ($ATUIN_VERSION)."
            else
                TMP_DIR=$(mktemp -d)
                ATUIN_ASSET="atuin-${ATUIN_TARGET}.tar.gz"
                if curl -fsSL "https://github.com/atuinsh/atuin/releases/download/${ATUIN_VERSION}/${ATUIN_ASSET}" -o "$TMP_DIR/$ATUIN_ASSET" 2>/dev/null \
                    && verify_sha256_url "$TMP_DIR/$ATUIN_ASSET" "$ATUIN_ASSET" \
                        "https://github.com/atuinsh/atuin/releases/download/${ATUIN_VERSION}/${ATUIN_ASSET}.sha256" \
                    && tar -xzf "$TMP_DIR/$ATUIN_ASSET" -C "$TMP_DIR" --strip-components=1 2>/dev/null \
                    && [ -f "$TMP_DIR/atuin" ]; then
                    mv "$TMP_DIR/atuin" "$HOME/.local/bin/atuin"
                    chmod +x "$HOME/.local/bin/atuin"
                    ok "Atuin actualizado ($ATUIN_VERSION)."
                else
                    warn "no se pudo descargar o verificar actualización de Atuin."
                fi
                rm -rf "$TMP_DIR"
            fi
        fi
    fi
elif command -v atuin &>/dev/null; then
    ok "Atuin gestionado fuera de ~/.local/bin (p. ej. APT)."
else
    warn "atuin no instalado (ejecuta 'make devtools')."
fi

step "Actualizando t3 (Task & Time Tracker)..."
if command -v t3 &>/dev/null || [ -x "$HOME/.local/bin/t3" ] || [ -x "$HOME/.go/bin/t3" ]; then
    T3_GO_BIN=""
    if [ -x "$HOME/.local/share/go/bin/go" ]; then
        T3_GO_BIN="$HOME/.local/share/go/bin/go"
    elif command -v go &>/dev/null; then
        T3_GO_BIN="$(command -v go)"
    fi

    T3_BIN="${HOME}/.local/bin/t3"
    [ -x "$T3_BIN" ] || T3_BIN="$(command -v t3 2>/dev/null || echo "$HOME/.go/bin/t3")"
    T3_CUR_VER="$("$T3_BIN" version 2>/dev/null | awk 'NR==1 {print $2; exit}' || true)"

    if [ -n "$T3_GO_BIN" ]; then
        T3_LATEST_VER="$(GOPATH="$HOME/.go" "$T3_GO_BIN" list -m -f '{{.Version}}' "github.com/fdomerlo/t3@latest" 2>/dev/null || true)"
        if [ -n "$T3_LATEST_VER" ] && [ -n "$T3_CUR_VER" ] && [ "$T3_CUR_VER" = "$T3_LATEST_VER" ]; then
            if [ -x "$HOME/.go/bin/t3" ] && [ ! -e "$HOME/.local/bin/t3" ]; then
                mkdir -p "$HOME/.local/bin"
                ln -sf "$HOME/.go/bin/t3" "$HOME/.local/bin/t3"
            fi
            ok "t3 ya está al día ($T3_CUR_VER)."
        else
            mkdir -p "$HOME/.local/bin" "$HOME/.go/bin"
            if CGO_ENABLED=0 GOPATH="$HOME/.go" GOBIN="$HOME/.go/bin" \
                "$T3_GO_BIN" install -trimpath "github.com/fdomerlo/t3/cmd/t3@latest" >/dev/null 2>&1 \
                && [ -x "$HOME/.go/bin/t3" ]; then
                ln -sf "$HOME/.go/bin/t3" "$HOME/.local/bin/t3"
                T3_NEW_VER="$("$HOME/.local/bin/t3" version 2>/dev/null | awk 'NR==1 {print $2; exit}' || true)"
                ok "t3 actualizado (${T3_NEW_VER:-latest})."
            else
                warn "no se pudo compilar actualización de t3 con Go."
            fi
        fi
    else
        DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
        if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
            T3_ARCH="amd64"
        elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
            T3_ARCH="arm64"
        else
            T3_ARCH=""
        fi
        if [ -n "$T3_ARCH" ]; then
            T3_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/fdomerlo/t3/releases/latest 2>/dev/null || echo "")
            T3_VERSION="${T3_LATEST_URL##*/}"
            if [ -n "$T3_VERSION" ] && [ "$T3_VERSION" != "latest" ]; then
                if [ -n "$T3_CUR_VER" ] && [ "$T3_CUR_VER" = "$T3_VERSION" ]; then
                    ok "t3 ya está al día ($T3_VERSION)."
                else
                    T3_VER_NUM="${T3_VERSION#v}"
                    T3_ASSET="t3_${T3_VER_NUM}_linux_${T3_ARCH}.tar.gz"
                    TMP_DIR=$(mktemp -d)
                    if curl -fsSL "https://github.com/fdomerlo/t3/releases/download/${T3_VERSION}/${T3_ASSET}" -o "$TMP_DIR/$T3_ASSET" 2>/dev/null \
                        && verify_sha256_url "$TMP_DIR/$T3_ASSET" "$T3_ASSET" \
                            "https://github.com/fdomerlo/t3/releases/download/${T3_VERSION}/checksums.txt" \
                        && tar -xzf "$TMP_DIR/$T3_ASSET" -C "$TMP_DIR" 2>/dev/null \
                        && [ -f "$TMP_DIR/t3" ]; then
                        mv "$TMP_DIR/t3" "$HOME/.local/bin/t3"
                        chmod +x "$HOME/.local/bin/t3"
                        ok "t3 actualizado ($T3_VERSION)."
                    else
                        warn "no se pudo descargar o verificar actualización de t3."
                    fi
                    rm -rf "$TMP_DIR"
                fi
            fi
        fi
    fi
else
    warn "t3 no instalado (ejecuta 'make devtools')."
fi

# ------------------------------------------------------------------------------
# 3. Editores/navegadores nativos (APT ya cubrió firefox/code/chrome/nvim; aquí Zed y user-space nvim)
# ------------------------------------------------------------------------------
step "Actualizando Zed editor..."
if command -v zed &>/dev/null || [ -f "$HOME/.local/bin/zed" ]; then
    curl -fsSL https://zed.dev/install.sh | sh || warn "no se pudo actualizar Zed."
    ok "Zed actualizado."
else
    warn "Zed no instalado (ejecuta 'make tooling')."
fi

step "Actualizando Neovim..."
if [ -d "$HOME/.local/share/neovim" ]; then
    DET_ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
    if [ "$DET_ARCH" = "amd64" ] || [ "$DET_ARCH" = "x86_64" ]; then
        NVIM_ARCH="x86_64"
    elif [ "$DET_ARCH" = "arm64" ] || [ "$DET_ARCH" = "aarch64" ]; then
        NVIM_ARCH="arm64"
    else
        NVIM_ARCH=""
    fi
    if [ -n "$NVIM_ARCH" ]; then
        NVIM_LATEST_URL=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/neovim/neovim/releases/latest 2>/dev/null || echo "")
        NVIM_VERSION="${NVIM_LATEST_URL##*/}"
        NVIM_CUR_VER="$("$HOME/.local/bin/nvim" --version 2>/dev/null | awk 'NR==1 {print $2}' || true)"
        if [ -n "$NVIM_VERSION" ] && [ "$NVIM_VERSION" != "latest" ] && [ -n "$NVIM_CUR_VER" ] && [ "$NVIM_CUR_VER" = "$NVIM_VERSION" ]; then
            ok "Neovim ya está al día ($NVIM_VERSION)."
        else
            TMP_DIR=$(mktemp -d)
            NVIM_ASSET="nvim-linux-${NVIM_ARCH}.tar.gz"
            if [ -n "$NVIM_VERSION" ] && [ "$NVIM_VERSION" != "latest" ]; then
                NVIM_BASE_URL="https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}"
            else
                NVIM_BASE_URL="https://github.com/neovim/neovim/releases/latest/download"
            fi
            if curl -fsSL "${NVIM_BASE_URL}/${NVIM_ASSET}" -o "$TMP_DIR/nvim.tar.gz" 2>/dev/null \
                && verify_sha256_url "$TMP_DIR/nvim.tar.gz" "$NVIM_ASSET" \
                    "${NVIM_BASE_URL}/shasum.txt" \
                    "${NVIM_BASE_URL}/${NVIM_ASSET}.sha256sum" \
                && tar -xzf "$TMP_DIR/nvim.tar.gz" -C "$TMP_DIR" 2>/dev/null \
                && [ -d "$TMP_DIR/nvim-linux-${NVIM_ARCH}" ]; then
                rm -rf "$HOME/.local/share/neovim"
                mv "$TMP_DIR/nvim-linux-${NVIM_ARCH}" "$HOME/.local/share/neovim"
                ln -sf "$HOME/.local/share/neovim/bin/nvim" "$HOME/.local/bin/nvim"
                ok "Neovim actualizado en ~/.local/bin/nvim (${NVIM_VERSION:-latest})."
            else
                warn "no se pudo descargar o verificar la última versión de Neovim."
            fi
            rm -rf "$TMP_DIR"
        fi
    fi
elif command -v nvim &>/dev/null; then
    ok "Neovim gestionado por APT."
else
    warn "Neovim no instalado (ejecuta 'make tooling')."
fi

step "Sincronizando plugins de Neovim (lazy.nvim)..."
if command -v nvim &>/dev/null && [ -d "$HOME/.local/share/nvim/lazy" ]; then
    nvim --headless "+Lazy! sync" +qa 2>/dev/null || warn "no se pudieron actualizar los plugins de Neovim en modo headless."
    ok "Plugins de Neovim sincronizados."
else
    ok "Neovim: plugins gestionados por lazy.nvim al iniciar."
fi

# ------------------------------------------------------------------------------
# 4. IA: OpenCode CLI + Antigravity CLI (antigravity-app se actualiza vía APT)
# ------------------------------------------------------------------------------
install_opencode() {
    curl -fsSL https://opencode.ai/v2/install | bash
}

install_antigravity_cli() {
    curl -fsSL https://antigravity.google/cli/install.sh | bash
}

step "Actualizando OpenCode CLI..."
if command -v opencode &>/dev/null || [ -x "$HOME/.opencode/bin/opencode" ]; then
    run_with_zshrc_guard install_opencode || warn "no se pudo actualizar OpenCode."
    ok "OpenCode actualizado."
else
    warn "opencode no instalado (ejecuta 'make devai')."
fi

step "Actualizando Antigravity CLI..."
if command -v agy &>/dev/null || [ -f "$HOME/.local/bin/agy" ]; then
    run_with_zshrc_guard install_antigravity_cli || warn "no se pudo actualizar Antigravity CLI."
    [ -f "$HOME/.local/bin/agy" ] && ln -sf "$HOME/.local/bin/agy" "$HOME/.local/bin/antigravity-cli"
    ok "Antigravity CLI actualizado."
fi

# ------------------------------------------------------------------------------
# 5. Oh My Zsh + plugins (git fast-forward, no reinstala, no chsh)
# ------------------------------------------------------------------------------
step "Actualizando Oh My Zsh y plugins..."
if [ -d "$HOME/.oh-my-zsh" ]; then
    git -C "$HOME/.oh-my-zsh" pull --ff-only -q || warn "OMZ core no avanzó (divergió o sin red)."
    for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
        PLUGIN_DIR="$HOME/.oh-my-zsh/custom/plugins/$plugin"
        if [ -d "$PLUGIN_DIR/.git" ]; then
            git -C "$PLUGIN_DIR" pull --ff-only -q || warn "$plugin no avanzó (divergió o sin red)."
        fi
    done
    ok "Oh My Zsh y plugins al día."
else
    warn "Oh My Zsh no instalado (ejecuta 'make shell')."
fi

# ------------------------------------------------------------------------------
# 6. Podman: verificar socket de usuario
# ------------------------------------------------------------------------------
step "Verificando servicio Podman rootless (systemd --user)..."
if command -v podman &>/dev/null; then
    if podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null | grep -qi "true"; then
        systemctl --user is-active --quiet podman.socket || systemctl --user start podman.socket 2>/dev/null || true
        ok "Podman rootless operativo (socket activo)."
    else
        warn "Podman no reporta modo Rootless (ejecuta 'make podman')."
    fi
else
    warn "podman no instalado (ejecuta 'make host')."
fi

# ------------------------------------------------------------------------------
# 7. Tipografías: refrescar caché (fc-cache)
# ------------------------------------------------------------------------------
step "Refrescando caché de tipografías (fc-cache)..."
fc-cache -f 2>/dev/null || true
ok "Caché de tipografías al día."

# ------------------------------------------------------------------------------
# 8. Flatpak: actualizar aplicaciones de escritorio de usuario
# ------------------------------------------------------------------------------
if command -v flatpak &>/dev/null; then
    step "Actualizando aplicaciones Flatpak..."
    flatpak update -y --noninteractive 2>/dev/null || flatpak update -y 2>/dev/null || warn "flatpak update devolvió advertencias."
    FLATPAK_APPS=()
    read_manifest "$REPO_DIR/packages/flatpak.txt" FLATPAK_APPS
    missing_flatpaks=()
    for app_id in "${FLATPAK_APPS[@]}"; do
        flatpak info "$app_id" &>/dev/null || missing_flatpaks+=("$app_id")
    done
    if [ "${#missing_flatpaks[@]}" -gt 0 ]; then
        warn "Flatpaks del manifiesto ausentes (${missing_flatpaks[*]}). Ejecuta 'make tooling' si deseas instalarlos."
    fi
    ok "Aplicaciones Flatpak al día."
fi

echo
echo "================================================================="
echo "✔ Update completado (idempotente). Valida con: make verify"
echo "  Nota: no se tocó SSH/gh auth ni chsh."
echo "  Si cambiaste configs/scripts de Hyprland en el repo: git pull && make refresh"
echo "================================================================="
