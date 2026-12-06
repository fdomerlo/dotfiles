#!/usr/bin/env bash
# ==============================================================================
# Refresca la configuración de Hyprland + Quickshell desde el repo, sin instalar paquetes.
#
# Re-enlaza los mismos destinos que scripts/hyprland.sh en ~/.config, elimina
# symlinks rotos que apunten al repo y, si hay una sesión Hyprland activa,
# recarga Hyprland, Quickshell e hypridle.
#
# Uso:
#   make refresh
#   bash scripts/hyprland-refresh.sh [--no-reload]
# ==============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HYPR_SRC="$REPO_DIR/hypr"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STAMP="$(date +%Y%m%d%H%M%S)"

NO_RELOAD=0
case "${1:-}" in
    --no-reload) NO_RELOAD=1 ;;
    "") ;;
    *) echo "Uso: $0 [--no-reload]" >&2; exit 2 ;;
esac

ok()  { echo "  ✔ $*"; }
warn(){ echo "  ⚠ $*"; }

# Si el perfil nunca se instaló acá, no crear configs sueltas en ~/.config.
if ! command -v hyprctl >/dev/null 2>&1 \
    && [ ! -e "$CONFIG_HOME/hypr/hyprland.lua" ] \
    && [ ! -e "$CONFIG_HOME/hypr/hyprland.conf" ]; then
    echo "Hyprland no está instalado en este equipo; nada que refrescar."
    exit 0
fi

echo "================================================================="
echo "==> Refrescando configuración de Hyprland + Quickshell"
echo "================================================================="

# El tema activo es estado runtime (gitignored); asegurar que exista.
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

link_file() {
    local src="$1" dest="$2"
    local src_real dest_real

    [ -e "$src" ] || { warn "falta en el repo: ${src#"$REPO_DIR"/}"; return 0; }

    mkdir -p "$(dirname "$dest")"
    src_real="$(readlink -f -- "$src" 2>/dev/null || true)"
    dest_real="$(readlink -f -- "$dest" 2>/dev/null || true)"
    if [ -L "$dest" ] && [ -n "$dest_real" ] && [ "$dest_real" = "$src_real" ]; then
        return 0
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        mv "$dest" "$dest.bak.$STAMP"
        warn "backup: $dest"
    fi
    ln -s "$src" "$dest"
    ok "$dest"
}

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

link_file "$HYPR_SRC/hypridle.conf" "$CONFIG_HOME/hypr/hypridle.conf"
HYPRLOCK_DEST="$CONFIG_HOME/hypr/hyprlock.conf"
if [ -L "$HYPRLOCK_DEST" ]; then
    HYPRLOCK_TARGET="$(readlink -- "$HYPRLOCK_DEST" 2>/dev/null || true)"
    if [[ "$HYPRLOCK_TARGET" == "$HYPR_SRC/lockscreens/"* ]]; then
        rm -f "$HYPRLOCK_DEST"
    fi
fi
link_file "$HYPR_SRC/hyprlock.conf" "$HYPRLOCK_DEST"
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
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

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

# Esquema GTK3/GTK4 (claro/oscuro segun tema), fuente Inter y cursor Bibata-Modern-Classic.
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

# Eliminar symlinks rotos que apunten al repo (scripts/configs retirados,
# incluidos los antiguos *.conf de Hyprland 0.55).
prune_stale_links() {
    local dir link
    if [ -L "$CONFIG_HOME/hypr/hyprland.conf" ] && [[ "$(readlink "$CONFIG_HOME/hypr/hyprland.conf")" == "$HYPR_SRC/"* ]]; then
        rm -f "$CONFIG_HOME/hypr/hyprland.conf"
        warn "eliminado symlink heredado de Hyprland 0.55: $CONFIG_HOME/hypr/hyprland.conf"
    fi
    for dir in "$CONFIG_HOME/hypr" "$CONFIG_HOME/hypr/conf" "$CONFIG_HOME/hypr/scripts" \
               "$CONFIG_HOME/waybar" "$CONFIG_HOME/rofi" "$CONFIG_HOME/fuzzel" "$CONFIG_HOME/foot" \
               "$CONFIG_HOME/swappy" "$CONFIG_HOME/wofi" "$CONFIG_HOME/kitty" \
               "$CONFIG_HOME/mako" "$CONFIG_HOME/swaync" "$CONFIG_HOME/swayosd" \
               "$CONFIG_HOME/quickshell" \
               "$CONFIG_HOME/fontconfig/conf.d" "$CONFIG_HOME/xdg-desktop-portal"; do
        [ -d "$dir" ] || continue
        while IFS= read -r -d '' link; do
            rm -f "$link"
            warn "eliminado symlink roto: $link"
        done < <(find "$dir" -maxdepth 1 -type l -lname "$HYPR_SRC/*" -xtype l -print0 2>/dev/null)
    done
}
prune_stale_links

if [ "$NO_RELOAD" = "1" ]; then
    echo "✔ Configuración sincronizada (sin recargar la sesión)."
    exit 0
fi

