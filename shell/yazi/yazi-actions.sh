#!/usr/bin/env bash
# ==============================================================================
# Acciones tipo Nautilus para Yazi (portapapeles URI, Drag & Drop, compresión,
# extracción, propiedades, papelera, saltos a montajes/GVFS y fondo de pantalla).
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
RUNTIME_UID="$(id -u)"

notify() {
    command -v notify-send >/dev/null 2>&1 && \
        notify-send -a "Yazi" "$@" 2>/dev/null || true
}

prompt_dmenu() {
    local prompt="$1" lines="$2"
    shift 2
    if command -v fuzzel >/dev/null 2>&1; then
        printf '%s\n' "$@" | fuzzel --dmenu --prompt "$prompt" --lines "$lines" --width 44 2>/dev/null || true
    else
        printf '%s\n' "$1"
    fi
}

prompt_input() {
    local prompt="$1" placeholder="$2"
    if command -v fuzzel >/dev/null 2>&1; then
        fuzzel --dmenu --prompt "$prompt" --lines 0 --width 46 --placeholder "$placeholder" </dev/null 2>/dev/null || true
    else
        printf '%s\n' "$placeholder"
    fi
}

uri_encode_path() {
    python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).resolve().as_uri())' "$1"
}

cmd_copy_uri() {
    [ $# -gt 0 ] || exit 0
    if ! command -v wl-copy >/dev/null 2>&1; then
        notify -u critical "Portapapeles" "Falta wl-copy para copiar archivos."
        exit 1
    fi
    local uris="" f
    for f in "$@"; do
        [ -e "$f" ] || continue
        uris+="$(uri_encode_path "$f")"$'\r\n'
    done
    [ -n "$uris" ] || exit 0
    printf '%s' "$uris" | wl-copy -t text/uri-list
    if [ $# -eq 1 ]; then
        notify "Copiado al portapapeles" "$(basename "$1") listo para pegar (Ctrl+V)"
    else
        notify "Copiado al portapapeles" "$# elementos listos para pegar (Ctrl+V)"
    fi
}

cmd_drag() {
    [ $# -gt 0 ] || exit 0
    if ! python3 -c "import gi; gi.require_version('Gtk', '4.0')" >/dev/null 2>&1; then
        notify -u critical "Drag & Drop" "Falta python3-gi o gir1.2-gtk-4.0."
        exit 1
    fi
    setsid "$SCRIPT_DIR/yazi-drag.py" "$@" >/dev/null 2>&1 </dev/null &
}

cmd_compress() {
    [ $# -gt 0 ] || exit 0
    local fmt default_base out_name dest
    fmt="$(prompt_dmenu "Comprimir como: " 3 ".zip" ".tar.gz" ".7z")"
    [ -n "$fmt" ] || exit 0

    if [ $# -eq 1 ]; then
        default_base="$(basename "$1")"
        default_base="${default_base%.*}"
        [ -n "$default_base" ] || default_base="$(basename "$1")"
    else
        default_base="archivo"
    fi

    out_name="$(prompt_input "Nombre (${fmt}): " "${default_base}${fmt}")"
    [ -n "$out_name" ] || out_name="${default_base}${fmt}"
    case "$out_name" in
        *"$fmt") ;;
        *) out_name="${out_name}${fmt}" ;;
    esac

    local work_dir
    work_dir="$(dirname "$(readlink -f "$1")")"
    dest="$work_dir/$out_name"

    local -a rel_items=()
    local f
    for f in "$@"; do
        rel_items+=("$(basename "$f")")
    done

    (
        cd "$work_dir"
        case "$fmt" in
            .zip)
                if command -v zip >/dev/null 2>&1; then
                    zip -rq "$dest" "${rel_items[@]}"
                elif command -v 7z >/dev/null 2>&1; then
                    7z a -bd -tzip "$dest" "${rel_items[@]}" >/dev/null
                else
                    exit 1
                fi
                ;;
            .tar.gz)
                tar -czf "$dest" "${rel_items[@]}"
                ;;
            .7z)
                7z a -bd "$dest" "${rel_items[@]}" >/dev/null
                ;;
        esac
    ) && notify "Comprimido creado" "$(basename "$dest")" \
      || notify -u critical "Error al comprimir" "No se pudo crear $(basename "$dest")"
}

cmd_extract() {
    [ $# -gt 0 ] || exit 0
    local archive dir base target
    for archive in "$@"; do
        [ -f "$archive" ] || continue
        dir="$(dirname "$(readlink -f "$archive")")"
        base="$(basename "$archive")"
        case "$base" in
            *.tar.gz)  base="${base%.tar.gz}" ;;
            *.tar.xz)  base="${base%.tar.xz}" ;;
            *.tar.bz2) base="${base%.tar.bz2}" ;;
            *.tar.zst) base="${base%.tar.zst}" ;;
            *)         base="${base%.*}" ;;
        esac
        target="$dir/$base"
        mkdir -p "$target"
        case "$archive" in
            *.tar|*.tar.gz|*.tgz|*.tar.xz|*.txz|*.tar.bz2|*.tbz2|*.tar.zst)
                tar -xf "$archive" -C "$target"
                ;;
            *.zip)
                if command -v unzip >/dev/null 2>&1; then
                    unzip -oq "$archive" -d "$target"
                else
                    7z x -y -o"$target" "$archive" >/dev/null
                fi
                ;;
            *.7z|*.rar|*.gz|*.xz|*.bz2|*.iso)
                7z x -y -o"$target" "$archive" >/dev/null
                ;;
            *)
                notify -u normal "Extraer" "Formato no reconocido: $(basename "$archive")"
                continue
                ;;
        esac
        notify "Extraído en carpeta" "$(basename "$target")/"
    done
}

