#!/usr/bin/env bash
# ==============================================================================
# Lanza el calendario predeterminado de la estación (MIME text/calendar), con
# respaldo automático a gnome-calendar.
# ==============================================================================
set -euo pipefail

if command -v xdg-mime >/dev/null 2>&1 && command -v gtk-launch >/dev/null 2>&1; then
    default_desktop="$(xdg-mime query default text/calendar 2>/dev/null || true)"
    if [ -n "$default_desktop" ] && gtk-launch "$default_desktop" "$@" >/dev/null 2>&1; then
        exit 0
    fi
fi

if command -v gnome-calendar >/dev/null 2>&1; then
    exec gnome-calendar "$@"
fi

command -v notify-send >/dev/null 2>&1 &&
    notify-send -a "Calendario" -t 4500 \
        "No hay aplicación de calendario disponible" \
        "Instalala con 'sudo apt install gnome-calendar' o configurá un manejador para text/calendar." || true

exit 1
