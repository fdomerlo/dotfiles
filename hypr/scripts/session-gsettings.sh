#!/usr/bin/env bash
# ==============================================================================
# Aplica o restaura claves GSettings (dconf) y settings.ini GTK3/GTK4 para
# portales, Flatpak y apps GTK/libadwaita dentro de Hyprland, manteniendo GNOME
# Shell estándar (sin overrides ni extensiones) como fallback limpio al salir.
#
# Uso:
#   session-gsettings.sh apply   # esquema claro/oscuro, fuentes del tema, cursor Bibata y acento
#   session-gsettings.sh reset   # restaura los defaults estándar de GNOME
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

active_theme() {
    desktop_active_theme
}

# Acento de libadwaita por tema (desde theme.env).
accent_for_theme() {
    desktop_theme_prop "ACCENT_COLOR" "$1" "blue"
}

# Tipografía de interfaz declarada en theme.env escalada por la estación (~/.config/hypr/typography.json).
ui_font_for_theme() {
    local family base_pt pt
    family="$(desktop_theme_prop "FONT_UI" "$1" "Inter")"
    base_pt="$(desktop_theme_prop "FONT_UI_PT" "$1" "9.75")"
    pt="$(desktop_scaled_pt "$base_pt")"
    printf '%s %s' "$family" "$pt"
}

document_font_for_theme() {
    ui_font_for_theme "$1"
}

mono_font_for_theme() {
    local base_pt pt
    base_pt="$(desktop_theme_prop "FONT_UI_PT" "$1" "9.75")"
    pt="$(desktop_scaled_pt "$base_pt")"
    printf 'JetBrains Mono %s' "$pt"
}

# Esquema claro/oscuro por tema.
scheme_for_theme() {
    if [ "$(desktop_theme_polarity "$1")" = "light" ]; then
        printf 'prefer-light'
    else
        printf 'prefer-dark'
    fi
}

