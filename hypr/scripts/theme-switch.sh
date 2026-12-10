#!/usr/bin/env bash
# ==============================================================================
# Intercambiador de temas de Hyprland (Waybar/Rofi y Quickshell).
#
# Los archivos con variantes visuales viven en hypr/themes/<tema>/ y los paths
# clásicos (hypr/conf/theme.lua, hypr/waybar/style.css, hypr/rofi/theme.rasi,
# etc.) son symlinks a hypr/themes/active/<archivo>. Cambiar de tema solo mueve
# el symlink "active" y sincroniza apps TUI/GTK/Qt, sin tocar archivos versionados.
#
# Uso:
#   theme-switch.sh                 # muestra el tema activo
#   theme-switch.sh list            # lista los temas disponibles
#   theme-switch.sh list-meta       # lista id|stack|polarity|label|qs_theme
#   theme-switch.sh menu            # selector con fuzzel
#   theme-switch.sh toggle          # alterna al siguiente tema dentro del stack activo
#   theme-switch.sh toggle-polarity # alterna claro/oscuro en la familia activa
#   theme-switch.sh dark|light      # aplica modo oscuro/claro en la familia activa
#   theme-switch.sh sync-apps       # sincroniza btop, yazi, tmux, mc, kitty, GTK y Qt5/Qt6
#   theme-switch.sh <tema>          # aplica un tema
#   theme-switch.sh --no-reload <tema>
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
HYPR_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_DIR="$(cd "$HYPR_DIR/.." && pwd)"
THEMES_DIR="$HYPR_DIR/themes"
ACTIVE_LINK="$THEMES_DIR/active"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

polarity_for_theme() {
    desktop_theme_polarity "$1"
}

family_for_theme() {
    desktop_theme_family "$1"
}

sync_btop_theme() {
    local theme="$1" mode="$2" fam
    fam="$(family_for_theme "$theme")"
    local btop_themes="${XDG_CONFIG_HOME:-$HOME/.config}/btop/themes"
    local src="$REPO_DIR/shell/btop/themes/neutral.theme"
    if [ -f "$REPO_DIR/shell/btop/themes/${theme}.theme" ]; then
        src="$REPO_DIR/shell/btop/themes/${theme}.theme"
    elif [ -f "$REPO_DIR/shell/btop/themes/${fam}.theme" ]; then
        src="$REPO_DIR/shell/btop/themes/${fam}.theme"
    elif [ "$mode" = "light" ] && [ -f "$REPO_DIR/shell/btop/themes/neutral-light.theme" ]; then
        src="$REPO_DIR/shell/btop/themes/neutral-light.theme"
    fi
    [ -f "$src" ] || return 0
    mkdir -p "$btop_themes"
    ln -sfn "$src" "$btop_themes/neutral.theme"
    pkill -USR2 -x btop 2>/dev/null || true
}

sync_mc_theme() {
    local theme="$1" mode="$2" fam
    fam="$(family_for_theme "$theme")"
    local mc_skins="${XDG_DATA_HOME:-$HOME/.local/share}/mc/skins"
    local src="$REPO_DIR/shell/mc/skins/nord.ini"
    if [ -f "$REPO_DIR/shell/mc/skins/${theme}.ini" ]; then
        src="$REPO_DIR/shell/mc/skins/${theme}.ini"
    elif [ -f "$REPO_DIR/shell/mc/skins/${fam}.ini" ]; then
        src="$REPO_DIR/shell/mc/skins/${fam}.ini"
    elif [ "$mode" = "light" ] && [ -f "$REPO_DIR/shell/mc/skins/cyber-teal-light.ini" ]; then
        src="$REPO_DIR/shell/mc/skins/cyber-teal-light.ini"
    fi
    [ -f "$src" ] || return 0
    mkdir -p "$mc_skins"
    ln -sfn "$src" "$mc_skins/active.ini"
}

