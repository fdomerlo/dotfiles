#!/usr/bin/env bash
# ==============================================================================
# host/power.sh - Política de energía sin hibernación (solo suspensión a RAM),
# swapfile colchón sobre ext4 y limpieza idempotente de artefactos previos.
#
# Uso:
#   sudo bash host/power.sh          # Aplica política y limpia hibernación previa
#   sudo bash host/power.sh --auto   # Alias compatible usado por make install
# ==============================================================================
set -euo pipefail

case "${1:-}" in
    --auto|"") ;;
    *) echo "Uso: $0 [--auto]" >&2; exit 2 ;;
esac

[[ $EUID -eq 0 ]] || { echo "Run as root (e.g. sudo bash host/power.sh)"; exit 1; }

has_battery() {
    local ps ptype
    for ps in /sys/class/power_supply/BAT*; do
        [ -e "$ps" ] && return 0
    done
    for ps in /sys/class/power_supply/*; do
        [ -d "$ps" ] || continue
        ptype=$(cat "$ps/type" 2>/dev/null || true)
        [ "$ptype" = "Battery" ] && return 0
    done
    return 1
}

# Escribe $file solo si su contenido difiere de $content (convergencia idempotente).
write_if_changed() {
    local file="$1"
    local content="$2"
    mkdir -p "$(dirname "$file")"
    if [ ! -f "$file" ] || [ "$(cat "$file")" != "$content" ]; then
        printf '%s\n' "$content" > "$file"
        return 0
    fi
    return 1
}

echo "================================================================="
echo "==> Configurando energía (solo suspensión; hibernación deshabilitada)"
echo "================================================================="

# 1. systemd-sleep: deshabilitar hibernación, suspend-then-hibernate e hybrid-sleep.
SLEEP_CONF="/etc/systemd/sleep.conf.d/10-workstation-power.conf"
SLEEP_CONTENT=$(cat <<'EOF'
[Sleep]
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no
EOF
)
if write_if_changed "$SLEEP_CONF" "$SLEEP_CONTENT"; then
    echo "  ✔ Política de sleep escrita en $SLEEP_CONF (hibernación deshabilitada)."
else
    echo "  ✔ Política de sleep ya configurada en $SLEEP_CONF."
fi

# 2. Limpieza idempotente de artefactos previos de hibernación.
GRUB_HIBERNATE_CFG="/etc/default/grub.d/99-hibernate.cfg"
if [ -f "$GRUB_HIBERNATE_CFG" ]; then
    rm -f "$GRUB_HIBERNATE_CFG"
    echo "  ✔ Eliminado $GRUB_HIBERNATE_CFG."
    if command -v update-grub >/dev/null 2>&1; then
        echo "  -> Actualizando GRUB para retirar resume=..."
        update-grub
    fi
fi

INITRAMFS_RESUME_CFG="/etc/initramfs-tools/conf.d/resume"
if [ -d /etc/initramfs-tools/conf.d ] && [ -f "$INITRAMFS_RESUME_CFG" ] && ! grep -qE '^RESUME=none[[:space:]]*$' "$INITRAMFS_RESUME_CFG" 2>/dev/null; then
    if write_if_changed "$INITRAMFS_RESUME_CFG" "RESUME=none"; then
        echo "  ✔ Deshabilitado resume en $INITRAMFS_RESUME_CFG (RESUME=none)."
        if command -v update-initramfs >/dev/null 2>&1; then
            echo "  -> Regenerando initramfs sin resume..."
            update-initramfs -u -k all
        fi
    fi
fi

STH_DROPIN_DIR="/etc/systemd/system/systemd-suspend-then-hibernate.service.d"
STH_DROPIN="${STH_DROPIN_DIR}/10-hibernate-delay.conf"
if [ -f "$STH_DROPIN" ]; then
    rm -f "$STH_DROPIN"
    rmdir "$STH_DROPIN_DIR" 2>/dev/null || true
    systemctl daemon-reload
    echo "  ✔ Eliminado drop-in $STH_DROPIN."
fi

DELAY_BIN="/usr/local/libexec/workstation-hibernate-delay"
if [ -e "$DELAY_BIN" ]; then
    rm -f "$DELAY_BIN"
    echo "  ✔ Eliminado $DELAY_BIN."
fi

RUNTIME_DELAY_CONF="/run/systemd/sleep.conf.d/50-hibernate-delay.conf"
if [ -e "$RUNTIME_DELAY_CONF" ]; then
    rm -f "$RUNTIME_DELAY_CONF"
    echo "  ✔ Eliminado $RUNTIME_DELAY_CONF."
fi

ROOT_FSTYPE=$(findmnt -no FSTYPE / 2>/dev/null || echo "")
if [ "$ROOT_FSTYPE" = "ext4" ] && grep -qE '^[[:space:]]*[^#[:space:]]+[[:space:]]+/[[:space:]]+ext4[[:space:]]+[^[:space:]]*commit=60' /etc/fstab; then
    sed -i -E '/^[[:space:]]*[^#[:space:]]+[[:space:]]+\/[[:space:]]+ext4[[:space:]]+/ s/(,commit=60|commit=60,)//g' /etc/fstab
    echo "  ✔ Eliminado commit=60 de / en /etc/fstab (se restaura el default seguro de ext4)."
fi

# 3. systemd-logind: cierre de tapa en laptop -> suspend; en desktop limpiar drop-in.
LOGIND_CONF="/etc/systemd/logind.conf.d/10-workstation-power.conf"
if has_battery; then
    LOGIND_CONTENT=$(cat <<'EOF'
[Login]
HandleLidSwitch=suspend
HandleLidSwitchExternalPower=suspend
HandleLidSwitchDocked=ignore
EOF
)
    if write_if_changed "$LOGIND_CONF" "$LOGIND_CONTENT"; then
        systemctl reload systemd-logind.service 2>/dev/null || true
        echo "  ✔ Política de tapa (laptop: suspend) aplicada en $LOGIND_CONF."
    else
        echo "  ✔ Política de tapa ya configurada en $LOGIND_CONF."
    fi
elif [ -f "$LOGIND_CONF" ]; then
    rm -f "$LOGIND_CONF"
    systemctl reload systemd-logind.service 2>/dev/null || true
    echo "  ✔ Eliminado $LOGIND_CONF (equipo sin batería)."
fi

# 4. Swap en disco: reutilizar partición swap preexistente (pri=10) si existe;
#    si no, gestionar /swapfile colchón (clamp(RAM/4, 2..4) GiB, pri=10 detrás de zRAM pri=100).
find_existing_swap_partition() {
    local dev=""
    if [ -r /proc/swaps ]; then
        dev=$(awk 'NR>1 && $1 !~ /^\/dev\/zram/ && $1 != "/swapfile" && $2 == "partition" {print $1; exit}' /proc/swaps)
        if [ -n "$dev" ]; then
            printf '%s\n' "$dev"
            return 0
        fi
    fi
    if [ -r /etc/fstab ]; then
        dev=$(awk '$1 !~ /^#/ && $1 != "/swapfile" && $1 !~ /^\/dev\/zram/ && $3 == "swap" {print $1; exit}' /etc/fstab)
        if [ -n "$dev" ]; then
            printf '%s\n' "$dev"
            return 0
        fi
    fi
    return 1
}

ensure_fstab_swap_pri10() {
    local target="$1"
    awk -v tgt="$target" '
        $1 == tgt && $3 == "swap" {
            if ($4 ~ /(^|,)pri=[0-9]+(,|$)/) {
                if ($4 !~ /(^|,)pri=10(,|$)/) {
                    gsub(/pri=[0-9]+/, "pri=10", $4)
                }
            } else {
                $4 = $4 ",pri=10"
            }
        }
        { print }
    ' /etc/fstab > /etc/fstab.tmp && ! cmp -s /etc/fstab /etc/fstab.tmp && mv /etc/fstab.tmp /etc/fstab && return 0
    rm -f /etc/fstab.tmp
    return 1
}

ensure_fstab_swapfile() {
    local line="/swapfile none swap defaults,pri=10 0 0"
    if grep -qE '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab; then
        if ! grep -qE '^[[:space:]]*/swapfile[[:space:]]+none[[:space:]]+swap[[:space:]]+defaults,pri=10[[:space:]]+0[[:space:]]+0[[:space:]]*$' /etc/fstab; then
            sed -i -E 's|^[[:space:]]*/swapfile[[:space:]]+.*|/swapfile none swap defaults,pri=10 0 0|' /etc/fstab
            echo "  ✔ Actualizada entrada /swapfile (pri=10) en /etc/fstab."
        fi
    else
        printf '%s\n' "$line" >> /etc/fstab
        echo "  ✔ Registrado /swapfile (pri=10) en /etc/fstab."
    fi
}