config_home() {
    printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

# Escribe una clave en un .ini estilo GTK solo si cambia (idempotente).
set_ini_setting() {
    local file="$1" key="$2" value="$3"
    if grep -qE "^[[:space:]]*${key}[[:space:]]*=" "$file"; then
        grep -qE "^[[:space:]]*${key}[[:space:]]*=[[:space:]]*${value}[[:space:]]*$" "$file" \
            || sed -i -E "s|^[[:space:]]*${key}[[:space:]]*=.*|${key} = ${value}|" "$file"
    else
        grep -q '^\[Settings\]' "$file" || sed -i '1i [Settings]' "$file"
        sed -i "/^\[Settings\]/a ${key} = ${value}" "$file"
    fi
}

resolve_font() {
    local requested="$1" fc_families="$2" fallback="${3:-}"
    local family="${requested% *}"
    if grep -iqE "(^|,)${family}(,|$)" <<<"$fc_families"; then
        printf '%s' "$requested"
    elif [ -n "$fallback" ]; then
        local fb_family="${fallback% *}"
        if grep -iqE "(^|,)${fb_family}(,|$)" <<<"$fc_families"; then
            printf '%s' "$fallback"
        fi
    fi
}

# GTK3/GTK4: sincroniza esquema claro/oscuro, fuente del tema activo y cursor.
apply_gtk_settings() {
    local theme="$1" ui_font="$2"
    local scheme prefer_dark ver dir settings
    scheme="$(scheme_for_theme "$theme")"
    prefer_dark=1
    [ "$scheme" = "prefer-light" ] && prefer_dark=0

    for ver in gtk-3.0 gtk-4.0; do
        dir="$(config_home)/$ver"
        settings="$dir/settings.ini"
        mkdir -p "$dir"
        [ -f "$settings" ] || printf '[Settings]\n' >"$settings"
        set_ini_setting "$settings" gtk-application-prefer-dark-theme "$prefer_dark"
        set_ini_setting "$settings" gtk-theme-name Adwaita
        [ -n "$ui_font" ] && set_ini_setting "$settings" gtk-font-name "$ui_font"
        set_ini_setting "$settings" gtk-cursor-theme-name Bibata-Modern-Classic
        set_ini_setting "$settings" gtk-cursor-theme-size 24
    done
}

set_if_changed() {
    local schema="$1" key="$2" expected="$3" value="$4"
    local current
    current="$(gsettings get "$schema" "$key" 2>/dev/null || true)"
    if [ "$current" != "$expected" ]; then
        gsettings set "$schema" "$key" "$value" 2>/dev/null || true
    fi
}

apply_hyprland() {
    local fc_families theme scheme req_ui req_doc req_mono ui_font doc_font mono_font
    fc_families="$(fc-list : family 2>/dev/null || true)"
    theme="$(active_theme)"
    scheme="$(scheme_for_theme "$theme")"

    req_ui="$(ui_font_for_theme "$theme")"
    req_doc="$(document_font_for_theme "$theme")"
    req_mono="$(mono_font_for_theme "$theme")"

    ui_font="$(resolve_font "$req_ui" "$fc_families" "Inter ${req_ui##* }")"
    doc_font="$(resolve_font "$req_doc" "$fc_families" "Inter ${req_doc##* }")"
    mono_font="$(resolve_font "$req_mono" "$fc_families")"

    apply_gtk_settings "$theme" "$ui_font"

    command -v gsettings >/dev/null 2>&1 || return 0

    set_if_changed org.gnome.desktop.interface color-scheme "'$scheme'" "$scheme"
    set_if_changed org.gnome.desktop.interface gtk-theme "'Adwaita'" "Adwaita"

    local accent
    accent="$(accent_for_theme "$theme")"
    set_if_changed org.gnome.desktop.interface accent-color "'$accent'" "$accent"

    [ -n "$ui_font" ] && set_if_changed org.gnome.desktop.interface font-name "'$ui_font'" "$ui_font"
    [ -n "$doc_font" ] && set_if_changed org.gnome.desktop.interface document-font-name "'$doc_font'" "$doc_font"
    [ -n "$mono_font" ] && set_if_changed org.gnome.desktop.interface monospace-font-name "'$mono_font'" "$mono_font"

    if [ -d /usr/share/icons/Bibata-Modern-Classic ] || [ -d "$HOME/.local/share/icons/Bibata-Modern-Classic" ]; then
        set_if_changed org.gnome.desktop.interface cursor-theme "'Bibata-Modern-Classic'" "Bibata-Modern-Classic"
        set_if_changed org.gnome.desktop.interface cursor-size "24" "24"
    fi

    # Bluetooth vive únicamente en la barra del sistema: evitar blueman-tray duplicado.
    if gsettings list-schemas 2>/dev/null | grep -qx 'org.blueman.general'; then
        set_if_changed org.blueman.general plugin-list "['!StatusIcon', '!ShowConnected']" "['!StatusIcon', '!ShowConnected']"
    fi
    pkill -x blueman-tray 2>/dev/null || true
    if ! pgrep -x blueman-manager >/dev/null 2>&1; then
        systemctl --user stop blueman-applet.service >/dev/null 2>&1 || true
    fi
}

reset_gnome() {
    local key ver dst target
    if command -v gsettings >/dev/null 2>&1; then
        for key in font-name document-font-name monospace-font-name cursor-theme cursor-size color-scheme gtk-theme accent-color; do
            gsettings reset org.gnome.desktop.interface "$key" 2>/dev/null || true
        done
        if gsettings list-schemas 2>/dev/null | grep -qx 'org.blueman.general'; then
            gsettings reset org.blueman.general plugin-list 2>/dev/null || true
        fi
    fi
    # Quitar overrides gtk.css del repo para dejar GNOME estándar 100% limpio.
    for ver in gtk-3.0 gtk-4.0; do
        dst="$(config_home)/$ver/gtk.css"
        if [ -L "$dst" ]; then
            target="$(readlink "$dst" 2>/dev/null || true)"
            case "$target" in
                "$HYPR_DIR/themes/"*) rm -f "$dst" ;;
            esac
        fi
    done
}

case "${1:-apply}" in
    apply) apply_hyprland ;;
    reset) reset_gnome ;;
    *)
        echo "Uso: $0 {apply|reset}" >&2
        exit 2
        ;;
esac
