#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/fnm:$HOME/.cargo/bin:/usr/local/bin:$PATH"

# shellcheck source=scripts/lib/packages.sh
source "$REPO_DIR/scripts/lib/packages.sh"
# shellcheck source=scripts/lib/debian.sh
source "$REPO_DIR/scripts/lib/debian.sh"
# shellcheck source=scripts/lib/yazi.sh
source "$REPO_DIR/scripts/lib/yazi.sh"

echo "================================================================="
echo "       Debian Testing Workstation - Verificación de Estado         "
echo "================================================================="

check_status() {
    if [ "$1" -eq 0 ]; then
        echo -e " [ \033[32mOK\033[0m ] $2"
    else
        echo -e " [ \033[31mFAIL\033[0m ] $2"
    fi
}

check_optional() {
    echo -e " [ \033[33mINFO\033[0m ] $1"
}

# 0. Validación de sintaxis de scripts del repositorio y manifiestos
echo -n "Sintaxis Bash de scripts del repositorio... "
syntax_fail=0
for s in "$REPO_DIR"/host/*.sh "$REPO_DIR"/scripts/*.sh "$REPO_DIR"/scripts/lib/*.sh "$REPO_DIR"/hypr/scripts/*.sh "$REPO_DIR"/hypr/scripts/t3-waybar "$REPO_DIR"/hypr/scripts/t3-quick-menu "$REPO_DIR"/shell/yazi/*.sh "$REPO_DIR"/hypr/xdg-desktop-portal/*.sh "$REPO_DIR"/shell/devctl; do
    if [ -f "$s" ] && ! bash -n "$s" &>/dev/null; then
        syntax_fail=1
        echo -e "\n  -> Error de sintaxis en: ${s#"$REPO_DIR/"}"
    fi
done
if [ $syntax_fail -eq 0 ]; then
    check_status 0 "Todos los scripts pasaron 'bash -n' correctamente"
else
    check_status 1 "Se detectaron errores de sintaxis en scripts"
fi

echo -n "ShellCheck en scripts del repositorio... "
if command -v shellcheck >/dev/null 2>&1; then
    sc_files=()
    for s in "$REPO_DIR"/host/*.sh "$REPO_DIR"/scripts/*.sh "$REPO_DIR"/scripts/lib/*.sh "$REPO_DIR"/hypr/scripts/*.sh "$REPO_DIR"/hypr/scripts/t3-waybar "$REPO_DIR"/hypr/scripts/t3-quick-menu "$REPO_DIR"/shell/yazi/*.sh "$REPO_DIR"/hypr/xdg-desktop-portal/*.sh "$REPO_DIR"/shell/devctl; do
        [ -f "$s" ] && sc_files+=("$s")
    done
    if shellcheck -S error -x -P "$REPO_DIR" "${sc_files[@]}" >/dev/null 2>&1; then
        sc_warn_count=$(shellcheck -S warning -f gcc -x -P "$REPO_DIR" "${sc_files[@]}" 2>/dev/null | wc -l || true)
        sc_warn_count="${sc_warn_count//[^0-9]/}"
        sc_warn_count="${sc_warn_count:-0}"
        if [ "$sc_warn_count" -gt 0 ]; then
            check_status 0 "Sin errores críticos ($sc_warn_count advertencia(s) menores)"
        else
            check_status 0 "Sin errores ni advertencias"
        fi
    else
        check_status 1 "Se detectaron errores de shellcheck (ejecutá 'shellcheck -S error -x -P \"$REPO_DIR\" ...')"
    fi
else
    check_optional "shellcheck no instalado (opcional: sudo apt install shellcheck)"
fi

echo -n "Manifiestos de paquetes (packages/)... "
manifest_fail=0
for m in apt-base.txt apt-firmware.txt apt-optional.txt apt-hyprland-core.txt apt-hyprland.txt flatpak.txt external.txt; do
    mpath="$REPO_DIR/packages/$m"
    _tmp_items=()
    if ! read_manifest "$mpath" _tmp_items 2>/dev/null || [ "${#_tmp_items[@]}" -eq 0 ]; then
        manifest_fail=1
        echo -e "\n  -> Inválido o vacío: packages/$m"
    fi
done
if [ $manifest_fail -eq 0 ]; then
    check_status 0 "6 manifiestos válidos en packages/"
else
    check_status 1 "Faltan o fallaron manifiestos en packages/"
fi

# 1. Controlador de Gráficos (AMD / Intel / NVIDIA / nouveau / virtualizados)
echo -n "Controlador de gráficos (DRM/GPU)... "
LOADED_GPU=""
for drv in /sys/class/drm/card[0-9]*/device/driver; do
    [ -e "$drv" ] || continue
    name="$(basename "$(readlink -f "$drv")")"
    case "$name" in
        amdgpu|i915|xe|nvidia|nouveau|radeon|virtio_gpu|vmwgfx|qxl)
            LOADED_GPU="$name"
            break
            ;;
    esac
done
if [ -n "$LOADED_GPU" ]; then
    check_status 0 "Módulo $LOADED_GPU cargado en el kernel"
else
    check_status 1 "Ningún módulo DRM acelerado (amdgpu/i915/xe/nvidia/nouveau) detectado"
fi

# 2. zRAM, swapfile colchón y sysctls de memoria
echo -n "Dispositivo zRAM... "
zram_prio="$(awk '$1 ~ /zram/ {print $5; exit}' /proc/swaps 2>/dev/null || true)"
if [ -n "$zram_prio" ]; then
    if [ "$zram_prio" = "100" ]; then
        check_status 0 "zRAM activo como swap principal (pri=100)"
    else
        check_status 1 "zRAM activo con prioridad ${zram_prio} (esperada 100)"
    fi
