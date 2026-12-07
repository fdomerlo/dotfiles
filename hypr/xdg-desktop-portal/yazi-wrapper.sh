#!/usr/bin/env bash
# Wrapper de xdg-desktop-portal-termfilechooser adaptado a la estación:
# resuelve `yazi` tanto en PATH como en ~/.local/bin/yazi y respeta TERMCMD.
set -u

if [ "${6:-0}" = "1" ]; then
    set -x
fi

multiple="${1:-0}"
directory="${2:-0}"
save="${3:-0}"
path="${4:-$HOME}"
out="${5:-}"

cmd="$(command -v yazi 2>/dev/null || true)"
if [ -z "$cmd" ] && [ -x "$HOME/.local/bin/yazi" ]; then
    cmd="$HOME/.local/bin/yazi"
fi
if [ -z "$cmd" ]; then
    echo "No se encontró el binario de yazi en PATH ni en ~/.local/bin/yazi" >&2
    exit 1
fi

if [ "$save" = "1" ]; then
    TITLE="Guardar archivo — Yazi"
elif [ "$directory" = "1" ]; then
    TITLE="Seleccionar carpeta — Yazi"
else
    TITLE="Abrir archivo — Yazi"
fi

quote_string() {
    local input="$1"
    printf "'%s'" "${input//\'/\'\\\'\'}"
}

termcmd="${TERMCMD:-/usr/bin/kitty --class=yazi-filechooser --title $(quote_string "$TITLE")}"
tmpfile=""

cleanup() {
    if [ -n "$tmpfile" ] && [ -f "$tmpfile" ]; then
        /usr/bin/rm -f "$tmpfile" || :
    fi
    if [ "$save" = "1" ] && [ -n "$out" ] && [ ! -s "$out" ]; then
        /usr/bin/rm -f "$path" || :
    fi
}

trap cleanup EXIT HUP INT QUIT ABRT TERM

if [ "$save" = "1" ]; then
    tmpfile="$(/usr/bin/mktemp)"
    /usr/bin/printf '%s' 'xdg-desktop-portal-termfilechooser saving files tutorial

Para confirmar el guardado:
1) Mové o renombrá este archivo donde quieras guardarlo.
2) Abrilo con <Enter> (o doble clic) para confirmar la ruta.
3) Si salís sin abrirlo, la operación se cancela.
' >"$path"
    set -- --chooser-file="$(quote_string "$tmpfile")" "$(quote_string "$path")"
elif [ "$directory" = "1" ]; then
    set -- --cwd-file="$(quote_string "$out")" "$(quote_string "$path")"
elif [ "$multiple" = "1" ]; then
    set -- --chooser-file="$(quote_string "$out")" "$(quote_string "$path")"
else
    set -- --chooser-file="$(quote_string "$out")" "$(quote_string "$path")"
fi

eval "$termcmd -- $cmd $*"

if [ "$save" = "1" ] && [ -n "$tmpfile" ] && [ -s "$tmpfile" ]; then
    selected_file="$(/usr/bin/head -n 1 "$tmpfile")"
    if [ -f "$selected_file" ] && /usr/bin/grep -qi "^xdg-desktop-portal-termfilechooser saving files tutorial" "$selected_file"; then
        /usr/bin/printf '%s\n' "$selected_file" >"$out"
        path="$selected_file"
    fi
fi