sync_tmux_theme() {
    local theme="$1" mode="$2" fam
    fam="$(family_for_theme "$theme")"
    local tmux_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/tmux"
    local src="$REPO_DIR/shell/tmux-theme-dark.conf"
    if [ -f "$REPO_DIR/shell/tmux-theme-${theme}.conf" ]; then
        src="$REPO_DIR/shell/tmux-theme-${theme}.conf"
    elif [ -f "$REPO_DIR/shell/tmux-theme-${fam}.conf" ]; then
        src="$REPO_DIR/shell/tmux-theme-${fam}.conf"
    elif [ "$mode" = "light" ] && [ -f "$REPO_DIR/shell/tmux-theme-light.conf" ]; then
        src="$REPO_DIR/shell/tmux-theme-light.conf"
    fi
    [ -f "$src" ] || return 0
    mkdir -p "$tmux_cfg"
    ln -sfn "$src" "$tmux_cfg/theme.conf"
    if command -v tmux >/dev/null 2>&1 && tmux list-sessions >/dev/null 2>&1; then
        tmux source-file "$tmux_cfg/theme.conf" 2>/dev/null || true
    fi
}

sync_yazi_theme() {
    local theme="$1" fam
    fam="$(family_for_theme "$theme")"
    local yazi_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/yazi"
    local src="$REPO_DIR/shell/yazi/theme.toml"
    mkdir -p "$yazi_cfg/flavors"
    if [ -d "$REPO_DIR/shell/yazi/flavors/${theme}.yazi" ]; then
        ln -sfn "$REPO_DIR/shell/yazi/flavors/${theme}.yazi" "$yazi_cfg/flavors/${theme}.yazi"
    elif [ -d "$REPO_DIR/shell/yazi/flavors/${fam}.yazi" ]; then
        ln -sfn "$REPO_DIR/shell/yazi/flavors/${fam}.yazi" "$yazi_cfg/flavors/${fam}.yazi"
    fi
    if [ -f "$REPO_DIR/shell/yazi/theme-${theme}.toml" ]; then
        src="$REPO_DIR/shell/yazi/theme-${theme}.toml"
    elif [ -f "$REPO_DIR/shell/yazi/theme-${fam}.toml" ]; then
        src="$REPO_DIR/shell/yazi/theme-${fam}.toml"
    fi
    [ -f "$src" ] || return 0
    ln -sfn "$src" "$yazi_cfg/theme.toml"
}

sync_kitty_local() {
    local theme="$1"
    local kitty_dir="${XDG_CONFIG_HOME:-$HOME/.config}/kitty"
    local kitty_theme="$THEMES_DIR/$theme/kitty/kitty.conf"
    local local_conf="$kitty_dir/local.conf"
    local base_sz="10.0" scale scaled_sz desired current

    if [ -r "$kitty_theme" ]; then
        base_sz="$(awk '/^[[:space:]]*font_size[[:space:]]+/ { print $2; exit }' "$kitty_theme" 2>/dev/null || true)"
    fi
    [ -n "$base_sz" ] || base_sz="10.0"
    scale="$(desktop_font_scale)"

    if LC_ALL=C awk -v s="$scale" 'BEGIN { exit !((s + 0) > 0.995 && (s + 0) < 1.005) }'; then
        desired="# Override tipográfico local por estación (escala base 1.00x del tema)"
    else
        scaled_sz="$(LC_ALL=C awk -v b="$base_sz" -v s="$scale" 'BEGIN {
            if (b !~ /^[0-9]+([.][0-9]+)?$/) b = 10.0
            v = int((b + 0) * (s + 0) * 2.0 + 0.5) / 2.0
            if (v < 7.0) v = 7.0
            printf "%.1f", v
        }')"
        desired="$(printf '# Override tipográfico local por estación (escala %sx)\nfont_size %s' "$scale" "$scaled_sz")"
    fi

    mkdir -p "$kitty_dir"
    if [ -r "$local_conf" ]; then
        current="$(cat "$local_conf" 2>/dev/null || true)"
        [ "$current" = "$desired" ] && return 0
    fi
    printf '%s\n' "$desired" >"$local_conf"
}