else
    check_status 1 "zRAM no detectado en /proc/swaps"
fi

echo -n "Configuración zRAM (systemd-zram-generator)... "
zram_conf="/etc/systemd/zram-generator.conf"
if [ -f "$zram_conf" ] && \
   grep -qE '^[[:space:]]*zram-size[[:space:]]*=[[:space:]]*min\(ram[[:space:]]*/[[:space:]]*2,[[:space:]]*4096\)' "$zram_conf" && \
   grep -qE '^[[:space:]]*compression-algorithm[[:space:]]*=[[:space:]]*zstd' "$zram_conf" && \
   grep -qE '^[[:space:]]*swap-priority[[:space:]]*=[[:space:]]*100' "$zram_conf"; then
    check_status 0 "zram-size=min(ram/2,4096), zstd, pri=100"
else
    check_status 1 "zram-generator.conf ausente o desalineado (ejecuta 'make memory')"
fi

zram_disksize="$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)"
if [ "${zram_disksize:-0}" -gt $((4096 * 1024 * 1024)) ]; then
    check_optional "zRAM activo con $((zram_disksize / 1024 / 1024)) MiB; el tope de 4096 MiB aplicará al reiniciar"
fi

echo -n "Swapfile colchón... "
if awk '$1 == "/swapfile" {found=1} END {exit !found}' /proc/swaps 2>/dev/null; then
    swap_prio="$(awk '$1 == "/swapfile" {print $5; exit}' /proc/swaps 2>/dev/null || true)"
    if [ "$swap_prio" = "10" ]; then
        check_status 0 "/swapfile activo (pri=10)"
    else
        check_status 1 "/swapfile activo con prioridad ${swap_prio:-desconocida} (esperada 10)"
    fi
else
    check_optional "/swapfile no activo (opcional en ext4; 'make power' lo crea)"
fi

echo -n "Sysctls de memoria (zRAM)... "
if [ "$(sysctl -n vm.swappiness 2>/dev/null || true)" = "100" ] && \
   [ "$(sysctl -n vm.page-cluster 2>/dev/null || true)" = "0" ] && \
   [ "$(sysctl -n vm.watermark_boost_factor 2>/dev/null || true)" = "0" ] && \
   [ "$(sysctl -n vm.watermark_scale_factor 2>/dev/null || true)" = "125" ]; then
    check_status 0 "swappiness=100, page-cluster=0, watermarks ajustados"
else
    check_status 1 "Sysctls de zRAM desalineados (ejecuta 'make memory')"
fi

echo -n "zswap (doble compresión)... "
if [ -r /sys/module/zswap/parameters/enabled ] && [ "$(cat /sys/module/zswap/parameters/enabled)" = "Y" ]; then
    check_optional "zswap activo junto a zRAM; revisar política"
else
    check_status 0 "zswap desactivado (zRAM como única compresión)"
fi

echo -n "Uso residente de zRAM... "
if [ -r /sys/block/zram0/mm_stat ] && [ -r /sys/block/zram0/disksize ]; then
    read -r _zram_orig _zram_compr zram_used _zram_rest < /sys/block/zram0/mm_stat 2>/dev/null || zram_used=0
    zram_limit="$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)"
    if [ "${zram_limit:-0}" -gt 0 ] && [ "${zram_used:-0}" -gt 0 ]; then
        zram_pct=$(( zram_used * 100 / zram_limit ))
        if [ "$zram_pct" -ge 80 ]; then
            check_optional "${zram_pct}% (${zram_used} B de ${zram_limit} B); evaluá bajar swappiness o sumar RAM antes del swapfile"
        else
            check_status 0 "${zram_pct}% (${zram_used} B de ${zram_limit} B)"
        fi
    else
        check_status 0 "sin uso residente (sin presión de memoria)"
    fi
else
    check_optional "métricas de zRAM no disponibles"
fi

