#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/vm-menu.sh - Gestor interactivo de VMs (Quickemu + QEMU/KVM)
#
# Diseñado para Hyprland (Fuzzel dmenu + kitty), sin daemons permanentes.
# Explora *.conf dentro de ${VMS_DIR:-$HOME/VMs} y permite iniciar, conectar,
# apagar (ACPI o --kill), gestionar snapshots, crear VMs con quickget,
# importar discos existentes (.qcow2/.img) o editar la configuración.
#
# Uso:
#   vm-menu.sh [menu|list|status|start <vm>|stop <vm>|kill <vm>]
# ==============================================================================
set -euo pipefail

VMS_DIR="${VMS_DIR:-$HOME/VMs}"
PROMPT_PREFIX="${VM_PROMPT_PREFIX:-VMs}"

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
        printf 'disk_img="%s"\n' "$disk_path"
    } > "$conf_file"
    chmod u+x "$conf_file"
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
        menu_main
        ;;
    list|status)
        cli_list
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
        printf 'Uso: %s [menu|list|status|start <vm>|stop <vm>|kill <vm>]\n' "$0" >&2
        exit 2
        ;;
esac
