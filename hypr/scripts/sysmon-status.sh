#!/usr/bin/env bash
# ==============================================================================
# Monitor unificado de temperatura de CPU, RAM, VRAM y mini-PSI para Waybar (JSON).
#
# Si /dev/shm/hypr-telemetry-$UID.json está fresco (escrito por
# desktop-widgets-gtk.py / telemetry-collector.py), lo lee en memoria sin
# lanzar subprocesos extra (GPU/VRAM, PSI, NVMe, servicios críticos).
# Si no está disponible, hace fallback directo a /proc y /sys.
#
# Modos:
#   (default)        : temperatura CPU + RAM en uso (todos los temas)
#   --cpu-only       : solo temperatura de CPU (portable AMD/Intel/ARM)
#   --hud            : formato táctico INIT ("SYS::41°C · 3.3G  VRAM::19% ▁▁▁")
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

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
HUD_POLARITY="dark"
for _theme_link in "$SCRIPT_DIR/../themes/active" "$CONFIG_HOME/hypr/themes/active"; do
    if [ -r "$_theme_link/theme.env" ]; then
        while IFS='=' read -r k v; do
            if [ "$k" = "POLARITY" ]; then
                v="${v%\"}"
                v="${v#\"}"
                v="${v%\'}"
                v="${v#\'}"
                [ "$v" = "light" ] && HUD_POLARITY="light"
                break
            fi
        done < "$_theme_link/theme.env"
        break
    elif [ -L "$_theme_link" ]; then
        case "$(readlink -f "$_theme_link" 2>/dev/null || true)" in
            *light*) HUD_POLARITY="light" ;;
        esac
        break
    fi
done

if [ "$HUD_POLARITY" = "light" ]; then
    HUD_CRIT="#cc193b"
    HUD_WARN="#b85600"
    HUD_SUBTLE="#4f6f7e"
else
    HUD_CRIT="#ff2a4b"
    HUD_WARN="#ff9e2c"
    HUD_SUBTLE="#5c8291"
fi

SHM_FILE="/dev/shm/hypr-telemetry-$(id -u).json"
if [ "$CPU_ONLY" = "0" ] && [ -r "$SHM_FILE" ] && command -v python3 >/dev/null 2>&1; then
    if python3 - "$SHM_FILE" "$HUD_MODE" "$HUD_POLARITY" <<'PY'
import json
import os
import sys
import time

shm_path = sys.argv[1]
hud_mode = sys.argv[2] == "1"
is_light = sys.argv[3] == "light"

c_crit = "#cc193b" if is_light else "#ff2a4b"
c_warn = "#b85600" if is_light else "#ff9e2c"
c_accent = "#00768a" if is_light else "#2de2e6"
c_subtle = "#4f6f7e" if is_light else "#5c8291"

try:
    if (time.time() - os.path.getmtime(shm_path)) > 12.0:
        sys.exit(1)
    with open(shm_path, "r", encoding="utf-8") as f:
        d = json.load(f)
except Exception:
    sys.exit(1)

cpu_temp = int(d.get("cpuTempC") if d.get("cpuTempC") is not None else -1)
cpu_pct = int(d.get("cpuUsage") or 0)
cpu_freq = float(d.get("cpuFreqGhz") or 0.0)
cpu_throt = bool(d.get("cpuThrottling"))
load_avg = str(d.get("loadAvg") or "n/d")

mem_used = float(d.get("memUsedGiB") or 0.0)
mem_tot = float(d.get("memTotalGiB") or 0.0)
mem_avail = float(d.get("memAvailableGiB") or 0.0)
swap_used = float(d.get("swapUsedGiB") or 0.0)
swap_tot = float(d.get("swapTotalGiB") or 0.0)
mem_pct = int(round((mem_used * 100.0) / mem_tot)) if mem_tot > 0 else 0

gpu_ok = bool(d.get("gpuAvailable"))
vram_pct = int(d.get("gpuVramPct") or 0)
gpu_core = int(d.get("gpuCorePct") or 0)
gpu_temp = int(d.get("gpuTempC") if d.get("gpuTempC") is not None else -1)
gpu_w = float(d.get("gpuPowerW") if d.get("gpuPowerW") is not None else -1.0)
vram_used_g = float(d.get("gpuVramUsedMiB") or 0.0) / 1024.0
vram_tot_g = float(d.get("gpuVramTotalMiB") or 0.0) / 1024.0

