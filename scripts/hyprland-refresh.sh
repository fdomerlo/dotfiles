#!/usr/bin/env bash
# ==============================================================================
# Refresca la configuración de Hyprland desde el repo, sin instalar paquetes.
#
# Re-enlaza los mismos destinos que scripts/hyprland.sh en ~/.config, elimina
# symlinks rotos que apunten al repo y, si hay una sesión Hyprland activa,
# recarga Hyprland, el escritorio Waybar/SwayNC e hypridle.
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

# shellcheck source=scripts/lib/yazi.sh
source "$REPO_DIR/scripts/lib/yazi.sh"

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
echo "==> Refrescando configuración de Hyprland"
echo "================================================================="

# El tema activo es estado runtime (gitignored); asegurar que sea un tema completo.
THEMES_DIR="$HYPR_SRC/themes"
ACTIVE_THEME_LINK="$THEMES_DIR/active"
if [ ! -r "$ACTIVE_THEME_LINK/theme.env" ] || [ ! -r "$ACTIVE_THEME_LINK/theme.lua" ]; then
    if [ -r "$THEMES_DIR/hud/theme.env" ] && [ -r "$THEMES_DIR/hud/theme.lua" ]; then
        ln -sfn hud "$ACTIVE_THEME_LINK"
        warn "Tema activo ausente o incompleto; se configuró hud por defecto."
    elif [ -r "$THEMES_DIR/qs-dark/theme.env" ] && [ -r "$THEMES_DIR/qs-dark/theme.lua" ]; then
        ln -sfn qs-dark "$ACTIVE_THEME_LINK"
        warn "Tema activo ausente o incompleto; se configuró qs-dark por defecto."
    fi
fi

