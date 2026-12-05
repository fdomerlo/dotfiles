#!/usr/bin/env bash
# ==============================================================================
# host/memory.sh - Política de memoria para estaciones Debian Testing (ext4).
#
# Configura systemd-zram-generator y los sysctls de swap de forma idempotente.
# El swapfile colchón (pri=10) lo gestiona host/power.sh; este script declara
# el zRAM (pri=100) y la política del kernel.
#
# Uso:
#   sudo bash host/memory.sh            # aplica (escribe solo si cambia)
#   sudo bash host/memory.sh --apply    # alias explícito
#   bash host/memory.sh --status        # muestra estado (sin root)
# ==============================================================================
set -euo pipefail

ZRAM_CONF="/etc/systemd/zram-generator.conf"
SYSCTL_CONF="/etc/sysctl.d/99-zram.conf"

ZRAM_CONTENT=$(cat <<'EOF'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF
)

SYSCTL_CONTENT=$(cat <<'EOF'
vm.swappiness = 100
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
EOF
)

usage() {
    cat >&2 <<EOF
Uso: $0 [--apply|--status]
  --apply   aplica zRAM + sysctls (requiere root)
  --status  muestra el estado actual (sin root)
EOF
}

write_if_changed() {
    local file="$1" content="$2"
    mkdir -p "$(dirname "$file")"
    if [ ! -f "$file" ] || [ "$(cat "$file")" != "$content" ]; then
        printf '%s\n' "$content" >"$file"
        return 0
    fi
    return 1
}

status() {
    echo "== zRAM =="
    if command -v zramctl >/dev/null 2>&1; then
        zramctl
    else
        echo "  zramctl no disponible"
    fi
    echo
    echo "== Swap =="
    swapon --show 2>/dev/null || cat /proc/swaps
    echo
    echo "== Sysctls =="
    sysctl vm.swappiness vm.page-cluster vm.watermark_boost_factor vm.watermark_scale_factor 2>/dev/null || true
    echo
    echo "== Configuración declarada =="
    if [ -f "$ZRAM_CONF" ] && [ "$(cat "$ZRAM_CONF")" = "$ZRAM_CONTENT" ]; then
        echo "  $ZRAM_CONF: OK"
    else
        echo "  $ZRAM_CONF: DIFIERE (sudo bash host/memory.sh)"
    fi
    if [ -f "$SYSCTL_CONF" ] && [ "$(cat "$SYSCTL_CONF")" = "$SYSCTL_CONTENT" ]; then
        echo "  $SYSCTL_CONF: OK"
    else
        echo "  $SYSCTL_CONF: DIFIERE (sudo bash host/memory.sh)"
    fi
    echo
    if [ -r /sys/block/zram0/mm_stat ] && [ -r /sys/block/zram0/disksize ]; then
        local _orig _compr used _rest limit pct
        read -r _orig _compr used _rest < /sys/block/zram0/mm_stat 2>/dev/null || used=0
        limit="$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)"
        if [ "${limit:-0}" -gt 0 ] && [ "${used:-0}" -ge 0 ]; then
            pct=$(( used * 100 / limit ))
            printf '  Residente: %d MiB de %d MiB (%d%%)\n' \
                "$((used / 1048576))" "$((limit / 1048576))" "$pct"
            if [ "$pct" -ge 80 ]; then
                echo "  ⚠️  zRAM ≥80%: evaluá bajar swappiness o sumar RAM antes de que el swapfile haga thrashing."
            fi
        fi
    fi
}

apply() {
    [[ $EUID -eq 0 ]] || { echo "Ejecutar como root: sudo bash $0" >&2; exit 1; }

    if ! dpkg-query -W -f='${Status}' systemd-zram-generator 2>/dev/null | grep -q 'install ok installed'; then
        echo "  ⚠️ systemd-zram-generator no está instalado; ejecutá 'make host' primero." >&2
        exit 1
    fi

    local changed=0
    if write_if_changed "$ZRAM_CONF" "$ZRAM_CONTENT"; then
        echo "  ✔ Escrito $ZRAM_CONF"
        changed=1
    else
        echo "  ✔ $ZRAM_CONF ya está actualizado."
    fi
    if write_if_changed "$SYSCTL_CONF" "$SYSCTL_CONTENT"; then
        echo "  ✔ Escrito $SYSCTL_CONF"
        changed=1
    else
        echo "  ✔ $SYSCTL_CONF ya está actualizado."
    fi

    if sysctl -p "$SYSCTL_CONF" >/dev/null 2>&1; then
        echo "  ✔ Sysctls aplicados (swappiness=$(sysctl -n vm.swappiness 2>/dev/null || echo '?'))."
    else
        echo "  ⚠️ No se pudieron aplicar todos los sysctls; revisá $SYSCTL_CONF." >&2
    fi

    if [ "$changed" -eq 1 ]; then
        systemctl daemon-reload 2>/dev/null || true
        echo "  ℹ️  El tamaño de zRAM se aplica en el próximo arranque."
        echo "      Para aplicarlo ahora (sin swap en uso): sudo swapoff /dev/zram0 && sudo systemctl restart systemd-zram-setup@zram0.service"
    fi
}

case "${1:-apply}" in
    apply|--apply) apply ;;
    --status|status) status ;;
    -h|--help) usage ;;
    *) usage; exit 2 ;;
esac