psi_c = float(d.get("psiCpuAvg10") or 0.0)
psi_m = float(d.get("psiMemAvg10") or 0.0)
psi_i = float(d.get("psiIoAvg10") or 0.0)
max_psi = max(psi_c, psi_m, psi_i)

nvme_t = int(d.get("nvmeTempC") if d.get("nvmeTempC") is not None else -1)
d_read = float(d.get("diskReadMBs") or 0.0)
d_write = float(d.get("diskWriteMBs") or 0.0)

svcs = d.get("services") or []
down_svcs = [s.get("label", "") for s in svcs if isinstance(s, dict) and s.get("critical") and s.get("status") == "down"]

temp_disp = f"{cpu_temp}°C" if cpu_temp >= 0 else "--°C"
mem_short = f"{mem_used:.1f}G"

cpu_state = "critical" if (cpu_temp >= 85 or cpu_throt) else ("warning" if cpu_temp >= 75 else "normal")
mem_state = "critical" if mem_pct >= 90 else ("warning" if mem_pct >= 75 else "normal")
vram_state = "critical" if (gpu_ok and vram_pct >= 92) else ("warning" if (gpu_ok and vram_pct >= 80) else "normal")
psi_state = "critical" if max_psi >= 20.0 else ("warning" if max_psi >= 5.0 else "normal")

overall = "normal"
if "critical" in (cpu_state, mem_state, vram_state, psi_state) or down_svcs:
    overall = "critical"
elif "warning" in (cpu_state, mem_state, vram_state, psi_state):
    overall = "warning"

def color_for(st, default_span=""):
    if st == "critical":
        return c_crit
    if st == "warning":
        return c_warn
    return default_span

def psi_glyph(val):
    blocks = "▁▂▃▄▅▆▇█"
    if val <= 0.1:
        idx = 0
    elif val >= 40.0:
        idx = 7
    else:
        idx = max(1, min(7, int((val / 40.0) ** 0.5 * 7)))
    if val >= 20.0:
        col = c_crit
    elif val >= 5.0:
        col = c_warn
    elif val >= 1.0:
        col = c_accent
    else:
        col = c_subtle
    return f"<span foreground='{col}'>{blocks[idx]}</span>"

if hud_mode:
    c_col = color_for(cpu_state)
    m_col = color_for(mem_state)
    c_span = f"<span foreground='{c_col}' weight='700'>{temp_disp}</span>" if c_col else f"<span weight='600'>{temp_disp}</span>"
    m_span = f"<span foreground='{m_col}' weight='700'>{mem_short}</span>" if m_col else f"<span weight='600'>{mem_short}</span>"
    parts = [f"<span foreground='{c_subtle}'>SYS::</span>{c_span}<span foreground='{c_subtle}'> · </span>{m_span}"]

    if gpu_ok:
        v_col = color_for(vram_state, c_accent)
        parts.append(f"<span foreground='{c_subtle}'>VRAM::</span><span foreground='{v_col}' weight='700'>{vram_pct}%</span>")

    parts.append(psi_glyph(psi_c) + psi_glyph(psi_m) + psi_glyph(psi_i))
    if down_svcs:
        parts.append(f"<span foreground='{c_crit}' weight='700'>●</span>")
    text = "  ".join(parts)
else:
    temp_icon = "󰸁" if cpu_temp >= 85 else ("󱃂" if cpu_temp >= 75 else ("󰔏" if cpu_temp >= 55 else "󱃃"))
    text = f"{temp_icon} {temp_disp}   󰍛 {mem_short}"
    if gpu_ok:
        text += f"   󰢮 {vram_pct}%"

tip_lines = [
    f"CPU: {cpu_pct}% · {temp_disp} ({cpu_freq:.2f} GHz) · carga {load_avg}" + (" [THROTTLING]" if cpu_throt else ""),
    f"RAM: {mem_used:.1f} / {mem_tot:.1f} GiB ({mem_pct}%) · Disp {mem_avail:.1f} GiB",
    f"Swap: {swap_used:.1f} / {swap_tot:.1f} GiB" if swap_tot > 0 else "Swap: desactivada",
]
if gpu_ok:
    g_extra = f" · {gpu_temp}°C" if gpu_temp >= 0 else ""
    if gpu_w >= 0:
        g_extra += f" · {round(gpu_w)}W"
    tip_lines.append(f"GPU: {gpu_core}% · VRAM {vram_used_g:.1f}/{vram_tot_g:.1f}G ({vram_pct}%){g_extra}")
