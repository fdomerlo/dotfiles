#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Ejecutá este script como usuario normal (sin sudo)." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ZSHRC_REPO="$REPO_DIR/shell/zshrc"

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:/usr/local/bin:$PATH"

echo "================================================================="
echo "==> Instalando herramientas de Inteligencia Artificial..."
echo "================================================================="

# Guarda para evitar que instaladores remotos ensucien shell/zshrc versionado
run_with_zshrc_guard() {
    local snapshot=""
    if [[ -f "$ZSHRC_REPO" ]]; then
        snapshot="$(mktemp)"
        cp "$ZSHRC_REPO" "$snapshot"
    fi

    "$@"

    if [[ -n "$snapshot" ]]; then
        if [[ -f "$ZSHRC_REPO" ]] && ! cmp -s "$snapshot" "$ZSHRC_REPO"; then
            cp "$snapshot" "$ZSHRC_REPO"
        fi
        rm -f "$snapshot"
    fi
}

install_opencode() {
    curl -fsSL https://opencode.ai/v2/install | bash
}

install_antigravity_cli() {
    curl -fsSL https://antigravity.google/cli/install.sh | bash
}

# 1. OpenCode CLI
if command -v opencode &>/dev/null || [[ -x "$HOME/.opencode/bin/opencode" ]] || [[ -x "$HOME/.local/bin/opencode" ]]; then
    echo "✔ OpenCode CLI ya está instalado."
else
    echo "Instalando OpenCode CLI..."
    run_with_zshrc_guard install_opencode
fi

# 2. Antigravity CLI (instalación autónoma sin requerir el paquete GUI)
mkdir -p "$HOME/.local/bin"
if [[ -x "$HOME/.local/bin/agy" ]] || command -v agy &>/dev/null; then
    echo "✔ Antigravity CLI ya está instalado."
else
    echo "Instalando Antigravity CLI..."
    run_with_zshrc_guard install_antigravity_cli
fi

# Enlaces simbólicos de conveniencia para CLI
if [ -f "$HOME/.local/bin/agy" ]; then
    ln -sf "$HOME/.local/bin/agy" "$HOME/.local/bin/antigravity-cli"
fi

# 3. Antigravity Desktop (APT oficial; componente opcional)
bash "$SCRIPT_DIR/setup_agy.sh"

# Fallback: si no existe el Core/IDE en PATH, enlazar 'antigravity' al CLI
if ! command -v antigravity &>/dev/null && [ ! -f "/usr/local/bin/antigravity" ] && [ -f "$HOME/.local/bin/agy" ]; then
    ln -sf "$HOME/.local/bin/agy" "$HOME/.local/bin/antigravity"
fi

# 4. Configuración versionada de OpenCode
OPENCODE_CFG_SRC="$REPO_DIR/ai/opencode/opencode.json"
OPENCODE_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
OPENCODE_CFG_DST="$OPENCODE_CFG_DIR/opencode.json"

