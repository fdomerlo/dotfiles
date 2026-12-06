#!/usr/bin/env bash
# ==============================================================================
# Monitoreo de estado VPN (OpenVPN / WireGuard) para Waybar (JSON)
# ==============================================================================
set -euo pipefail

vpn_name=""
while IFS= read -r line; do
    case "$line" in
        *:vpn)
            vpn_name="${line%:vpn}"
            break
            ;;
        *:wireguard)
            vpn_name="${line%:wireguard}"
            break
            ;;
    esac
done < <(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null || true)

if [ -n "$vpn_name" ]; then
    if command -v jq >/dev/null 2>&1; then
        jq -nc --arg name "$vpn_name" \
            '{text: (" " + $name), tooltip: ("VPN conectada: " + $name + "\nClick para administrar"), class: "connected"}'
    else
        esc="${vpn_name//\\/\\\\}"
        esc="${esc//\"/\\\"}"
        printf '{"text": "\uf132 %s", "tooltip": "VPN conectada: %s\\nClick para administrar", "class": "connected"}\n' "$esc" "$esc"
    fi
else
    printf '{"text": "", "tooltip": "Sin VPN activa\\nClick para conectar", "class": "disconnected"}\n'
fi
