#!/usr/bin/env bash
# scripts/hyprland.sh - Escritorio principal Hyprland + Quickshell para Debian Testing (GNOME como fallback).
#
# Instala el stack Hyprland + Quickshell desde Debian Testing main y despliega
# la configuración del repo (Hyprland 0.57+ Lua) en ~/.config con symlinks idempotentes.
# No reemplaza GNOME: Hyprland se agrega como sesión adicional en GDM.
#
# Uso:
#   make hyprland
#   bash scripts/hyprland.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HYPR_SRC="$REPO_DIR/hypr"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

BACKPORTS_FILE="/etc/apt/sources.list.d/debian-backports.sources"

# shellcheck source=scripts/hyprland-packages.sh
source "$REPO_DIR/scripts/hyprland-packages.sh"
# shellcheck source=scripts/lib/debian.sh
source "$REPO_DIR/scripts/lib/debian.sh"

die() { echo -e "\n\033[31m✘ $*\033[0m" >&2; exit 1; }
ok()  { echo -e "  \033[32m✔\033[0m $*"; }
warn(){ echo -e "  \033[33m⚠\033[0m $*"; }

echo "================================================================="
echo "==> Escritorio Hyprland + Quickshell (Debian Testing rolling)"
echo "================================================================="

# ------------------------------------------------------------------------------
# 1. Preflight: usuario, sudo y Debian Testing
# ------------------------------------------------------------------------------
if [ "$EUID" -eq 0 ]; then
    die "No ejecutes este script como root. Usá: make hyprland"
fi

command -v sudo >/dev/null 2>&1 || die "sudo no está disponible."
command -v apt-get >/dev/null 2>&1 || die "apt-get no está disponible (¿es Debian?)."

# shellcheck disable=SC1091
[ -r /etc/os-release ] || die "No se pudo leer /etc/os-release."
. /etc/os-release
[ "${ID:-}" = "debian" ] || die "Este repositorio solo soporta Debian. Sistema detectado: ${PRETTY_NAME:-desconocido}"

sudo -v || die "Se requieren privilegios de sudo para instalar paquetes."

# ------------------------------------------------------------------------------
# 2. Repositorios y disponibilidad en Debian Testing
# ------------------------------------------------------------------------------
echo "==> Actualizando índices APT..."
sudo apt-get update -y

if ! debian_is_testing; then
    die "Esta rama requiere Debian Testing (rolling). Sistema detectado: ${PRETTY_NAME:-desconocido}"
fi
ok "Debian Testing detectado (instalación directa desde main)."

if [ -f "$BACKPORTS_FILE" ]; then
    warn "Existe $BACKPORTS_FILE heredado (ejecutá 'make host' para limpiarlo)."
fi

echo "==> Verificando disponibilidad del stack Hyprland + Quickshell en Testing main..."
for pkg in "${HYPR_CORE_PKGS[@]}"; do
    cand="$(LC_ALL=C apt-cache policy "$pkg" 2>/dev/null | awk '/^[[:space:]]*Candidate:/ { print $2; exit }')"
    if [ -z "$cand" ] || [ "$cand" = "(none)" ]; then
        die "El paquete '$pkg' no tiene candidato en Testing. Revisá los repositorios con 'devctl doctor'."
    fi
done
ok "Stack Hyprland + Quickshell disponible en Testing main."

# ------------------------------------------------------------------------------
# 3. Instalación
# ------------------------------------------------------------------------------
echo "==> Instalando Hyprland, Quickshell y utilidades del escritorio (Testing main)..."
sudo apt-get install -y "${HYPR_CORE_PKGS[@]}" "${HYPR_MAIN_PKGS[@]}"

# ------------------------------------------------------------------------------
# 4. Verificación de binarios y archivos de sesión
# ------------------------------------------------------------------------------
echo "==> Verificando instalación..."
REQUIRED_BINS=("${HYPR_REQUIRED_BINS[@]}")
missing=()
for bin in "${REQUIRED_BINS[@]}"; do
    command -v "$bin" >/dev/null 2>&1 || missing+=("$bin")
done
if [ "${#missing[@]}" -gt 0 ]; then
    die "Faltan binarios tras la instalación: ${missing[*]}"
fi
ok "Binarios requeridos presentes."

[ -x /usr/libexec/hyprpolkitagent ] || die "No se encontró /usr/libexec/hyprpolkitagent."
[ -f /usr/share/wayland-sessions/hyprland.desktop ] || die "No se encontró la sesión Hyprland para el display manager."
[ -f /usr/share/xdg-desktop-portal/portals/hyprland.portal ] || die "No se encontró el portal de Hyprland."
ok "Sesión de GDM y portal de escritorio presentes."

