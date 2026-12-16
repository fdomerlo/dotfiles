#!/usr/bin/env bash
# scripts/lib/yazi.sh - Sincronización y verificación idempotente de plugins de Yazi (package.toml).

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
