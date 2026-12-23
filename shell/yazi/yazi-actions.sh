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

ya_bin() {
    if command -v ya >/dev/null 2>&1; then
        command -v ya
    elif [ -x "$HOME/.local/bin/ya" ]; then
        printf '%s\n' "$HOME/.local/bin/ya"
    fi
}

ya_emit() {
    local bin
    bin="$(ya_bin || true)"
    [ -n "$bin" ] && "$bin" emit "$@"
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
    fmt="$(prompt_dmenu "Comprimir como: " 6 ".zip" ".tar.gz" ".tar.xz" ".tar.zst" ".tar.bz2" ".7z")"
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
            .tar.xz)
                tar -cJf "$dest" "${rel_items[@]}"
                ;;
            .tar.zst)
                tar --zstd -cf "$dest" "${rel_items[@]}"
                ;;
            .tar.bz2)
                tar -cjf "$dest" "${rel_items[@]}"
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
        if [ -f "$f" ]; then
            local extra=""
            if command -v mediainfo >/dev/null 2>&1; then
                case "$mime" in
                    video/*|audio/*|image/*)
                        extra="$(mediainfo --Inform="General;%Duration/String3%" "$f" 2>/dev/null || true)"
                        [ -n "$extra" ] && info+="Duración: $extra"$'\n'
                        extra="$(mediainfo --Inform="Image;%Width%x%Height%" "$f" 2>/dev/null || true)"
                        [ -z "$extra" ] && extra="$(mediainfo --Inform="Video;%Width%x%Height%" "$f" 2>/dev/null || true)"
                        [ -n "$extra" ] && [ "$extra" != "x" ] && info+="Resolución: $extra"$'\n'
                        ;;
                esac
            fi
            if command -v exiftool >/dev/null 2>&1; then
                case "$mime" in
                    image/*|application/pdf)
                        extra="$(exiftool -s3 -ImageSize -PageCount -DateTimeOriginal "$f" 2>/dev/null | paste -sd ' · ' - || true)"
                        [ -n "$extra" ] && info+="Meta: $extra"$'\n'
                        ;;
                esac
            fi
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

cmd_open_dev() {
    local target="${1:-$PWD}"
    [ -d "$target" ] || target="$(dirname "$target")"
    target="$(readlink -f "$target" 2>/dev/null || printf '%s' "$target")"

    if ! command -v tmux >/dev/null 2>&1; then
        notify -u critical "Dev (agy + nvim)" "Falta tmux para abrir la sesión persistente."
        exit 1
    fi

    local base session
    base="$(basename "$target")"
    # tmux no admite ':' ni '.' en nombres de sesión; limpiar prefijo oculto y caracteres no válidos.
    session="$(printf '%s' "$base" | sed -E 's/^\.+//; s/[^A-Za-z0-9_-]+/-/g; s/^-+|-+$//g')"
    [ -n "$session" ] || session="dev"

    if ! tmux has-session -t "=$session" 2>/dev/null; then
        local nvim_bin="" agy_bin="" nvim_cmd agy_cmd agy_pane
        [ -x "$HOME/.local/bin/nvim" ] && nvim_bin="$HOME/.local/bin/nvim"
        [ -z "$nvim_bin" ] && nvim_bin="$(command -v nvim || true)"
        [ -x "$HOME/.local/bin/agy" ] && agy_bin="$HOME/.local/bin/agy"
        [ -z "$agy_bin" ] && agy_bin="$(command -v agy || true)"

        if [ -n "$agy_bin" ]; then
            printf -v agy_cmd '%q' "$agy_bin"
        else
            printf -v agy_cmd '%q' "${SHELL:-bash}"
        fi
        if [ -n "$nvim_bin" ]; then
            printf -v nvim_cmd '%q .' "$nvim_bin"
        else
            printf -v nvim_cmd '%q' "${SHELL:-bash}"
        fi

        agy_pane="$(tmux new-session -d -P -F '#{pane_id}' -s "$session" -c "$target" "$agy_cmd")"
        tmux split-window -h -l 65% -t "$agy_pane" -c "$target" "$nvim_cmd"
        tmux select-pane -t "$agy_pane"
    fi

    setsid kitty --directory "$target" --class=dev --title="dev · $session" -- tmux attach-session -t "=$session" >/dev/null 2>&1 </dev/null &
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

cmd_checksum() {
    [ $# -gt 0 ] || exit 0
    if ! command -v sha256sum >/dev/null 2>&1; then
        notify -u critical "SHA256" "No se encontró sha256sum."
        exit 1
    fi
    local -a files=()
    local f
    for f in "$@"; do
        [ -f "$f" ] && files+=("$f")
    done
    if [ "${#files[@]}" -eq 0 ]; then
        notify "SHA256" "Seleccioná al menos un archivo regular."
        exit 0
    fi
    local out copied=0
    out="$(sha256sum -- "${files[@]}")"
    if command -v wl-copy >/dev/null 2>&1; then
        if [ "${#files[@]}" -eq 1 ]; then
            printf '%s' "${out%% *}" | wl-copy 2>/dev/null && copied=1 || true
        else
            printf '%s\n' "$out" | wl-copy 2>/dev/null && copied=1 || true
        fi
    fi
    if [ "${#files[@]}" -eq 1 ]; then
        if [ "$copied" -eq 1 ]; then
            notify "SHA256 copiado" "$(basename "${files[0]}"): ${out%% *}"
        else
            notify "SHA256" "$(basename "${files[0]}"): ${out%% *}"
        fi
    else
        if [ "$copied" -eq 1 ]; then
            notify "SHA256 copiado" "${#files[@]} hashes copiados al portapapeles."
        else
            notify -u normal "SHA256" "No se pudo copiar al portapapeles (calculados ${#files[@]} hashes)."
        fi
    fi
}

cmd_bookmark_add() {
    local target="${1:-$PWD}"
    [ -d "$target" ] || target="$(dirname "$target")"
    target="$(readlink -f "$target" 2>/dev/null || printf '%s' "$target")"
    local bm_file="${XDG_CONFIG_HOME:-$HOME/.config}/yazi/bookmarks"
    mkdir -p "$(dirname "$bm_file")"
    touch "$bm_file"
    if awk -F'|' -v t="$target" '$0 == t || (NF >= 2 && $2 == t) { found=1; exit } END { exit !found }' "$bm_file" 2>/dev/null; then
        notify "Marcadores" "Ya está guardado: $(basename "$target")"
        exit 0
    fi
    printf '%s\n' "$target" >>"$bm_file"
    notify "Marcador guardado" "$target"
}

cmd_bookmarks() {
    local bm_file="${XDG_CONFIG_HOME:-$HOME/.config}/yazi/bookmarks"
    if [ ! -s "$bm_file" ]; then
        notify "Marcadores" "No hay marcadores aún (usá g B para guardar esta carpeta)."
        exit 0
    fi
    local -a lines=()
    local line
    while IFS= read -r line; do
        case "$line" in
            ""|\#*) continue ;;
            *) lines+=("$line") ;;
        esac
    done <"$bm_file"
    if [ "${#lines[@]}" -eq 0 ]; then
        notify "Marcadores" "No hay marcadores válidos en $bm_file."
        exit 0
    fi
    local pick path
    pick="$(prompt_dmenu "Marcadores: " 10 "${lines[@]}")"
    [ -n "$pick" ] || exit 0
    path="${pick#*|}"
    if [ -d "$path" ]; then
        ya_emit cd "$path"
    else
        notify -u normal "Marcadores" "La ruta no existe: $path"
    fi
}

cmd_recent() {
    local xbel="${XDG_DATA_HOME:-$HOME/.local/share}/recently-used.xbel"
    if [ ! -r "$xbel" ]; then
        notify "Recientes" "No se encontró $xbel."
        exit 0
    fi
    local -a items=()
    mapfile -t items < <(python3 - "$xbel" <<'PY' 2>/dev/null || true
import os, sys, urllib.parse, xml.etree.ElementTree as ET

path = sys.argv[1]
try:
    root = ET.parse(path).getroot()
except Exception:
    sys.exit(0)

entries = []
for bm in root.findall("bookmark"):
    href = bm.get("href", "")
    if not href.startswith("file://"):
        continue
    parsed = urllib.parse.urlparse(href)
    if parsed.netloc not in ("", "localhost"):
        continue
    local = urllib.parse.unquote(parsed.path)
    if not os.path.exists(local):
        continue
    ts = bm.get("modified") or bm.get("visited") or bm.get("added") or ""
    entries.append((ts, local))

entries.sort(key=lambda x: x[0], reverse=True)
seen = set()
count = 0
for _, local in entries:
    if local in seen:
        continue
    seen.add(local)
    print(local)
    count += 1
    if count >= 40:
        break
PY
)
    if [ "${#items[@]}" -eq 0 ]; then
        notify "Recientes" "No hay archivos o carpetas recientes disponibles."
        exit 0
    fi
    local pick
    pick="$(prompt_dmenu "Recientes: " 12 "${items[@]}")"
    [ -n "$pick" ] || exit 0
    if [ -d "$pick" ]; then
        ya_emit cd "$pick"
    elif [ -e "$pick" ]; then
        ya_emit reveal "$pick"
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
    if [ -n "$target" ] && [ -d "$target" ]; then
        ya_emit cd "$target"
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
    checksum)       cmd_checksum "$@" ;;
    bookmarks)      cmd_bookmarks ;;
    bookmark-add)   cmd_bookmark_add "${1:-$PWD}" ;;
    recent)         cmd_recent ;;
    open-terminal)  cmd_open_terminal "${1:-$PWD}" ;;
    open-dev)       cmd_open_dev "${1:-$PWD}" ;;
    trash-empty)    cmd_trash_empty ;;
    set-wallpaper)  cmd_set_wallpaper "${1:-}" ;;
    goto)           cmd_goto "${1:-}" ;;
    *)
        echo "Uso: $0 {copy-uri|drag|compress|extract|props|checksum|bookmarks|bookmark-add|recent|open-terminal|open-dev|trash-empty|set-wallpaper|goto} [args...]" >&2
        exit 2
        ;;
esac