# ------------------------------------------------------------------------------
# 5. Despliegue de configuración (symlinks idempotentes con backup)
# ------------------------------------------------------------------------------
echo "==> Desplegando configuración en $CONFIG_HOME..."
STAMP="$(date +%Y%m%d%H%M%S)"

link_file() {
    local src="$1" dest="$2"
    [ -e "$src" ] || die "Falta el archivo de configuración en el repo: $src"

    mkdir -p "$(dirname "$dest")"
    if [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ]; then
        return 0
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        mv "$dest" "$dest.bak.$STAMP"
        warn "Backup: $dest.bak.$STAMP"
    fi
    ln -s "$src" "$dest"
    ok "$dest"
}

THEMES_DIR="$HYPR_SRC/themes"
ACTIVE_THEME_LINK="$THEMES_DIR/active"
if [ ! -d "$ACTIVE_THEME_LINK" ]; then
    prev_theme="$(readlink "$ACTIVE_THEME_LINK" 2>/dev/null || true)"
    case "$prev_theme" in
        *light*) default_mode="light" ;;
        *)       default_mode="dark" ;;
    esac
    ln -sfn "$default_mode" "$ACTIVE_THEME_LINK"
    warn "Modo de tema migrado/inicializado a '$default_mode'."
fi

if [ -L "$CONFIG_HOME/hypr/hyprland.conf" ] && [[ "$(readlink "$CONFIG_HOME/hypr/hyprland.conf")" == "$HYPR_SRC/"* ]]; then
    rm -f "$CONFIG_HOME/hypr/hyprland.conf"
    warn "Eliminado symlink legado de Hyprland 0.55: $CONFIG_HOME/hypr/hyprland.conf"
fi

link_file "$HYPR_SRC/hyprland.lua" "$CONFIG_HOME/hypr/hyprland.lua"