link_file() {
    local src="$1" dest="$2"
    local src_real dest_real

    [ -e "$src" ] || [ -L "$src" ] || { warn "falta en el repo: ${src#"$REPO_DIR"/}"; return 0; }

    mkdir -p "$(dirname "$dest")"
    if [ -L "$dest" ]; then
        local cur_raw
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
HYPRLOCK_CUR="$(readlink -f -- "$HYPRLOCK_DEST" 2>/dev/null || true)"
if [ -L "$HYPRLOCK_DEST" ] && [[ "$HYPRLOCK_CUR" == "$HYPR_SRC/lockscreens/"*.conf ]] && [ -e "$HYPRLOCK_CUR" ]; then
    ok "$HYPRLOCK_DEST (preset $(basename "$HYPRLOCK_CUR" .conf) preservado)"
else
    link_file "$HYPR_SRC/hyprlock.conf" "$HYPRLOCK_DEST"
fi
if [ -x "$HYPR_SRC/scripts/lockscreen-switch.sh" ]; then
    bash "$HYPR_SRC/scripts/lockscreen-switch.sh" sync-colors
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
# Limpiar artefactos legados del subsistema de escala tipográfica en runtime.
rm -f "$CONFIG_HOME/waybar/runtime-style.css" "$CONFIG_HOME/swaync/runtime-style.css"
if [ -f "$CONFIG_HOME/kitty/local.conf" ] && [ ! -L "$CONFIG_HOME/kitty/local.conf" ] \
    && grep -q '^# Override tipográfico local por estación' "$CONFIG_HOME/kitty/local.conf" 2>/dev/null; then
    rm -f "$CONFIG_HOME/kitty/local.conf"
fi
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

mkdir -p "$CONFIG_HOME/hypr/wallpapers"
if [ -f "$HYPR_SRC/wallpapers/default.png" ]; then
    link_file "$HYPR_SRC/wallpapers/default.png" "$CONFIG_HOME/hypr/wallpapers/default.png"
fi

# Eliminar symlinks rotos que apunten al repo (scripts/configs retirados,
# incluidos los antiguos *.conf de Hyprland 0.55 y quickshell/).
prune_stale_links() {
    local dir link
    if [ -L "$CONFIG_HOME/hypr/hyprland.conf" ] && [[ "$(readlink "$CONFIG_HOME/hypr/hyprland.conf")" == "$HYPR_SRC/"* ]]; then
        rm -f "$CONFIG_HOME/hypr/hyprland.conf"
        warn "eliminado symlink heredado de Hyprland 0.55: $CONFIG_HOME/hypr/hyprland.conf"
    fi
    for dir in "$CONFIG_HOME/hypr" "$CONFIG_HOME/hypr/conf" "$CONFIG_HOME/hypr/scripts" \
               "$CONFIG_HOME/waybar" "$CONFIG_HOME/rofi" "$CONFIG_HOME/fuzzel" \
               "$CONFIG_HOME/swappy" "$CONFIG_HOME/wofi" "$CONFIG_HOME/kitty" \
               "$CONFIG_HOME/mako" "$CONFIG_HOME/swaync" "$CONFIG_HOME/swayosd" \
               "$CONFIG_HOME/quickshell" "$CONFIG_HOME/xdg-desktop-portal-termfilechooser" \
               "$CONFIG_HOME/fontconfig/conf.d" "$CONFIG_HOME/xdg-desktop-portal"; do
        [ -d "$dir" ] || continue
        while IFS= read -r -d '' link; do
            local target
            target="$(readlink "$link" 2>/dev/null || true)"
            # Conservar symlinks cuyo primer salto existe en el repo (p.ej. waybar/* -> ../themes/active/* cuando un tema Quickshell está activo).
            if [ -n "$target" ] && [ -L "$target" ]; then
                continue
            fi
            rm -f "$link"
            warn "eliminado symlink roto: $link"
        done < <(find "$dir" -maxdepth 1 -type l -lname "$HYPR_SRC/*" -xtype l -print0 2>/dev/null)
    done
}
prune_stale_links

# Sincronizar apps TUI/GTK/Qt y fuentes del tema activo (incluso sin recargar Hyprland).
if [ -x "$CONFIG_HOME/hypr/scripts/theme-switch.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/theme-switch.sh" sync-apps >/dev/null 2>&1 || true
fi
if [ -x "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/session-gsettings.sh" apply >/dev/null 2>&1 || true
fi

if [ "$NO_RELOAD" = "1" ]; then
    echo "✔ Configuración sincronizada (sin recargar la sesión)."
    exit 0
fi

# Recargar solo si hay una sesión Hyprland activa.
if ! command -v hyprctl >/dev/null 2>&1 || ! hyprctl version >/dev/null 2>&1; then
    # En GNOME no hay Hyprland que recargar, pero el portal debe releer la
    # configuración si se migró portals.conf -> hyprland-portals.conf.
    if printf '%s' "${XDG_CURRENT_DESKTOP:-}" | grep -qi 'gnome' && command -v systemctl >/dev/null 2>&1; then
        systemctl --user restart xdg-desktop-portal.service 2>/dev/null \
            && ok "xdg-desktop-portal reiniciado para la sesión GNOME."
    fi
    echo "✔ Configuración sincronizada. Hyprland no está activo; se aplicará al iniciar sesión."
    exit 0
fi

echo "==> Recargando Hyprland..."
hyprctl reload >/dev/null 2>&1 || warn "hyprctl reload falló."

if [ -d /usr/share/icons/Bibata-Modern-Classic ] || [ -d "$HOME/.local/share/icons/Bibata-Modern-Classic" ]; then
    hyprctl setcursor Bibata-Modern-Classic 24 >/dev/null 2>&1 || true
    ok "Cursor aplicado: Bibata-Modern-Classic (24 px)."
fi

# Workspaces dinámicos: reiniciar el watcher para tomar cambios (p. ej.
# WS_PER_MONITOR) y re-aplicar de forma síncrona antes de reiniciar Waybar.
if [ -x "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" ]; then
    for wpid in $(pgrep -f "workspaces-init.sh.*--watch" 2>/dev/null || true); do
        pkill -P "$wpid" 2>/dev/null || true
        kill "$wpid" 2>/dev/null || true
    done
    "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" --once >/dev/null 2>&1 || true
    setsid "$CONFIG_HOME/hypr/scripts/workspaces-init.sh" --watch >/dev/null 2>&1 </dev/null &
    ok "workspaces-init re-aplicado y watcher activo (--watch)."
fi

# Enmascarar unidades systemd --user heredadas de Debian que compiten con autostart.lua.
# ADVERTENCIA (gvfs-metadata): gvfs-metadata.service NO se enmascara aquí todavía
# (mitigado con Enfoque 2 en scripts/clean-system.sh y scripts/verify.sh). Si
# persisten incidentes de temperatura/100% CPU, sumar gvfs-metadata.service aquí (Enfoque 1).
if command -v systemctl >/dev/null 2>&1; then
    for unit in waybar.service swaync.service hypridle.service hyprsunset.service; do
        if systemctl --user is-enabled "$unit" 2>/dev/null | grep -qv "masked"; then
            systemctl --user disable --now "$unit" 2>/dev/null || true
            systemctl --user mask "$unit" 2>/dev/null || true
        fi
        systemctl --user reset-failed "$unit" 2>/dev/null || true
    done
fi

# Orquestar el stack UI activo del tema actual (waybar | quickshell).
if [ -x "$CONFIG_HOME/hypr/scripts/ui-stack-sync.sh" ]; then
    "$CONFIG_HOME/hypr/scripts/ui-stack-sync.sh" --restart
    active_stack="$(bash "$CONFIG_HOME/hypr/scripts/ui-stack-sync.sh" --status 2>/dev/null | sed -n 's/.*stack=\([^ ]*\).*/\1/p' || true)"
    ok "Stack UI sincronizado (${active_stack:-activo})."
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
echo "  Nota: hyprlock, rofi y fuzzel toman los cambios en su próxima apertura."
