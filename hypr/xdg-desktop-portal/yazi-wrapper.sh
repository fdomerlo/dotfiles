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
    TITLE="Seleccionar carpeta — Yazi (Enter elegir · q cancelar)"
else
    TITLE="Abrir archivo — Yazi"
fi

quote_string() {
    local input="$1"
    printf "'%s'" "${input//\'/\'\\\'\'}"
}

if [ -n "${TERMCMD:-}" ]; then
    termcmd="$TERMCMD"
    case "$termcmd" in
        *--title*|*" -T "*) ;;
        *) termcmd="$termcmd --title $(quote_string "$TITLE")" ;;
    esac
else
    termcmd="/usr/bin/kitty --class=yazi-filechooser --title $(quote_string "$TITLE")"
fi
tmpfile=""

cleanup() {
    if [ -n "$tmpfile" ] && [ -f "$tmpfile" ]; then
        /usr/bin/rm -f "$tmpfile" || :
    fi
    if [ "$save" = "1" ] && [ -n "$out" ] && [ ! -s "$out" ]; then
        /usr/bin/rm -f "$path" || :
    fi
    if [ -n "$out" ] && [ ! -e "$out" ]; then
        : >"$out" || :
    fi
}

trap cleanup EXIT
trap 'exit 0' HUP INT QUIT ABRT TERM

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
    # Usar --chooser-file permite confirmar carpetas con <Enter> (en vez de
    # disparar el opener folder/* de yazi.toml) y cancelar con q.
    tmpfile="$(/usr/bin/mktemp)"
    set -- --chooser-file="$(quote_string "$tmpfile")" "$(quote_string "$path")"
elif [ "$multiple" = "1" ]; then
    set -- --chooser-file="$(quote_string "$out")" "$(quote_string "$path")"
else
    set -- --chooser-file="$(quote_string "$out")" "$(quote_string "$path")"
fi

eval "$termcmd -- $(quote_string "$cmd") $*" || :

if [ "$save" = "1" ] && [ -n "$tmpfile" ] && [ -s "$tmpfile" ]; then
    selected_file="$(/usr/bin/head -n 1 "$tmpfile")"
    if [ -f "$selected_file" ] && /usr/bin/grep -qi "^xdg-desktop-portal-termfilechooser saving files tutorial" "$selected_file"; then
        /usr/bin/printf '%s\n' "$selected_file" >"$out"
        path="$selected_file"
    fi
elif [ "$directory" = "1" ] && [ -n "$tmpfile" ] && [ -s "$tmpfile" ] && [ -n "$out" ]; then
    : >"$out"
    seen=""
    while IFS= read -r entry || [ -n "$entry" ]; do
        [ -n "$entry" ] || continue
        if [ -d "$entry" ]; then
            dir="$entry"
        elif [ -e "$entry" ]; then
            dir="$(/usr/bin/dirname -- "$entry")"
        else
            continue
        fi
        case $'\n'"$seen"$'\n' in
            *$'\n'"$dir"$'\n'*) continue ;;
        esac
        seen="${seen}${seen:+$'\n'}${dir}"
        /usr/bin/printf '%s\n' "$dir" >>"$out"
        if [ "$multiple" != "1" ]; then
            break
        fi
    done <"$tmpfile"
fi
