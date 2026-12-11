#!/usr/bin/env bash
# ==============================================================================
# Indicador de mute para Waybar (módulo custom/volume).
#
# El volumen normal no se muestra en la barra: el slider vive en el centro de
# control de SwayNC. Solo cuando el sink por defecto está silenciado se emite
# "VOL::MUTE" (en rojo vía CSS). Sin mute devuelve texto vacío y Waybar oculta
# el módulo con `hide-empty-text`.
#
# Uso: volume-mute-status.sh    # JSON para Waybar
# ==============================================================================
set -euo pipefail

line="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)" || line=""

if [[ "$line" == *MUTED* ]]; then
    volume="$(LC_ALL=C awk '{printf "%d", $2 * 100}' <<<"$line")"
    printf '{"text":"MUTE","tooltip":"Volumen silenciado (%s%%)\\nClick: reactivar · click der.: mezclador","class":"muted"}\n' "$volume"
else
    printf '{"text":""}\n'
fi