EXISTING_SWAP_PART="$(find_existing_swap_partition || true)"
if [ -n "$EXISTING_SWAP_PART" ]; then
    echo "  ✔ Partición swap preexistente detectada ($EXISTING_SWAP_PART); se reutiliza sin crear /swapfile."
    # Ajustar prioridad en /etc/fstab (por ruta literal o UUID).
    if [ -r /etc/fstab ]; then
        SWAP_FSTAB_ID=$(awk -v p="$EXISTING_SWAP_PART" '$1 !~ /^#/ && $3 == "swap" && $1 != "/swapfile" && $1 !~ /^\/dev\/zram/ {print $1; exit}' /etc/fstab)
        if [ -n "$SWAP_FSTAB_ID" ] && ensure_fstab_swap_pri10 "$SWAP_FSTAB_ID"; then
            echo "  ✔ Prioridad de $SWAP_FSTAB_ID ajustada a pri=10 en /etc/fstab (detrás de zRAM pri=100)."
        fi
    fi
elif [ "$ROOT_FSTYPE" = "ext4" ]; then
    TARGET_SWAP_GIB=$(awk '/MemTotal:/ {gb=int(($2+1048575)/1048576/4); if (gb<2) gb=2; if (gb>4) gb=4; print gb}' /proc/meminfo)
    TARGET_BYTES=$((TARGET_SWAP_GIB * 1024 * 1024 * 1024))
    TOLERANCE_BYTES=$((512 * 1024 * 1024))
    MARGIN_BYTES=$((4 * 1024 * 1024 * 1024))
    AVAIL_BYTES=$(df --output=avail -B1 / | tail -n 1 | tr -dc '0-9')
    AVAIL_BYTES=${AVAIL_BYTES:-0}

    NEED_CREATE=false
    if [ -f /swapfile ]; then
        CUR_BYTES=$(stat -c %s /swapfile 2>/dev/null || echo 0)
        DIFF=$((CUR_BYTES - TARGET_BYTES))
        [ "$DIFF" -lt 0 ] && DIFF=$((-DIFF))
        if [ "$DIFF" -gt "$TOLERANCE_BYTES" ]; then
            if [ $((AVAIL_BYTES + CUR_BYTES)) -ge $((TARGET_BYTES + MARGIN_BYTES)) ]; then
                if grep -qE '^[[:space:]]*/swapfile[[:space:]]' /proc/swaps && ! swapoff /swapfile 2>/dev/null; then
                    echo "  ⚠️ No se pudo desactivar /swapfile actual para ajustarlo a ${TARGET_SWAP_GIB} GiB (en uso)."
                else
                    rm -f /swapfile
                    NEED_CREATE=true
                    echo "  -> Redimensionando /swapfile a colchón de ${TARGET_SWAP_GIB} GiB (antes $((CUR_BYTES / 1024 / 1024 / 1024)) GiB)..."
                fi
            else
                echo "  ⚠️ Espacio libre insuficiente en / para recrear /swapfile de ${TARGET_SWAP_GIB} GiB."
            fi
        fi
    else
        if [ "$AVAIL_BYTES" -ge $((TARGET_BYTES + MARGIN_BYTES)) ]; then
            NEED_CREATE=true
        else
            echo "  ⚠️ Espacio libre insuficiente en / para crear /swapfile colchón (${TARGET_SWAP_GIB} GiB)."
        fi
    fi

    if [ "$NEED_CREATE" = true ]; then
        fallocate -l "${TARGET_SWAP_GIB}G" /swapfile
        chmod 600 /swapfile
        mkswap /swapfile >/dev/null
        swapon --priority 10 /swapfile
        echo "  ✔ Creado /swapfile colchón (${TARGET_SWAP_GIB} GiB, pri=10)."
    fi

    if [ -f /swapfile ]; then
        ensure_fstab_swapfile
        if ! grep -qE '^[[:space:]]*/swapfile[[:space:]]' /proc/swaps; then
            swapon --priority 10 /swapfile 2>/dev/null || true
        fi
        if [ "$NEED_CREATE" = false ]; then
            echo "  ✔ /swapfile colchón (${TARGET_SWAP_GIB} GiB, pri=10) operativo detrás de zRAM."
        fi
    fi
elif [ -n "$ROOT_FSTYPE" ]; then
    echo "  ℹ️ Swapfile colchón: raíz $ROOT_FSTYPE; este perfil solo lo gestiona sobre ext4 (Timeshift rsync). zRAM sigue siendo el swap principal."
fi

# 5. Avisos informativos no destructivos.
if grep -q 'resume=' /proc/cmdline 2>/dev/null; then
    echo "  ℹ️ El kernel actual aún arrancó con 'resume='; reiniciá el equipo una vez para aplicar la limpieza de GRUB."
fi

echo "✔ Política de energía completada."
