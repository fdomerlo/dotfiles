#!/usr/bin/env bash
# scripts/hyprland.sh - Escritorio principal Hyprland para Debian Testing (GNOME como fallback).
#
# Instala el stack Hyprland desde Debian Testing main (Hyprland 0.57+ Lua +
# Waybar + Rofi 2.0 + Fuzzel + SwayNC + SwayOSD + Quickshell)
# y despliega la configuración del repo en ~/.config con symlinks idempotentes.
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
# shellcheck source=scripts/lib/yazi.sh
source "$REPO_DIR/scripts/lib/yazi.sh"

die() { echo -e "\n\033[31m✘ $*\033[0m" >&2; exit 1; }
ok()  { echo -e "  \033[32m✔\033[0m $*"; }
warn(){ echo -e "  \033[33m⚠\033[0m $*"; }

echo "================================================================="
echo "==> Escritorio Hyprland (Debian Testing rolling)"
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

echo "==> Verificando disponibilidad del stack Hyprland en Testing main..."
for pkg in "${HYPR_CORE_PKGS[@]}"; do
    cand="$(LC_ALL=C apt-cache policy "$pkg" 2>/dev/null | awk '/^[[:space:]]*Candidate:/ { print $2; exit }')"
    if [ -z "$cand" ] || [ "$cand" = "(none)" ]; then
        die "El paquete '$pkg' no tiene candidato en Testing. Revisá los repositorios con 'devctl doctor'."
    fi
done
ok "Stack Hyprland disponible en Testing main."

# ------------------------------------------------------------------------------
# 3. Instalación
# ------------------------------------------------------------------------------
echo "==> Instalando Hyprland y utilidades del escritorio (Testing main)..."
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
    [ -e "$src" ] || [ -L "$src" ] || die "Falta el archivo de configuración en el repo: $src"

    mkdir -p "$(dirname "$dest")"
    if [ -L "$dest" ]; then
        local cur_raw src_real dest_real
        cur_raw="$(readlink -- "$dest" 2>/dev/null || true)"
        if [ "$cur_raw" = "$src" ]; then
            return 0
        fi
        src_real="$(readlink -f -- "$src" 2>/dev/null || true)"
        dest_real="$(readlink -f -- "$dest" 2>/dev/null || true)"
        if [ -n "$dest_real" ] && [ "$dest_real" = "$src_real" ]; then
            return 0
        fi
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
if [ ! -r "$ACTIVE_THEME_LINK/theme.env" ] || [ ! -r "$ACTIVE_THEME_LINK/theme.lua" ]; then
    if [ -r "$THEMES_DIR/hud/theme.env" ] && [ -r "$THEMES_DIR/hud/theme.lua" ]; then
        ln -sfn hud "$ACTIVE_THEME_LINK"
        warn "Tema activo ausente o incompleto; se configuró hud por defecto."
    elif [ -r "$THEMES_DIR/notch-dark/theme.env" ] && [ -r "$THEMES_DIR/notch-dark/theme.lua" ]; then
        ln -sfn notch-dark "$ACTIVE_THEME_LINK"
        warn "Tema activo ausente o incompleto; se configuró notch-dark por defecto."
    fi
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

if [ -x "$HYPR_SRC/scripts/smart-gaps-sync.sh" ]; then
    bash "$HYPR_SRC/scripts/smart-gaps-sync.sh" --no-reload sync
    ok "$CONFIG_HOME/hypr/conf/smart-gaps.lua"
fi

link_file "$HYPR_SRC/hypridle.conf" "$CONFIG_HOME/hypr/hypridle.conf"
HYPRLOCK_DEST="$CONFIG_HOME/hypr/hyprlock.conf"
if [ -x "$HYPR_SRC/scripts/lockscreen-switch.sh" ]; then
    bash "$HYPR_SRC/scripts/lockscreen-switch.sh" sync-theme
    ok "$HYPRLOCK_DEST (asignado al tema activo)"
else
    link_file "$HYPR_SRC/hyprlock.conf" "$HYPRLOCK_DEST"