sync_gtk_css() {
    local theme="$1"
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    local src="$THEMES_DIR/$theme/gtk.css"
    local ver dst target

    for ver in gtk-3.0 gtk-4.0; do
        mkdir -p "$config_home/$ver"
        dst="$config_home/$ver/gtk.css"
        if [ -f "$src" ]; then
            ln -sfn "$src" "$dst"
        elif [ -L "$dst" ]; then
            target="$(readlink "$dst" 2>/dev/null || true)"
            case "$target" in
                "$THEMES_DIR/"*) rm -f "$dst" ;;
            esac
        fi
    done

    # Permitir que apps GTK en Flatpak lean gtk.css de forma idempotente.
    if [ -f "$src" ] && command -v flatpak >/dev/null 2>&1; then
        local overrides
        overrides="$(flatpak override --user --show 2>/dev/null || true)"
        if ! grep -q 'xdg-config/gtk-4.0' <<<"$overrides"; then
            flatpak override --user --filesystem=xdg-config/gtk-3.0:ro --filesystem=xdg-config/gtk-4.0:ro >/dev/null 2>&1 || true
        fi
    fi
}

qt_fonts_for_theme() {
    local theme="$1"
    local ui_family base_pt ui_pt
    ui_family="$(desktop_theme_prop "FONT_UI" "$theme" "Inter")"
    base_pt="$(desktop_theme_prop "FONT_UI_PT" "$theme" "9.75")"
    ui_pt="$(desktop_scaled_pt "$base_pt")"
    printf '%s\n%s\n' "$ui_family" "$ui_pt"
}

set_qt_conf_key() {
    local file="$1" section="$2" key="$3" value="$4"
    if grep -qE "^[[:space:]]*${key}=" "$file"; then
        grep -qxF "${key}=${value}" "$file" \
            || sed -i "s|^[[:space:]]*${key}=.*|${key}=${value}|" "$file"
    elif grep -qF "[$section]" "$file"; then
        sed -i "/^\[${section}\]/a ${key}=${value}" "$file"
    else
        printf '\n[%s]\n%s=%s\n' "$section" "$key" "$value" >>"$file"
    fi
}

sync_qt_tool_theme() {
    local tool="$1" theme="$2" mode="$3"
    local qt_dir="${XDG_CONFIG_HOME:-$HOME/.config}/$tool"
    local qt_conf="$qt_dir/${tool}.conf"
    local colors_dir="$qt_dir/colors"
    local active_colors="$colors_dir/active.conf"
    local src="" share_dir="/usr/share/$tool"

    if [ -f "$THEMES_DIR/$theme/qt6ct-colors.conf" ]; then
        src="$THEMES_DIR/$theme/qt6ct-colors.conf"
    elif [ "$mode" = "light" ] && [ -f "$share_dir/colors/airy.conf" ]; then
        src="$share_dir/colors/airy.conf"
    elif [ -f "$share_dir/colors/darker.conf" ]; then
        src="$share_dir/colors/darker.conf"
    fi

    [ -n "$src" ] || return 0
    mkdir -p "$colors_dir"
    ln -sfn "$src" "$active_colors"

    local ui_family ui_pt general_val fixed_val
    mapfile -t _qt_font < <(qt_fonts_for_theme "$theme")
    ui_family="${_qt_font[0]}"
    ui_pt="${_qt_font[1]}"
    general_val="\"${ui_family},${ui_pt},-1,5,400,0,0,0,0,0,0,0,0,0,0,1\""
    fixed_val="\"JetBrains Mono,${ui_pt},-1,5,400,0,0,0,0,0,0,0,0,0,0,1\""

    if [ ! -f "$qt_conf" ] && command -v "$tool" >/dev/null 2>&1; then
        cat >"$qt_conf" <<EOF
[Appearance]
color_scheme_path=$active_colors
custom_palette=true
icon_theme=Adwaita
standard_dialogs=gtk3
style=Fusion

[Fonts]
fixed=$fixed_val
general=$general_val
EOF
        return 0
    fi

    if [ -f "$qt_conf" ]; then
        set_qt_conf_key "$qt_conf" "Appearance" "color_scheme_path" "$active_colors"
        set_qt_conf_key "$qt_conf" "Appearance" "custom_palette" "true"
        set_qt_conf_key "$qt_conf" "Fonts" "fixed" "$fixed_val"
        set_qt_conf_key "$qt_conf" "Fonts" "general" "$general_val"
    fi
}

