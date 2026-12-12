#!/usr/bin/env bash
# ==============================================================================
# Volumen, brillo e indicadores de teclado (Caps/Num Lock) con SwayOSD y
# respaldo directo (wpctl/brightnessctl).
#
# Uso:
#   osd.sh volume raise|lower|mute
#   osd.sh mic mute
#   osd.sh brightness raise|lower
#   osd.sh lock caps|num
# ==============================================================================
set -euo pipefail

action="${1:-}"
sub="${2:-}"

if command -v swayosd-client >/dev/null 2>&1 && pgrep -x swayosd-server >/dev/null 2>&1; then
    case "$action:$sub" in
        volume:raise)     exec swayosd-client --output-volume raise ;;
        volume:lower)     exec swayosd-client --output-volume lower ;;
        volume:mute)      exec swayosd-client --output-volume mute-toggle ;;
        mic:mute)         exec swayosd-client --input-volume mute-toggle ;;
        brightness:raise) exec swayosd-client --brightness raise ;;
        brightness:lower) exec swayosd-client --brightness lower ;;
        lock:caps)        exec swayosd-client --caps-lock ;;
        lock:num)         exec swayosd-client --num-lock ;;
    esac
fi

case "$action:$sub" in
    volume:raise)
        wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+
        ;;
    volume:lower)
        wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
        ;;
    volume:mute)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        ;;
    mic:mute)
        wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        ;;
    brightness:raise)
        brightnessctl set 5%+ >/dev/null
        ;;
    brightness:lower)
        brightnessctl set 5%- >/dev/null
        ;;
    lock:caps|lock:num)
        # SwayOSD muestra el indicador; sin OSD no hay acción adicional.
        ;;
    *)
        echo "Uso: $0 {volume raise|lower|mute|mic mute|brightness raise|lower|lock caps|num}" >&2
        exit 2
        ;;
esac