for f in "$HYPR_SRC"/conf/*.lua; do
    base_f="$(basename "$f")"
    [ "$base_f" = "local.lua" ] || [ "$base_f" = "webapps.lua" ] || [ "$base_f" = "smart-gaps.lua" ] && continue
    link_file "$f" "$CONFIG_HOME/hypr/conf/$base_f"
done

LOCAL_LUA="$CONFIG_HOME/hypr/conf/local.lua"
if [ ! -e "$LOCAL_LUA" ] && [ ! -L "$LOCAL_LUA" ]; then
    if [ -x "$HYPR_SRC/scripts/station-profile.sh" ]; then
        bash "$HYPR_SRC/scripts/station-profile.sh" apply auto
    else
        mkdir -p "$(dirname "$LOCAL_LUA")"
        cat >"$LOCAL_LUA" <<'EOF'
-- ==============================================================================
-- Overrides locales por máquina (no versionado).
-- Se carga al final de hyprland.lua; sirve para monitores, sensibilidad o
-- variables específicas de este equipo sin ensuciar el repositorio.
-- ==============================================================================
EOF
        ok "$LOCAL_LUA (plantilla local)"
    fi
fi

WEBAPPS_LUA="$CONFIG_HOME/hypr/conf/webapps.lua"
if [ ! -e "$WEBAPPS_LUA" ] && [ ! -L "$WEBAPPS_LUA" ]; then
    mkdir -p "$(dirname "$WEBAPPS_LUA")"
    cat >"$WEBAPPS_LUA" <<'EOF'
-- ==============================================================================
-- Reglas de Web Apps (PWAs) generadas localmente por webapp-install.sh.
-- No versionado; cargado al final de hypr/conf/windowrules.lua.
-- ==============================================================================
EOF
    ok "$WEBAPPS_LUA (semilla vacía)"
fi

if [ -f "$HYPR_SRC/scripts/smart-gaps-sync.sh" ]; then
    bash "$HYPR_SRC/scripts/smart-gaps-sync.sh" --no-reload
    ok "$CONFIG_HOME/hypr/conf/smart-gaps.lua"
fi

for f in "$HYPR_SRC"/hypridle.conf "$HYPR_SRC"/hyprlock.conf; do
    link_file "$f" "$CONFIG_HOME/hypr/$(basename "$f")"
done
for f in "$HYPR_SRC"/scripts/*.sh; do
    link_file "$f" "$CONFIG_HOME/hypr/scripts/$(basename "$f")"
done
for f in "$HYPR_SRC"/fuzzel/*; do
    link_file "$f" "$CONFIG_HOME/fuzzel/$(basename "$f")"
done
for f in "$HYPR_SRC"/kitty/*; do
    link_file "$f" "$CONFIG_HOME/kitty/$(basename "$f")"
done
for f in "$HYPR_SRC"/swappy/*; do
    link_file "$f" "$CONFIG_HOME/swappy/$(basename "$f")"
done
for f in "$HYPR_SRC"/quickshell/*; do
    [ "$(basename "$f")" = "local.json" ] && continue
    link_file "$f" "$CONFIG_HOME/quickshell/$(basename "$f")"
done
for link in "$CONFIG_HOME"/quickshell/*.qml; do
    [ -L "$link" ] && [ ! -e "$link" ] && rm -f "$link"
done

QS_LOCAL="$CONFIG_HOME/quickshell/local.json"
if [ ! -e "$QS_LOCAL" ] && [ ! -L "$QS_LOCAL" ]; then
    mkdir -p "$(dirname "$QS_LOCAL")"
    printf '{}\n' >"$QS_LOCAL"
    ok "$QS_LOCAL (override local vacío)"
fi
for f in "$HYPR_SRC"/fontconfig/*.conf; do
    link_file "$f" "$CONFIG_HOME/fontconfig/conf.d/$(basename "$f")"
done
if [ -f /usr/share/xdg-desktop-portal/portals/termfilechooser.portal ] || [ -f "$HOME/.local/share/xdg-desktop-portal/portals/termfilechooser.portal" ]; then
    ln -sfn "$HYPR_SRC/xdg-desktop-portal/hyprland-portals-termfilechooser.conf" "$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf"
    ok "$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf (termfilechooser)"
else
    link_file "$HYPR_SRC/xdg-desktop-portal/hyprland-portals.conf" "$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf"
fi
link_file "$HYPR_SRC/xdg-desktop-portal/termfilechooser-config" "$CONFIG_HOME/xdg-desktop-portal-termfilechooser/config"
link_file "$HYPR_SRC/xdg-desktop-portal/yazi-wrapper.sh" "$CONFIG_HOME/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh"
link_file "$REPO_DIR/shell/yazi/yazi.desktop" "$HOME/.local/share/applications/yazi.desktop"
link_file "$REPO_DIR/shell/yazi/package.toml" "$CONFIG_HOME/yazi/package.toml"
link_file "$REPO_DIR/shell/yazi/yazi-actions.sh" "$CONFIG_HOME/yazi/yazi-actions.sh"
link_file "$REPO_DIR/shell/yazi/yazi-drag.py" "$CONFIG_HOME/yazi/yazi-drag.py"
if command -v xdg-mime >/dev/null 2>&1; then
    xdg-mime default yazi.desktop inode/directory 2>/dev/null || true
    ok "Gestor de carpetas predeterminado: yazi.desktop (inode/directory)"
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

# Semilla inicial de qt6ct si no existe (qt6ct escribe cambios propios en este archivo).
if [ -f "$HYPR_SRC/qt6ct/qt6ct.conf" ] && [ ! -e "$CONFIG_HOME/qt6ct/qt6ct.conf" ]; then
    mkdir -p "$CONFIG_HOME/qt6ct"
    cp "$HYPR_SRC/qt6ct/qt6ct.conf" "$CONFIG_HOME/qt6ct/qt6ct.conf"
    ok "$CONFIG_HOME/qt6ct/qt6ct.conf (semilla inicial)"
elif [ -f "$CONFIG_HOME/qt6ct/qt6ct.conf" ] && grep -q 'Adwaita Sans' "$CONFIG_HOME/qt6ct/qt6ct.conf"; then
    sed -i 's/Adwaita Sans/Inter/g' "$CONFIG_HOME/qt6ct/qt6ct.conf"
    ok "$CONFIG_HOME/qt6ct/qt6ct.conf (fuente migrada a Inter)"
fi

mkdir -p "$CONFIG_HOME/hypr/wallpapers"
if [ -f "$HYPR_SRC/wallpapers/default.png" ]; then
    link_file "$HYPR_SRC/wallpapers/default.png" "$CONFIG_HOME/hypr/wallpapers/default.png"
fi
ok "Directorio de wallpapers: $CONFIG_HOME/hypr/wallpapers"

# Esquema GTK3/GTK4 (claro/oscuro segun tema), fuente Inter y cursor Bibata-Modern-Classic para apps en Hyprland.
set_gtk_setting() {
    local file="$1" key="$2" value="$3"
    if grep -qE "^[[:space:]]*${key}[[:space:]]*=" "$file"; then
        sed -i -E "s|^[[:space:]]*${key}[[:space:]]*=.*|${key} = ${value}|" "$file"
    else
        grep -q '^\[Settings\]' "$file" || sed -i '1i [Settings]' "$file"
        sed -i "/^\[Settings\]/a ${key} = ${value}" "$file"
    fi
}

for gtk_ver in gtk-3.0 gtk-4.0; do
    mkdir -p "$CONFIG_HOME/$gtk_ver"
    settings="$CONFIG_HOME/$gtk_ver/settings.ini"
    [ -f "$settings" ] || printf '[Settings]\n' >"$settings"
    set_gtk_setting "$settings" gtk-theme-name Adwaita
    set_gtk_setting "$settings" gtk-font-name "Inter 11"
    set_gtk_setting "$settings" gtk-cursor-theme-name Bibata-Modern-Classic
    set_gtk_setting "$settings" gtk-cursor-theme-size 24
done

# Aplicar esquema claro/oscuro, acento y paleta Qt segun el tema activo.
if [ -x "$CONFIG_HOME/hypr/scripts/theme-switch.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/theme-switch.sh" sync-apps >/dev/null 2>&1 || true
fi
if [ -x "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" apply >/dev/null 2>&1 || true
fi

# Refrescar caché de fontconfig tras desplegar las reglas del perfil
command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true

# Nerd Fonts (solo glifos/iconos): los menús usan "Symbols Nerd Font".
NERD_FONT_DIR="$HOME/.local/share/fonts"
if fc-list : family 2>/dev/null | grep -qi "Symbols Nerd Font"; then
    ok "Symbols Nerd Font ya está instalada."
else
    echo "==> Instalando Symbols Nerd Font..."
    NERD_TMP="$(mktemp -d)"
    if curl -fsSL -o "$NERD_TMP/symbols.zip" \
            https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.zip \
        && unzip -oq "$NERD_TMP/symbols.zip" -d "$NERD_TMP"; then
        mkdir -p "$NERD_FONT_DIR"
        cp -f "$NERD_TMP"/SymbolsNerdFont*.ttf "$NERD_FONT_DIR"/
        fc-cache -f "$NERD_FONT_DIR" >/dev/null 2>&1 || true
        ok "Symbols Nerd Font instalada en $NERD_FONT_DIR"
    else
        warn "No se pudo descargar Symbols Nerd Font; algunos iconos se verán como cuadros."
    fi
    rm -rf "$NERD_TMP"
fi

# ------------------------------------------------------------------------------
# 6. Agente polkit de usuario y servicios systemd
# ------------------------------------------------------------------------------
if [ -f /usr/lib/systemd/user/hyprpolkitagent.service ]; then
    ok "hyprpolkitagent disponible (se inicia desde autostart.lua en Hyprland)."
else
    warn "No se encontró la unidad hyprpolkitagent.service; el agente podría no iniciarse."
fi

for unit in waybar.service swaync.service hypridle.service hyprsunset.service; do
    if systemctl --user is-enabled "$unit" 2>/dev/null | grep -qv "masked"; then
        systemctl --user disable --now "$unit" 2>/dev/null || true
        systemctl --user mask "$unit" 2>/dev/null || true
    fi
    systemctl --user reset-failed "$unit" 2>/dev/null || true
done

# ------------------------------------------------------------------------------
# 7. Resultado y próximos pasos
# ------------------------------------------------------------------------------
echo
echo "================================================================="
echo "✔ Escritorio Hyprland + Quickshell instalado (GNOME disponible como fallback en GDM)."
echo "================================================================="
cat <<EOF

Próximos pasos:
  1. Cerrá sesión y elegí la sesión "Hyprland" en GDM.
  2. Para volver a GNOME, elegí "GNOME" (o "GNOME on Xorg") en GDM.
  3. Verificá el estado con: devctl doctor
  4. Wallpaper opcional: colocá una imagen en
     $CONFIG_HOME/hypr/wallpapers/default.png
     y recargá con $CONFIG_HOME/hypr/scripts/wallpaper.sh
  5. Overrides locales por equipo: editá $LOCAL_LUA
     (o aplicá perfil base con 'devctl profile desktop' / 'devctl profile laptop')

Atajos y gestos principales:
  Super                abrir/cerrar lanzador     Super+A       overview (Quickshell)
  Super+Return         terminal (kitty)           Super+L       bloquear (hyprlock)
  Super+Shift+Return   terminal con tmux         Super+Q       cerrar ventana
  Alt+Tab              cambiar de ventana        Super+N       notificaciones (Quickshell)
  Super+Shift+S        scratchpad (terminal)     Super+F1      cheatsheet de atajos
  Super+Shift+V        historial portapapeles    Print         captura + swappy
  3 dedos horizontal   cambiar workspace         3 dedos arriba/abajo lanzador / overview

EOF
