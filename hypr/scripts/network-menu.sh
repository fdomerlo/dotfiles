#!/usr/bin/env bash
# ==============================================================================
# Menú de red Wi-Fi y VPN (OpenVPN / WireGuard) interactivo para Hyprland (Fuzzel)
#
# Incluye:
#   - Conectar / desconectar VPNs configuradas en NetworkManager (con fallback a
#     terminal flotante si requiere contraseña o 2FA)
#   - Listado en vivo de redes Wi-Fi con intensidad y seguridad
#   - Conexión directa a redes guardadas o abiertas, y prompt de contraseña en
#     Fuzzel (--password) para redes protegidas nuevas
#   - Rescanear redes Wi-Fi, activar/desactivar radio y nm-connection-editor
# ==============================================================================
set -euo pipefail

signal_waybar_vpn() {
    pkill -RTMIN+13 waybar 2>/dev/null || true
}

notify_net() {
    local urgency="$1" icon="$2" title="$3" body="$4"
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a "NetworkManager" -u "$urgency" -i "$icon" "$title" "$body" 2>/dev/null || true
}

signal_icon() {
    local sig="${1:-0}"
    if ! [[ "$sig" =~ ^[0-9]+$ ]]; then
        sig=0
    fi
    if [ "$sig" -ge 75 ]; then
        printf '󰤨'
    elif [ "$sig" -ge 50 ]; then
        printf '󰤥'
    elif [ "$sig" -ge 25 ]; then
        printf '󰤢'
    else
        printf '󰤟'
    fi
}

declare -a ROW_LABELS=()
declare -a ROW_ACTIONS=()

add_row() {
    ROW_LABELS+=("$1")
    ROW_ACTIONS+=("$2")
}

# 1. Detectar VPNs configuradas y activas
all_vpns=()
while IFS= read -r line; do
    [ -n "$line" ] && all_vpns+=("$line")
done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null | grep -E ':(vpn|wireguard)$' | sed -E 's/:(vpn|wireguard)$//' || true)

active_vpns=()
while IFS= read -r line; do
    [ -n "$line" ] && active_vpns+=("$line")
done < <(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | grep -E ':(vpn|wireguard)$' | sed -E 's/:(vpn|wireguard)$//' || true)

is_vpn_active() {
    local target="$1" v
    for v in "${active_vpns[@]:-}"; do
        [ "$v" = "$target" ] && return 0
    done
    return 1
}

# 2. Detectar estado de Wi-Fi, conexiones guardadas y redes visibles
wifi_radio="$(nmcli radio wifi 2>/dev/null || echo "disabled")"
active_wifi="$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | grep ':802-11-wireless$' | sed 's/:802-11-wireless$//' | head -n1 || true)"

saved_wifis=()
while IFS= read -r line; do
    [ -n "$line" ] && saved_wifis+=("$line")
done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null | grep ':802-11-wireless$' | sed 's/:802-11-wireless$//' || true)

is_wifi_saved() {
    local target="$1" w
    for w in "${saved_wifis[@]:-}"; do
        [ "$w" = "$target" ] && return 0
    done
    return 1
}

# Bloque VPN
if [ "${#all_vpns[@]}" -gt 0 ]; then
    for vpn in "${all_vpns[@]}"; do
        if is_vpn_active "$vpn"; then
            add_row "󰌆 Desconectar VPN: $vpn [CONECTADA]" "vpn-down:$vpn"
        else
            add_row "󰌆 Conectar VPN: $vpn [DESCONECTADA]" "vpn-up:$vpn"
        fi
    done
fi

# Bloque Wi-Fi
if [ "$wifi_radio" = "enabled" ]; then
    if [ -n "$active_wifi" ]; then
        add_row "󰤨 Desconectar Wi-Fi: $active_wifi [ACTIVA]" "wifi-down:$active_wifi"
    fi
    add_row "󰑐 Rescanear redes Wi-Fi" "wifi-rescan"

    # Listar redes disponibles deduplicadas por SSID (mayor señal primero)
    while IFS=$'\t' read -r in_use ssid signal security; do
        [ -n "$ssid" ] || continue
        icon="$(signal_icon "$signal")"
        lock_tag=""
        sec_flag="open"
        if [ -n "$security" ] && [ "$security" != "--" ]; then
            lock_tag=" · "
            sec_flag="secure"
        fi
        if [ "$in_use" = "*" ]; then
            add_row "$icon $ssid [CONECTADA · ${signal}%${lock_tag}]" "wifi-down:$ssid"
        elif is_wifi_saved "$ssid"; then
            add_row "$icon $ssid [${signal}% · guardada${lock_tag}]" "wifi-up-saved:$ssid"
        else
            add_row "$icon $ssid [${signal}%${lock_tag}]" "wifi-connect:${sec_flag}:$ssid"
        fi
    done < <(
        nmcli -t -e yes -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null \
            | python3 -c '
import sys

def split_nmcli(line: str):
    parts = []
    cur = []
    esc = False
    for ch in line:
        if esc:
            cur.append(ch)
            esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    parts.append("".join(cur))
    return parts

best = {}
for raw in sys.stdin:
    line = raw.rstrip("\r\n")
    if not line:
        continue
    cols = split_nmcli(line)
    if len(cols) < 4:
        continue
    in_use = cols[0].strip()
    ssid = cols[1].strip()
    sig_str = cols[2].strip()
    sec = ":".join(cols[3:]).strip()
    if not ssid:
        continue
    try:
        sig = int(sig_str)
    except ValueError:
        sig = 0
    prev = best.get(ssid)
    if prev is None or (in_use == "*" and prev[0] != "*") or (in_use == prev[0] and sig > prev[1]):
        best[ssid] = (in_use, sig, sec)

rows = sorted(best.items(), key=lambda kv: (0 if kv[1][0] == "*" else 1, -kv[1][1], kv[0].lower()))
for ssid, (in_use, sig, sec) in rows[:14]:
    print(f"{in_use}\t{ssid}\t{sig}\t{sec}")
' || true
    )

    add_row "󰤮 Desactivar Wi-Fi" "wifi-off"
