#!/usr/bin/env bash
# ==============================================================================
# Monitor unificado de temperatura de CPU y memoria RAM para Waybar (JSON).
#
# Modos:
#   (default)        : temperatura CPU + RAM en uso (todos los temas)
#   --cpu-only       : solo temperatura de CPU (portable AMD/Intel/ARM)
#   --hud            : formato táctico INIT ("CPU::41°C" o "CPU::41°C MEM::3.2G")
# ==============================================================================
set -euo pipefail

LC_ALL=C
export LC_ALL

CPU_ONLY=0
HUD_MODE=0
for arg in "$@"; do
    case "$arg" in
        --cpu-only) CPU_ONLY=1 ;;
        --hud)      HUD_MODE=1 ;;
    esac
done

CPU_TEMP_C=""
CPU_SENSOR="n/d"

read_cpu_temp() {
    local hw name lbl lbl_text input_file raw tz tz_type

    for hw in /sys/class/hwmon/hwmon*; do
        [ -r "$hw/name" ] || continue
        name="$(<"$hw/name")"
        case "$name" in
            coretemp|k10temp|zenpower|cpu_thermal|soc_thermal)
                for lbl in "$hw"/temp*_label; do
                    [ -r "$lbl" ] || continue
                    lbl_text="$(<"$lbl")"
                    case "$lbl_text" in
                        "Package id 0"|Tctl|Tdie)
                            input_file="${lbl%_label}_input"
                            if [ -r "$input_file" ]; then
                                raw="$(<"$input_file")"
                                if [[ "$raw" =~ ^[0-9]+$ ]] && [ "$raw" -gt 1000 ] && [ "$raw" -lt 150000 ]; then
                                    CPU_TEMP_C="$((raw / 1000))"
                                    CPU_SENSOR="${name}: ${lbl_text}"
                                    return 0
                                fi
                            fi
                            ;;
                    esac
                done
                if [ -r "$hw/temp1_input" ]; then
                    raw="$(<"$hw/temp1_input")"
                    if [[ "$raw" =~ ^[0-9]+$ ]] && [ "$raw" -gt 1000 ] && [ "$raw" -lt 150000 ]; then
                        CPU_TEMP_C="$((raw / 1000))"
                        CPU_SENSOR="$name"
                        return 0
                    fi
                fi
                ;;
        esac
    done

    for tz in /sys/class/thermal/thermal_zone*; do
        [ -r "$tz/type" ] && [ -r "$tz/temp" ] || continue
        tz_type="$(<"$tz/type")"
        case "$tz_type" in
            x86_pkg_temp|cpu-thermal|TCPU|B0D4|k10temp)
                raw="$(<"$tz/temp")"
                if [[ "$raw" =~ ^[0-9]+$ ]] && [ "$raw" -gt 1000 ] && [ "$raw" -lt 150000 ]; then
                    CPU_TEMP_C="$((raw / 1000))"
                    CPU_SENSOR="$tz_type"
                    return 0
                fi
                ;;
        esac
    done

    for tz in /sys/class/thermal/thermal_zone*; do
        [ -r "$tz/temp" ] || continue
        raw="$(<"$tz/temp")"
        if [[ "$raw" =~ ^[0-9]+$ ]] && [ "$raw" -gt 1000 ] && [ "$raw" -lt 150000 ]; then
            CPU_TEMP_C="$((raw / 1000))"
            if [ -r "$tz/type" ]; then
                tz_type="$(<"$tz/type")"
            else
                tz_type="thermal"
            fi
            CPU_SENSOR="$tz_type"
            return 0
        fi
    done

    return 1
}

read_cpu_temp || true

if [ -n "$CPU_TEMP_C" ]; then
    temp_disp="${CPU_TEMP_C}°C"
    if [ "$CPU_TEMP_C" -ge 85 ]; then
        temp_icon="󰸁"
    elif [ "$CPU_TEMP_C" -ge 75 ]; then
        temp_icon="󱃂"
    elif [ "$CPU_TEMP_C" -ge 55 ]; then
        temp_icon="󰔏"
    else
        temp_icon="󱃃"
    fi
    temp_line="Temperatura CPU: ${CPU_TEMP_C}°C (${CPU_SENSOR})"
