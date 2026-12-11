#!/usr/bin/env bash
# ==============================================================================
# Utilidades compartidas para resolver el tema activo, sus metadatos (theme.env),
# el stack de interfaz activo (waybar | quickshell) y la escala tipográfica local.
# Pensado para ser cargado con `source` desde hypr/scripts/*.sh.
# ==============================================================================

_LIB_DESKTOP_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
_LIB_HYPR_DIR="${HYPR_DIR:-$(cd "$_LIB_DESKTOP_DIR/.." && pwd)}"
_LIB_THEMES_DIR="${THEMES_DIR:-$_LIB_HYPR_DIR/themes}"
_LIB_ACTIVE_LINK="${ACTIVE_LINK:-$_LIB_THEMES_DIR/active}"

desktop_active_theme() {
    local resolved
    if [ -L "$_LIB_ACTIVE_LINK" ] || [ -d "$_LIB_ACTIVE_LINK" ]; then
        resolved="$(basename "$(readlink "$_LIB_ACTIVE_LINK" 2>/dev/null || printf '%s' "$_LIB_ACTIVE_LINK")")"
        if [ -n "$resolved" ] && [ -d "$_LIB_THEMES_DIR/$resolved" ]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    fi
    if [ -d "$_LIB_THEMES_DIR/init-hud" ]; then
        printf 'init-hud\n'
    elif [ -d "$_LIB_THEMES_DIR/qs-dark" ]; then
        printf 'qs-dark\n'
    else
        find "$_LIB_THEMES_DIR" -mindepth 1 -maxdepth 1 -type d ! -name 'active' -printf '%f\n' 2>/dev/null | sort | head -n1
    fi
}

desktop_theme_env_file() {
    local theme="${1:-$(desktop_active_theme)}"
    printf '%s/%s/theme.env\n' "$_LIB_THEMES_DIR" "$theme"
}

desktop_theme_prop() {
    local key="$1"
    local theme="${2:-$(desktop_active_theme)}"
    local default="${3:-}"
    local env_file line val=""

    env_file="$(desktop_theme_env_file "$theme")"
    if [ -r "$env_file" ]; then
        line="$(grep -E "^[[:space:]]*${key}=" "$env_file" | head -n1 || true)"
        if [ -n "$line" ]; then
            val="${line#*=}"
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            case "$val" in
                \"*\") val="${val#\"}"; val="${val%\"}" ;;
                \'*\') val="${val#\'}"; val="${val%\'}" ;;
            esac
        fi
    fi

    if [ -n "$val" ]; then
        printf '%s\n' "$val"
    else
        printf '%s\n' "$default"
    fi
}

desktop_theme_stack() {
    local theme="${1:-$(desktop_active_theme)}"
    local stack
    stack="$(desktop_theme_prop "UI_STACK" "$theme" "waybar")"
    case "$stack" in
        quickshell)
            if command -v qs >/dev/null 2>&1; then
                printf 'quickshell\n'
            else
                printf 'waybar\n'
            fi
            ;;
        *)
            printf 'waybar\n'
            ;;
    esac
}

desktop_active_stack() {
    desktop_theme_stack "$(desktop_active_theme)"
}

desktop_theme_polarity() {
    local theme="${1:-$(desktop_active_theme)}"
    local pol
    pol="$(desktop_theme_prop "POLARITY" "$theme" "")"
    if [ "$pol" = "light" ] || [ "$pol" = "dark" ]; then
        printf '%s\n' "$pol"
        return 0
    fi
    case "$theme" in
        *light*) printf 'light\n' ;;
        *)       printf 'dark\n' ;;
    esac
}

desktop_theme_family() {
    local theme="${1:-$(desktop_active_theme)}"
    local fam
    fam="$(desktop_theme_prop "FAMILY" "$theme" "")"
    if [ -n "$fam" ]; then
        printf '%s\n' "$fam"
        return 0
    fi
    fam="${theme#qs-}"
    fam="${fam%-dark}"
    fam="${fam%-light}"
    printf '%s\n' "$fam"
}

