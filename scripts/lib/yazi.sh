#!/usr/bin/env bash
# scripts/lib/yazi.sh - Enlaces, sincronización y verificación idempotente de Yazi.

# Enlaza de forma idempotente los archivos y flavors de shell/yazi/ en ~/.config/yazi
# y yazi.desktop en ~/.local/share/applications/. Si se pasa una función de enlace
# en $3 (p.ej. `link_file` con backup), la reutiliza; si no, usa `ln -sfn`.
yazi_link_configs() {
    local repo_dir="$1"
    local config_home="${2:-${XDG_CONFIG_HOME:-$HOME/.config}}"
    local link_fn="${3:-}"
    local yazi_src="$repo_dir/shell/yazi"
    local yazi_cfg="$config_home/yazi"
    local apps_dir="$HOME/.local/share/applications"
    local use_custom=0

    if [ -n "$link_fn" ] && declare -F "$link_fn" >/dev/null 2>&1; then
        use_custom=1
    fi

    mkdir -p "$yazi_cfg/flavors" "$apps_dir"

    local f base dest
    for f in yazi.toml keymap.toml init.lua package.toml yazi-actions.sh yazi-drag.py; do
        [ -e "$yazi_src/$f" ] || continue
        dest="$yazi_cfg/$f"
        if [ "$use_custom" -eq 1 ]; then
            "$link_fn" "$yazi_src/$f" "$dest"
        else
            ln -sfn "$yazi_src/$f" "$dest"
        fi
    done

    # theme.toml solo se inicializa si no existe; theme-switch.sh gestiona el tema activo.
    if [ ! -e "$yazi_cfg/theme.toml" ] && [ ! -L "$yazi_cfg/theme.toml" ] && [ -e "$yazi_src/theme.toml" ]; then
        if [ "$use_custom" -eq 1 ]; then
            "$link_fn" "$yazi_src/theme.toml" "$yazi_cfg/theme.toml"
        else
            ln -sfn "$yazi_src/theme.toml" "$yazi_cfg/theme.toml"
        fi
    fi

    for f in "$yazi_src"/flavors/*.yazi; do
        [ -d "$f" ] || continue
        base="$(basename "$f")"
        dest="$yazi_cfg/flavors/$base"
        if [ "$use_custom" -eq 1 ]; then
            "$link_fn" "$f" "$dest"
        else
            ln -sfn "$f" "$dest"
        fi
    done

    if [ -e "$yazi_src/yazi.desktop" ]; then
        if [ "$use_custom" -eq 1 ]; then
            "$link_fn" "$yazi_src/yazi.desktop" "$apps_dir/yazi.desktop"
        else
            ln -sfn "$yazi_src/yazi.desktop" "$apps_dir/yazi.desktop"
        fi
    fi
}

# Imprime (uno por línea) los plugins declarados en package.toml que aún no están
# desplegados en ~/.config/yazi/plugins/<nombre>.yazi/main.lua.
yazi_missing_plugins() {
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    local pkg_toml="${1:-$config_home/yazi/package.toml}"
    local plugins_dir="${2:-$config_home/yazi/plugins}"
    [ -r "$pkg_toml" ] || return 0

    local entry name
    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        name="${entry##*:}"
        name="${name##*/}"
        name="${name%.yazi}"
        [ -n "$name" ] || continue
        [ -f "$plugins_dir/${name}.yazi/main.lua" ] || printf '%s\n' "$name"
    done < <(sed -nE 's/^[[:space:]]*use[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$pkg_toml")
}

# Instala/sincroniza los plugins fijados en ~/.config/yazi/package.toml vía `ya pkg install`.
# Por defecto solo invoca `ya pkg install` si falta algún plugin (rápido y apto offline);
# con `--force` re-sincroniza contra las revisiones fijadas en package.toml.
yazi_sync_plugins() {
    local force=0
    [ "${1:-}" = "--force" ] && force=1

    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    local pkg_toml="$config_home/yazi/package.toml"
    local ya_bin=""

    if [ -x "$HOME/.local/bin/ya" ]; then
        ya_bin="$HOME/.local/bin/ya"
    elif command -v ya >/dev/null 2>&1; then
        ya_bin="$(command -v ya)"
    fi

    [ -n "$ya_bin" ] && [ -r "$pkg_toml" ] || return 0

    local -a _yazi_missing=()
    mapfile -t _yazi_missing < <(yazi_missing_plugins "$pkg_toml" "$config_home/yazi/plugins")
    if [ "$force" -eq 0 ] && [ "${#_yazi_missing[@]}" -eq 0 ]; then
        return 0
    fi

    "$ya_bin" pkg install >/dev/null 2>&1
}
