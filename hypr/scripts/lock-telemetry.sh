#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/lock-telemetry.sh - Telemetría liviana para el HUD de Hyprlock
#
# Diseñado para ejecutarse periódicamente desde `label { text = cmd[update:...] }`
# sin levantar runtimes pesados ni emitir caracteres reservados de Pango (<, >, &).
# Mantiene un ancho máximo fijo de 58 caracteres Unicode para el HUD libre
# de SOC Console.
#
# Uso:
#   lock-telemetry.sh [soc-feed]   # Cabecera SOC + feed progresivo (máx. 14 líneas)
# ==============================================================================
set -euo pipefail

LC_ALL=C.UTF-8
export LC_ALL

readonly MAX_COLS=58
readonly DIVIDER="────────────────────────────────────────────"

sanitize() {
    tr -d '<>&'
}

fit_line() {
    local clean
    clean="$(printf '%s' "$1" | tr -d '\r\n<>&')"
    printf '%s\n' "${clean:0:$MAX_COLS}"
}

fmt_uptime() {
    local secs d h m
    secs="${1%.*}"
    d=$((secs / 86400))
    h=$(((secs % 86400) / 3600))
    m=$(((secs % 3600) / 60))
    if [ "$d" -gt 0 ]; then
        printf '%dd%02dh%02dm' "$d" "$h" "$m"
    else
        printf '%02dh%02dm' "$h" "$m"
    fi
}

read_cpu_temp() {
    local hw name raw
    for hw in /sys/class/hwmon/hwmon*; do
        [ -r "$hw/name" ] && [ -r "$hw/temp1_input" ] || continue
        name="$(cat "$hw/name" 2>/dev/null || true)"
        case "$name" in
            k10temp|coretemp|zenpower|cpu_thermal)
                raw="$(cat "$hw/temp1_input" 2>/dev/null || true)"
                if [[ "$raw" =~ ^[0-9]+$ ]] && [ "$raw" -gt 1000 ]; then
                    printf '%dC' "$((raw / 1000))"
                    return 0
                fi
                ;;
        esac
    done
    return 1
}

probe_host_facts() {
    read -r HOST_NAME </proc/sys/kernel/hostname 2>/dev/null || HOST_NAME="workstation"
    HOST_NAME="${HOST_NAME%%.*}"
    read -r KERNEL_REL </proc/sys/kernel/osrelease 2>/dev/null || KERNEL_REL="linux"
    KERNEL_SHORT="${KERNEL_REL%%-*}"
    read -r UP_SECS _ </proc/uptime 2>/dev/null || UP_SECS="0"
    UPTIME_STR="$(fmt_uptime "$UP_SECS")"
    LOAD_STR="$(awk '{printf "%s %s %s", $1, $2, $3}' /proc/loadavg 2>/dev/null || printf 'n/a')"

    read -r _ _ _ PROCS_PAIR _ </proc/loadavg 2>/dev/null || PROCS_PAIR="?/?"
    PROCS_RUN="${PROCS_PAIR%%/*}"
    PROCS_TOT="${PROCS_PAIR#*/}"

    MEM_COMPACT="$(awk '
        /^MemTotal:/     { t = $2 }
        /^MemAvailable:/ { a = $2 }
        END {
            if (t > 0) {
                u = t - a
                printf "%.1f/%.1fG(%d%%)", u / 1048576, t / 1048576, (u * 100) / t
            } else {
                printf "n/a"
            }
        }
    ' /proc/meminfo 2>/dev/null || printf 'n/a')"

    SWAP_COMPACT="$(awk '
        /^SwapTotal:/ { t = $2 }
        /^SwapFree:/  { f = $2 }
        END {
            if (t > 0) {
                u = t - f
                printf "%.1f/%.1fG", u / 1048576, t / 1048576
            } else {
                printf "OFF"
            }
        }
    ' /proc/meminfo 2>/dev/null || printf 'n/a')"

    local route_line
    route_line="$(ip -4 route get 1.1.1.1 2>/dev/null | head -n1 || true)"
    if [ -n "$route_line" ]; then
        NET_IFACE="$(awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}' <<<"$route_line")"
        NET_IP="$(awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' <<<"$route_line")"
    else
        NET_IFACE=""
        NET_IP=""
    fi
    if [ -z "$NET_IFACE" ]; then
        NET_IFACE="OFFLINE"
        NET_IP="0.0.0.0"
    else
        [ -n "$NET_IP" ] || NET_IP="DHCP"
    fi

    VPN_IFACES="$(ip -o link show up 2>/dev/null | awk -F': ' '{print $2}' | cut -d@ -f1 | grep -E '^(wg|tun|tap|proton|tailscale)[0-9A-Za-z_-]*$' | paste -sd ',' - || true)"
    if [ -n "$VPN_IFACES" ]; then
        VPN_SHORT="UP:$VPN_IFACES"
    else
        VPN_SHORT="OFF"
    fi

    VM_RUNNING=0
    local vms_dir="${VMS_DIR:-$HOME/VMs}"
    if [ -d "$vms_dir" ]; then
        local pid_file pid
        while IFS= read -r pid_file; do
            [ -r "$pid_file" ] || continue
            pid="$(head -n 1 "$pid_file" 2>/dev/null || true)"
            if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
                VM_RUNNING=$((VM_RUNNING + 1))
            fi
        done < <(find "$vms_dir" -maxdepth 2 -name '*.pid' 2>/dev/null || true)
    fi

    CPU_TEMP="$(read_cpu_temp || printf 'n/a')"
}