# Recargar solo si hay una sesión Hyprland activa.
if ! command -v hyprctl >/dev/null 2>&1 || ! hyprctl version >/dev/null 2>&1; then
    if printf '%s' "${XDG_CURRENT_DESKTOP:-}" | grep -qi 'gnome' && command -v systemctl >/dev/null 2>&1; then
        systemctl --user restart xdg-desktop-portal.service 2>/dev/null \
            && ok "xdg-desktop-portal reiniciado para la sesión GNOME."
    fi
    echo "✔ Configuración sincronizada. Hyprland no está activo; se aplicará al iniciar sesión."
    exit 0
fi

echo "==> Recargando Hyprland..."
hyprctl reload >/dev/null 2>&1 || warn "hyprctl reload falló."

if [ -x "$CONFIG_HOME/hypr/scripts/theme-switch.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/theme-switch.sh" sync-apps >/dev/null 2>&1 || true
fi
if [ -x "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" apply >/dev/null 2>&1 || true
fi
if [ -d /usr/share/icons/Bibata-Modern-Classic ] || [ -d "$HOME/.local/share/icons/Bibata-Modern-Classic" ]; then
    hyprctl setcursor Bibata-Modern-Classic 24 >/dev/null 2>&1 || true
    ok "Cursor aplicado: Bibata-Modern-Classic (24 px)."
fi

# Workspaces dinámicos: asegurar que el watcher esté activo y re-aplicar
# antes de reiniciar Quickshell para que los workspaces persistentes existan.
if [ -x "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" ]; then
    if ! pgrep -f "workspaces-init.sh.*--watch" >/dev/null 2>&1; then
        setsid "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" --watch >/dev/null 2>&1 </dev/null &
        ok "workspaces-init iniciado en segundo plano (--watch)."
    else
        "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" --once >/dev/null 2>&1 || true
        ok "workspaces-init re-aplicado."
    fi
fi

# Waybar retirado: la barra superior ahora corre integrada en Quickshell.
if pgrep -x waybar >/dev/null 2>&1; then
    pkill -x waybar 2>/dev/null || true
    ok "Waybar detenido (reemplazado por Quickshell Bar)."
fi

# SwayNC retirado: detener antes de reiniciar Quickshell para liberar org.freedesktop.Notifications.
if pgrep -x swaync >/dev/null 2>&1 || pgrep -f 'swaync-state\.sh' >/dev/null 2>&1; then
    pkill -f 'swaync-state\.sh' 2>/dev/null || true
    pkill -x swaync-client 2>/dev/null || true
    pkill -x swaync 2>/dev/null || true
    sleep 0.2
    ok "swaync detenido (reemplazado por Quickshell)."
fi

# Quickshell: shell residente (Notificaciones, OSD, lanzador, overview); reiniciar para releer QML/Theme.
if command -v qs >/dev/null 2>&1 && [ -x "$CONFIG_HOME/hypr/scripts/start-quickshell.sh" ]; then
    setsid "$CONFIG_HOME/hypr/scripts/start-quickshell.sh" --restart >/dev/null 2>&1 </dev/null &
    ok "Quickshell (re)iniciado."
fi

# SwayOSD retirado: el OSD ahora corre integrado en Quickshell.
if pgrep -x swayosd-server >/dev/null 2>&1; then
    pkill -x swayosd-server 2>/dev/null || true
    ok "swayosd-server detenido (reemplazado por Quickshell OSD)."
fi

# Evitar duplicados systemd --user de waybar / swaync / hypridle / hyprsunset heredados de Debian.
if command -v systemctl >/dev/null 2>&1; then
    for unit in waybar.service swaync.service hypridle.service hyprsunset.service; do
        if systemctl --user is-enabled "$unit" 2>/dev/null | grep -qv "masked"; then
            systemctl --user disable --now "$unit" 2>/dev/null || true
            systemctl --user mask "$unit" 2>/dev/null || true
        fi
        systemctl --user reset-failed "$unit" 2>/dev/null || true
    done
fi

# Detener hyprsunset neutro heredado si la luz nocturna no está activa.
if pgrep -x hyprsunset >/dev/null 2>&1 && [ ! -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr-nightlight.state" ]; then
    pkill -x hyprsunset 2>/dev/null || true
    ok "hyprsunset neutro detenido (se inicia bajo demanda)."
fi

# hypridle: reiniciar para releer hypridle.conf.
if pgrep -x hypridle >/dev/null 2>&1; then
    pkill -x hypridle 2>/dev/null || true
    sleep 0.2
    setsid hypridle >/dev/null 2>&1 </dev/null &
    ok "hypridle reiniciado."
fi

# Kitty: recargar kitty.conf en vivo si hay instancias abiertas.
if pgrep -x kitty >/dev/null 2>&1; then
    pkill -USR1 -x kitty 2>/dev/null || true
    ok "kitty recargado (kitty.conf)."
fi

# Mostrar errores de configuración si los hay.
config_errors="$(hyprctl configerrors 2>/dev/null || true)"
if [ -n "$config_errors" ] && ! printf '%s\n' "$config_errors" | grep -qiE '^no errors|config ok'; then
    warn "hyprctl configerrors: $config_errors"
fi

echo "✔ Configuración y sesión refrescadas."
echo "  Nota: hyprlock y fuzzel toman los cambios en su próxima apertura."
