#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/vm-menu.sh - Gestor interactivo de VMs (Quickemu + QEMU/KVM)
#
# Diseñado para Hyprland (Fuzzel dmenu + kitty), sin daemons permanentes.
# Explora *.conf dentro de ${VMS_DIR:-$HOME/VMs} y permite iniciar, conectar,
# apagar (ACPI o --kill), gestionar snapshots, crear VMs con quickget o desde .iso,
# importar discos existentes (.qcow2/.img) o editar la configuración.
#
# Uso:
#   vm-menu.sh [menu|list|status|start <vm>|stop <vm>|kill <vm>]
# ==============================================================================
set -euo pipefail

VMS_DIR="${VMS_DIR:-$HOME/VMs}"
PROMPT_PREFIX="${VM_PROMPT_PREFIX:-VMs}"
VIRTIO_WIN_URL="https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso"
SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
[ -r "$SCRIPT_DIR/lib-desktop.sh" ] && source "$SCRIPT_DIR/lib-desktop.sh"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "VMs · Quickemu" "$@" 2>/dev/null || true
    fi
}

die() {
    notify -u critical "VMs · Quickemu" "$1"
    printf 'Error: %s\n' "$1" >&2
    exit 1
}

dmenu() {
    local prompt="$1" lines="$2" width="$3"
    shift 3
    [ "$lines" -gt 14 ] && lines=14
    [ "$lines" -lt 2 ] && lines=2
    printf '%s\n' "$@" | fuzzel --dmenu \
        --prompt "$prompt" \
        --width "$width" \
        --lines "$lines" 2>/dev/null || true
}

dmenu_input() {
    local prompt="$1" width="${2:-44}"
    printf '' | fuzzel --dmenu \
        --prompt "$prompt" \
        --width "$width" \
        --lines 0 2>/dev/null || true
}

require_quickemu() {
    command -v quickemu >/dev/null 2>&1 ||
        die "Quickemu no está instalado. Ejecutá 'make virt' en ~/.dotfiles."
}

# Resuelve metadata de una VM leyendo su .conf en subshell aislado,
# imitando exactamente la lógica de /usr/bin/quickemu.
# Salida: vmname|vmdir|disk_img|display|monitor|pid
vm_inspect() {
    local conf="$1"
    local vmname vmdir disk_img display monitor pid=""
    vmname="$(basename "$conf" .conf)"

    eval "$(
        bash -c '
            set -e
            disk_img=""
            disk_format="qcow2"
            display="sdl"
            monitor="socket"
            # shellcheck source=/dev/null
            source "$1" >/dev/null 2>&1 || true
            vmname="$(basename "$1" .conf)"
            if [ -n "$disk_img" ]; then
                vmdir="$(dirname "$disk_img")"
            else
                vmdir="$(cd "$(dirname "$1")" && pwd)/$vmname"
                disk_img="$vmdir/disk.${disk_format:-qcow2}"
            fi
            printf "vmdir=%q\ndisk_img=%q\ndisplay=%q\nmonitor=%q\n" \
                "$vmdir" "$disk_img" "$display" "$monitor"
        ' _ "$conf"
    )"

    local pid_file="$vmdir/$vmname.pid"
    if [ -r "$pid_file" ]; then
        pid="$(head -n 1 "$pid_file" 2>/dev/null || true)"
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
            pid=""
        fi
    fi

    printf '%s|%s|%s|%s|%s|%s\n' "$vmname" "$vmdir" "$disk_img" "$display" "$monitor" "$pid"
}

