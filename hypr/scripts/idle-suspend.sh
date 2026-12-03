#!/usr/bin/env bash
# ==============================================================================
# Suspensión automática a RAM por inactividad (sin hibernación).
#
# Uso:
#   idle-suspend.sh                # Suspende siempre (corriente o batería)
#   idle-suspend.sh --battery-only # Solo suspende si está funcionando con batería
# ==============================================================================
set -euo pipefail

is_on_battery() {
    local has_battery=false
    local ps ptype online status

    for ps in /sys/class/power_supply/BAT*; do
        [ -e "$ps" ] || continue
        has_battery=true
        break
    done
    [ "$has_battery" = true ] || return 1

    # Si alguna fuente Mains o USB PD está conectada, se considera con corriente.
    for ps in /sys/class/power_supply/*; do
        [ -d "$ps" ] || continue
        ptype=$(cat "$ps/type" 2>/dev/null || true)
        case "$ptype" in
            Mains|USB)
                online=$(cat "$ps/online" 2>/dev/null || echo 0)
                if [ "$online" = "1" ]; then
                    return 1
                fi
                ;;
        esac
    done

    for ps in /sys/class/power_supply/BAT*; do
        [ -d "$ps" ] || continue
        status=$(cat "$ps/status" 2>/dev/null || true)
        if [ "$status" = "Discharging" ]; then
            return 0
        fi
    done

    return 1
}

if [ "${1:-}" = "--battery-only" ]; then
    if ! is_on_battery; then
        exit 0
    fi
fi

exec systemctl suspend