sync_qt6ct_theme() {
    sync_qt_tool_theme "qt6ct" "$1" "$2"
    if command -v qt5ct >/dev/null 2>&1 || [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/qt5ct" ]; then
        sync_qt_tool_theme "qt5ct" "$1" "$2"
    fi
}

sync_all_apps() {
    local theme="$1"
    local mode
    mode="$(polarity_for_theme "$theme")"
    sync_btop_theme "$theme" "$mode"
    sync_mc_theme "$theme" "$mode"
    sync_tmux_theme "$theme" "$mode"
    sync_yazi_theme "$theme"
    sync_kitty_local "$theme"
    sync_gtk_css "$theme"
    sync_qt6ct_theme "$theme" "$mode"
}

list_themes() {
    desktop_list_themes
}

list_themes_meta() {
    local t stack pol label qs_theme
    while IFS= read -r t; do
        [ -n "$t" ] || continue
        stack="$(desktop_theme_stack "$t")"
        pol="$(desktop_theme_polarity "$t")"
        label="$(desktop_theme_label "$t")"
        qs_theme="$(desktop_theme_prop "QS_THEME" "$t" "")"
        printf '%s|%s|%s|%s|%s\n' "$t" "$stack" "$pol" "$label" "$qs_theme"
    done < <(list_themes)
}

current_theme() {
    [ -L "$ACTIVE_LINK" ] || return 1
    local resolved
    resolved="$(basename "$(readlink "$ACTIVE_LINK")")"
    [ -n "$resolved" ] && [ -d "$THEMES_DIR/$resolved" ] || return 1
    printf '%s\n' "$resolved"
}

reload_desktop() {
    local theme="$1" prev_stack="$2" new_stack="$3" label
    label="$(desktop_theme_label "$theme")"

    if [ -x "$HYPR_DIR/scripts/smart-gaps-sync.sh" ]; then
        "$HYPR_DIR/scripts/smart-gaps-sync.sh" --no-reload sync >/dev/null 2>&1 || true
    fi

    hyprctl reload >/dev/null 2>&1 || true

    if [ -x "$HYPR_DIR/scripts/ui-stack-sync.sh" ]; then
        "$HYPR_DIR/scripts/ui-stack-sync.sh" --switch "$prev_stack" "$new_stack" || true
    fi

    pkill -USR1 -x kitty 2>/dev/null || true
    "$HYPR_DIR/scripts/session-gsettings.sh" apply >/dev/null 2>&1 || true
    "$HYPR_DIR/scripts/wallpaper.sh" --next >/dev/null 2>&1 || true
    notify-send -a "Temas" -t 2000 "Tema aplicado" "$label" >/dev/null 2>&1 || true
}

apply_theme() {
    local theme="$1" reload="${2:-1}"
    local theme_dir="$THEMES_DIR/$theme"

    [ -d "$theme_dir" ] || die "no existe el tema '$theme'"

    local prev_theme prev_stack ui_stack missing=() f
    prev_theme="$(current_theme || true)"
    if [ -n "$prev_theme" ] && [ -d "$THEMES_DIR/$prev_theme" ]; then
        prev_stack="$(desktop_theme_stack "$prev_theme")"
    else
        prev_stack="$(desktop_active_stack)"
    fi

    ui_stack="$(desktop_theme_prop "UI_STACK" "$theme" "waybar")"
    for f in theme.env theme.lua hyprlock.conf kitty/kitty.conf fuzzel/fuzzel.ini; do
        [ -e "$theme_dir/$f" ] || missing+=("$f")
    done
    if [ "$ui_stack" = "waybar" ]; then
        for f in rofi/theme.rasi rofi/powermenu.rasi rofi/overview.rasi \
                 swaync/style.css swayosd/style.css \
                 waybar/config.jsonc waybar/style.css; do
            [ -e "$theme_dir/$f" ] || missing+=("$f")
        done
    fi
    if [ "${#missing[@]}" -gt 0 ]; then
        die "al tema '$theme' le faltan: ${missing[*]}"
    fi

    local new_stack
    new_stack="$(desktop_theme_stack "$theme")"

    ln -sfn "$theme" "$ACTIVE_LINK"
    sync_all_apps "$theme"

    if [ "$reload" = "1" ]; then
        reload_desktop "$theme" "$prev_stack" "$new_stack"
    fi

    printf 'Tema activo: %s\n' "$theme"
}

show_menu() {
    local current choice t stack tag label
    local -a rows=()
    current="$(current_theme || true)"
    if ! command -v fuzzel >/dev/null 2>&1; then
        die "fuzzel no está instalado"
    fi
    while IFS='|' read -r t stack _ label _; do
        [ -n "$t" ] || continue
        if [ "$stack" = "quickshell" ]; then
            tag="QS"
        else
            tag="Waybar"
        fi
        rows+=("$(printf '%-14s [%s · %s]' "$t" "$tag" "$label")")
    done < <(list_themes_meta)

    choice="$(printf '%s\n' "${rows[@]}" | fuzzel --dmenu --prompt "Temas (actual: ${current:-ninguno}): " --width 48 --lines "${#rows[@]}" 2>/dev/null || true)"
    [ -n "$choice" ] || exit 0
    choice="${choice%%[[:space:]]*}"
    apply_theme "$choice" "${1:-1}"
}

toggle_theme() {
    local current stack themes=() next t
    current="$(current_theme || true)"
    stack="$(desktop_active_stack)"
    while IFS= read -r t; do
        [ -n "$t" ] || continue
        if [ "$(desktop_theme_stack "$t")" = "$stack" ]; then
            themes+=("$t")
        fi
    done < <(list_themes)

    if [ "${#themes[@]}" -eq 0 ]; then
        mapfile -t themes < <(list_themes)
    fi
    [ "${#themes[@]}" -gt 0 ] || die "no hay temas en $THEMES_DIR"

    next="${themes[0]}"
    local i
    for i in "${!themes[@]}"; do
        if [ "${themes[$i]}" = "$current" ]; then
            next="${themes[$(((i + 1) % ${#themes[@]}))]}"
            break
        fi
    done
    apply_theme "$next" "${1:-1}"
}

apply_polarity() {
    local target_polarity="$1" reload="${2:-1}"
    local current stack family candidate t
    current="$(desktop_active_theme)"
    stack="$(desktop_theme_prop "UI_STACK" "$current" "waybar")"
    family="$(family_for_theme "$current")"
    candidate=""

    while IFS= read -r t; do
        if [ "$(desktop_theme_prop "UI_STACK" "$t" "waybar")" = "$stack" ] \
           && [ "$(family_for_theme "$t")" = "$family" ] \
           && [ "$(polarity_for_theme "$t")" = "$target_polarity" ]; then
            candidate="$t"
            break
        fi
    done < <(list_themes)

    if [ -z "$candidate" ]; then
        if [ "$stack" = "quickshell" ] && [ -d "$THEMES_DIR/qs-${target_polarity}" ]; then
            candidate="qs-${target_polarity}"
        elif [ "$target_polarity" = "dark" ] && [ -d "$THEMES_DIR/init-hud" ]; then
            candidate="init-hud"
        elif command -v qs >/dev/null 2>&1 && [ -d "$THEMES_DIR/qs-${target_polarity}" ]; then
            candidate="qs-${target_polarity}"
        else
            if command -v notify-send >/dev/null 2>&1; then
                notify-send -a "Temas" -t 2500 "Sin variante $target_polarity" "No hay un tema '$target_polarity' disponible para '$stack'" >/dev/null 2>&1 || true
            fi
            die "no hay un tema '$target_polarity' disponible para el stack '$stack'"
        fi
    fi
    apply_theme "$candidate" "$reload"
}

toggle_polarity() {
    local current
    current="$(desktop_active_theme)"
    if [ "$(polarity_for_theme "$current")" = "light" ]; then
        apply_polarity "dark" "${1:-1}"
    else
        apply_polarity "light" "${1:-1}"
    fi
}

reload=1
if [ "${1:-}" = "--no-reload" ]; then
    reload=0
    shift
fi

case "${1:-}" in
    ""|current)
        current_theme || die "no hay un tema activo (falta $ACTIVE_LINK)"
        ;;
    list)
        list_themes
        ;;
    list-meta)
        list_themes_meta
        ;;
    menu)
        show_menu "$reload"
        ;;
    toggle)
        toggle_theme "$reload"
        ;;
    toggle-polarity|polarity)
        toggle_polarity "$reload"
        ;;
    dark|light)
        apply_polarity "$1" "$reload"
        ;;
    sync-apps)
        active="$(current_theme || true)"
        [ -n "$active" ] && sync_all_apps "$active"
        ;;
    -h|--help)
        sed -n '2,22p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
        ;;
    *)
        apply_theme "$1" "$reload"
        ;;
esac