if [ -f "$OPENCODE_CFG_SRC" ]; then
    mkdir -p "$OPENCODE_CFG_DIR"
    if [ -L "$OPENCODE_CFG_DST" ] || [ ! -e "$OPENCODE_CFG_DST" ]; then
        ln -sfn "$OPENCODE_CFG_SRC" "$OPENCODE_CFG_DST"
        echo "✔ Configuración de OpenCode enlazada en $OPENCODE_CFG_DST."
        if command -v opencode &>/dev/null && [[ "$(opencode service status 2>/dev/null | head -n1 | tr -d '\r' || true)" =~ ^https?:// ]]; then
            opencode reload >/dev/null 2>&1 || true
        fi
    else
        echo "  ⚠️ $OPENCODE_CFG_DST existe y no es un symlink; se deja intacto."
    fi
fi

# 5. Skills globales del repo para OpenCode y Antigravity.
#    Cada ai/skills/<id>/SKILL.md se enlaza con ruta absoluta (requisito de IDE/CLI).
link_skill_into_dir() {
    local skill_src="$1"
    local skill_name="$2"
    local target_dir="$3"
    local skill_dest="$target_dir/$skill_name"

    mkdir -p "$target_dir"
    if [ -L "$skill_dest" ] || [ ! -e "$skill_dest" ]; then
        ln -sfn "$skill_src" "$skill_dest"
        echo "✔ Skill '$skill_name' enlazada en $target_dir."
    else
        echo "  ⚠️ $skill_dest existe y no es un symlink; se deja intacta."
    fi
}

SKILL_TARGET_DIRS=(
    "${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills"
    "$HOME/.gemini/config/skills"
)

if command -v agy &>/dev/null || [ -x "$HOME/.local/bin/agy" ] || [ -d "$HOME/.gemini/antigravity-cli" ]; then
    SKILL_TARGET_DIRS+=("$HOME/.gemini/antigravity-cli/skills")
fi

if dpkg -s antigravity-app &>/dev/null || [ -d "$HOME/.gemini/antigravity" ]; then
    SKILL_TARGET_DIRS+=("$HOME/.gemini/antigravity/skills")
fi

shopt -s nullglob
for skill_md in "$REPO_DIR"/ai/skills/*/SKILL.md; do
    skill_src="$(cd "$(dirname "$skill_md")" && pwd)"
    skill_name="$(basename "$skill_src")"
    for target_dir in "${SKILL_TARGET_DIRS[@]}"; do
        link_skill_into_dir "$skill_src" "$skill_name" "$target_dir"
    done
done
shopt -u nullglob

# 6. Registro idempotente del servidor MCP de t3 en Antigravity y Zed (si están presentes).
upsert_t3_mcp_json() {
    local target_file="$1"
    local mode="$2" # antigravity | zed

    command -v python3 &>/dev/null || {
        echo "  ⚠️ python3 no disponible; se omite registro MCP de t3 en $target_file."
        return 0
    }

    python3 - "$target_file" "$mode" <<'PY'
import json
import os
import re
import sys
import tempfile

target_file = sys.argv[1]
mode = sys.argv[2]

def strip_jsonc(text):
    out = []
    i = 0
    n = len(text)
    in_str = False
    escape = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if escape:
                escape = False
            elif c == "\\":
                escape = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n":
                i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
        else:
            out.append(c)
            i += 1
    cleaned = "".join(out)
    return re.sub(r",(\s*[}\]])", r"\1", cleaned)

data = {}
if os.path.exists(target_file):
    try:
        with open(target_file, "r", encoding="utf-8") as f:
            raw = f.read().strip()
        if raw:
            try:
                data = json.loads(raw)
            except json.JSONDecodeError:
                if mode == "zed":
                    data = json.loads(strip_jsonc(raw))
                else:
                    raise
        if not isinstance(data, dict):
            print(f"  ⚠️ {target_file} no contiene un objeto JSON; se deja intacto.")
            sys.exit(0)
    except Exception as exc:
        print(f"  ⚠️ No se pudo parsear {target_file} ({exc}); se deja intacto.")
        sys.exit(0)

if mode == "antigravity":
    desired = {"command": "t3", "args": ["mcp"]}
    servers = data.setdefault("mcpServers", {})
    if not isinstance(servers, dict):
        print(f"  ⚠️ mcpServers en {target_file} no es un objeto; se deja intacto.")
        sys.exit(0)
    if servers.get("t3") == desired:
        print(f"✔ MCP 't3' ya registrado en {target_file}.")
        sys.exit(0)
    servers["t3"] = desired
elif mode == "zed":
    desired = {"command": {"path": "t3", "args": ["mcp"]}}
    ctx = data.setdefault("context_servers", {})
    if not isinstance(ctx, dict):
        print(f"  ⚠️ context_servers en {target_file} no es un objeto; se deja intacto.")
        sys.exit(0)
    if ctx.get("t3") == desired:
        print(f"✔ MCP 't3' ya registrado en {target_file}.")
        sys.exit(0)
    ctx["t3"] = desired
else:
    sys.exit(0)

os.makedirs(os.path.dirname(target_file), exist_ok=True)
fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(target_file), prefix=".tmp-mcp-")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp_path, target_file)
    print(f"✔ MCP 't3' registrado en {target_file}.")
except Exception:
    os.unlink(tmp_path)
    raise
PY
}

if [ -d "$HOME/.gemini/config" ] || command -v agy &>/dev/null || [ -x "$HOME/.local/bin/agy" ]; then
    upsert_t3_mcp_json "$HOME/.gemini/config/mcp_config.json" "antigravity"
fi

if dpkg -s antigravity-app &>/dev/null || [ -d "$HOME/.gemini/antigravity" ]; then
    upsert_t3_mcp_json "$HOME/.gemini/antigravity/mcp_config.json" "antigravity"
fi

ZED_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/zed"
if command -v zed &>/dev/null || [ -x "$HOME/.local/bin/zed" ] || [ -d "$ZED_CFG_DIR" ]; then
    upsert_t3_mcp_json "$ZED_CFG_DIR/settings.json" "zed"
fi

echo "✔ Herramientas de IA configuradas."