cmd_props() {
    [ $# -gt 0 ] || exit 0
    local f name size mime perms owner mtime target info=""
    for f in "$@"; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        name="$(basename "$f")"
        size="$(du -sh "$f" 2>/dev/null | cut -f1 || echo "?")"
        mime="$(file -b --mime-type "$f" 2>/dev/null || echo "desconocido")"
        perms="$(stat -c '%A (%a)' "$f" 2>/dev/null || echo "?")"
        owner="$(stat -c '%U:%G' "$f" 2>/dev/null || echo "?")"
        mtime="$(stat -c '%y' "$f" 2>/dev/null | cut -d'.' -f1 || echo "?")"
        info+="Tipo: $mime"$'\n'
        info+="Tamaño: $size"$'\n'
        info+="Permisos: $perms · $owner"$'\n'
        info+="Modificado: $mtime"$'\n'
        if [ -L "$f" ]; then
            target="$(readlink -f "$f" 2>/dev/null || readlink "$f" || true)"
            info+="Destino: $target"$'\n'
        fi
        info+="Ruta: $(readlink -f "$f" 2>/dev/null || printf '%s' "$f")"
        notify "Propiedades · $name" "$info"
        break
    done
}

cmd_open_terminal() {
    local target="${1:-$PWD}"
    [ -d "$target" ] || target="$(dirname "$target")"
    setsid kitty --directory "$target" >/dev/null 2>&1 </dev/null &
}

cmd_trash_empty() {
    local trash_files="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"
    local count=0
    if [ -d "$trash_files" ]; then
        count="$(find "$trash_files" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)"
    fi
    if [ "$count" -eq 0 ]; then
        notify "Papelera" "La papelera ya está vacía."
        exit 0
    fi
    local ans
    ans="$(prompt_dmenu "Vaciar papelera ($count elementos): " 2 "Cancelar" "Sí, vaciar papelera")"
    [ "$ans" = "Sí, vaciar papelera" ] || exit 0
    if command -v gio >/dev/null 2>&1; then
        gio trash --empty
    else
        rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files/"* \
               "${XDG_DATA_HOME:-$HOME/.local/share}/Trash/info/"* 2>/dev/null || true
    fi
    notify "Papelera vaciada" "Se eliminaron $count elemento(s)."
}

cmd_set_wallpaper() {
    local img="${1:-}"
    [ -f "$img" ] || exit 0
    local wp_script="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/wallpaper.sh"
    if [ -x "$wp_script" ]; then
        setsid "$wp_script" "$img" >/dev/null 2>&1 </dev/null &
        notify "Fondo de pantalla" "$(basename "$img") aplicado."
    fi
}

cmd_goto() {
    local kind="${1:-}" target=""
    case "$kind" in
        trash)
            target="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"
            mkdir -p "$target"
            ;;
        mounts)
            if [ -d "/run/media/$USER" ]; then
                target="/run/media/$USER"
            elif [ -d "/media/$USER" ]; then
                target="/media/$USER"
            else
                target="/media"
            fi
            ;;
        gvfs)
            target="/run/user/$RUNTIME_UID/gvfs"
            [ -d "$target" ] || { notify "Red / GVFS" "No hay recursos GVFS montados actualmente."; exit 0; }
            ;;
        downloads)
            if command -v xdg-user-dir >/dev/null 2>&1; then
                target="$(xdg-user-dir DOWNLOAD 2>/dev/null || true)"
            fi
            [ -n "$target" ] || target="$HOME/Descargas"
            [ -d "$target" ] || target="$HOME/Downloads"
            ;;
    esac
    if [ -n "$target" ] && [ -d "$target" ] && command -v ya >/dev/null 2>&1; then
        ya emit cd "$target"
    fi
}

action="${1:-}"
shift || true

case "$action" in
    copy-uri)       cmd_copy_uri "$@" ;;
    drag)           cmd_drag "$@" ;;
    compress)       cmd_compress "$@" ;;
    extract)        cmd_extract "$@" ;;
    props)          cmd_props "$@" ;;
    open-terminal)  cmd_open_terminal "${1:-$PWD}" ;;
    trash-empty)    cmd_trash_empty ;;
    set-wallpaper)  cmd_set_wallpaper "${1:-}" ;;
    goto)           cmd_goto "${1:-}" ;;
    *)
        echo "Uso: $0 {copy-uri|drag|compress|extract|props|open-terminal|trash-empty|set-wallpaper|goto} [args...]" >&2
        exit 2
        ;;
esac