desktop_theme_label() {
    local theme="${1:-$(desktop_active_theme)}"
    desktop_theme_prop "LABEL" "$theme" "$theme"
}

desktop_list_themes() {
    local d name
    for d in "$_LIB_THEMES_DIR"/*/; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        [ "$name" = "active" ] && continue
        printf '%s\n' "$name"
    done | sort
}

# ------------------------------------------------------------------------------
# Escala tipográfica local por estación (~/.config/hypr/typography.json)
#
# Semántica v2 (scaleVersion=2): 1.00x es la base de diseño (la extinta escala
# "compact" 1.11x de v1). Las constantes de layout y tipografía ya están
# horneadas a esa base; el factor solo escala fuentes y acepta recortes al
# alejarse. Los archivos v1 se migran una sola vez (factor / 1.11) al leerlos.
# ------------------------------------------------------------------------------

desktop_typography_file() {
    printf '%s/hypr/typography.json\n' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

desktop_typography_scale_version() {
    local cfg ver=""
    cfg="$(desktop_typography_file)"
    [ -r "$cfg" ] || { printf '0\n'; return 0; }
    if command -v jq >/dev/null 2>&1; then
        ver="$(jq -r '.scaleVersion // empty' "$cfg" 2>/dev/null || true)"
    else
        ver="$(sed -nE 's/.*"scaleVersion"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' "$cfg" | head -n1 || true)"
    fi
    printf '%s\n' "${ver:-0}"
}

desktop_preset_label() {
    local scale="${1:-$(desktop_font_scale)}"
    LC_ALL=C awk -v s="$scale" 'BEGIN {
        v = s + 0
        if (v >= 0.99 && v <= 1.01)      print "normal"
        else if (v >= 1.09 && v <= 1.11) print "large"
        else if (v >= 0.89 && v <= 0.91) print "small"
        else                             print "custom"
    }'
}

desktop_typography_migrate() {
    local cfg tmp raw new preset ver
    cfg="$(desktop_typography_file)"
    [ -r "$cfg" ] || return 0
    ver="$(desktop_typography_scale_version)"
    if [[ "$ver" =~ ^[0-9]+$ ]] && [ "$ver" -ge 2 ]; then
        return 0
    fi
    if command -v jq >/dev/null 2>&1; then
        raw="$(jq -r '.fontScale // empty' "$cfg" 2>/dev/null || true)"
    else
        raw="$(sed -nE 's/.*"fontScale"[[:space:]]*:[[:space:]]*([0-9]+(\.[0-9]+)?).*/\1/p' "$cfg" | head -n1 || true)"
    fi
    new="$(LC_ALL=C awk -v v="${raw:-1.0}" 'BEGIN {
        if (v !~ /^[0-9]+([.][0-9]+)?$/) v = 1.0
        v = (v + 0) / 1.11
        if (v < 0.80) v = 0.80
        if (v > 1.60) v = 1.60
        printf "%.2f", v
    }')"
    preset="$(desktop_preset_label "$new")"
    tmp="${cfg}.migrate.$$"
    if printf '{\n  "fontScale": %s,\n  "preset": "%s",\n  "scaleVersion": 2\n}\n' "$new" "$preset" >"$tmp" 2>/dev/null; then
        mv -f "$tmp" "$cfg" 2>/dev/null || rm -f "$tmp"
    else
        rm -f "$tmp"
    fi
}

desktop_font_scale() {
    local cfg raw=""
    desktop_typography_migrate
    cfg="$(desktop_typography_file)"
    if [ -r "$cfg" ]; then
        if command -v jq >/dev/null 2>&1; then
            raw="$(jq -r '.fontScale // empty' "$cfg" 2>/dev/null || true)"
        else
            raw="$(sed -nE 's/.*"fontScale"[[:space:]]*:[[:space:]]*([0-9]+(\.[0-9]+)?).*/\1/p' "$cfg" | head -n1 || true)"
        fi
    fi
    LC_ALL=C awk -v v="${raw:-1.0}" 'BEGIN {
        if (v !~ /^[0-9]+([.][0-9]+)?$/) v = 1.0
        else v = v + 0
        if (v < 0.80) v = 0.80
        if (v > 1.60) v = 1.60
        printf "%.2f\n", v
    }'
}