else
    add_row "󰤨 Activar Wi-Fi" "wifi-on"
fi

add_row "󰢻 Abrir configuración avanzada (nm-connection-editor)" "editor"

# 3. Mostrar menú Fuzzel (mantener --prompt "Red: " para toggle-menu.sh)
num_lines="${#ROW_LABELS[@]}"
[ "$num_lines" -gt 14 ] && num_lines=14
[ "$num_lines" -lt 3 ] && num_lines=3

idx="$(printf '%s\n' "${ROW_LABELS[@]}" | fuzzel --dmenu \
    --index \
    --prompt "Red: " \
    --width 48 \
    --lines "$num_lines")" || exit 0

[ -n "$idx" ] || exit 0
action="${ROW_ACTIONS[$idx]:-}"
[ -n "$action" ] || exit 0

case "$action" in
    vpn-down:*)
        vpn_name="${action#vpn-down:}"
        if nmcli connection down "$vpn_name" >/dev/null 2>&1; then
            signal_waybar_vpn
            notify_net normal network-vpn "VPN Desconectada" "Se ha desconectado de $vpn_name."
        else
            notify_net critical dialog-error "Error VPN" "No se pudo desconectar de $vpn_name."
        fi
        ;;
    vpn-up:*)
        vpn_name="${action#vpn-up:}"
        notify_net normal network-vpn "VPN" "Conectando a $vpn_name..."
        if nmcli connection up "$vpn_name" >/dev/null 2>&1; then
            signal_waybar_vpn
            notify_net normal network-vpn "VPN Conectada" "Conexión establecida con $vpn_name."
        elif command -v kitty >/dev/null 2>&1; then
            if kitty --class=tui-float --title "VPN: $vpn_name" -- nmcli --ask connection up "$vpn_name"; then
                signal_waybar_vpn
                notify_net normal network-vpn "VPN Conectada" "Conexión establecida con $vpn_name."
            else
                notify_net critical dialog-error "Error VPN" "No se pudo conectar a $vpn_name. Revisá tus credenciales o conexión."
            fi
        else
            notify_net critical dialog-error "Error VPN" "No se pudo conectar a $vpn_name. Revisá tus certificados o conexión."
        fi
        ;;
    wifi-rescan)
        notify_net low network-wireless "Wi-Fi" "Escaneando redes disponibles..."
        nmcli device wifi rescan >/dev/null 2>&1 || true
        sleep 1
        exec "$0"
        ;;
    wifi-down:*)
        ssid="${action#wifi-down:}"
        if nmcli connection down "$ssid" >/dev/null 2>&1; then
            signal_waybar_vpn
            notify_net normal network-wireless-offline "Wi-Fi" "Desconectado de $ssid."
        else
            notify_net critical dialog-error "Error Wi-Fi" "No se pudo desconectar de $ssid."
        fi
        ;;
    wifi-up-saved:*)
        ssid="${action#wifi-up-saved:}"
        notify_net normal network-wireless "Wi-Fi" "Conectando a $ssid..."
        if nmcli connection up "$ssid" >/dev/null 2>&1; then
            signal_waybar_vpn
            notify_net normal network-wireless "Wi-Fi Conectado" "Conectado a $ssid."
        else
            notify_net critical dialog-error "Error Wi-Fi" "No se pudo conectar a $ssid."
        fi
        ;;
    wifi-connect:*)
        rest="${action#wifi-connect:}"
        sec_flag="${rest%%:*}"
        ssid="${rest#*:}"
        if [ "$sec_flag" = "open" ]; then
            notify_net normal network-wireless "Wi-Fi" "Conectando a $ssid..."
            if nmcli device wifi connect "$ssid" >/dev/null 2>&1; then
                signal_waybar_vpn
                notify_net normal network-wireless "Wi-Fi Conectado" "Conectado a $ssid."
            else
                notify_net critical dialog-error "Error Wi-Fi" "No se pudo conectar a $ssid."
            fi
        else
            pw="$(printf '' | fuzzel --dmenu --password --prompt "Clave ($ssid): " --width 44 --lines 0)" || exit 0
            [ -n "$pw" ] || exit 0
            notify_net normal network-wireless "Wi-Fi" "Conectando a $ssid..."
            if nmcli device wifi connect "$ssid" password "$pw" >/dev/null 2>&1; then
                signal_waybar_vpn
                notify_net normal network-wireless "Wi-Fi Conectado" "Conectado a $ssid."
            else
                notify_net critical dialog-error "Error Wi-Fi" "No se pudo conectar a $ssid. Verificá la clave."
            fi
        fi
        ;;
    wifi-off)
        nmcli radio wifi off
        signal_waybar_vpn
        notify_net normal network-wireless-offline "Wi-Fi" "Wi-Fi desactivado."
        ;;
    wifi-on)
        nmcli radio wifi on
        signal_waybar_vpn
        notify_net normal network-wireless "Wi-Fi" "Wi-Fi activado."
        ;;
    editor)
        setsid nm-connection-editor >/dev/null 2>&1 </dev/null &
        ;;
esac
