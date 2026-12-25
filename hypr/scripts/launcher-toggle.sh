#!/usr/bin/env bash
# ==============================================================================
# Abre o cierra el Lanzador / Centro Unificado según el stack visual activo
# (Quickshell IPC o Rofi 2.0 Wayland nativo).
#
# Uso:
#   launcher-toggle.sh              # alterna en la pestaña global Todo / Apps
#   launcher-toggle.sh todo         # abre o alterna en Todo / Dashboard
#   launcher-toggle.sh apps         # abre o alterna en Apps
#   launcher-toggle.sh dev          # abre en Dev & IA
#   launcher-toggle.sh capturar     # abre en Capturar / Media
#   launcher-toggle.sh estilo       # abre en Estilo / Apariencia
#   launcher-toggle.sh sistema      # abre en Sistema
#   launcher-toggle.sh manuales     # abre en Ayuda
#   launcher-toggle.sh ventanas     # delega en overview-toggle.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

tab="${1:-todo}"

if [ "$tab" = "ventanas" ]; then
    exec "$SCRIPT_DIR/overview-toggle.sh"
fi

stack="$(desktop_active_stack)"

if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    pkill -x fuzzel 2>/dev/null || true
    pkill -x rofi 2>/dev/null || true

    qs_dispatch_tab() {
        case "$tab" in
            ""|todo|all)
                qs ipc call launcher toggle >/dev/null 2>&1
                ;;
            apps|drun)
                qs ipc call launcher openTab apps >/dev/null 2>&1
                ;;
            dev|capturar|estilo|sistema)
                qs ipc call launcher openTab "$tab" >/dev/null 2>&1
                ;;
            manuales)
                # La pestaña Ayuda/Manuales vive en Rofi; hacer fallback directo.
                return 1
                ;;
            *)
                qs ipc call launcher toggle >/dev/null 2>&1
                ;;
        esac
    }

    if [ "$tab" != "manuales" ]; then
        if qs_dispatch_tab; then
            exit 0
        fi

        if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
            setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
            for _ in $(seq 1 30); do
                if qs_dispatch_tab; then
                    exit 0
                fi
                sleep 0.1
            done
        fi
    fi
fi

command -v rofi >/dev/null 2>&1 || exit 0

# Una sola pasada sobre /proc: cierra fuzzel si hubiera un submenú abierto y
# alterna Rofi si ya está visible (ahorra dos escaneos pkill/pgrep).
rofi_open=0
for comm_file in /proc/[0-9]*/comm; do
    [ -O "$comm_file" ] || continue
    IFS= read -r proc_name <"$comm_file" 2>/dev/null || continue
    case "$proc_name" in
        fuzzel)
            pid="${comm_file#/proc/}"
            kill "${pid%/comm}" 2>/dev/null || true
            ;;
        rofi)
            pid="${comm_file#/proc/}"
            kill "${pid%/comm}" 2>/dev/null || true
            rofi_open=1
            ;;
    esac
done
[ "$rofi_open" -eq 1 ] && exit 0

case "$tab" in
    todo|all|"") mode="todo" ;;
    apps|drun) mode="apps" ;;
    dev|capturar|estilo|sistema|manuales) mode="$tab" ;;
    *) mode="todo" ;;
esac

rofi -show "$mode" &
rofi_pid=$!
if [ -x "$SCRIPT_DIR/rofi-focus-guard.py" ]; then
    "$SCRIPT_DIR/rofi-focus-guard.py" "$rofi_pid" >/dev/null 2>&1 </dev/null &
fi
wait "$rofi_pid" 2>/dev/null || true