desktop_font_scale_active() {
    local scale="${1:-$(desktop_font_scale)}"
    LC_ALL=C awk -v s="$scale" 'BEGIN { exit ((s + 0) <= 0.995 || (s + 0) >= 1.005) ? 0 : 1 }'
}

desktop_scaled_pt() {
    local base="${1:-10}"
    local scale="${2:-$(desktop_font_scale)}"
    LC_ALL=C awk -v b="$base" -v s="$scale" 'BEGIN {
        if (b !~ /^[0-9]+([.][0-9]+)?$/) b = 10
        if (s !~ /^[0-9]+([.][0-9]+)?$/) s = 1.0
        val = int((b + 0) * (s + 0) * 4.0 + 0.5) / 4.0
        if (val < 7.0) val = 7.0
        out = sprintf("%.2f", val)
        sub(/0+$/, "", out)
        sub(/\.$/, "", out)
        printf "%s\n", out
    }'
}

desktop_scaled_px() {
    local base="${1:-12}"
    local scale="${2:-$(desktop_font_scale)}"
    LC_ALL=C awk -v b="$base" -v s="$scale" 'BEGIN {
        if (b !~ /^[0-9]+([.][0-9]+)?$/) b = 12
        if (s !~ /^[0-9]+([.][0-9]+)?$/) s = 1.0
        val = int((b + 0) * (s + 0) + 0.5)
        if (val < 6) val = 6
        printf "%d\n", val
    }'
}

desktop_scaled_font_desc() {
    local desc="$1"
    local scale="${2:-$(desktop_font_scale)}"
    if [[ "$desc" =~ ^(.*[[:space:]])([0-9]+([.][0-9]+)?)(px|pt)?$ ]]; then
        local prefix="${BASH_REMATCH[1]}"
        local num="${BASH_REMATCH[2]}"
        local unit="${BASH_REMATCH[4]}"
        local scaled
        if [ "$unit" = "px" ]; then
            scaled="$(desktop_scaled_px "$num" "$scale")"
            printf '%s%spx\n' "$prefix" "$scaled"
        else
            scaled="$(desktop_scaled_pt "$num" "$scale")"
            printf '%s%s%s\n' "$prefix" "$scaled" "$unit"
        fi
    else
        printf '%s\n' "$desc"
    fi
}

desktop_scale_css_stream() {
    local scale="${1:-$(desktop_font_scale)}"
    local island_mode="${2:-0}"
    local scale_on=0
    if desktop_font_scale_active "$scale"; then
        scale_on=1
    fi
    LC_ALL=C awk -v s="$scale" -v scale_on="$scale_on" -v island="$island_mode" '
        {
            line = $0
            if (island == 1) {
                gsub(/window#waybar\.solo > box/, "window#waybar.solo-disabled > box", line)
            }
            if (scale_on == 1) {
                if (match(line, /font-size:[ \t]*[0-9]+(\.[0-9]+)?px/)) {
                    num = substr(line, RSTART, RLENGTH)
                    sub(/^font-size:[ \t]*/, "", num)
                    sub(/px$/, "", num)
                    v = int((num + 0) * (s + 0) + 0.5)
                    if (v < 8) v = 8
                    line = substr(line, 1, RSTART - 1) "font-size: " v "px" substr(line, RSTART + RLENGTH)
                }
                if (match(line, /min-height:[ \t]*[0-9]+(\.[0-9]+)?px/)) {
                    num = substr(line, RSTART, RLENGTH)
                    sub(/^min-height:[ \t]*/, "", num)
                    sub(/px$/, "", num)
                    if ((num + 0) >= 24) {
                        v = int((num + 0) * (s + 0) + 0.5)
                        line = substr(line, 1, RSTART - 1) "min-height: " v "px" substr(line, RSTART + RLENGTH)
                    }
                }
            }
            print line
        }
    '
}
