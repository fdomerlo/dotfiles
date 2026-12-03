#!/usr/bin/env bash
# ==============================================================================
# host/power.sh - Política de energía sin hibernación (solo suspensión a RAM)
# y limpieza idempotente de artefactos previos de hibernación.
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

# 4. Avisos informativos no destructivos.
if grep -q 'resume=' /proc/cmdline 2>/dev/null; then
    echo "  ℹ️ El kernel actual aún arrancó con 'resume='; reiniciá el equipo una vez para aplicar la limpieza de GRUB."
fi

if [ -f /swapfile ]; then
    echo "  ℹ️ Se detectó /swapfile en disco; ya no es necesario para hibernar (zRAM gestiona el swap)."
fi

echo "✔ Política de energía completada."