list_vm_confs() {
    [ -d "$VMS_DIR" ] || return 0
    shopt -s nullglob
    local -a confs=("$VMS_DIR"/*.conf)
    shopt -u nullglob
    if [ "${#confs[@]}" -gt 0 ]; then
        printf '%s\n' "${confs[@]}" | LC_ALL=C sort
    fi
}

__launch() {
    local conf="$1" vmname="$2" log="$3"
    shift 3
    mkdir -p "$(dirname "$log")"
    local rc=0
    quickemu --vm "$conf" "$@" >"$log" 2>&1 || rc=$?
    if [ "$rc" -ne 0 ]; then
        local err
        err="$(tail -n 3 "$log" 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]\+/ /g')"
        notify -u critical "Error al iniciar $vmname (código $rc)" "${err:-Revisá $log}"
        if command -v kitty >/dev/null 2>&1; then
            setsid kitty --title "Error · $vmname" -- bash -c '
                printf "\033[1;31mError al iniciar %s (código %s)\033[0m\n\n" "$1" "$2"
                cat "$3" 2>/dev/null || true
                printf "\n[Presioná cualquier tecla para cerrar]"
                read -rn1 -s _
            ' _ "$vmname" "$rc" "$log" >/dev/null 2>&1 </dev/null &
        fi
        exit "$rc"
    fi
}

launch_quickemu() {
    local conf="$1"
    shift
    local info vmname vmdir disk_img display monitor pid
    info="$(vm_inspect "$conf")"
    IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"

    local launch_log="$vmdir/${vmname}.launch.log"
    local self
    self="$(readlink -f "${BASH_SOURCE[0]}")"
    setsid "$self" __launch "$conf" "$vmname" "$launch_log" "$@" >/dev/null 2>&1 </dev/null &

    notify "VM: $vmname" "Iniciando con Quickemu..."
}

acpi_shutdown_vm() {
    local conf="$1"
    local info vmname vmdir disk_img display monitor pid
    info="$(vm_inspect "$conf")"
    IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"

    local sock="$vmdir/${vmname}-monitor.socket"
    if [ -S "$sock" ] && command -v socat >/dev/null 2>&1; then
        if printf 'system_powerdown\n' | socat -,shut-down "unix-connect:$sock" >/dev/null 2>&1; then
            notify "VM: $vmname" "Señal ACPI de apagado enviada."
            return 0
        fi
    fi

    if quickemu --vm "$conf" --monitor-cmd system_powerdown >/dev/null 2>&1; then
        notify "VM: $vmname" "Señal ACPI de apagado enviada."
    else
        notify -u critical "VM: $vmname" "No se pudo enviar apagado ACPI; probá forzar apagado (--kill)."
    fi
}

kill_vm() {
    local conf="$1"
    local info vmname vmdir disk_img display monitor pid
    info="$(vm_inspect "$conf")"
    IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"

    if quickemu --vm "$conf" --kill >/dev/null 2>&1; then
        notify "VM: $vmname" "Proceso QEMU detenido (--kill)."
    else
        notify -u critical "VM: $vmname" "No se pudo detener la VM."
    fi
}

open_term_hold() {
    local title="$1" cmd="$2"
    command -v kitty >/dev/null 2>&1 || die "No se encontró kitty."
    setsid kitty --title "$title" -- bash -lc \
        "$cmd; rc=\$?; printf '\n[Estado: %s] Presioná cualquier tecla para cerrar...' \"\$rc\"; read -rn1 -s _" \
        >/dev/null 2>&1 </dev/null &
}

open_quickget_shell() {
    mkdir -p "$VMS_DIR"
    command -v kitty >/dev/null 2>&1 || die "No se encontró kitty."
    setsid kitty --title "Quickget · Nueva VM" --directory "$VMS_DIR" -- bash -lc '
        printf "\033[1;36mCrear nueva VM en %s\033[0m\n\n" "'"$VMS_DIR"'"
        printf "Ejemplos:\n"
        printf "  quickget ubuntu 24.04\n"
        printf "  quickget windows 10\n"
        printf "  quickget fedora 41\n"
        printf "  quickget --list | less\n\n"
        exec "${SHELL:-/bin/bash}" -i
    ' >/dev/null 2>&1 </dev/null &
}

expand_tilde() {
    local p="$1"
    if [ "$p" = "~" ]; then
        printf '%s\n' "$HOME"
    elif [ "${p#\~/}" != "$p" ]; then
        printf '%s/%s\n' "$HOME" "${p#\~/}"
    else
        printf '%s\n' "$p"
    fi
}

find_disk_tool() {
    if command -v fd >/dev/null 2>&1; then
        printf 'fd\n'
    elif command -v fdfind >/dev/null 2>&1; then
        printf 'fdfind\n'
    fi
}

list_unconfigured_vm_disks() {
    [ -d "$VMS_DIR" ] || return 0

    local -A used_disks=()
    local c info vmname vmdir disk_img display monitor pid real_disk
    while IFS= read -r c; do
        [ -n "$c" ] || continue
        info="$(vm_inspect "$c")"
        IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"
        [ -n "$disk_img" ] || continue
        real_disk="$(readlink -f "$disk_img" 2>/dev/null || printf '%s' "$disk_img")"
        used_disks["$real_disk"]=1
    done < <(list_vm_confs)

    local f real_f
    while IFS= read -r -d '' f; do
        real_f="$(readlink -f "$f" 2>/dev/null || printf '%s' "$f")"
        [ -n "${used_disks[$real_f]:-}" ] && continue
        printf '%s\n' "$f"
    done < <(find "$VMS_DIR" -maxdepth 3 -type f \( -iname '*.qcow2' -o -iname '*.img' \) -print0 2>/dev/null | LC_ALL=C sort -z)
}

pick_disk_in_home() {
    local fd_bin
    fd_bin="$(find_disk_tool || true)"
    local -a found=()

    if [ -n "$fd_bin" ]; then
        while IFS= read -r f; do
            [ -n "$f" ] && found+=("$f")
        done < <("$fd_bin" --type f --max-depth 5 --exclude '.cache' --exclude '.local/share/Trash' \
            -e qcow2 -e img . "$HOME" 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
    else
        while IFS= read -r f; do
            [ -n "$f" ] && found+=("$f")
        done < <(find "$HOME" -maxdepth 4 -type f \( -iname '*.qcow2' -o -iname '*.img' \) \
            ! -path '*/.cache/*' ! -path '*/.local/share/Trash/*' 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
    fi

    if [ "${#found[@]}" -eq 0 ]; then
        notify "Importar disco" "No se encontraron archivos .qcow2/.img en $HOME."
        return 1
    fi

    local -a display_opts=()
    local item
    for item in "${found[@]}"; do
        display_opts+=("${item/#$HOME\//~/}")
    done

    local picked
    picked="$(dmenu "Elegir imagen en ~: " "${#display_opts[@]}" 64 "${display_opts[@]}")"
    [ -n "$picked" ] || return 1
    expand_tilde "$picked"
}

write_quickemu_conf() {
    local conf_file="$1" guest_os="$2" boot_mode="$3" disk_path="$4" tpm_mode="$5"
    local disk_size="${6:-}" ram="${7:-}" iso_path="${8:-}" fixed_iso="${9:-}"
    local quickemu_bin
    quickemu_bin="$(command -v quickemu || printf '/usr/bin/quickemu')"

    mkdir -p "$(dirname "$conf_file")"
    {
        printf '#!%s --vm\n' "$quickemu_bin"
        printf 'guest_os="%s"\n' "$guest_os"
        printf 'boot="%s"\n' "$boot_mode"
        if [ "$tpm_mode" = "on" ]; then
            printf 'tpm="on"\n'
            printf 'secureboot="off"\n'
        fi
        if [ -n "$disk_size" ]; then
            printf 'disk_size="%s"\n' "$disk_size"
        fi
        if [ -n "$ram" ]; then
            printf 'ram="%s"\n' "$ram"
        fi
        printf 'disk_img="%s"\n' "$disk_path"
        if [ -n "$iso_path" ]; then
            printf 'iso="%s"\n' "$iso_path"
        fi
        if [ -n "$fixed_iso" ]; then
            printf 'fixed_iso="%s"\n' "$fixed_iso"
        fi
    } > "$conf_file"
    chmod u+x "$conf_file"
}

list_isos_in_vms() {
    [ -d "$VMS_DIR" ] || return 0
    find "$VMS_DIR" -maxdepth 2 -type f -iname '*.iso' \
        ! -iname 'virtio-win.iso' ! -iname 'unattended.iso' \
        -print0 2>/dev/null | LC_ALL=C sort -z
}

pick_iso_in_home() {
    local fd_bin
    fd_bin="$(find_disk_tool || true)"
    local -a found=()

    if [ -n "$fd_bin" ]; then
        while IFS= read -r f; do
            [ -n "$f" ] && found+=("$f")
        done < <("$fd_bin" --type f --max-depth 5 --exclude '.cache' --exclude '.local/share/Trash' \
            -e iso . "$HOME" 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
    else
        while IFS= read -r f; do
            [ -n "$f" ] && found+=("$f")
        done < <(find "$HOME" -maxdepth 4 -type f -iname '*.iso' \
            ! -path '*/.cache/*' ! -path '*/.local/share/Trash/*' 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
    fi

    if [ "${#found[@]}" -eq 0 ]; then
        notify "Crear VM desde ISO" "No se encontraron archivos .iso en $HOME."
        return 1
    fi

    local -a display_opts=()
    local item
    for item in "${found[@]}"; do
        display_opts+=("${item/#$HOME\//~/}")
    done

    local picked
    picked="$(dmenu "Elegir ISO en ~: " "${#display_opts[@]}" 64 "${display_opts[@]}")"
    [ -n "$picked" ] || return 1
    expand_tilde "$picked"
}

suggest_vm_name_from_iso() {
    local iso_file="$1" stem lower
    stem="$(basename "$iso_file")"
    stem="${stem%.*}"
    lower="${stem,,}"
    if [[ "$lower" =~ win(dows)?[-_.\ ]*10 ]]; then
        printf 'windows-10\n'
    elif [[ "$lower" =~ win(dows)?[-_.\ ]*11 ]]; then
        printf 'windows-11\n'
    else
        stem="$(sed -E 's/[^A-Za-z0-9._-]+/-/g; s/^-+//; s/-+$//' <<<"$stem")"
        printf '%s\n' "${stem:-nueva-vm}"
    fi
}

create_from_iso_menu() {
    mkdir -p "$VMS_DIR"

    local -a isos=() opts=()
    while IFS= read -r -d '' f; do
        [ -n "$f" ] && isos+=("$f")
    done < <(list_isos_in_vms)

    local f rel sz
    for f in "${isos[@]}"; do
        rel="${f#"$VMS_DIR"/}"
        sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
        if [ -n "$sz" ]; then
            opts+=("󰆧  $rel  [$sz]")
        else
            opts+=("󰆧  $rel")
        fi
    done

    opts+=(
        "󰈞  Buscar .iso en $HOME"
        "󰌌  Escribir ruta del ISO manualmente"
        "󰁍  Volver"
    )

    local src_pick="" src_iso=""
    src_pick="$(dmenu "${PROMPT_PREFIX} · Crear VM desde ISO: " "${#opts[@]}" 64 "${opts[@]}")"
    [ -n "$src_pick" ] || return 0

    case "$src_pick" in
        "󰁍 "*)
            return 0
            ;;
        "󰈞 "*)
            src_iso="$(pick_iso_in_home || true)"
            [ -n "$src_iso" ] || return 0
            ;;
        "󰌌 "*)
            src_iso="$(dmenu_input "Ruta del ISO (ej. ~/VMs/windows10.iso): " 64)"
            [ -n "$src_iso" ] || return 0
            src_iso="$(expand_tilde "$src_iso")"
            ;;
        "󰆧 "*)
            local rel_clean
            rel_clean="$(sed -E 's/^󰆧  (.*)  \[[^]]*\]$/\1/; s/^󰆧  //' <<<"$src_pick")"
            src_iso="$VMS_DIR/$rel_clean"
            ;;
    esac

    if [ ! -f "$src_iso" ]; then
        notify -u critical "Crear VM desde ISO" "No existe el archivo: $src_iso"
        return 0
    fi

    local suggested vmname=""
    suggested="$(suggest_vm_name_from_iso "$src_iso")"

    while true; do
        local name_choice
        name_choice="$(dmenu "Nombre de la VM: " 3 52 \
            "󰄬  Usar: $suggested" \
            "󰌌  Escribir otro nombre" \
            "󰁍  Cancelar")"
        [ -n "$name_choice" ] || return 0
        case "$name_choice" in
            "󰄬 "*) vmname="$suggested" ;;
            "󰌌 "*)
                vmname="$(dmenu_input "Nombre para el .conf (sin espacios): " 48)"
                [ -n "$vmname" ] || return 0
                vmname="${vmname%.conf}"
                vmname="${vmname// /-}"
                ;;
            *) return 0 ;;
        esac

        if [[ ! "$vmname" =~ ^[A-Za-z0-9._-]+$ ]]; then
            notify -u critical "Crear VM desde ISO" "Nombre inválido: '$vmname' (usá letras, números, '-', '_' o '.')."
            continue
        fi

        local target_conf="$VMS_DIR/$vmname.conf"
        if [ -e "$target_conf" ]; then
            local ov_choice
            ov_choice="$(dmenu "$vmname.conf ya existe: " 3 50 \
                "󰒓  Sobrescribir $vmname.conf" \
                "󰌌  Elegir otro nombre" \
                "󰁍  Cancelar")"
            case "$ov_choice" in
                "󰒓 "*) break ;;
                "󰌌 "*) suggested="$vmname"; continue ;;
                *) return 0 ;;
            esac
        else
            break
        fi
    done

    local os_choice guest_os="linux" tpm_mode="off" need_virtio=0 win_ver="w10"
    os_choice="$(dmenu "Sistema operativo ($vmname): " 5 60 \
        "󰍲  Windows 10 (VirtIO + disco 64G)" \
        "󰍲  Windows 11 (VirtIO + TPM + disco 64G)" \
        "󰍲  Windows sin drivers VirtIO (IDE compatibilidad)" \
        "󰌽  Linux (Ubuntu / Debian / Fedora / Arch)" \
        "󰁍  Cancelar")"
    [ -n "$os_choice" ] || return 0

    case "$os_choice" in
        "󰍲  Windows 10"*)
            guest_os="windows"
            need_virtio=1
            win_ver="w10"
            ;;
        "󰍲  Windows 11"*)
            guest_os="windows"
            tpm_mode="on"
            need_virtio=1
            win_ver="w11"
            ;;
        "󰍲  Windows sin drivers VirtIO"*)
            guest_os="windows-server"
            win_ver="w10"
            ;;
        "󰌽  Linux"*)
            guest_os="linux"
            ;;
        *)
            return 0
            ;;
    esac

    local size_choice disk_size="32G"
    if [ "$guest_os" = "windows" ] || [ "$guest_os" = "windows-server" ]; then
        size_choice="$(dmenu "Tamaño del disco ($vmname): " 6 52 \
            "󰋊  64G (recomendado para Windows)" \
            "󰋊  48G" \
            "󰋊  80G" \
            "󰋊  120G" \
            "󰌌  Escribir otro tamaño (ej. 50G)" \
            "󰁍  Cancelar")"
    else
        size_choice="$(dmenu "Tamaño del disco ($vmname): " 6 52 \
            "󰋊  32G (recomendado para Linux)" \
            "󰋊  20G" \
            "󰋊  48G" \
            "󰋊  64G" \
            "󰌌  Escribir otro tamaño (ej. 40G)" \
            "󰁍  Cancelar")"
    fi
    [ -n "$size_choice" ] || return 0

    case "$size_choice" in
        "󰁍 "*) return 0 ;;
        "󰌌 "*)
            disk_size="$(dmenu_input "Tamaño del disco (ej. 64G, 100G): " 44)"
            disk_size="${disk_size^^}"
            disk_size="${disk_size//[[:space:]]/}"
            if [[ ! "$disk_size" =~ ^[0-9]+[GMK]$ ]]; then
                notify -u critical "Crear VM desde ISO" "Tamaño inválido: '$disk_size' (usá ej. 64G)."
                return 0
            fi
            ;;
        *)
            disk_size="$(awk '{print $2}' <<<"$size_choice")"
            ;;
    esac

    local ram_choice ram_size=""
    if [ "$guest_os" = "windows" ] || [ "$guest_os" = "windows-server" ]; then
        ram_choice="$(dmenu "Memoria RAM ($vmname): " 6 50 \
            "󰒓  4G (mínimo recomendado Windows)" \
            "󰒓  6G" \
            "󰒓  8G" \
            "󰒓  Auto (definida por Quickemu)" \
            "󰌌  Escribir otro valor (ej. 5G)" \
            "󰁍  Cancelar")"
    else
        ram_choice="$(dmenu "Memoria RAM ($vmname): " 6 50 \
            "󰒓  Auto (definida por Quickemu)" \
            "󰒓  2G" \
            "󰒓  4G" \
            "󰒓  6G" \
            "󰌌  Escribir otro valor (ej. 8G)" \
            "󰁍  Cancelar")"
    fi
    [ -n "$ram_choice" ] || return 0

    case "$ram_choice" in
        "󰁍 "*) return 0 ;;
        "󰒓  Auto"*) ram_size="" ;;
        "󰌌 "*)
            ram_size="$(dmenu_input "RAM (ej. 4G, 6G, 4096M): " 44)"
            ram_size="${ram_size^^}"
            ram_size="${ram_size//[[:space:]]/}"
            if [[ ! "$ram_size" =~ ^[0-9]+[GM]$ ]]; then
                notify -u critical "Crear VM desde ISO" "RAM inválida: '$ram_size' (usá ej. 4G)."
                return 0
            fi
            ;;
        *)
            ram_size="$(awk '{print $2}' <<<"$ram_choice")"
            ;;
    esac

    local boot_choice boot_mode="efi"
    boot_choice="$(dmenu "Modo de arranque ($vmname): " 3 56 \
        "󰒓  UEFI (recomendado)" \
        "󰒓  Legacy BIOS (ISOs / sistemas antiguos)" \
        "󰁍  Cancelar")"
    [ -n "$boot_choice" ] || return 0

    case "$boot_choice" in
        "󰒓  UEFI"*) boot_mode="efi" ;;
        "󰒓  Legacy BIOS"*) boot_mode="legacy" ;;
        *) return 0 ;;
    esac

    local target_dir="$VMS_DIR/$vmname"
    local final_disk="$target_dir/disk.qcow2"
    local target_conf="$VMS_DIR/$vmname.conf"
    local fixed_iso="" virtio_action="none"

    if [ "$need_virtio" -eq 1 ]; then
        if [ -f "$target_dir/virtio-win.iso" ]; then
            fixed_iso="$target_dir/virtio-win.iso"
            virtio_action="existing"
        else
            local -a v_opts=()
            if [ -f "$VMS_DIR/virtio-win.iso" ]; then
                v_opts+=("󰄬  Reusar $VMS_DIR/virtio-win.iso")
            fi
            v_opts+=(
                "󰆞  Descargar virtio-win.iso (recomendado)"
                "󰈙  Sin virtio-win.iso (manual)"
                "󰁍  Cancelar"
            )
            local v_choice
            v_choice="$(dmenu "Drivers VirtIO para Windows ($vmname): " "${#v_opts[@]}" 58 "${v_opts[@]}")"
            [ -n "$v_choice" ] || return 0
            case "$v_choice" in
                "󰄬 "*)
                    fixed_iso="$VMS_DIR/virtio-win.iso"
                    virtio_action="existing"
                    ;;
                "󰆞 "*)
                    fixed_iso="$target_dir/virtio-win.iso"
                    virtio_action="download"
                    ;;
                "󰈙 "*)
                    fixed_iso=""
                    virtio_action="none"
                    ;;
                *)
                    return 0
                    ;;
            esac
        fi
    fi

    local iso_action="keep" final_iso="$src_iso"
    local src_real target_dir_real dest_iso
    src_real="$(readlink -f "$src_iso" 2>/dev/null || printf '%s' "$src_iso")"
    target_dir_real="$(readlink -f "$target_dir" 2>/dev/null || printf '%s' "$target_dir")"
    dest_iso="$target_dir/$(basename "$src_iso")"

    if [ "$(dirname "$src_real")" != "$target_dir_real" ]; then
        local loc_choice
        loc_choice="$(dmenu "Ubicación de la ISO: " 4 62 \
            "󰌷  Usar en su ruta actual (sin mover ni copiar)" \
            "󰉋  Mover a $vmname/$(basename "$src_iso")" \
            "󰆏  Copiar a $vmname/$(basename "$src_iso")" \
            "󰁍  Cancelar")"
        [ -n "$loc_choice" ] || return 0

        case "$loc_choice" in
            "󰌷 "*)
                iso_action="keep"
                final_iso="$src_iso"
                ;;
            "󰉋 "*)
                if [ -e "$dest_iso" ]; then
                    notify -u critical "Crear VM desde ISO" "Ya existe $dest_iso"
                    return 0
                fi
                iso_action="move"
                final_iso="$dest_iso"
                ;;
            "󰆏 "*)
                if [ -e "$dest_iso" ]; then
                    notify -u critical "Crear VM desde ISO" "Ya existe $dest_iso"
                    return 0
                fi
                iso_action="copy"
                final_iso="$dest_iso"
                ;;
            *)
                return 0
                ;;
        esac
    fi

    if [ "$iso_action" = "copy" ] || [ "$virtio_action" = "download" ]; then
        command -v kitty >/dev/null 2>&1 || die "No se encontró kitty para mostrar progreso."
        local self
        self="$(readlink -f "${BASH_SOURCE[0]}")"
        setsid kitty --title "Crear VM · $vmname" -- bash -c '
            set -uo pipefail
            src_iso="$1" final_iso="$2" iso_action="$3" target_dir="$4"
            virtio_action="$5" virtio_url="$6" fixed_iso="$7"
            conf="$8" self="$9" gos="${10}" bmode="${11}"
            disk_img="${12}" tmode="${13}" dsize="${14}" ram="${15}"
            vname="${16}" win_ver="${17}"

            finish() {
                local rc=$?
                if [ "$rc" -ne 0 ]; then
                    printf "\n\033[1;31m✘ Error (código %s). No se modificó %s.\033[0m\n" "$rc" "$conf"
                    command -v notify-send >/dev/null 2>&1 && \
                        notify-send -u critical -a "VMs · Quickemu" "Error creando VM: $vname" "Revisá la terminal." 2>/dev/null || true
                fi
                printf "\nPresioná cualquier tecla para cerrar..."
                read -rn1 -s _
                exit "$rc"
            }
            trap finish EXIT
            set -e

            mkdir -p "$target_dir"

            if [ "$iso_action" = "copy" ]; then
                printf "==> Copiando ISO a %s...\n" "$final_iso"
                cp --reflink=auto -v "$src_iso" "$final_iso"
            elif [ "$iso_action" = "move" ]; then
                printf "==> Moviendo ISO a %s...\n" "$final_iso"
                mv -v "$src_iso" "$final_iso"
            fi

            if [ "$virtio_action" = "download" ]; then
                printf "\n==> Descargando virtio-win.iso...\n"
                tmp_virtio="${fixed_iso}.part"
                if command -v curl >/dev/null 2>&1; then
                    curl -fL --progress-bar -o "$tmp_virtio" "$virtio_url"
                elif command -v wget >/dev/null 2>&1; then
                    wget -O "$tmp_virtio" "$virtio_url"
                else
                    printf "ERROR: No se encontró curl ni wget para descargar virtio-win.iso.\n" >&2
                    exit 1
                fi
                mv -f "$tmp_virtio" "$fixed_iso"
            fi

            "$self" __write-conf "$conf" "$gos" "$bmode" "$disk_img" "$tmode" "$dsize" "$ram" "$final_iso" "$fixed_iso"
            command -v notify-send >/dev/null 2>&1 && \
                notify-send -a "VMs · Quickemu" "VM creada: $vname" "$conf ($dsize · $bmode)" 2>/dev/null || true

            printf "\n\033[1;32m✔ VM creada: %s\033[0m\n" "$conf"
            printf "  Arrancar: quickemu --vm %q\n" "$conf"
            if [ -n "$fixed_iso" ] && [ "$gos" = "windows" ]; then
                printf "\n  \033[1;36mNota para instalar Windows:\033[0m\n"
                printf "  Si no aparece el disco, pulsá \"Cargar controlador\" y elegí:\n"
                printf "    Disco VirtIO: E:\\viostor\\%s\\amd64  (o E:\\amd64\\%s)\n" "$win_ver" "$win_ver"
                printf "    Red VirtIO:   E:\\NetKVM\\%s\\amd64\n" "$win_ver"
            fi
        ' _ "$src_iso" "$final_iso" "$iso_action" "$target_dir" \
            "$virtio_action" "$VIRTIO_WIN_URL" "$fixed_iso" \
            "$target_conf" "$self" "$guest_os" "$boot_mode" \
            "$final_disk" "$tpm_mode" "$disk_size" "$ram_size" \
            "$vmname" "$win_ver" >/dev/null 2>&1 </dev/null &
        notify "Creando VM ($vmname)" "Preparando ISO/drivers en terminal..."
        exit 0
    fi

    if [ "$iso_action" = "move" ]; then
        mkdir -p "$target_dir"
        mv "$src_iso" "$final_iso"
    fi

    write_quickemu_conf "$target_conf" "$guest_os" "$boot_mode" "$final_disk" "$tpm_mode" \
        "$disk_size" "$ram_size" "$final_iso" "$fixed_iso"
    notify "VM creada: $vmname" "$final_iso ($guest_os · $boot_mode · $disk_size)"
    menu_vm_actions "$target_conf"
}

import_disk_menu() {
    mkdir -p "$VMS_DIR"

    local -a unconfigured=() opts=()
    while IFS= read -r d; do
        [ -n "$d" ] && unconfigured+=("$d")
    done < <(list_unconfigured_vm_disks)

    local d rel sz
    for d in "${unconfigured[@]}"; do
        rel="${d#"$VMS_DIR"/}"
        sz="$(du -h "$d" 2>/dev/null | awk '{print $1}' || true)"
        if [ -n "$sz" ]; then
            opts+=("󰋊  $rel  [$sz]")
        else
            opts+=("󰋊  $rel")
        fi
    done

    opts+=(
        "󰈞  Buscar .qcow2 / .img en $HOME"
        "󰌌  Escribir ruta de disco manualmente"
        "󰁍  Volver"
    )

    local src_pick="" src_disk=""
    src_pick="$(dmenu "${PROMPT_PREFIX} · Importar disco: " "${#opts[@]}" 64 "${opts[@]}")"
    [ -n "$src_pick" ] || return 0

    case "$src_pick" in
        "󰁍 "*)
            return 0
            ;;
        "󰈞 "*)
            src_disk="$(pick_disk_in_home || true)"
            [ -n "$src_disk" ] || return 0
            ;;
        "󰌌 "*)
            src_disk="$(dmenu_input "Ruta del disco (ej. ~/VMs/win10/disk.qcow2): " 64)"
            [ -n "$src_disk" ] || return 0
            src_disk="$(expand_tilde "$src_disk")"
            ;;
        "󰋊 "*)
            local rel_clean
            rel_clean="$(sed -E 's/^󰋊  (.*)  \[[^]]*\]$/\1/; s/^󰋊  //' <<<"$src_pick")"
            src_disk="$VMS_DIR/$rel_clean"
            ;;
    esac

    if [ ! -f "$src_disk" ]; then
        notify -u critical "Importar disco" "No existe el archivo: $src_disk"
        return 0
    fi

    # Sugerir nombre a partir del subdirectorio en $VMS_DIR o del nombre del archivo.
    local suggested="" parent_dir stem
    parent_dir="$(dirname "$src_disk")"
    stem="$(basename "$src_disk")"
    stem="${stem%.*}"
    if [[ "$parent_dir" == "$VMS_DIR"/* ]] && [ "$parent_dir" != "$VMS_DIR" ]; then
        suggested="$(basename "$parent_dir")"
    else
        suggested="$stem"
    fi
    suggested="${suggested// /-}"

    local vmname=""
    while true; do
        local name_choice
        name_choice="$(dmenu "Nombre de la VM: " 3 52 \
            "󰄬  Usar: $suggested" \
            "󰌌  Escribir otro nombre" \
            "󰁍  Cancelar")"
        [ -n "$name_choice" ] || return 0
        case "$name_choice" in
            "󰄬 "*) vmname="$suggested" ;;
            "󰌌 "*)
                vmname="$(dmenu_input "Nombre para el .conf (sin espacios): " 48)"
                [ -n "$vmname" ] || return 0
                vmname="${vmname%.conf}"
                vmname="${vmname// /-}"
                ;;
            *) return 0 ;;
        esac

        if [[ ! "$vmname" =~ ^[A-Za-z0-9._-]+$ ]]; then
            notify -u critical "Importar disco" "Nombre inválido: '$vmname' (usá letras, números, '-', '_' o '.')."
            continue
        fi

        local target_conf="$VMS_DIR/$vmname.conf"
        if [ -e "$target_conf" ]; then
            local ov_choice
            ov_choice="$(dmenu "$vmname.conf ya existe: " 3 50 \
                "󰒓  Sobrescribir $vmname.conf" \
                "󰌌  Elegir otro nombre" \
                "󰁍  Cancelar")"
            case "$ov_choice" in
                "󰒓 "*) break ;;
                "󰌌 "*) suggested="$vmname"; continue ;;
                *) return 0 ;;
            esac
        else
            break
        fi
    done

    local os_choice guest_os="linux" tpm_mode="off"
    os_choice="$(dmenu "Sistema operativo del disco ($vmname): " 5 58 \
        "󰍲  Windows 10 (VirtIO · estándar Quickemu)" \
        "󰍲  Windows 11 (VirtIO + TPM)" \
        "󰍲  Windows sin drivers VirtIO (IDE compatibilidad)" \
        "󰌽  Linux (Ubuntu / Debian / Fedora / Arch)" \
        "󰁍  Cancelar")"
    [ -n "$os_choice" ] || return 0

    case "$os_choice" in
        "󰍲  Windows 10"*)
            guest_os="windows"
            ;;
        "󰍲  Windows 11"*)
            guest_os="windows"
            tpm_mode="on"
            ;;
        "󰍲  Windows sin drivers VirtIO"*)
            guest_os="windows-server"
            ;;
        "󰌽  Linux"*)
            guest_os="linux"
            ;;
        *)
            return 0
            ;;
    esac

    local boot_choice boot_mode="efi"
    boot_choice="$(dmenu "Modo de arranque ($vmname): " 3 56 \
        "󰒓  UEFI (recomendado para discos GPT modernos)" \
        "󰒓  Legacy BIOS (discos MBR / instalaciones antiguas)" \
        "󰁍  Cancelar")"
    [ -n "$boot_choice" ] || return 0

    case "$boot_choice" in
        "󰒓  UEFI"*) boot_mode="efi" ;;
        "󰒓  Legacy BIOS"*) boot_mode="legacy" ;;
        *) return 0 ;;
    esac

    local final_disk="$src_disk"
    local target_dir="$VMS_DIR/$vmname"
    local src_real target_dir_real
    src_real="$(readlink -f "$src_disk" 2>/dev/null || printf '%s' "$src_disk")"
    target_dir_real="$(readlink -f "$target_dir" 2>/dev/null || printf '%s' "$target_dir")"

    if [ "$(dirname "$src_real")" != "$target_dir_real" ]; then
        local loc_choice dest_disk
        dest_disk="$target_dir/$(basename "$src_disk")"
        loc_choice="$(dmenu "Ubicación de la imagen: " 4 62 \
            "󰌷  Usar en su ruta actual (sin mover ni copiar)" \
            "󰉋  Mover a $vmname/$(basename "$src_disk")" \
            "󰆏  Copiar a $vmname/$(basename "$src_disk")" \
            "󰁍  Cancelar")"
        [ -n "$loc_choice" ] || return 0

        case "$loc_choice" in
            "󰌷 "*)
                final_disk="$src_disk"
                ;;
            "󰉋 "*)
                mkdir -p "$target_dir"
                if [ -e "$dest_disk" ]; then
                    notify -u critical "Importar disco" "Ya existe $dest_disk"
                    return 0
                fi
                mv "$src_disk" "$dest_disk"
                final_disk="$dest_disk"
                ;;
            "󰆏 "*)
                mkdir -p "$target_dir"
                if [ -e "$dest_disk" ]; then
                    notify -u critical "Importar disco" "Ya existe $dest_disk"
                    return 0
                fi
                command -v kitty >/dev/null 2>&1 || die "No se encontró kitty para mostrar progreso de copia."
                local self
                self="$(readlink -f "${BASH_SOURCE[0]}")"
                setsid kitty --title "Importar · $vmname" -- bash -c '
                    set -euo pipefail
                    src="$1" dest="$2" conf="$3" self="$4" gos="$5" bmode="$6" tmode="$7" vname="$8"
                    printf "Copiando imagen a %s...\n" "$dest"
                    cp --reflink=auto -v "$src" "$dest"
                    "$self" __write-conf "$conf" "$gos" "$bmode" "$dest" "$tmode"
                    command -v notify-send >/dev/null 2>&1 && \
                        notify-send -a "VMs · Quickemu" "VM importada: $vname" "$dest" 2>/dev/null || true
                    printf "\n✔ Listo. Presioná cualquier tecla para cerrar..."
                    read -rn1 -s _
                ' _ "$src_disk" "$dest_disk" "$VMS_DIR/$vmname.conf" "$self" \
                    "$guest_os" "$boot_mode" "$tpm_mode" "$vmname" >/dev/null 2>&1 </dev/null &
                notify "Importando disco ($vmname)" "Copiando imagen en terminal..."
                exit 0
                ;;
            *)
                return 0
                ;;
        esac
    fi

    local target_conf="$VMS_DIR/$vmname.conf"
    write_quickemu_conf "$target_conf" "$guest_os" "$boot_mode" "$final_disk" "$tpm_mode"
    notify "VM importada: $vmname" "$final_disk ($guest_os · $boot_mode)"
    menu_vm_actions "$target_conf"
}

menu_snapshots() {
    local conf="$1" vmname="$2" disk_img="$3"
    if [ ! -e "$disk_img" ]; then
        notify -u critical "Snapshots · $vmname" "No existe el disco: $disk_img"
        return 0
    fi

    while true; do
        local -a opts=(
            "󰐕  Crear snapshot nuevo"
            "󰋼  Ver detalle en terminal (qemu-img info)"
        )

        if command -v qemu-img >/dev/null 2>&1; then
            while IFS= read -r line; do
                [ -n "$line" ] || continue
                # qemu-img snapshot -l: ID  TAG  VM_SIZE (num unit)  DATE  TIME  VM_CLOCK ...
                local tag snap_dt
                tag="$(awk '{print $2}' <<<"$line")"
                snap_dt="$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}' <<<"$line" | head -n1 || true)"
                [ -n "$tag" ] || continue
                if [ -n "$snap_dt" ]; then
                    opts+=("󰁯  Restaurar: $tag ($snap_dt)")
                else
                    opts+=("󰁯  Restaurar: $tag")
                fi
            done < <(qemu-img snapshot -l "$disk_img" 2>/dev/null | tail -n +3 || true)
        fi

        opts+=("󰁍  Volver")

        local choice
        choice="$(dmenu "${PROMPT_PREFIX} · $vmname · Snapshots: " "${#opts[@]}" 54 "${opts[@]}")"
        [ -n "$choice" ] || exit 0

        case "$choice" in
            "󰐕 "*)
                local new_tag
                new_tag="$(dmenu_input "Nombre del snapshot (ej. pre-update): " 46)"
                [ -n "$new_tag" ] || continue
                new_tag="${new_tag// /_}"
                open_term_hold "Snapshot · $vmname" \
                    "quickemu --vm $(printf '%q' "$conf") --snapshot create $(printf '%q' "$new_tag")"
                return 0
                ;;
            "󰋼 "*)
                open_term_hold "Snapshots · $vmname" \
                    "quickemu --vm $(printf '%q' "$conf") --snapshot info"
                return 0
                ;;
            "󰁯  Restaurar: "*)
                local chosen_tag
                chosen_tag="$(sed -E 's/^󰁯  Restaurar: (.*)( \([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\))$/\1/; s/^󰁯  Restaurar: //' <<<"$choice")"
                local confirm
                confirm="$(dmenu "¿Restaurar '$chosen_tag' en $vmname?: " 2 46 \
                    "󰁯  Sí, restaurar '$chosen_tag'" \
                    "󰁍  Cancelar")"
                if [[ "$confirm" == "󰁯 "* ]]; then
                    open_term_hold "Restaurar snapshot · $vmname" \
                        "quickemu --vm $(printf '%q' "$conf") --snapshot apply $(printf '%q' "$chosen_tag")"
                    return 0
                fi
                ;;
            "󰁍 "*)
                return 0
                ;;
        esac
    done
}

menu_vm_actions() {
    local conf="$1"
    local info vmname vmdir disk_img display monitor pid

    while true; do
        # Refrescar PID en cada iteración del submenú
        info="$(vm_inspect "$conf")"
        IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"

        local -a opts=()
        if [ -n "$pid" ]; then
            opts+=(
                "󰓦  Conectar visor / abrir ventana (PID $pid)"
                "󰐥  Apagar limpio (ACPI system_powerdown)"
                "󰅖  Forzar apagado (--kill)"
            )
            if [ -f "$vmdir/$vmname.log" ]; then
                opts+=("󰜷  Ver log de QEMU en vivo")
            fi
            opts+=(
                "󰒓  Editar configuración ($vmname.conf)"
                "󰁍  Volver"
            )

            local choice
            choice="$(dmenu "${PROMPT_PREFIX} · $vmname [CORRIENDO]: " "${#opts[@]}" 52 "${opts[@]}")"
            [ -n "$choice" ] || exit 0

            case "$choice" in
                "󰓦 "*) launch_quickemu "$conf"; exit 0 ;;
                "󰐥 "*) acpi_shutdown_vm "$conf"; exit 0 ;;
                "󰅖 "*) kill_vm "$conf"; exit 0 ;;
                "󰜷 "*)
                    setsid kitty --title "Log · $vmname" -- tail -n 80 -f "$vmdir/$vmname.log" \
                        >/dev/null 2>&1 </dev/null &
                    exit 0
                    ;;
                "󰒓 "*)
                    setsid kitty --title "Config · $vmname.conf" -- "${EDITOR:-nvim}" "$conf" \
                        >/dev/null 2>&1 </dev/null &
                    exit 0
                    ;;
                "󰁍 "*) return 0 ;;
            esac
        else
            opts+=(
                "󰐊  Iniciar VM (config: $display)"
                "󰓦  Iniciar con SPICE (qxl-vga · spicy)"
                "󰔟  Iniciar temporal sin guardar cambios (--status-quo)"
                "󰆓  Snapshots (ver / crear / restaurar)"
                "󰒓  Editar configuración ($vmname.conf)"
            )
            if [ -f "$vmdir/$vmname.log" ] || [ -f "$vmdir/$vmname.launch.log" ]; then
                opts+=("󰜷  Ver último log")
            fi
            opts+=("󰁍  Volver")

            local choice
            choice="$(dmenu "${PROMPT_PREFIX} · $vmname [APAGADA]: " "${#opts[@]}" 56 "${opts[@]}")"
            [ -n "$choice" ] || exit 0

            case "$choice" in
                "󰐊 "*) launch_quickemu "$conf"; exit 0 ;;
                "󰓦 "*) launch_quickemu "$conf" --display spice; exit 0 ;;
                "󰔟 "*) launch_quickemu "$conf" --status-quo; exit 0 ;;
                "󰆓 "*) menu_snapshots "$conf" "$vmname" "$disk_img" ;;
                "󰒓 "*)
                    setsid kitty --title "Config · $vmname.conf" -- "${EDITOR:-nvim}" "$conf" \
                        >/dev/null 2>&1 </dev/null &
                    exit 0
                    ;;
                "󰜷 "*)
                    local log_cmd=""
                    if [ -f "$vmdir/$vmname.launch.log" ]; then
                        log_cmd+="printf '=== Launch log ===\n'; cat $(printf '%q' "$vmdir/$vmname.launch.log"); printf '\n'"
                    fi
                    if [ -f "$vmdir/$vmname.log" ]; then
                        [ -n "$log_cmd" ] && log_cmd+="; "
                        log_cmd+="printf '=== QEMU log ===\n'; cat $(printf '%q' "$vmdir/$vmname.log")"
                    fi
                    open_term_hold "Log · $vmname" "$log_cmd"
                    exit 0
                    ;;
                "󰁍 "*) return 0 ;;
            esac
        fi
    done
}

menu_main() {
    command -v fuzzel >/dev/null 2>&1 || die "Fuzzel no está instalado."
    require_quickemu

    while true; do
        local -a confs=() opts=()
        while IFS= read -r c; do
            [ -n "$c" ] || continue
            confs+=("$c")
        done < <(list_vm_confs)

        for c in "${confs[@]}"; do
            local info vmname vmdir disk_img display monitor pid
            info="$(vm_inspect "$c")"
            IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"
            if [ -n "$pid" ]; then
                opts+=("󰐊  $vmname  [CORRIENDO · PID $pid]")
            else
                opts+=("󰍹  $vmname  [APAGADA]")
            fi
        done

        opts+=(
            "󰐕  Nueva VM (quickget en terminal)"
            "󰆧  Crear VM desde ISO (.iso)"
            "󰋊  Importar disco existente (.qcow2)"
            "󰉋  Abrir carpeta de VMs ($VMS_DIR)"
        )
        if [ "${#confs[@]}" -eq 0 ]; then
            opts+=("󰒍  Comprobar entorno KVM/Quickemu")
        fi

        local choice
        choice="$(dmenu "${PROMPT_PREFIX}: " "${#opts[@]}" 54 "${opts[@]}")"
        [ -n "$choice" ] || exit 0

        case "$choice" in
            "󰐕 "*)
                open_quickget_shell
                exit 0
                ;;
            "󰆧 "*)
                create_from_iso_menu
                ;;
            "󰋊 "*)
                import_disk_menu
                ;;
            "󰉋 "*)
                mkdir -p "$VMS_DIR"
                setsid xdg-open "$VMS_DIR" >/dev/null 2>&1 </dev/null &
                exit 0
                ;;
            "󰒍 "*)
                open_term_hold "Verificación Quickemu/KVM" \
                    "bash \"${DOTFILES_DIR:-$HOME/.dotfiles}/scripts/virt.sh\" --check"
                exit 0
                ;;
            *)
                local chosen_name
                chosen_name="$(sed -E 's/^(󰐊|󰍹)  (.*)  \[[^]]*\]$/\2/' <<<"$choice")"
                local target_conf="$VMS_DIR/$chosen_name.conf"
                if [ -f "$target_conf" ]; then
                    menu_vm_actions "$target_conf"
                else
                    notify -u critical "VMs" "No se encontró $target_conf"
                fi
                ;;
        esac
    done
}

cli_list() {
    local -a confs=()
    while IFS= read -r c; do
        [ -n "$c" ] && confs+=("$c")
    done < <(list_vm_confs)

    if [ "${#confs[@]}" -eq 0 ]; then
        printf 'No hay VMs (.conf) en %s\n' "$VMS_DIR"
        return 0
    fi

    for c in "${confs[@]}"; do
        local info vmname vmdir disk_img display monitor pid
        info="$(vm_inspect "$c")"
        IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"
        if [ -n "$pid" ]; then
            printf '%-20s CORRIENDO (PID %s)  %s\n' "$vmname" "$pid" "$disk_img"
        else
            printf '%-20s APAGADA               %s\n' "$vmname" "$disk_img"
        fi
    done
}

cli_json_list() {
    local available="false"
    command -v quickemu >/dev/null 2>&1 && available="true"

    local lines=""
    local -a confs=()
    while IFS= read -r c; do
        [ -n "$c" ] && confs+=("$c")
    done < <(list_vm_confs)

    local c info vmname vmdir disk_img display monitor pid
    local disk_exists has_log has_launch_log running
    for c in "${confs[@]}"; do
        info="$(vm_inspect "$c")"
        IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"
        disk_exists="0"
        [ -e "$disk_img" ] && disk_exists="1"
        has_log="0"
        [ -f "$vmdir/$vmname.log" ] && has_log="1"
        has_launch_log="0"
        [ -f "$vmdir/$vmname.launch.log" ] && has_launch_log="1"
        running="0"
        [ -n "$pid" ] && running="1"
        lines+="${vmname}"$'\t'"${c}"$'\t'"${vmdir}"$'\t'"${disk_img}"$'\t'"${disk_exists}"$'\t'"${display}"$'\t'"${monitor}"$'\t'"${pid}"$'\t'"${running}"$'\t'"${has_log}"$'\t'"${has_launch_log}"$'\n'
    done

    python3 -c '
import json, os, sys
avail = (sys.argv[1] == "true")
vms_dir = sys.argv[2]
raw = sys.argv[3]
vms = []
for ln in raw.splitlines():
    if not ln:
        continue
    p = ln.split("\t")
    if len(p) < 11:
        continue
    vms.append({
        "name": p[0],
        "conf": p[1],
        "vmdir": p[2],
        "diskImg": p[3],
        "diskExists": p[4] == "1",
        "display": p[5],
        "monitor": p[6],
        "pid": p[7],
        "running": p[8] == "1",
        "hasLog": p[9] == "1",
        "hasLaunchLog": p[10] == "1",
    })
print(json.dumps({
    "available": avail,
    "vmsDir": vms_dir,
    "hasVirtioShared": os.path.isfile(os.path.join(vms_dir, "virtio-win.iso")),
    "vms": vms,
}, ensure_ascii=False))
' "$available" "$VMS_DIR" "$lines"
}

cli_json_snapshots() {
    local name="${1%.conf}"
    local conf="$VMS_DIR/$name.conf"
    [ -f "$conf" ] || { printf '{"error":"No existe %s","snapshots":[]}\n' "$name"; return 0; }
    local info vmname vmdir disk_img display monitor pid
    info="$(vm_inspect "$conf")"
    IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"

    local raw=""
    if [ -e "$disk_img" ] && command -v qemu-img >/dev/null 2>&1; then
        raw="$(qemu-img snapshot -l "$disk_img" 2>/dev/null | tail -n +3 || true)"
    fi

    python3 -c '
import json, os, re, sys
vmname, disk_img, raw = sys.argv[1], sys.argv[2], sys.argv[3]
snaps = []
for ln in raw.splitlines():
    ln = ln.strip()
    if not ln:
        continue
    parts = ln.split()
    if len(parts) < 2:
        continue
    tag = parts[1]
    m = re.search(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}", ln)
    snaps.append({"tag": tag, "date": m.group(0) if m else ""})
print(json.dumps({
    "name": vmname,
    "diskImg": disk_img,
    "diskExists": os.path.exists(disk_img),
    "snapshots": snaps,
}, ensure_ascii=False))
' "$vmname" "$disk_img" "$raw"
}

cli_json_isos() {
    local scope="${1:-vms}"
    local raw="" f rel sz suggested
    if [ "$scope" = "--home" ] || [ "$scope" = "home" ]; then
        local fd_bin
        fd_bin="$(find_disk_tool || true)"
        if [ -n "$fd_bin" ]; then
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
                suggested="$(suggest_vm_name_from_iso "$f")"
                rel="${f/#$HOME\//~/}"
                raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
            done < <("$fd_bin" --type f --max-depth 5 --exclude '.cache' --exclude '.local/share/Trash' \
                -e iso . "$HOME" 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
        else
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
                suggested="$(suggest_vm_name_from_iso "$f")"
                rel="${f/#$HOME\//~/}"
                raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
            done < <(find "$HOME" -maxdepth 4 -type f -iname '*.iso' \
                ! -path '*/.cache/*' ! -path '*/.local/share/Trash/*' 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
        fi
    else
        while IFS= read -r -d '' f; do
            [ -n "$f" ] || continue
            sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
            suggested="$(suggest_vm_name_from_iso "$f")"
            rel="${f#"$VMS_DIR"/}"
            raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
        done < <(list_isos_in_vms)
    fi

    python3 -c '
import json, sys
items = []
for ln in sys.argv[1].splitlines():
    p = ln.split("\t")
    if len(p) < 4:
        continue
    items.append({"path": p[0], "label": p[1], "size": p[2], "suggested": p[3]})
print(json.dumps({"items": items}, ensure_ascii=False))
' "$raw"
}

cli_json_disks() {
    local scope="${1:-vms}"
    local raw="" f rel sz parent_dir stem suggested
    suggest_disk_name() {
        parent_dir="$(dirname "$1")"
        stem="$(basename "$1")"
        stem="${stem%.*}"
        if [[ "$parent_dir" == "$VMS_DIR"/* ]] && [ "$parent_dir" != "$VMS_DIR" ]; then
            suggested="$(basename "$parent_dir")"
        else
            suggested="$stem"
        fi
        printf '%s\n' "${suggested// /-}"
    }

    if [ "$scope" = "--home" ] || [ "$scope" = "home" ]; then
        local fd_bin
        fd_bin="$(find_disk_tool || true)"
        if [ -n "$fd_bin" ]; then
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
                suggested="$(suggest_disk_name "$f")"
                rel="${f/#$HOME\//~/}"
                raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
            done < <("$fd_bin" --type f --max-depth 5 --exclude '.cache' --exclude '.local/share/Trash' \
                -e qcow2 -e img . "$HOME" 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
        else
            while IFS= read -r f; do
                [ -n "$f" ] || continue
                sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
                suggested="$(suggest_disk_name "$f")"
                rel="${f/#$HOME\//~/}"
                raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
            done < <(find "$HOME" -maxdepth 4 -type f \( -iname '*.qcow2' -o -iname '*.img' \) \
                ! -path '*/.cache/*' ! -path '*/.local/share/Trash/*' 2>/dev/null | LC_ALL=C sort | head -n 40 || true)
        fi
    else
        while IFS= read -r f; do
            [ -n "$f" ] || continue
            sz="$(du -h "$f" 2>/dev/null | awk '{print $1}' || true)"
            suggested="$(suggest_disk_name "$f")"
            rel="${f#"$VMS_DIR"/}"
            raw+="${f}"$'\t'"${rel}"$'\t'"${sz}"$'\t'"${suggested}"$'\n'
        done < <(list_unconfigured_vm_disks)
    fi

    python3 -c '
import json, sys
items = []
for ln in sys.argv[1].splitlines():
    p = ln.split("\t")
    if len(p) < 4:
        continue
    items.append({"path": p[0], "label": p[1], "size": p[2], "suggested": p[3]})
print(json.dumps({"items": items}, ensure_ascii=False))
' "$raw"
}

cli_create_from_iso() {
    # Args: <iso> <name> <os_preset> <disk_size> <ram_size> <boot_mode> <virtio_action> <iso_action>
    local src_iso raw_name os_preset disk_size ram_size boot_mode virtio_action iso_action
    src_iso="$(expand_tilde "${1:-}")"
    raw_name="${2:-}"
    os_preset="${3:-linux}"
    disk_size="${4:-32G}"
    ram_size="${5:-}"
    boot_mode="${6:-efi}"
    virtio_action="${7:-none}"
    iso_action="${8:-keep}"

    [ -f "$src_iso" ] || die "No existe el archivo ISO: $src_iso"
    local vmname="${raw_name%.conf}"
    vmname="${vmname// /-}"
    [[ "$vmname" =~ ^[A-Za-z0-9._-]+$ ]] || die "Nombre inválido: '$vmname'"
    disk_size="${disk_size^^}"
    disk_size="${disk_size//[[:space:]]/}"
    [[ "$disk_size" =~ ^[0-9]+[GMK]$ ]] || die "Tamaño de disco inválido: '$disk_size'"
    if [ -n "$ram_size" ] && [ "${ram_size,,}" != "auto" ]; then
        ram_size="${ram_size^^}"
        ram_size="${ram_size//[[:space:]]/}"
        [[ "$ram_size" =~ ^[0-9]+[GM]$ ]] || die "RAM inválida: '$ram_size'"
    else
        ram_size=""
    fi

    local guest_os="linux" tpm_mode="off" win_ver="w10"
    case "$os_preset" in
        win10)     guest_os="windows"; win_ver="w10" ;;
        win11)     guest_os="windows"; tpm_mode="on"; win_ver="w11" ;;
        win-ide)   guest_os="windows-server"; win_ver="w10" ;;
        *)         guest_os="linux" ;;
    esac

    local target_dir="$VMS_DIR/$vmname"
    local target_conf="$VMS_DIR/$vmname.conf"
    local final_disk="$target_dir/disk.qcow2"
    local fixed_iso=""
    case "$virtio_action" in
        shared)   [ -f "$VMS_DIR/virtio-win.iso" ] && fixed_iso="$VMS_DIR/virtio-win.iso" ;;
        existing) [ -f "$target_dir/virtio-win.iso" ] && fixed_iso="$target_dir/virtio-win.iso" ;;
        download) fixed_iso="$target_dir/virtio-win.iso" ;;
        *)        fixed_iso="" ;;
    esac

    local src_real target_dir_real dest_iso final_iso="$src_iso"
    src_real="$(readlink -f "$src_iso" 2>/dev/null || printf '%s' "$src_iso")"
    target_dir_real="$(readlink -f "$target_dir" 2>/dev/null || printf '%s' "$target_dir")"
    dest_iso="$target_dir/$(basename "$src_iso")"
    if [ "$(dirname "$src_real")" = "$target_dir_real" ]; then
        iso_action="keep"
        final_iso="$src_iso"
    elif [ "$iso_action" = "move" ] || [ "$iso_action" = "copy" ]; then
        [ ! -e "$dest_iso" ] || die "Ya existe $dest_iso"
        final_iso="$dest_iso"
    fi

    if [ "$iso_action" = "copy" ] || [ "$virtio_action" = "download" ]; then
        command -v kitty >/dev/null 2>&1 || die "No se encontró kitty para mostrar progreso."
        setsid kitty --title "Crear VM · $vmname" -- bash -c '
            set -uo pipefail
            src_iso="$1" final_iso="$2" iso_action="$3" target_dir="$4"
            virtio_action="$5" virtio_url="$6" fixed_iso="$7"
            conf="$8" self="$9" gos="${10}" bmode="${11}"
            disk_img="${12}" tmode="${13}" dsize="${14}" ram="${15}"
            vname="${16}" win_ver="${17}"
            finish() {
                local rc=$?
                if [ "$rc" -ne 0 ]; then
                    printf "\n\033[1;31m✘ Error (código %s). No se modificó %s.\033[0m\n" "$rc" "$conf"
                    command -v notify-send >/dev/null 2>&1 && \
                        notify-send -u critical -a "VMs · Quickemu" "Error creando VM: $vname" "Revisá la terminal." 2>/dev/null || true
                fi
                printf "\nPresioná cualquier tecla para cerrar..."
                read -rn1 -s _
                exit "$rc"
            }
            trap finish EXIT
            set -e
            mkdir -p "$target_dir"
            if [ "$iso_action" = "copy" ]; then
                printf "==> Copiando ISO a %s...\n" "$final_iso"
                cp --reflink=auto -v "$src_iso" "$final_iso"
            elif [ "$iso_action" = "move" ]; then
                printf "==> Moviendo ISO a %s...\n" "$final_iso"
                mv -v "$src_iso" "$final_iso"
            fi
            if [ "$virtio_action" = "download" ]; then
                printf "\n==> Descargando virtio-win.iso...\n"
                tmp_virtio="${fixed_iso}.part"
                if command -v curl >/dev/null 2>&1; then
                    curl -fL --progress-bar -o "$tmp_virtio" "$virtio_url"
                elif command -v wget >/dev/null 2>&1; then
                    wget -O "$tmp_virtio" "$virtio_url"
                else
                    printf "ERROR: No se encontró curl ni wget.\n" >&2
                    exit 1
                fi
                mv -f "$tmp_virtio" "$fixed_iso"
            fi
            "$self" __write-conf "$conf" "$gos" "$bmode" "$disk_img" "$tmode" "$dsize" "$ram" "$final_iso" "$fixed_iso"
            command -v notify-send >/dev/null 2>&1 && \
                notify-send -a "VMs · Quickemu" "VM creada: $vname" "$conf ($dsize · $bmode)" 2>/dev/null || true
            printf "\n\033[1;32m✔ VM creada: %s\033[0m\n" "$conf"
        ' _ "$src_iso" "$final_iso" "$iso_action" "$target_dir" \
            "$virtio_action" "$VIRTIO_WIN_URL" "$fixed_iso" \
            "$target_conf" "$SCRIPT_PATH" "$guest_os" "$boot_mode" \
            "$final_disk" "$tpm_mode" "$disk_size" "$ram_size" \
            "$vmname" "$win_ver" >/dev/null 2>&1 </dev/null &
        notify "Creando VM ($vmname)" "Preparando ISO/drivers en terminal..."
        printf 'OK_TERM\n'
        return 0
    fi

    if [ "$iso_action" = "move" ]; then
        mkdir -p "$target_dir"
        mv "$src_iso" "$final_iso"
    fi
    write_quickemu_conf "$target_conf" "$guest_os" "$boot_mode" "$final_disk" "$tpm_mode" \
        "$disk_size" "$ram_size" "$final_iso" "$fixed_iso"
    notify "VM creada: $vmname" "$final_disk ($guest_os · $boot_mode · $disk_size)"
    printf 'OK\n'
}

cli_import_disk() {
    # Args: <disk> <name> <os_preset> <boot_mode> <loc_action>
    local src_disk raw_name os_preset boot_mode loc_action
    src_disk="$(expand_tilde "${1:-}")"
    raw_name="${2:-}"
    os_preset="${3:-linux}"
    boot_mode="${4:-efi}"
    loc_action="${5:-keep}"

    [ -f "$src_disk" ] || die "No existe el archivo de disco: $src_disk"
    local vmname="${raw_name%.conf}"
    vmname="${vmname// /-}"
    [[ "$vmname" =~ ^[A-Za-z0-9._-]+$ ]] || die "Nombre inválido: '$vmname'"

    local guest_os="linux" tpm_mode="off"
    case "$os_preset" in
        win10)   guest_os="windows" ;;
        win11)   guest_os="windows"; tpm_mode="on" ;;
        win-ide) guest_os="windows-server" ;;
        *)       guest_os="linux" ;;
    esac

    local target_dir="$VMS_DIR/$vmname"
    local target_conf="$VMS_DIR/$vmname.conf"
    local final_disk="$src_disk"
    local src_real target_dir_real dest_disk
    src_real="$(readlink -f "$src_disk" 2>/dev/null || printf '%s' "$src_disk")"
    target_dir_real="$(readlink -f "$target_dir" 2>/dev/null || printf '%s' "$target_dir")"
    dest_disk="$target_dir/$(basename "$src_disk")"

    if [ "$(dirname "$src_real")" != "$target_dir_real" ]; then
        case "$loc_action" in
            move)
                mkdir -p "$target_dir"
                [ ! -e "$dest_disk" ] || die "Ya existe $dest_disk"
                mv "$src_disk" "$dest_disk"
                final_disk="$dest_disk"
                ;;
            copy)
                mkdir -p "$target_dir"
                [ ! -e "$dest_disk" ] || die "Ya existe $dest_disk"
                command -v kitty >/dev/null 2>&1 || die "No se encontró kitty para mostrar progreso."
                setsid kitty --title "Importar · $vmname" -- bash -c '
                    set -euo pipefail
                    src="$1" dest="$2" conf="$3" self="$4" gos="$5" bmode="$6" tmode="$7" vname="$8"
                    printf "Copiando imagen a %s...\n" "$dest"
                    cp --reflink=auto -v "$src" "$dest"
                    "$self" __write-conf "$conf" "$gos" "$bmode" "$dest" "$tmode"
                    command -v notify-send >/dev/null 2>&1 && \
                        notify-send -a "VMs · Quickemu" "VM importada: $vname" "$dest" 2>/dev/null || true
                    printf "\n✔ Listo. Presioná cualquier tecla para cerrar..."
                    read -rn1 -s _
                ' _ "$src_disk" "$dest_disk" "$target_conf" "$SCRIPT_PATH" \
                    "$guest_os" "$boot_mode" "$tpm_mode" "$vmname" >/dev/null 2>&1 </dev/null &
                notify "Importando disco ($vmname)" "Copiando imagen en terminal..."
                printf 'OK_TERM\n'
                return 0
                ;;
        esac
    fi

    write_quickemu_conf "$target_conf" "$guest_os" "$boot_mode" "$final_disk" "$tpm_mode"
    notify "VM importada: $vmname" "$final_disk ($guest_os · $boot_mode)"
    printf 'OK\n'
}

case "${1:-menu}" in
    __launch)
        shift
        __launch "$@"
        ;;
    __write-conf)
        shift
        write_quickemu_conf "$@"
        ;;
    menu|"")
        if [ "${VM_FORCE_FUZZEL:-0}" != "1" ] && declare -F desktop_active_stack >/dev/null 2>&1 \
            && [ "$(desktop_active_stack)" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
            if qs ipc call vms toggle >/dev/null 2>&1; then
                exit 0
            fi
        fi
        menu_main
        ;;
    list|status)
        cli_list
        ;;
    json-list)
        cli_json_list
        ;;
    json-snapshots)
        [ -n "${2:-}" ] || die "Uso: $0 json-snapshots <nombre-vm>"
        cli_json_snapshots "$2"
        ;;
    json-isos)
        cli_json_isos "${2:-vms}"
        ;;
    json-disks)
        cli_json_disks "${2:-vms}"
        ;;
    create-from-iso)
        shift
        cli_create_from_iso "$@"
        ;;
    import-disk)
        shift
        cli_import_disk "$@"
        ;;
    quickget)
        require_quickemu
        open_quickget_shell
        ;;
    open-dir)
        mkdir -p "$VMS_DIR"
        setsid xdg-open "$VMS_DIR" >/dev/null 2>&1 </dev/null &
        ;;
    check)
        open_term_hold "Verificación Quickemu/KVM" \
            "bash \"${DOTFILES_DIR:-$HOME/.dotfiles}/scripts/virt.sh\" --check"
        ;;
    snapshots-create)
        require_quickemu
        [ -n "${2:-}" ] && [ -n "${3:-}" ] || die "Uso: $0 snapshots-create <nombre-vm> <tag>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        tag="${3// /_}"
        open_term_hold "Snapshot · ${2%.conf}" \
            "quickemu --vm $(printf '%q' "$conf") --snapshot create $(printf '%q' "$tag")"
        ;;
    snapshots-apply)
        require_quickemu
        [ -n "${2:-}" ] && [ -n "${3:-}" ] || die "Uso: $0 snapshots-apply <nombre-vm> <tag>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        open_term_hold "Restaurar snapshot · ${2%.conf}" \
            "quickemu --vm $(printf '%q' "$conf") --snapshot apply $(printf '%q' "$3")"
        ;;
    snapshots-info)
        require_quickemu
        [ -n "${2:-}" ] || die "Uso: $0 snapshots-info <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        open_term_hold "Snapshots · ${2%.conf}" \
            "quickemu --vm $(printf '%q' "$conf") --snapshot info"
        ;;
    log)
        [ -n "${2:-}" ] || die "Uso: $0 log <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        info="$(vm_inspect "$conf")"
        IFS='|' read -r vmname vmdir disk_img display monitor pid <<<"$info"
        if [ -n "$pid" ] && [ -f "$vmdir/$vmname.log" ]; then
            setsid kitty --title "Log · $vmname" -- tail -n 80 -f "$vmdir/$vmname.log" >/dev/null 2>&1 </dev/null &
        else
            log_cmd=""
            if [ -f "$vmdir/$vmname.launch.log" ]; then
                log_cmd+="printf '=== Launch log ===\n'; cat $(printf '%q' "$vmdir/$vmname.launch.log"); printf '\n'"
            fi
            if [ -f "$vmdir/$vmname.log" ]; then
                [ -n "$log_cmd" ] && log_cmd+="; "
                log_cmd+="printf '=== QEMU log ===\n'; cat $(printf '%q' "$vmdir/$vmname.log")"
            fi
            [ -n "$log_cmd" ] || die "No hay logs para $vmname"
            open_term_hold "Log · $vmname" "$log_cmd"
        fi
        ;;
    edit)
        [ -n "${2:-}" ] || die "Uso: $0 edit <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        setsid kitty --title "Config · ${2%.conf}.conf" -- "${EDITOR:-nvim}" "$conf" >/dev/null 2>&1 </dev/null &
        ;;
    start)
        require_quickemu
        [ -n "${2:-}" ] || die "Uso: $0 start <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        shift 2
        launch_quickemu "$conf" "$@"
        ;;
    stop)
        require_quickemu
        [ -n "${2:-}" ] || die "Uso: $0 stop <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        acpi_shutdown_vm "$conf"
        ;;
    kill)
        require_quickemu
        [ -n "${2:-}" ] || die "Uso: $0 kill <nombre-vm>"
        conf="$VMS_DIR/${2%.conf}.conf"
        [ -f "$conf" ] || die "No existe $conf"
        kill_vm "$conf"
        ;;
    *)
        printf 'Uso: %s [menu|list|status|json-list|json-snapshots|json-isos|json-disks|start|stop|kill|create-from-iso|import-disk]\n' "$0" >&2
        exit 2
        ;;
esac