fi
for f in "$HYPR_SRC"/scripts/*.sh "$HYPR_SRC"/scripts/*.py; do
    [ -e "$f" ] || continue
    link_file "$f" "$CONFIG_HOME/hypr/scripts/$(basename "$f")"
done
link_file "$HYPR_SRC/scripts/t3-waybar" "$HOME/.local/bin/t3-waybar"
link_file "$HYPR_SRC/scripts/t3-quick-menu" "$HOME/.local/bin/t3-quick-menu"
for f in "$HYPR_SRC"/waybar/*; do
    [ "$(basename "$f")" = "local.jsonc" ] && continue
    link_file "$f" "$CONFIG_HOME/waybar/$(basename "$f")"
done

WAYBAR_LOCAL="$CONFIG_HOME/waybar/local.jsonc"
if [ ! -e "$WAYBAR_LOCAL" ] && [ ! -L "$WAYBAR_LOCAL" ]; then
    mkdir -p "$(dirname "$WAYBAR_LOCAL")"
    printf '{}\n' >"$WAYBAR_LOCAL"
    ok "$WAYBAR_LOCAL (override local vacío)"
fi

for f in "$HYPR_SRC"/rofi/*; do
    link_file "$f" "$CONFIG_HOME/rofi/$(basename "$f")"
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
for f in "$HYPR_SRC"/swaync/*; do
    link_file "$f" "$CONFIG_HOME/swaync/$(basename "$f")"
done
for f in "$HYPR_SRC"/swayosd/*; do
    link_file "$f" "$CONFIG_HOME/swayosd/$(basename "$f")"
done
for f in "$HYPR_SRC"/quickshell/*.qml "$HYPR_SRC"/quickshell/qmldir; do
    [ -e "$f" ] || continue
    link_file "$f" "$CONFIG_HOME/quickshell/$(basename "$f")"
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
yazi_link_configs "$REPO_DIR" "$CONFIG_HOME" link_file
if ! yazi_sync_plugins; then
    warn "No se pudieron sincronizar los plugins de Yazi (ejecutá 'ya pkg install')."
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi
if command -v xdg-mime >/dev/null 2>&1 && [ -f "$HOME/.local/share/applications/yazi.desktop" ]; then
    xdg-mime default yazi.desktop inode/directory x-directory/normal 2>/dev/null || true
fi

mkdir -p "$CONFIG_HOME/hypr/wallpapers"
if [ -f "$HYPR_SRC/wallpapers/default.png" ]; then
    link_file "$HYPR_SRC/wallpapers/default.png" "$CONFIG_HOME/hypr/wallpapers/default.png"
fi
ok "Directorio de wallpapers: $CONFIG_HOME/hypr/wallpapers"

# Aplicar esquema claro/oscuro, acento y tipografía GTK/libadwaita/Qt según el tema activo.
if [ -x "$CONFIG_HOME/hypr/scripts/theme-switch.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/theme-switch.sh" sync-apps >/dev/null 2>&1 || true
fi
if [ -x "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" apply >/dev/null 2>&1 || true
fi

# Refrescar caché de fontconfig tras desplegar las reglas del perfil
command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true

# Nerd Fonts (solo glifos/iconos): style.css de Waybar, Rofi y menús usan
# "Symbols Nerd Font" para sus iconos. Debian no empaqueta Nerd Fonts, así que
# se descarga el paquete oficial de símbolos si no está instalado (no es fuente de texto).
NERD_FONT_DIR="$HOME/.local/share/fonts"
if fc-list : family 2>/dev/null | grep -qi "Symbols Nerd Font"; then
    ok "Symbols Nerd Font ya está instalada."
else
    echo "==> Instalando Symbols Nerd Font (glifos de Waybar/Rofi)..."
    NERD_TMP="$(mktemp -d)"
    if curl -fsSL -o "$NERD_TMP/symbols.zip" \
            https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.zip \
        && unzip -oq "$NERD_TMP/symbols.zip" -d "$NERD_TMP"; then
        mkdir -p "$NERD_FONT_DIR"
        cp -f "$NERD_TMP"/SymbolsNerdFont*.ttf "$NERD_FONT_DIR"/
        fc-cache -f "$NERD_FONT_DIR" >/dev/null 2>&1 || true
        ok "Symbols Nerd Font instalada en $NERD_FONT_DIR"
    else
        warn "No se pudo descargar Symbols Nerd Font; los iconos de Waybar se verán como cuadros."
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

# El paquete Debian habilita waybar.service, swaync.service, hypridle.service e hyprsunset.service
# con graphical-session.target; se enmascaran para iniciarlos solo desde autostart.lua.
# ADVERTENCIA (gvfs-metadata): gvfs-metadata.service NO se enmascara aquí todavía;
# se mitiga mediante purga en scripts/clean-system.sh y chequeo en scripts/verify.sh
# (Enfoque 2). Si el bucle de 100% CPU/temperatura vuelve a ocurrir, agregar
# gvfs-metadata.service a esta lista para enmascararlo (Enfoque 1).
for unit in waybar.service swaync.service hypridle.service hyprsunset.service; do
    if systemctl --user is-enabled "$unit" 2>/dev/null | grep -qv "masked"; then
        systemctl --user disable --now "$unit" 2>/dev/null || true
        systemctl --user mask "$unit" 2>/dev/null || true
    fi
    systemctl --user reset-failed "$unit" 2>/dev/null || true
done

# ------------------------------------------------------------------------------
# 6b. Display manager liviano (greetd + tuigreet) si no hay otro DM presente
# ------------------------------------------------------------------------------
EXISTING_DM=""
for dm in gdm3.service gdm.service sddm.service lightdm.service ly.service greetd.service; do
    if systemctl is-enabled --quiet "$dm" 2>/dev/null; then
        EXISTING_DM="$dm"
        break
    fi
done

if [ -z "$EXISTING_DM" ]; then
    for pkg_dm in gdm3 sddm lightdm ly; do
        if dpkg -s "$pkg_dm" >/dev/null 2>&1; then
            EXISTING_DM="${pkg_dm}.service"
            break
        fi
    done
fi

if [ -n "$EXISTING_DM" ] && [ "$EXISTING_DM" != "greetd.service" ]; then
    ok "Display manager existente detectado ($EXISTING_DM); se conserva sin instalar greetd."
else
    echo "==> Configurando display manager liviano (greetd + tuigreet + keyring PAM)..."
    sudo apt-get install -y greetd tuigreet libpam-gnome-keyring

    GREETD_USER=""
    if id _greetd >/dev/null 2>&1; then
        GREETD_USER="_greetd"
    elif id greeter >/dev/null 2>&1; then
        GREETD_USER="greeter"
    fi

    if [ -z "$GREETD_USER" ]; then
        warn "No existe usuario sin privilegios para greetd (_greetd/greeter); se omite la configuración de /etc/greetd/config.toml."
    else
        HYPR_CMD="/usr/bin/start-hyprland"
        if [ ! -x "$HYPR_CMD" ] && [ -x /usr/bin/Hyprland ]; then
            HYPR_CMD="/usr/bin/Hyprland"
        fi

        GREETD_TEMPLATE="$HYPR_SRC/greetd/config.toml"
        GREETD_CONF="/etc/greetd/config.toml"
        if [ -r "$GREETD_TEMPLATE" ]; then
            GREETD_CONTENT="$(sed -E -e "s|^user = \".*\"|user = \"${GREETD_USER}\"|" -e "s|/usr/bin/start-hyprland|${HYPR_CMD}|g" "$GREETD_TEMPLATE")"
        else
            GREETD_CONTENT="$(cat <<EOF
# Generado por ~/.dotfiles/scripts/hyprland.sh
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --remember-user-session --asterisks --width 64 --window-padding 2 --greeting 'Debian Testing - Workstation' --greet-align center --power-shutdown 'systemctl poweroff' --power-reboot 'systemctl reboot' --sessions /usr/share/wayland-sessions --cmd ${HYPR_CMD} --theme 'border=cyan;title=cyan;time=cyan;greet=cyan;prompt=cyan;input=white;text=white;action=gray;button=cyan;container=black'"
user = "${GREETD_USER}"
EOF
)"
        fi
        if [ ! -f "$GREETD_CONF" ] || [ "$(sudo cat "$GREETD_CONF" 2>/dev/null || true)" != "$GREETD_CONTENT" ]; then
            if [ -f "$GREETD_CONF" ] && ! sudo grep -qE "Generado por ~/.dotfiles/scripts/hyprland.sh|Plantilla de configuración de greetd" "$GREETD_CONF" 2>/dev/null; then
                sudo cp -a "$GREETD_CONF" "${GREETD_CONF}.bak.$(date +%Y%m%d%H%M%S)"
            fi
            sudo mkdir -p /etc/greetd
            printf '%s\n' "$GREETD_CONTENT" | sudo tee "$GREETD_CONF" >/dev/null
            ok "$GREETD_CONF configurado desde hypr/greetd/config.toml (user=${GREETD_USER}, cmd=${HYPR_CMD})."
        else
            ok "$GREETD_CONF ya está actualizado."
        fi

        # Desbloqueo automático de gnome-keyring al iniciar sesión desde greetd.
        GREETD_PAM="/etc/pam.d/greetd"
        if [ -f "$GREETD_PAM" ] && ! sudo grep -q "pam_gnome_keyring.so" "$GREETD_PAM" 2>/dev/null; then
            sudo cp -a "$GREETD_PAM" "${GREETD_PAM}.bak.$(date +%Y%m%d%H%M%S)"
            if sudo grep -qE '^@include common-auth' "$GREETD_PAM"; then
                sudo sed -i '/^@include common-auth/a auth       optional     pam_gnome_keyring.so' "$GREETD_PAM"
            else
                echo 'auth       optional     pam_gnome_keyring.so' | sudo tee -a "$GREETD_PAM" >/dev/null
            fi
            if sudo grep -qE '^@include common-session' "$GREETD_PAM"; then
                sudo sed -i '/^@include common-session/a session    optional     pam_gnome_keyring.so auto_start' "$GREETD_PAM"
            else
                echo 'session    optional     pam_gnome_keyring.so auto_start' | sudo tee -a "$GREETD_PAM" >/dev/null
            fi
            ok "$GREETD_PAM configurado con pam_gnome_keyring."
        fi

        sudo systemctl enable greetd.service >/dev/null 2>&1 || warn "No se pudo habilitar greetd.service."
        sudo systemctl set-default graphical.target >/dev/null 2>&1 || true
        EXISTING_DM="greetd.service"
    fi
fi

# ------------------------------------------------------------------------------
# 7. Resultado y próximos pasos
# ------------------------------------------------------------------------------
echo
echo "================================================================="
echo "✔ Escritorio Hyprland instalado y configurado (DM: ${EXISTING_DM:-desconocido})."
echo "================================================================="
cat <<EOF

Próximos pasos:
  1. Reiniciá (o cerrá sesión) y elegí "Hyprland" en el display manager (${EXISTING_DM:-greetd}).
  2. Si necesitás una sesión gráfica de recuperación (GNOME + gdm3), ejecutá: make gnome-fallback
  3. Verificá el estado con: devctl doctor
  4. Wallpaper opcional: colocá una imagen en
     $CONFIG_HOME/hypr/wallpapers/default.png
     y recargá con $CONFIG_HOME/hypr/scripts/wallpaper.sh
  5. Overrides locales por equipo: editá $LOCAL_LUA
     ('devctl refresh' la crea vacía si no existe).

Atajos y gestos principales:
  Super                abrir/cerrar lanzador     Super+I       Dashboard / Centro Unificado
  Super+A              ventanas y workspaces     Super+Y       yazi (Super+Shift+F nautilus)
  Super+Return         terminal (kitty)          Super+L       bloquear (hyprlock)
  Super+Shift+Return   terminal con tmux         Super+Q       cerrar ventana
  Alt+Tab              cambiar de ventana        Super+N       notificaciones (QS / SwayNC)
  Super+Shift+T        apariencia / temas (qs-*) Super+F1      cheatsheet de atajos
  Super+V              historial portapapeles    Print         captura + swappy
  3 dedos horizontal   cambiar workspace         3 dedos arriba/abajo lanzador / ventanas

EOF