verify_has_battery() {
    local ps ptype
    for ps in /sys/class/power_supply/BAT*; do
        [ -e "$ps" ] && return 0
    done
    for ps in /sys/class/power_supply/*; do
        [ -d "$ps" ] || continue
        ptype=$(cat "$ps/type" 2>/dev/null || true)
        [ "$ptype" = "Battery" ] && return 0
    done
    return 1
}

# 3. Política de energía (solo suspensión, sin hibernación)
echo -n "Política de energía (solo suspensión)... "
sleep_conf="/etc/systemd/sleep.conf.d/10-workstation-power.conf"
logind_conf="/etc/systemd/logind.conf.d/10-workstation-power.conf"
power_clean=true
if [ ! -f "$sleep_conf" ] || ! grep -q '^AllowHibernation=no$' "$sleep_conf" 2>/dev/null; then
    power_clean=false
fi
if [ -e /etc/default/grub.d/99-hibernate.cfg ] || [ -e /usr/local/libexec/workstation-hibernate-delay ]; then
    power_clean=false
fi
if [ -f /etc/initramfs-tools/conf.d/resume ] && ! grep -qE '^RESUME=none[[:space:]]*$' /etc/initramfs-tools/conf.d/resume 2>/dev/null; then
    power_clean=false
fi
if grep -qE '^[[:space:]]*[^#[:space:]]+[[:space:]]+/[[:space:]]+ext4[[:space:]]+[^[:space:]]*commit=60' /etc/fstab 2>/dev/null; then
    power_clean=false
fi
if verify_has_battery; then
    if [ ! -f "$logind_conf" ] || ! grep -q '^HandleLidSwitch=suspend$' "$logind_conf" 2>/dev/null; then
        power_clean=false
    fi
fi

if [ "$power_clean" = true ]; then
    if grep -q 'resume=' /proc/cmdline 2>/dev/null; then
        check_optional "Hibernación deshabilitada en disco; reiniciá una vez para retirar resume= del kernel"
    else
        check_status 0 "Solo suspensión a RAM (hibernación deshabilitada)"
    fi
else
    check_optional "Pendiente aplicar política sin hibernación / limpiar residuos (ejecutá 'make power')"
fi

# 4. Timeshift (Opcional)
echo -n "Timeshift (Snapshots - opcional)... "
if command -v timeshift &>/dev/null && [ -f /etc/timeshift/timeshift.json ]; then
    check_status 0 "Timeshift instalado y configurado (/etc/timeshift/timeshift.json)"
else
    check_optional "No instalado (opcional: ejecuta 'make timeshift' si lo requieres)"
fi

# 5. Podman Rootless
echo -n "Podman Rootless... "
if command -v podman &>/dev/null && { [ "$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" = "true" ] || [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock" ]; }; then
    check_status 0 "Podman Rootless activo y operativo"
else
    check_status 1 "Podman Rootless no disponible o sin modo rootless"
fi

# 6. Tipografías Base (paquetes Debian)
echo -n "Tipografías base (JetBrains Mono / Noto Sans)... "
fonts_ok=0
INSTALLED_FONTS=$(fc-list : family 2>/dev/null || true)
for f in "JetBrains Mono" "Noto Sans"; do
    if ! grep -iq "$f" <<<"$INSTALLED_FONTS"; then
        fonts_ok=1
    fi
done
if [ $fonts_ok -eq 0 ]; then
    check_status 0 "Fuentes base reconocidas por fontconfig"
else
    check_status 1 "Faltan fuentes base en fontconfig (ejecuta 'make host')"
fi

# 7. Enlaces simbólicos de dotfiles e identidad Git local
echo -n "Integridad de dotfiles... "
missing=0
for f in "$HOME/.zshrc" "$HOME/.gitconfig" "$HOME/.local/bin/devctl" \
         "$HOME/.config/nvim/init.lua" "$HOME/.config/zathura/zathurarc" \
         "$HOME/.config/lazydocker/config.yml"; do
    if [ ! -e "$f" ]; then
        missing=1
        echo -e "\n  -> Falta: $f"
    fi
done
if [ $missing -eq 0 ]; then
    check_status 0 "Dotfiles principales enlazados correctamente"
else
    check_status 1 "Faltan dotfiles requeridos"
fi

echo -n "Plugins de Yazi (package.toml)... "
if [ -r "$REPO_DIR/shell/yazi/package.toml" ]; then
    yazi_missing=()
    mapfile -t yazi_missing < <(yazi_missing_plugins "$REPO_DIR/shell/yazi/package.toml" "${XDG_CONFIG_HOME:-$HOME/.config}/yazi/plugins")
    if [ "${#yazi_missing[@]}" -eq 0 ]; then
        check_status 0 "Todos los plugins instalados en ~/.config/yazi/plugins/"
    else
        check_status 1 "Faltan: ${yazi_missing[*]} (ejecutá 'ya pkg install' o 'devctl refresh')"
    fi
fi

echo -n "Previews de Yazi (resvg / magick / pdftoppm / ffmpeg)... "
yazi_preview_missing=()
for cmd in resvg magick pdftoppm ffmpeg; do
    command -v "$cmd" >/dev/null 2>&1 || yazi_preview_missing+=("$cmd")
done
if [ "${#yazi_preview_missing[@]}" -eq 0 ]; then
    check_status 0 "Binarios de preview completos"
else
    check_optional "Faltan: ${yazi_preview_missing[*]} (ejecutá 'make host' / 'make hyprland')"
fi

echo -n "Gestor de carpetas por defecto (MIME)... "
if command -v xdg-mime >/dev/null 2>&1; then
    yazi_mime_def="$(xdg-mime query default inode/directory 2>/dev/null || true)"
    if [ "$yazi_mime_def" = "yazi.desktop" ]; then
        check_status 0 "yazi.desktop"
    else
        check_optional "Actual: '${yazi_mime_def:-ninguno}' (esperado: yazi.desktop)"
    fi
else
    check_optional "xdg-mime no disponible"
fi

echo -n "Identidad Git local (user.name / user.email)... "
GIT_NAME=$(git config --includes --global --get user.name 2>/dev/null || true)
GIT_EMAIL=$(git config --includes --global --get user.email 2>/dev/null || true)
if [ -n "$GIT_NAME" ] && [ -n "$GIT_EMAIL" ]; then
    check_status 0 "$GIT_NAME <$GIT_EMAIL>"
else
    check_status 1 "Falta user.name o user.email (ejecuta 'make gitconfig')"
fi

# 8. Herramientas CLI críticas
echo "Disponibilidad de herramientas clave:"
for cmd in git gh go uv fnm rustup cargo code zed nvim opencode antigravity agy podman yazi mc lazydocker t3; do
    echo -n "  -> $cmd: "
    if command -v "$cmd" &>/dev/null || [ -f "$HOME/.local/bin/$cmd" ]; then
        check_status 0 "Presente"
    else
        check_status 1 "No encontrado en PATH"
    fi
done

# 8b. IA integrada (OpenCode / Antigravity + skills) y virtualización opcional
check_skills_dir() {
    local label="$1"
    local skills_dir="$2"
    local skills_total=0
    local skills_missing=0
    echo -n "Skills del repo ($label): "
    shopt -s nullglob
    for skill_md in "$REPO_DIR"/ai/skills/*/SKILL.md; do
        skills_total=$((skills_total + 1))
        skill_name="$(basename "$(dirname "$skill_md")")"
        [ -f "$skills_dir/$skill_name/SKILL.md" ] || skills_missing=$((skills_missing + 1))
    done
    shopt -u nullglob
    if [ "$skills_total" -eq 0 ]; then
        check_optional "No hay skills versionadas en ai/skills/"
    elif [ "$skills_missing" -eq 0 ]; then
        check_status 0 "$skills_total enlazada(s)"
    else
        check_optional "$skills_missing de $skills_total sin enlazar (ejecuta 'make devai')"
    fi
}

