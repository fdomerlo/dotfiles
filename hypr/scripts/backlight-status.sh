#!/usr/bin/env bash
# ==============================================================================
# Indicador de brillo para Waybar (módulo custom/backlight).
#
# Solo reporta brillo de pantalla real (clase `backlight` de brightnessctl).
# En equipos sin backlight (desktops con monitores externos) devuelve texto
# vacío y Waybar oculta el módulo con `hide-empty-text`.
#
# Evita el falso "LUM::0%": Waybar 0.16 también enumera LEDs del teclado en el
# subsistema `leds` (input3::kana, capslock, …) y los elegía como "brillo"
# cuando no había backlight de pantalla.
#
# Uso: backlight-status.sh    # JSON para Waybar
# ==============================================================================
set -euo pipefail

line="$(brightnessctl -c backlight info -m 2>/dev/null | head -n1)" || line=""

if [ -n "$line" ]; then
    percent="$(cut -d, -f4 <<<"$line")"
    percent="${percent%\%}"
fi

if [[ "${percent:-}" =~ ^[0-9]+$ ]]; then
    printf '{"text":"%s%%","tooltip":"Brillo: %s%%"}\n' "$percent" "$percent"
else
    printf '{"text":""}\n'
fi