else
    temp_disp="--°C"
    temp_icon="󰔏"
    temp_line="Temperatura CPU: n/d"
fi

if read -r l1 l2 l3 _ </proc/loadavg 2>/dev/null; then
    load_avg="${l1} ${l2} ${l3}"
else
    load_avg="n/d"
fi

if [ "$CPU_ONLY" = "1" ]; then
    class="normal"
    if [ -n "$CPU_TEMP_C" ] && [ "$CPU_TEMP_C" -ge 85 ]; then
        class="critical"
    elif [ -n "$CPU_TEMP_C" ] && [ "$CPU_TEMP_C" -ge 75 ]; then
        class="warning"
    fi

    if [ "$HUD_MODE" = "1" ]; then
        case "$class" in
            critical) text="<span foreground='#ff2a4b' weight='bold'>CPU::${temp_disp}</span>" ;;
            warning)  text="<span foreground='#ff9e2c' weight='bold'>CPU::${temp_disp}</span>" ;;
            *)        text="<span foreground='#5c8291'>CPU::</span><span foreground='#d8f3f8' weight='600'>${temp_disp}</span>" ;;
        esac
    else
        text="${temp_icon} ${temp_disp}"
    fi

    tooltip="${temp_line}"$'\n'"Carga: ${load_avg}"$'\n'"Click para abrir btop"
else
    mem_stats="$(awk '
        /^MemTotal:/     { mt = $2 }
        /^MemAvailable:/ { ma = $2 }
        /^SwapTotal:/    { st = $2 }
        /^SwapFree:/     { sf = $2 }
        END {
            if (mt > 0) {
                mu = mt - ma
                mp = int((mu * 100) / mt)
                ms = sprintf("%.1fG", mu / 1048576)
                mf = sprintf("%.2f / %.2f GiB (%d%%)", mu / 1048576, mt / 1048576, mp)
            } else {
                mp = 0
                ms = "--G"
                mf = "n/d"
            }
            if (st > 0) {
                su = st - sf
                sp = int((su * 100) / st)
                swf = sprintf("%.2f / %.2f GiB (%d%%)", su / 1048576, st / 1048576, sp)
            } else {
                swf = "desactivada"
            }
            printf "%s|%s|%d|%s\n", ms, mf, mp, swf
        }
    ' /proc/meminfo 2>/dev/null || printf -- '--G|n/d|0|n/d\n')"

    IFS='|' read -r mem_short mem_full mem_pct swap_full <<<"$mem_stats"

    if [ "$HUD_MODE" = "1" ]; then
        text="<span foreground='#5c8291'>CPU::</span><span foreground='#d8f3f8' weight='600'>${temp_disp}</span> <span foreground='#5c8291'>// MEM::</span><span foreground='#d8f3f8' weight='600'>${mem_short}</span>"
    else
        text="${temp_icon} ${temp_disp}   󰍛 ${mem_short}"
    fi

    class="normal"
    if { [ -n "$CPU_TEMP_C" ] && [ "$CPU_TEMP_C" -ge 85 ]; } || [ "$mem_pct" -ge 95 ]; then
        class="critical"
    elif { [ -n "$CPU_TEMP_C" ] && [ "$CPU_TEMP_C" -ge 75 ]; } || [ "$mem_pct" -ge 85 ]; then
        class="warning"
    fi

    tooltip="${temp_line}"$'\n'"Memoria RAM: ${mem_full}"$'\n'"Swap: ${swap_full}"$'\n'"Carga: ${load_avg}"$'\n'"Click para abrir btop"
fi

esc_text="${text//\\/\\\\}"
esc_text="${esc_text//\"/\\\"}"
esc_tip="${tooltip//\\/\\\\}"
esc_tip="${esc_tip//\"/\\\"}"
esc_tip="${esc_tip//$'\n'/\\n}"

printf '{"text": "%s", "class": "%s", "tooltip": "%s"}\n'     "$esc_text" "$class" "$esc_tip"