check_skills_dir "OpenCode" "${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills"

echo -n "Configuración de OpenCode (opencode.json): "
OPENCODE_CFG_SRC="$(readlink -f "$REPO_DIR/ai/opencode/opencode.json" 2>/dev/null || true)"
OPENCODE_CFG_DST="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/opencode.json"
if [ -L "$OPENCODE_CFG_DST" ] && [ -n "$OPENCODE_CFG_SRC" ] && \
   [ "$(readlink -f "$OPENCODE_CFG_DST" 2>/dev/null || true)" = "$OPENCODE_CFG_SRC" ]; then
    check_status 0 "Enlazado al repo ($OPENCODE_CFG_DST)"
elif [ -e "$OPENCODE_CFG_DST" ]; then
    check_optional "Existe en $OPENCODE_CFG_DST pero no apunta al repo (ejecuta 'make devai')"
else
    check_optional "No enlazado en $OPENCODE_CFG_DST (ejecuta 'make devai')"
fi

check_skills_dir "Antigravity" "$HOME/.gemini/config/skills"
if command -v agy &>/dev/null || [ -x "$HOME/.local/bin/agy" ] || [ -d "$HOME/.gemini/antigravity-cli" ]; then
    check_skills_dir "Antigravity CLI" "$HOME/.gemini/antigravity-cli/skills"
fi
if dpkg -s antigravity-app &>/dev/null || [ -d "$HOME/.gemini/antigravity" ]; then
    check_skills_dir "Antigravity IDE" "$HOME/.gemini/antigravity/skills"
fi

check_t3_mcp() {
    local label="$1"
    local cfg_file="$2"
    local mode="$3" # antigravity | zed
    echo -n "MCP 't3' ($label): "
    if [ ! -f "$cfg_file" ]; then
        check_optional "No encontrado ($cfg_file; ejecuta 'make devai')"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        check_optional "python3 no disponible para validar $cfg_file"
        return 0
    fi
    if python3 - "$cfg_file" "$mode" <<'PY' >/dev/null 2>&1
import json, re, sys
path, mode = sys.argv[1], sys.argv[2]
def strip_jsonc(text):
    out, i, n, in_str, esc = [], 0, len(text), False, False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if esc: esc = False
            elif c == "\\": esc = True
            elif c == '"': in_str = False
            i += 1
        elif c == '"':
            in_str = True; out.append(c); i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n": i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"): i += 1
            i += 2
        else:
            out.append(c); i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))
raw = open(path, encoding="utf-8").read().strip()
if not raw:
    sys.exit(1)
try:
    data = json.loads(raw)
except json.JSONDecodeError:
    if mode != "zed":
        sys.exit(1)
    data = json.loads(strip_jsonc(raw))
if not isinstance(data, dict):
    sys.exit(1)
if mode == "antigravity":
    ok = (data.get("mcpServers") or {}).get("t3") == {"command": "t3", "args": ["mcp"]}
elif mode == "zed":
    ok = (data.get("context_servers") or {}).get("t3") == {"command": {"path": "t3", "args": ["mcp"]}}
else:
    ok = False
sys.exit(0 if ok else 1)
PY
    then
        check_status 0 "Registrado ($cfg_file)"
    else
        check_optional "No registrado o difiere en $cfg_file (ejecuta 'make devai')"
    fi
}

if [ -d "$HOME/.gemini/config" ] || command -v agy &>/dev/null || [ -x "$HOME/.local/bin/agy" ]; then
    check_t3_mcp "Antigravity CLI" "$HOME/.gemini/config/mcp_config.json" "antigravity"
fi
if dpkg -s antigravity-app &>/dev/null || [ -d "$HOME/.gemini/antigravity" ]; then
    check_t3_mcp "Antigravity IDE" "$HOME/.gemini/antigravity/mcp_config.json" "antigravity"