last_login_line() {
    if command -v last >/dev/null 2>&1; then
        last -n 1 -w 2>/dev/null | head -n1 | awk '{print $1 "@" $2 " " $5 " " $6 " " $7}' | sanitize || true
    fi
}

# Lee entradas reales del journal: si el usuario tiene acceso al journal del sistema
# (grupo systemd-journal/adm), prioriza eventos del sistema; si no, usa journal --user.
recent_journal_lines() {
    local count="${1:-1}"
    command -v journalctl >/dev/null 2>&1 || return 0

    local raw=""
    if id -nG 2>/dev/null | tr ' ' '\n' | grep -qxE 'adm|systemd-journal'; then
        raw="$(journalctl -q -n 40 -o short-iso --no-pager 2>/dev/null || true)"
    fi
    if [ -z "$raw" ]; then
        raw="$(journalctl -q --user -n 30 -o short-iso --no-pager 2>/dev/null || true)"
    fi

    [ -n "$raw" ] || return 0
    local line
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        fit_line "$line"
    done < <(
        printf '%s\n' "$raw" \
            | grep -v 'health_status' \
            | tail -n "$count" \
            | sed -E 's/^[^T]+T([0-9:]+)-[^ ]+ [^ ]+ ([^:]+): (.*)$/[\1] \2: \3/' \
            || true
    )
}

# Genera una línea nueva por tick para el feed progresivo de soc-console.
next_soc_line() {
    local step="$1" ts tcp_est net_io top_procs fs_root last_pkg j_entry line
    ts="$(date +"%H:%M:%S")"

    case $((step % 6)) in
        0)
            line="[MON $ts] ld=${LOAD_STR%% *} · pr=$PROCS_RUN/$PROCS_TOT · $CPU_TEMP"
            ;;
        1)
            j_entry="$(recent_journal_lines 1 || true)"
            if [ -n "$j_entry" ] && ! grep -Fqx -- "$j_entry" "$FEED_LOG" 2>/dev/null; then
                line="$j_entry"
            else
                tcp_est="$(ss -Ht state established 2>/dev/null | wc -l || echo 0)"
                line="[SEC $ts] pam_unix armed · tcp=$tcp_est · vm=$VM_RUNNING"
            fi
            ;;
        2)
            net_io="$(awk '
                NR > 2 {
                    gsub(/:/, "", $1)
                    if ($1 != "lo" && $2 + $10 > 0) {
                        printf "%s rx=%.1fM tx=%.1fM", $1, $2 / 1048576, $10 / 1048576
                        exit
                    }
                }
            ' /proc/net/dev 2>/dev/null || printf 'idle')"
            line="[IO  $ts] ${net_io:-idle}"
            ;;
        3)
            top_procs="$(ps -eo comm=,rss= --sort=-rss 2>/dev/null | awk '
                NR <= 3 {
                    if (NR > 1) out = out " · "
                    out = out sprintf("%s(%dM)", $1, int($2 / 1024))
                }
                END { print out }
            ' || printf 'n/a')"
            line="[TOP $ts] $top_procs"
            ;;
        4)
            fs_root="$(df -P / 2>/dev/null | awk 'NR==2{print $5 "(" $4 ")"}')"
            line="[FS  $ts] /=${fs_root:-n/a} · zram=$SWAP_COMPACT"
            ;;
        5)
            last_pkg="$(grep -E ' (install|upgrade) ' /var/log/dpkg.log 2>/dev/null | tail -n1 | awk '{print $1 " " $4}' | cut -d: -f1 || true)"
            if [ -n "$last_pkg" ]; then
                line="[PKG $ts] apt: $last_pkg"
            else
                line="[SVC $ts] hypridle/quickshell · lock=300s"
            fi
            ;;
    esac

    fit_line "$line"
}