nvme_txt = f"{nvme_t}°C · " if nvme_t >= 0 else ""
tip_lines.append(f"NVMe: {nvme_txt}R {d_read:.1f} / W {d_write:.1f} MB/s")
tip_lines.append(f"PSI (avg10): C {psi_c:.1f} · M {psi_m:.1f} · I {psi_i:.1f}")
if svcs:
    svc_str = " · ".join(f"{s.get('label','')}({s.get('status','')})" for s in svcs if isinstance(s, dict))
    tip_lines.append(f"Servicios: {svc_str}")
tip_lines.append("Click izq.: btop · Click der.: widgets de escritorio")

print(json.dumps({"text": text, "class": overall, "tooltip": "\n".join(tip_lines)}, ensure_ascii=False))
PY
    then
        exit 0
    fi
fi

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

cpu_state="normal"
if [ -n "$CPU_TEMP_C" ]; then
    temp_disp="${CPU_TEMP_C}°C"
    if [ "$CPU_TEMP_C" -ge 85 ]; then
        temp_icon="󰸁"
        cpu_state="critical"
    elif [ "$CPU_TEMP_C" -ge 75 ]; then
        temp_icon="󱃂"
        cpu_state="warning"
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
    class="$cpu_state"

    if [ "$HUD_MODE" = "1" ]; then
        case "$class" in
            critical) text="<span foreground='${HUD_CRIT}' weight='bold'>CPU::${temp_disp}</span>" ;;
            warning)  text="<span foreground='${HUD_WARN}' weight='bold'>CPU::${temp_disp}</span>" ;;
            *)        text="<span foreground='${HUD_SUBTLE}'>CPU::</span><span weight='600'>${temp_disp}</span>" ;;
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
                mf = sprintf("%.1f / %.1f GiB (%d%%)", mu / 1048576, mt / 1048576, mp)
            } else {
                mp = 0
                ms = "--G"
                mf = "n/d"
            }
            if (st > 0) {
                su = st - sf
                sp = int((su * 100) / st)
                swf = sprintf("%.1f / %.1f GiB (%d%%)", su / 1048576, st / 1048576, sp)
            } else {
                swf = "desactivada"
            }
            printf "%s|%s|%d|%s\n", ms, mf, mp, swf
        }
    ' /proc/meminfo 2>/dev/null || printf -- '--G|n/d|0|n/d\n')"

    IFS='|' read -r mem_short mem_full mem_pct swap_full <<<"$mem_stats"

    mem_state="normal"
    if [ "$mem_pct" -ge 90 ]; then
        mem_state="critical"
    elif [ "$mem_pct" -ge 75 ]; then
        mem_state="warning"
    fi

    class="normal"
    if [ "$cpu_state" = "critical" ] || [ "$mem_state" = "critical" ]; then
        class="critical"
    elif [ "$cpu_state" = "warning" ] || [ "$mem_state" = "warning" ]; then
        class="warning"
    fi

    if [ "$HUD_MODE" = "1" ]; then
        case "$cpu_state" in
            critical) cpu_span="<span foreground='${HUD_CRIT}' weight='700'>${temp_disp}</span>" ;;
            warning)  cpu_span="<span foreground='${HUD_WARN}' weight='700'>${temp_disp}</span>" ;;
            *)        cpu_span="<span weight='600'>${temp_disp}</span>" ;;
        esac
        case "$mem_state" in
            critical) mem_span="<span foreground='${HUD_CRIT}' weight='700'>${mem_short}</span>" ;;
            warning)  mem_span="<span foreground='${HUD_WARN}' weight='700'>${mem_short}</span>" ;;
            *)        mem_span="<span weight='600'>${mem_short}</span>" ;;
        esac
        text="<span foreground='${HUD_SUBTLE}'>SYS::</span>${cpu_span}<span foreground='${HUD_SUBTLE}'> · </span>${mem_span}"
    else
        text="${temp_icon} ${temp_disp}   󰍛 ${mem_short}"
    fi

    tooltip="${temp_line}"$'\n'"RAM: ${mem_full}"$'\n'"Swap: ${swap_full}"$'\n'"Carga: ${load_avg}"$'\n'"Click: abrir btop"
fi

esc_text="${text//\\/\\\\}"
esc_text="${esc_text//\"/\\\"}"
esc_tip="${tooltip//\\/\\\\}"
esc_tip="${esc_tip//\"/\\\"}"
esc_tip="${esc_tip//$'\n'/\\n}"

printf '{"text": "%s", "class": "%s", "tooltip": "%s"}\n' \
    "$esc_text" "$class" "$esc_tip"