fi
if command -v zed &>/dev/null || [ -x "$HOME/.local/bin/zed" ] || [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/zed" ]; then
    check_t3_mcp "Zed" "${XDG_CONFIG_HOME:-$HOME/.config}/zed/settings.json" "zed"
fi

echo -n "Acciones IA de Hyprland (ai.sh): "
if [ -x "$HOME/.config/hypr/scripts/ai.sh" ]; then
    check_status 0 "Presente"
else
    check_optional "No instalada (ejecuta 'make hyprland' o 'make refresh')"
fi

echo -n "Virtualización (Quickemu + /dev/kvm): "
if command -v quickemu &>/dev/null && [ -c /dev/kvm ]; then
    check_status 0 "Disponible"
elif command -v quickemu &>/dev/null; then
    check_optional "Quickemu instalado, pero /dev/kvm ausente (revisa BIOS/grupo kvm)"
else
    check_optional "No instalada (opcional: 'make virt')"
fi

echo -n "  -> firefox (navegador default): "
if command -v firefox &>/dev/null || (command -v flatpak &>/dev/null && flatpak info org.mozilla.firefox &>/dev/null) || command -v firefox-esr &>/dev/null; then
    DEF_BROWSER="$(xdg-settings get default-web-browser 2>/dev/null || true)"
    if [[ "${DEF_BROWSER,,}" == *firefox* ]]; then
        check_status 0 "Presente y predeterminado ($DEF_BROWSER)"
    else
        check_optional "Presente, pero default actual es '${DEF_BROWSER:-ninguno}' (ejecuta 'make tooling')"
    fi
else
    check_optional "No instalado aún (ejecuta 'make tooling' para instalar Firefox)"
fi

echo -n "  -> google-chrome (soporte PWAs): "
if command -v google-chrome &>/dev/null; then
    check_status 0 "Presente"
else
    check_optional "No instalado aún (ejecuta 'make tooling' para habilitar PWAs con Chrome)"
fi

echo "Herramientas de shell productiva:"
for cmd in zoxide atuin starship tmux; do
    echo -n "  -> $cmd: "
    if command -v "$cmd" &>/dev/null; then
        check_status 0 "Presente"
    else
        check_status 1 "No encontrado (ejecuta 'make host')"
    fi
done

# 9. Higiene APT (solo lectura: podman-only, sin duplicados, keyrings presentes)
echo -n "Higiene APT (podman-only, sin duplicados)... "
apt_ok=0
SOURCES_D="/etc/apt/sources.list.d"
[ -e "$SOURCES_D/docker.list" ] && { echo -e "\n  -> Persiste fuente activa: docker.list"; apt_ok=1; }
[ -e "$SOURCES_D/docker.sources" ] && { echo -e "\n  -> Persiste fuente activa: docker.sources"; apt_ok=1; }
if [ -f "$SOURCES_D/mozilla.list" ] && [ -f "$SOURCES_D/mozilla.sources" ]; then
    echo -e "\n  -> Mozilla duplicado (mozilla.list + mozilla.sources)"
    apt_ok=1
fi
if [ -f "$SOURCES_D/vscode.list" ] && [ -f "$SOURCES_D/vscode.sources" ]; then
    echo -e "\n  -> VS Code duplicado (vscode.list + vscode.sources)"
    apt_ok=1
fi
if [ -f "$SOURCES_D/google-chrome.list" ] && [ -f "$SOURCES_D/google-chrome.sources" ]; then
    echo -e "\n  -> Google Chrome duplicado (google-chrome.list + google-chrome.sources)"
    apt_ok=1
fi
if [ -f "$SOURCES_D/antigravity-app.list" ] && [ -f "$SOURCES_D/antigravity-app.sources" ]; then
    echo -e "\n  -> Antigravity duplicado (antigravity-app.list + antigravity-app.sources)"
    apt_ok=1
fi
for pkg in docker-ce docker-ce-cli containerd.io docker.io; do
    if dpkg -s "$pkg" &>/dev/null; then
        echo -e "\n  -> Paquete Docker instalado: $pkg"
        apt_ok=1
    fi
done
if [ -e /etc/apt/keyrings/docker.asc ]; then
    if ! grep -rh 'docker\.asc' "$SOURCES_D" --include='*.list' --include='*.sources' 2>/dev/null | grep -v '^[[:space:]]*\(#\|$\)' >/dev/null; then
        echo -e "\n  -> Keyring huérfano: /etc/apt/keyrings/docker.asc"
        apt_ok=1
    fi
fi
if [ $apt_ok -eq 0 ]; then
    check_status 0 "Fuentes limpias, podman-only, keyrings presentes"
else
    check_status 1 "Se detectaron residuos de Docker o duplicados (ejecuta 'sudo bash scripts/apt-maintenance.sh')"
fi

# 10. Autenticación con GitHub (solo lectura, sin mutar credenciales)
echo -n "Login GitHub (SSH)... "
if ssh-keygen -F github.com >/dev/null 2>&1; then
    KEY_ARGS=()
    [ -f "$HOME/.ssh/id_ed25519" ] && KEY_ARGS=(-i "$HOME/.ssh/id_ed25519")
    SSH_REPLY=$(ssh -T "${KEY_ARGS[@]}" -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=5 git@github.com 2>&1 || true)
    if grep -q "successfully authenticated" <<<"$SSH_REPLY"; then
        SSH_USER=$(echo "$SSH_REPLY" | sed -n 's/^Hi \([^!]*\)!.*/\1/p')
        check_status 0 "SSH autenticado como ${SSH_USER:-usuario}"
    else
        check_status 1 "SSH con GitHub no autenticado (revisa ~/.ssh/id_ed25519)"
    fi
else
    check_optional "Host github.com no registrado en ~/.ssh/known_hosts (ejecutá 'make github-auth')"
fi

echo -n "Login GitHub (gh CLI)... "
GH_USER=""
if command -v gh &>/dev/null; then
    GH_USER=$(gh api user --jq '.login' 2>/dev/null || true)
fi
if [[ "$GH_USER" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]]; then
    check_status 0 "gh autenticado como $GH_USER"
else
    check_status 1 "gh CLI sin sesión activa (ejecuta 'gh auth login -h github.com -p ssh -w')"
fi

# 11. Directorios de Trabajo y GNOME Fallback estándar
echo -n "Directorio dedicado de proyectos (XDG_PROJECTS_DIR)... "
PROJECTS_DIR="${XDG_PROJECTS_DIR:-$HOME/Proyectos}"
if [ -d "$PROJECTS_DIR" ]; then
    check_status 0 "Presente en $PROJECTS_DIR"
else
    check_status 1 "No encontrado en $PROJECTS_DIR"
fi

if dpkg -s gnome-shell-extension-dashtodock &>/dev/null; then
    echo -n "GNOME estándar (fallback limpio)... "
    check_optional "Paquete residual gnome-shell-extension-dashtodock instalado (purgar con: sudo apt-get purge -y gnome-shell-extension-dashtodock)"
fi

# 12. Ecosistema de Aplicaciones (Flatpak, AppImage y Repositorios Oficiales)
echo -n "Soporte Flatpak & Flathub... "
if command -v flatpak &>/dev/null; then
    if flatpak remotes 2>/dev/null | grep -q "flathub"; then
        check_status 0 "Flatpak instalado con repositorio Flathub activo"
    else
        check_optional "Flatpak presente pero Flathub no registrado (ejecuta 'make host')"
    fi
    echo -n "Aplicaciones Flatpak (packages/flatpak.txt)... "
    FLATPAK_APPS=()
    read_manifest "$REPO_DIR/packages/flatpak.txt" FLATPAK_APPS
    fp_installed=0
    fp_missing=()
    for app_id in "${FLATPAK_APPS[@]}"; do
        if flatpak info "$app_id" &>/dev/null; then
            fp_installed=$((fp_installed + 1))
        else
            fp_missing+=("$app_id")
        fi
    done
    if [ "${#fp_missing[@]}" -eq 0 ]; then
        check_status 0 "${fp_installed}/${#FLATPAK_APPS[@]} instaladas"
    else
        check_optional "${fp_installed}/${#FLATPAK_APPS[@]} instaladas (ausentes: ${fp_missing[*]})"
    fi
else
    check_status 1 "Flatpak no instalado"
fi

echo -n "Soporte AppImage (FUSE runtime)... "
if dpkg -s libfuse2t64 &>/dev/null || dpkg -s libfuse2 &>/dev/null || [ -e /usr/lib/x86_64-linux-gnu/libfuse.so.2 ]; then
    check_status 0 "Biblioteca FUSE 2 activa para AppImages"
else
    check_optional "libfuse2t64 / libfuse2 no detectado (opcional si no se usan AppImages FUSE 2)"
fi

echo -n "Directorio de aplicaciones portables/AppImages... "
APPIMAGE_DIR="${XDG_APPLICATIONS_DIR:-$HOME/Aplicaciones}"
if [ -d "$APPIMAGE_DIR" ]; then
    check_status 0 "Presente en $APPIMAGE_DIR"
else
    check_optional "No creado aún ($APPIMAGE_DIR)"
fi

echo -n "Repositorios oficiales de Debian Testing... "
if debian_is_testing; then
    if [ -f "/etc/apt/sources.list.d/debian-backports.sources" ]; then
        check_optional "Debian Testing activo, pero persiste debian-backports.sources (ejecutá 'make host')"
    elif ! debian_sources_tracks_testing; then
        check_optional "Debian Testing activo, pero las fuentes fijan un codename en vez de 'Suites: testing'"
    else
        check_status 0 "Debian Testing (rolling) configurado"
    fi
else
    check_optional "No se detectó Debian Testing en apt-cache policy"
fi

echo -n "Protección contra bugs críticos en Testing (apt-listbugs)... "
if dpkg -s apt-listbugs &>/dev/null; then
    check_status 0 "apt-listbugs instalado"
else
    check_optional "apt-listbugs no instalado (ejecutá 'make host')"
fi

if [ -f "/etc/apt/sources.list.d/debian-fasttrack.sources" ]; then
    check_optional "FastTrack legacy detectado (se elimina con 'make host')"
fi

# 13. Escritorio Hyprland (GNOME estándar queda como fallback)
echo -n "Escritorio Hyprland... "
if ! command -v Hyprland &>/dev/null; then
    check_optional "No instalado (instalación base; agrega Hyprland con 'make hyprland')"
else
    check_status 0 "Instalado"

    echo -n "Componentes del escritorio Hyprland... "
    # shellcheck source=scripts/hyprland-packages.sh
    source "$REPO_DIR/scripts/hyprland-packages.sh"
    hypr_missing=()
    for cmd in "${HYPR_REQUIRED_BINS[@]}"; do
        command -v "$cmd" &>/dev/null || hypr_missing+=("$cmd")
    done
    if [ -x /usr/libexec/hyprpolkitagent ]; then
        :
    else
        hypr_missing+=("hyprpolkitagent")
    fi
    if [ "${#hypr_missing[@]}" -eq 0 ]; then
        check_status 0 "Binarios y agente polkit presentes"
    else
        check_status 1 "Faltan: ${hypr_missing[*]} (ejecuta 'make hyprland')"
    fi

    echo -n "Tipografías Debian para Hyprland (Inter / Atkinson Hyperlegible / JetBrains Mono)... "
    hypr_fonts_missing=()
    for f in "Inter" "Atkinson Hyperlegible" "JetBrains Mono"; do
        if ! grep -iqE "(^|,)${f}(,|$)" <<<"$INSTALLED_FONTS"; then
            hypr_fonts_missing+=("$f")
        fi
    done
    if [ "${#hypr_fonts_missing[@]}" -eq 0 ]; then
        check_status 0 "Presentes en fontconfig"
    else
        check_optional "Faltan: ${hypr_fonts_missing[*]} (ejecuta 'make hyprland' o 'sudo apt-get install -y fonts-inter fonts-atkinson-hyperlegible fonts-jetbrains-mono')"
    fi

    echo -n "Cursor Bibata para Hyprland (bibata-cursor-theme)... "
    if [ -d /usr/share/icons/Bibata-Modern-Classic ] || [ -d "$HOME/.local/share/icons/Bibata-Modern-Classic" ]; then
        check_status 0 "Bibata-Modern-Classic presente"
    else
        check_optional "Bibata-Modern-Classic no encontrado (ejecuta 'make hyprland' o 'sudo apt-get install -y bibata-cursor-theme')"
    fi

    echo -n "Sesión de Hyprland en el display manager... "
    if [ -f /usr/share/wayland-sessions/hyprland.desktop ]; then
        check_status 0 "hyprland.desktop presente (GDM la detecta automáticamente)"
    else
        check_status 1 "No se encontró /usr/share/wayland-sessions/hyprland.desktop"
    fi

    echo -n "Portal de escritorio (screen sharing)... "
    if [ -f /usr/share/xdg-desktop-portal/portals/hyprland.portal ]; then
        if dpkg -s xdg-desktop-portal-gtk &>/dev/null; then
            check_status 0 "Portal Hyprland + fallback GTK presentes"
        else
            check_optional "Portal Hyprland presente (falta xdg-desktop-portal-gtk)"
        fi
    else
        check_status 1 "No se encontró hyprland.portal (ejecuta 'make hyprland')"
    fi

    echo -n "Selector de archivos Yazi (termfilechooser, opcional)... "
    if [ -f /usr/share/xdg-desktop-portal/portals/termfilechooser.portal ]; then
        if command -v udiskie &>/dev/null; then
            check_status 0 "termfilechooser + udiskie activos"
        else
            check_optional "termfilechooser activo; falta udiskie (sudo apt install udiskie)"
        fi
    else
        check_optional "No activado (opcional: 'make yazi-portal' para Abrir/Guardar con Yazi)"
    fi

    # shellcheck source=hypr/scripts/lib-desktop.sh
    source "$REPO_DIR/hypr/scripts/lib-desktop.sh"
    active_theme="$(desktop_active_theme)"
    active_stack="$(desktop_active_stack)"

    echo -n "Widgets de escritorio GTK4 (LayerShell)... "
    if python3 -c 'import gi; gi.require_version("Gtk4LayerShell", "1.0"); from gi.repository import Gtk4LayerShell' >/dev/null 2>&1; then
        check_status 0 "gir1.2-gtk4layershell-1.0 presente"
    else
        check_status 1 "Falta gir1.2-gtk4layershell-1.0 (sudo apt-get install -y gir1.2-gtk4layershell-1.0)"
    fi

    echo -n "Configuración de Hyprland desplegada... "
    cfg_missing=()
    for f in "$HOME/.config/hypr/hyprland.lua" \
             "$HOME/.config/hypr/hypridle.conf" \
             "$HOME/.config/hypr/scripts/idle-suspend.sh" \
             "$HOME/.config/hypr/scripts/theme-switch.sh" \
             "$HOME/.config/hypr/scripts/ui-stack-sync.sh" \
             "$HOME/.config/hypr/conf/plugins.lua" \
             "$HOME/.config/hypr/conf/local.lua" \
             "$HOME/.config/hypr/conf/webapps.lua" \
             "$HOME/.config/hypr/conf/smart-gaps.lua" \
             "$HOME/.config/hypr/scripts/smart-gaps-sync.sh" \
             "$HOME/.config/hypr/conf/appearance.lua" \
             "$HOME/.config/hypr/conf/theme.lua" \
             "$HOME/.config/fontconfig/conf.d/10-hyprland-fonts.conf" \
             "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf" \
             "$HOME/.config/xdg-desktop-portal-termfilechooser/config" \
             "$HOME/.config/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh" \
             "$HOME/.local/share/applications/yazi.desktop" \
             "$HOME/.config/yazi/package.toml" \
             "$HOME/.config/yazi/yazi-actions.sh" \
             "$HOME/.config/yazi/yazi-drag.py" \
             "$HOME/.config/waybar/local.jsonc" \
             "$HOME/.config/rofi/config.rasi" \
             "$HOME/.config/fuzzel/fuzzel.ini" \
             "$HOME/.config/kitty/kitty.conf" \
             "$HOME/.config/swappy/config" \
             "$HOME/.config/swaync/config.json" \
             "$HOME/.local/bin/t3-waybar" \
             "$HOME/.local/bin/t3-quick-menu" \
             "$HOME/.config/swayosd/config.toml" \
             "$HOME/.config/quickshell/shell.qml" \
             "$HOME/.config/quickshell/Theme.qml" \
             "$HOME/.config/quickshell/qmldir" \
             "$HOME/.config/quickshell/local.json"; do
        [ -e "$f" ] || cfg_missing+=("$f")
    done
    for f in "$HOME/.config/waybar/config.jsonc" \
             "$HOME/.config/waybar/style.css" \
             "$HOME/.config/rofi/theme.rasi" \
             "$HOME/.config/rofi/powermenu.rasi" \
             "$HOME/.config/rofi/overview.rasi" \
             "$HOME/.config/swaync/style.css" \
             "$HOME/.config/swayosd/style.css"; do
        if [ "$active_stack" = "waybar" ]; then
            [ -e "$f" ] || cfg_missing+=("$f")
        else
            [ -L "$f" ] || [ -e "$f" ] || cfg_missing+=("$f")
        fi
    done
    if [ "${#cfg_missing[@]}" -eq 0 ]; then
        check_status 0 "Symlinks de configuración presentes (tema: $active_theme · stack: $active_stack)"
    else
        check_status 1 "Faltan: ${cfg_missing[*]} (ejecuta 'make hyprland')"
    fi

    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl &>/dev/null; then
        echo -n "Errores de configuración de Hyprland... "
        HYPR_ERRORS="$(hyprctl configerrors 2>/dev/null || true)"
        if [ -z "$HYPR_ERRORS" ] || grep -iqE '^no errors|config ok' <<<"$HYPR_ERRORS"; then
            check_status 0 "Sin errores de configuración"
        else
            check_status 1 "hyprctl reportó errores: $HYPR_ERRORS"
        fi

        echo -n "Stack UI residente ($active_stack · tema: $active_theme)... "
        if [ "$active_stack" = "quickshell" ]; then
            if pgrep -x qs >/dev/null 2>&1 && qs ipc show >/dev/null 2>&1; then
                if pgrep -x waybar >/dev/null 2>&1 || pgrep -x swaync >/dev/null 2>&1; then
                    check_optional "Quickshell activo, pero Waybar/SwayNC siguen corriendo (ejecutá 'make refresh')"
                else
                    check_status 0 "Quickshell + IPC activos (sin solapamiento)"
                fi
            else
                check_optional "Quickshell o IPC no detectados en sesión (ejecutá 'make refresh')"
            fi
        else
            if pgrep -x waybar >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
                if pgrep -x qs >/dev/null 2>&1 || pgrep -x quickshell >/dev/null 2>&1; then
                    check_optional "Waybar/SwayNC activos, pero Quickshell sigue corriendo (ejecutá 'make refresh')"
                else
                    check_status 0 "Waybar y SwayNC activos (sin solapamiento)"
                fi
            else
                check_optional "Waybar o SwayNC no detectados en sesión (ejecutá 'make refresh')"
            fi
        fi

        echo -n "Agente SSH y Keyring en sesión... "
        KEYRING_COUNT=$(pgrep -u "$USER" -f '(^|/)gnome-keyring-daemon([[:space:]]|$)' 2>/dev/null | wc -l | tr -d ' ' || true)
        KEYRING_COUNT=${KEYRING_COUNT:-0}
        if [ -n "${SSH_AUTH_SOCK:-}" ] && [ -S "$SSH_AUTH_SOCK" ] && [ "$KEYRING_COUNT" -le 1 ]; then
            check_status 0 "SSH_AUTH_SOCK activo (${SSH_AUTH_SOCK}), keyring=${KEYRING_COUNT}"
        elif [ "$KEYRING_COUNT" -gt 1 ]; then
            check_optional "Instancias duplicadas de gnome-keyring-daemon ($KEYRING_COUNT); se normalizará al reiniciar sesión"
        else
            check_optional "SSH_AUTH_SOCK no apunta a un socket activo (${SSH_AUTH_SOCK:-unset})"
        fi
    fi
fi

# 14. Salud de gvfsd-metadata (Enfoque 2: detección sin deshabilitar el servicio)
# ADVERTENCIA: Si el bucle de 100% CPU / sobrecalentamiento asociado a gvfsd-metadata
# persiste a pesar de la purga con 'devctl clean --deep', pasar al Enfoque 1 y
# enmascarar gvfs-metadata.service en scripts/hyprland.sh y scripts/hyprland-refresh.sh.
echo -n "Servicio gvfsd-metadata (consumo CPU / temperatura)... "
gvfs_pids_raw="$(pgrep -u "${USER:-$(id -un)}" -x gvfsd-metadata 2>/dev/null || true)"
gvfs_meta_dir="${XDG_DATA_HOME:-$HOME/.local/share}/gvfs-metadata"
gvfs_meta_mb=0
if [ -d "$gvfs_meta_dir" ]; then
    gvfs_meta_mb="$(du -sm "$gvfs_meta_dir" 2>/dev/null | awk '{print $1}' || echo 0)"
    gvfs_meta_mb="${gvfs_meta_mb:-0}"
fi
if [ -z "$gvfs_pids_raw" ]; then
    if [ "$gvfs_meta_mb" -ge 50 ]; then
        check_optional "Inactivo, pero $gvfs_meta_dir ocupa ${gvfs_meta_mb} MiB (ejecutá 'devctl clean --deep')"
    else
        check_status 0 "Sin procesos activos (${gvfs_meta_mb} MiB en caché)"
    fi
else
    mapfile -t gvfs_pids <<<"$gvfs_pids_raw"
    gvfs_cpu="0.0"
    if command -v python3 >/dev/null 2>&1; then
        gvfs_cpu="$(python3 - "${gvfs_pids[@]}" <<'PY' 2>/dev/null || echo "0.0"
import os, sys, time

clk = os.sysconf("SC_CLK_TCK")
pids = [int(p) for p in sys.argv[1:] if p.isdigit()]

def read_ticks(pid):
    with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="replace") as f:
        s = f.read()
    rest = s.rsplit(") ", 1)[1].split()
    return int(rest[11]) + int(rest[12])