# HUD completo en esquina superior derecha: cabecera fija + feed progresivo en tmpfs.
# Usa flock + timestamp para sincronizar múltiples monitores sin duplicar ticks.
render_soc_feed() {
    probe_host_facts

    local run_dir="${XDG_RUNTIME_DIR:-/tmp}"
    local FEED_LOG="$run_dir/hyprlock-soc.feed"
    local STATE_FILE="$run_dir/hyprlock-soc.state"
    local LOCK_FILE="$run_dir/hyprlock-soc.lock"
    local now ts login_info
    now="$(date +%s)"
    ts="$(date +"%H:%M:%S")"
    login_info="$(last_login_line)"

    exec 9>"$LOCK_FILE"
    flock -w 1 9 2>/dev/null || true

    local prev_ts=0 tick=0
    if [ -r "$STATE_FILE" ]; then
        read -r prev_ts tick <"$STATE_FILE" 2>/dev/null || { prev_ts=0; tick=0; }
    fi

    # Si es un bloqueo nuevo (>8s desde el último refresco) o no existe buffer, reiniciar feed
    if [ ! -f "$FEED_LOG" ] || [ $((now - prev_ts)) -gt 8 ]; then
        {
            fit_line "[SEC $ts] session-lock active · pam armed"
            fit_line "[NET $ts] $NET_IFACE $NET_IP · vpn $VPN_SHORT"
            if [ -n "$login_info" ]; then
                fit_line "[LOG $ts] auth.last $login_info"
            fi
        } >"$FEED_LOG"
        printf '%s %s\n' "$now" "0" >"$STATE_FILE"
    elif [ $((now - prev_ts)) -ge 1 ]; then
        tick=$((tick + 1))
        next_soc_line "$tick" >>"$FEED_LOG"
        tail -n 10 "$FEED_LOG" >"$FEED_LOG.tmp" && mv -f "$FEED_LOG.tmp" "$FEED_LOG"
        printf '%s %s\n' "$now" "$tick" >"$STATE_FILE"
    fi

    local kvm_tag line
    kvm_tag="$([ -c /dev/kvm ] && printf '%dVMs' "$VM_RUNNING" || printf 'off')"

    fit_line "SOC // $HOST_NAME · up $UPTIME_STR · $KERNEL_SHORT"
    fit_line "MEM $MEM_COMPACT · CPU $CPU_TEMP · LD ${LOAD_STR%% *}"
    fit_line "NET $NET_IFACE $NET_IP · VPN $VPN_SHORT · KVM $kvm_tag"
    printf '%s\n' "$DIVIDER"

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        fit_line "$line"
    done < <(tail -n 10 "$FEED_LOG" 2>/dev/null || true)
}

case "${1:-soc-feed}" in
    ""|soc-feed)
        render_soc_feed
        ;;
    *)
        printf 'Uso: %s [soc-feed]\n' "$0" >&2
        exit 2
        ;;
esac