t0 = time.monotonic()
before = {}
for pid in pids:
    try:
        before[pid] = read_ticks(pid)
    except OSError:
        pass
time.sleep(0.3)
dt = max(time.monotonic() - t0, 0.05)
max_pct = 0.0
for pid, b in before.items():
    try:
        a = read_ticks(pid)
        pct = ((a - b) / clk) / dt * 100.0
        if pct > max_pct:
            max_pct = pct
    except OSError:
        pass
print(f"{max_pct:.1f}")
PY
)"
    else
        gvfs_cpu="$(ps -p "$(IFS=,; echo "${gvfs_pids[*]}")" -o pcpu= 2>/dev/null | awk 'BEGIN{m=0} {v=$1+0; if(v>m)m=v} END{printf "%.1f", m}' || echo "0.0")"
    fi
    gvfs_high="$(awk -v c="${gvfs_cpu:-0}" 'BEGIN { print (c >= 25.0) ? 1 : 0 }')"
    if [ "$gvfs_high" -eq 1 ]; then
        check_status 1 "CPU elevado (${gvfs_cpu}% en PID ${gvfs_pids[*]}); ejecutá 'devctl clean --deep' (si persiste, enmascarar gvfs-metadata.service)"
    elif [ "$gvfs_meta_mb" -ge 50 ]; then
        check_optional "CPU normal (${gvfs_cpu}%), pero $gvfs_meta_dir ocupa ${gvfs_meta_mb} MiB (ejecutá 'devctl clean --deep')"
    else
        check_status 0 "Activo en reposo (${gvfs_cpu}% CPU, ${gvfs_meta_mb} MiB)"
    fi
fi

echo "================================================================="
echo "Verificación finalizada."
echo "================================================================="
