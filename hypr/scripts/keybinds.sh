#!/usr/bin/env bash
# ==============================================================================
# Cheatsheet de atajos: lee los binds activos de Hyprland y los muestra en fuzzel.
#
# Uso:
#   keybinds.sh          # cheatsheet interactivo en fuzzel
#   keybinds.sh --tsv    # salida tecla<TAB>acción para Quickshell
#
# El texto "Atajos" se pasa como --prompt para que toggle-menu.sh pueda
# reconocer el menú y cerrarlo con la misma tecla.
# ==============================================================================
set -euo pipefail

OUTPUT_MODE="menu"
if [ "${1:-}" = "--tsv" ]; then
    OUTPUT_MODE="tsv"
fi

for bin in hyprctl jq; do
    command -v "$bin" >/dev/null 2>&1 || exit 1
done
if [ "$OUTPUT_MODE" = "menu" ]; then
    command -v fuzzel >/dev/null 2>&1 || exit 1
fi

mods() {
    local mask="$1" out=()
    (( mask & 64 )) && out+=("Super")
    (( mask & 4 )) && out+=("Ctrl")
    (( mask & 8 )) && out+=("Alt")
    (( mask & 1 )) && out+=("Shift")
    local IFS="+"
    printf '%s' "${out[*]}"
}

keyname() {
    case "$1" in
        grave)              printf '`' ;;
        slash)              printf '/' ;;
        equal)              printf '=' ;;
        Return)             printf 'Enter' ;;
        Escape)             printf 'Esc' ;;
        Space)              printf 'Espacio' ;;
        Page_Down)          printf 'Av.Pág' ;;
        Page_Up)            printf 'Re.Pág' ;;
        left)               printf '←' ;;
        right)              printf '→' ;;
        up)                 printf '↑' ;;
        down)               printf '↓' ;;
        Print)              printf 'Print' ;;
        mouse:272)          printf 'Click Izq.' ;;
        mouse:273)          printf 'Click Der.' ;;
        mouse:274)          printf 'Click Medio' ;;
        mouse_down)         printf 'Rueda ↓' ;;
        mouse_up)           printf 'Rueda ↑' ;;
        Caps_Lock)          printf 'Bloq Mayús' ;;
        Num_Lock)           printf 'Bloq Num' ;;
        "switch:on:Lid Switch")  printf 'Cerrar tapa' ;;
        "switch:off:Lid Switch") printf 'Abrir tapa' ;;
        XF86AudioRaiseVolume) printf 'Volumen +' ;;
        XF86AudioLowerVolume) printf 'Volumen -' ;;
        XF86AudioMute)      printf 'Mute' ;;
        XF86AudioMicMute)   printf 'Mic mute' ;;
        XF86AudioPlay)      printf 'Play/Pausa' ;;
        XF86AudioNext)      printf 'Siguiente' ;;
        XF86AudioPrev)      printf 'Anterior' ;;
        XF86AudioStop)      printf 'Stop' ;;
        XF86MonBrightnessUp)   printf 'Brillo +' ;;
        XF86MonBrightnessDown) printf 'Brillo -' ;;
        # Teclado numérico: mismos nombres para los estados con y sin NumLock.
        KP_[0-9])           printf 'Numpad %s' "${1#KP_}" ;;
        KP_End)             printf 'Numpad 1' ;;
        KP_Down)            printf 'Numpad 2' ;;
        KP_Next)            printf 'Numpad 3' ;;
        KP_Left)            printf 'Numpad 4' ;;
        KP_Begin)           printf 'Numpad 5' ;;
        KP_Right)           printf 'Numpad 6' ;;
        KP_Home)            printf 'Numpad 7' ;;
        KP_Up)              printf 'Numpad 8' ;;
        KP_Prior)           printf 'Numpad 9' ;;
        KP_Insert)          printf 'Numpad 0' ;;
        [a-z])              printf '%s' "${1^^}" ;;
        *)                  printf '%s' "$1" ;;
    esac
}

format_binds() {
    hyprctl binds -j 2>/dev/null | jq -r '
        .[]
        | select(.key != "")
        | [ (.modmask | tostring), .key, (.dispatcher // ""), (.arg // ""), (.description // "") ]
        | @tsv
    '
}

describe_dir() {
    case "$1" in
        l|left)  printf 'izquierda' ;;
        r|right) printf 'derecha' ;;
        u|up)    printf 'arriba' ;;
        d|down)  printf 'abajo' ;;
        *)       printf '%s' "$1" ;;
    esac
}

describe_action() {
    local combo="$1" dispatcher="$2" arg="$3" desc="$4"
    local d="${dispatcher,,}" a="$arg"

    # Si Hyprland ya provee una descripción explícita, respetarla.
    if [ -n "$desc" ]; then
        printf '%s' "$desc"
        return 0
    fi

    # 1. Scripts y comandos conocidos (cuando dispatcher es exec/execr/etc. o el arg contiene la ruta)
    case "$a" in
        *"launcher-toggle.sh dev"*)     printf 'Lanzador · pestaña Dev & IA'; return 0 ;;
        *"launcher-toggle.sh"*)         printf 'Lanzador de aplicaciones'; return 0 ;;
        *"dashboard-toggle.sh"*)        printf 'Dashboard / Centro Unificado'; return 0 ;;
        *"overview-toggle.sh"*)         printf 'Overview de ventanas y workspaces'; return 0 ;;
        *"appearance-toggle.sh"*)       printf 'Apariencia (tema, barra, wallpaper)'; return 0 ;;
        *"notifications-toggle.sh dnd"*) printf 'Alternar No Molestar (DND)'; return 0 ;;
        *"notifications-toggle.sh"*)    printf 'Centro de notificaciones'; return 0 ;;
        *"nightlight-toggle.sh"*)       printf 'Alternar luz nocturna (4000K)'; return 0 ;;
        *"wallpaper.sh --next"*)        printf 'Siguiente wallpaper'; return 0 ;;
        *"wallpaper.sh"*)               printf 'Cambiar wallpaper'; return 0 ;;
        *"file-search.sh"*)             printf 'Buscar archivos en HOME'; return 0 ;;
        *"color-picker.sh"*)            printf 'Selector de color (Hex)'; return 0 ;;
        *"ocr-region.sh"*)              printf 'OCR de región (copiar texto)'; return 0 ;;
        *"t3-quick-menu --open"*)       printf 't3 · Abrir TUI de tareas y timers'; return 0 ;;
        *"t3-quick-menu --note"*)       printf 't3 · Nota rápida en INBOX'; return 0 ;;
        *"t3-quick-menu"*)              printf 't3 · Menú rápido (agenda/timer)'; return 0 ;;
        *"ai.sh open-antigravity"*)     printf 'IA · Abrir Antigravity'; return 0 ;;
        *"ai.sh open"*)                 printf 'IA · Abrir OpenCode'; return 0 ;;
        *"ai.sh explain"*)              printf 'IA · Explicar texto o portapapeles'; return 0 ;;
        *"ai.sh"*)                      printf 'IA · Asistente OpenCode'; return 0 ;;
        *"keybinds.sh"*)                printf 'Cheatsheet de atajos activos'; return 0 ;;
        *"powermenu.sh"*)               printf 'Menú de energía y sesión'; return 0 ;;
        *"clipboard.sh"*)               printf 'Historial del portapapeles'; return 0 ;;
        *"scratchpad.sh"*)              printf 'Terminal flotante (Scratchpad)'; return 0 ;;
        *"screenshot-region.sh --raw"*) printf 'Captura de región al portapapeles'; return 0 ;;
        *"screenshot-region.sh"*)       printf 'Captura de región (Swappy)'; return 0 ;;
        *"screenshot-full.sh"*)         printf 'Captura de pantalla completa'; return 0 ;;
        *"screen-record.sh --region"*)  printf 'Grabar región de pantalla'; return 0 ;;
        *"screen-record.sh"*)           printf 'Grabar pantalla (iniciar/detener)'; return 0 ;;
        *"workspace-cycle.sh next --move"*) printf 'Mover ventana al siguiente workspace'; return 0 ;;
        *"workspace-cycle.sh prev --move"*) printf 'Mover ventana al workspace anterior'; return 0 ;;
        *"workspace-cycle.sh next"*)    printf 'Ir al siguiente workspace'; return 0 ;;
        *"workspace-cycle.sh prev"*)    printf 'Ir al workspace anterior'; return 0 ;;
        *"osd.sh volume raise"*)        printf 'Subir volumen'; return 0 ;;
        *"osd.sh volume lower"*)        printf 'Bajar volumen'; return 0 ;;
        *"osd.sh volume mute"*)         printf 'Silenciar audio'; return 0 ;;
        *"osd.sh mic mute"*)            printf 'Silenciar micrófono'; return 0 ;;
        *"osd.sh brightness raise"*)    printf 'Subir brillo'; return 0 ;;
        *"osd.sh brightness lower"*)    printf 'Bajar brillo'; return 0 ;;
        *"osd.sh lock caps"*)           printf 'Indicador OSD de Bloq Mayús'; return 0 ;;
        *"osd.sh lock num"*)            printf 'Indicador OSD de Bloq Num'; return 0 ;;
        *"browser.sh"*)                 printf 'Navegador web'; return 0 ;;
        *"quick-editor.sh"*)            printf 'Editor rápido de notas (micro)'; return 0 ;;
        *"editor.sh"*)                  printf 'Editor principal (Zed)'; return 0 ;;
        *"tmux new-session"*)           printf 'Terminal Kitty con tmux'; return 0 ;;
        *"--class=yazi"*)               printf 'Gestor de archivos (yazi)'; return 0 ;;
        nautilus)                       printf 'Archivos gráficos (Nautilus)'; return 0 ;;
        kitty)                          printf 'Terminal (Kitty)'; return 0 ;;
        gnome-calculator)               printf 'Calculadora'; return 0 ;;
        *"hyprlock --grace 0"*)         printf 'Bloquear pantalla de inmediato'; return 0 ;;
        *"hyprlock"*)                   printf 'Bloquear pantalla (Hyprlock)'; return 0 ;;
        *"hyprctl kill"*)               printf 'Forzar cierre de ventana (kill)'; return 0 ;;
        *"playerctl play-pause"*)       printf 'Multimedia · Reproducir / Pausar'; return 0 ;;
        *"playerctl next"*)             printf 'Multimedia · Pista siguiente'; return 0 ;;
        *"playerctl previous"*)         printf 'Multimedia · Pista anterior'; return 0 ;;
        *"playerctl stop"*)             printf 'Multimedia · Detener'; return 0 ;;
        *"special:magic"*)              printf 'Enviar ventana al Scratchpad'; return 0 ;;
    esac

    # 2. Dispatchers nativos de Hyprland
    case "$d" in
        killactive)            printf 'Cerrar ventana activa'; return 0 ;;
        exit)                  printf 'Cerrar sesión de Hyprland'; return 0 ;;
        forcerendererreload|reloadconfig) printf 'Recargar configuración de Hyprland'; return 0 ;;
        togglefloating)        printf 'Alternar ventana flotante'; return 0 ;;
        movewindow)
            case "$a" in
                "") printf 'Arrastrar ventana con el mouse'; return 0 ;;
                *)  printf 'Mover ventana (%s)' "$(describe_dir "$a")"; return 0 ;;
            esac ;;
        resizewindow)          printf 'Redimensionar ventana con el mouse'; return 0 ;;
        resizeactive)          printf 'Redimensionar ventana (%s)' "$a"; return 0 ;;
        movefocus)             printf 'Enfocar ventana (%s)' "$(describe_dir "$a")"; return 0 ;;
        cyclenext)
            if [[ "$a" == *"prev"* ]]; then
                printf 'Cambiar a ventana anterior'
            else
                printf 'Cambiar a siguiente ventana'
            fi
            return 0 ;;
        focuscurrentorlast)    printf 'Alternar con la ventana anterior'; return 0 ;;
        togglegroup)           printf 'Agrupar / desagrupar ventana (tabs)'; return 0 ;;
        changegroupactive)
            if [[ "$a" == "b" || "$a" == "prev" ]]; then
                printf 'Pestaña anterior del grupo'
            else
                printf 'Siguiente pestaña del grupo'
            fi
            return 0 ;;
        moveintogroup)         printf 'Meter ventana en grupo (%s)' "$(describe_dir "$a")"; return 0 ;;
        moveoutofgroup)        printf 'Sacar ventana del grupo'; return 0 ;;
        fullscreen)
            if [[ "$a" == "1" ]]; then
                printf 'Maximizar ventana'
            else
                printf 'Pantalla completa'
            fi
            return 0 ;;
        fullscreenstate)       printf 'Pantalla completa / maximizar'; return 0 ;;
        workspace)             printf 'Ir al workspace %s' "$a"; return 0 ;;
        movetoworkspacesilent) printf 'Mover ventana al workspace %s (sin seguir)' "$a"; return 0 ;;
        movetoworkspace)       printf 'Mover ventana al workspace %s' "$a"; return 0 ;;
        dpms)
            if [[ "$a" == *"on"* || "$a" == *"enable"* ]]; then
                printf 'Encender pantalla (DPMS)'
            else
                printf 'Apagar pantalla (DPMS)'
            fi
            return 0 ;;
    esac

    # 3. Mapa completo de atajos definidos en hypr/conf/keybinds.lua.
    #    En Hyprland 0.57 (hyprland.lua), hl.bind registra callbacks Lua cuyo
    #    `arg` en `hyprctl binds -j` es un ID numérico (p. ej. 160).
    case "$combo" in
        # Aplicaciones principales y lanzadores
        "Super+Enter")              printf 'Terminal (Kitty)'; return 0 ;;
        "Super+Shift+Enter")        printf 'Terminal Kitty con tmux'; return 0 ;;
        "Super")                    printf 'Lanzador de aplicaciones'; return 0 ;;
        "Super+D"|"Super+Espacio")  printf 'Lanzador de aplicaciones'; return 0 ;;
        "Super+I")                  printf 'Dashboard / Centro Unificado'; return 0 ;;
        "Super+A")                  printf 'Overview de ventanas y workspaces'; return 0 ;;
        "Super+Shift+F")            printf 'Archivos gráficos (Nautilus)'; return 0 ;;
        "Super+Y")                  printf 'Gestor de archivos (yazi)'; return 0 ;;
        "Super+B"|"Super+Shift+B")  printf 'Navegador web'; return 0 ;;
        "Super+C")                  printf 'Editor principal (Zed)'; return 0 ;;
        "Super+E")                  printf 'Editor rápido de notas (micro)'; return 0 ;;
        "Super+W")                  printf 'Siguiente wallpaper'; return 0 ;;

        # Búsqueda y acciones rápidas
        "Super+Shift+C")            printf 'Calculadora (GNOME Calculator)'; return 0 ;;
        "Super+Ctrl+F")             printf 'Buscar archivos en HOME'; return 0 ;;
        "Super+Shift+P")            printf 'Selector de color (Hex)'; return 0 ;;
        "Super+Ctrl+O")             printf 'OCR de región (copiar texto)'; return 0 ;;
        "Super+T")                  printf 't3 · Menú rápido (agenda/timer)'; return 0 ;;
        "Super+Ctrl+T")             printf 't3 · Abrir TUI de tareas y timers'; return 0 ;;
        "Super+Alt+N")              printf 't3 · Nota rápida en INBOX'; return 0 ;;

        # IA integrada
        "Super+Shift+A")            printf 'IA · Pestaña Dev & IA'; return 0 ;;
        "Super+Shift+I")            printf 'IA · Abrir OpenCode'; return 0 ;;
        "Super+Ctrl+I")             printf 'IA · Explicar texto o portapapeles'; return 0 ;;

        # Apariencia y descubrimiento
        "Super+Shift+T"|"Super+Alt+T") printf 'Apariencia (tema, barra, wallpaper)'; return 0 ;;
        "Super+F1")                 printf 'Cheatsheet de atajos activos'; return 0 ;;

        # Gestión de ventanas y sesión
        "Super+Q")                  printf 'Cerrar ventana activa'; return 0 ;;
        "Super+Ctrl+Q")             printf 'Forzar cierre de ventana (kill)'; return 0 ;;
        "Super+F")                  printf 'Pantalla completa'; return 0 ;;
        "Super+M")                  printf 'Maximizar ventana'; return 0 ;;
        "Super+S"|"Super+Shift+Espacio") printf 'Alternar ventana flotante centrada'; return 0 ;;
        "Super+L")                  printf 'Bloquear pantalla (Hyprlock)'; return 0 ;;
        "Super+X")                  printf 'Menú de energía y sesión'; return 0 ;;
        "Super+Esc")                printf 'Recargar configuración de Hyprland'; return 0 ;;
        "Super+Shift+Q"|"Super+Shift+E") printf 'Cerrar sesión de Hyprland'; return 0 ;;
        "Super+V"|"Super+Shift+V")  printf 'Historial del portapapeles'; return 0 ;;

        # Cambio de ventanas y Scratchpad
        "Alt+Tab")                  printf 'Cambiar a siguiente ventana'; return 0 ;;
        "Alt+Shift+Tab")            printf 'Cambiar a ventana anterior'; return 0 ;;
        "Super+Ctrl+Tab")           printf 'Alternar con la ventana anterior'; return 0 ;;
        "Super+Shift+S")            printf 'Terminal flotante (Scratchpad)'; return 0 ;;
        "Super+Ctrl+S")             printf 'Enviar ventana al Scratchpad'; return 0 ;;

        # Grupos de ventanas (tabs)
        "Super+G")                  printf 'Agrupar / desagrupar ventana (tabs)'; return 0 ;;
        "Super+Alt+Tab")            printf 'Siguiente pestaña del grupo'; return 0 ;;
        "Super+Alt+Shift+Tab")      printf 'Pestaña anterior del grupo'; return 0 ;;
        "Super+Ctrl+G")             printf 'Meter ventana en grupo (izquierda)'; return 0 ;;
        "Super+Shift+G")            printf 'Sacar ventana del grupo'; return 0 ;;

        # Notificaciones y luz nocturna
        "Super+N")                  printf 'Centro de notificaciones'; return 0 ;;
        "Super+Shift+N")            printf 'Alternar No Molestar (DND)'; return 0 ;;
        "Super+Ctrl+N")             printf 'Alternar luz nocturna (4000K)'; return 0 ;;

        # Capturas y grabación
        "Print")                    printf 'Captura de región (Swappy)'; return 0 ;;
        "Ctrl+Print")               printf 'Captura de región al portapapeles'; return 0 ;;
        "Shift+Print")              printf 'Captura de pantalla completa'; return 0 ;;
        "Super+Shift+R")            printf 'Grabar pantalla (iniciar/detener)'; return 0 ;;

        # Workspaces (fila numérica y numpad)
        "Super+"[1-9])              printf 'Ir al workspace %s' "${combo#Super+}"; return 0 ;;
        "Super+0")                  printf 'Ir al workspace 10'; return 0 ;;
        "Super+Numpad "[1-9])       printf 'Ir al workspace %s' "${combo#Super+Numpad }"; return 0 ;;
        "Super+Numpad 0")           printf 'Ir al workspace 10'; return 0 ;;
        "Super+Shift+"[1-9])        printf 'Mover ventana al workspace %s' "${combo#Super+Shift+}"; return 0 ;;
        "Super+Shift+0")            printf 'Mover ventana al workspace 10'; return 0 ;;
        "Super+Shift+Numpad "[1-9]) printf 'Mover ventana al workspace %s' "${combo#Super+Shift+Numpad }"; return 0 ;;
        "Super+Shift+Numpad 0")     printf 'Mover ventana al workspace 10'; return 0 ;;

        # Ciclo de workspaces
        "Super+Tab"|"Super+Av.Pág") printf 'Ir al siguiente workspace'; return 0 ;;
        "Super+Shift+Tab"|"Super+Re.Pág") printf 'Ir al workspace anterior'; return 0 ;;
        "Super+Shift+Av.Pág")       printf 'Mover ventana al siguiente workspace'; return 0 ;;
        "Super+Shift+Re.Pág")       printf 'Mover ventana al workspace anterior'; return 0 ;;

        # Foco de ventanas (flechas y vim-keys)
        "Super+←"|"Super+H")        printf 'Enfocar ventana (izquierda)'; return 0 ;;
        "Super+→")                  printf 'Enfocar ventana (derecha)'; return 0 ;;
        "Super+↑"|"Super+K")        printf 'Enfocar ventana (arriba)'; return 0 ;;
        "Super+↓"|"Super+J")        printf 'Enfocar ventana (abajo)'; return 0 ;;

        # Mover ventanas
        "Super+Shift+←")            printf 'Mover ventana (izquierda)'; return 0 ;;
        "Super+Shift+→")            printf 'Mover ventana (derecha)'; return 0 ;;
        "Super+Shift+↑")            printf 'Mover ventana (arriba)'; return 0 ;;
        "Super+Shift+↓")            printf 'Mover ventana (abajo)'; return 0 ;;

        # Redimensionar ventanas
        "Super+Ctrl+←")             printf 'Redimensionar ventana (-40 px ancho)'; return 0 ;;
        "Super+Ctrl+→")             printf 'Redimensionar ventana (+40 px ancho)'; return 0 ;;
        "Super+Ctrl+↑")             printf 'Redimensionar ventana (-40 px alto)'; return 0 ;;
        "Super+Ctrl+↓")             printf 'Redimensionar ventana (+40 px alto)'; return 0 ;;

        # Mouse
        "Super+Click Izq.")         printf 'Arrastrar ventana con el mouse'; return 0 ;;
        "Super+Click Der.")         printf 'Redimensionar ventana con el mouse'; return 0 ;;

        # Audio, brillo, multimedia e indicadores
        "Volumen +")                printf 'Subir volumen'; return 0 ;;
        "Volumen -")                printf 'Bajar volumen'; return 0 ;;
        "Mute")                     printf 'Silenciar audio'; return 0 ;;
        "Mic mute")                 printf 'Silenciar micrófono'; return 0 ;;
        "Brillo +")                 printf 'Subir brillo'; return 0 ;;
        "Brillo -")                 printf 'Bajar brillo'; return 0 ;;
        "Play/Pausa")               printf 'Multimedia · Reproducir / Pausar'; return 0 ;;
        "Siguiente")                printf 'Multimedia · Pista siguiente'; return 0 ;;
        "Anterior")                 printf 'Multimedia · Pista anterior'; return 0 ;;
        "Stop")                     printf 'Multimedia · Detener'; return 0 ;;
        "Bloq Mayús")               printf 'Indicador OSD de Bloq Mayús'; return 0 ;;
        "Bloq Num")                 printf 'Indicador OSD de Bloq Num'; return 0 ;;

        # Tapa de notebook
        "Cerrar tapa")              printf 'Bloquear pantalla al cerrar tapa'; return 0 ;;
        "Abrir tapa")               printf 'Encender pantalla al abrir tapa'; return 0 ;;
    esac

    # 4. Fallback legible para atajos locales / webapps (evita exponer IDs numéricos Lua)
    if [[ "$a" =~ ^[0-9]+$ ]]; then
        printf 'Acción personalizada'
    elif [ -n "$a" ]; then
        local base
        base="$(printf '%s' "$a" | sed -E 's|^.*/([^/[:space:]]+).*|\1|')"
        if [[ "$a" == */* && -n "$base" ]]; then
            printf '%s' "$base"
        else
            printf '%s' "$a"
        fi
    else
        printf '%s' "$dispatcher"
    fi
}

generate_tsv() {
    while IFS=$'\t' read -r modmask key dispatcher arg desc; do
        [ -n "$key" ] || continue
        combo="$(mods "$modmask")"
        # Un toque de Super se muestra como "Super", sin repetir la tecla física.
        if [[ "${key,,}" == super_* ]]; then
            [ -n "$combo" ] || combo="Super"
        else
            name="$(keyname "$key")"
            if [ -n "$combo" ]; then
                combo="$combo+$name"
            else
                combo="$name"
            fi
        fi
        action="$(describe_action "$combo" "$dispatcher" "$arg" "$desc")"
        printf '%s\t%s\n' "$combo" "$action"
    done < <(format_binds) | sort -u -f
}

if [ "$OUTPUT_MODE" = "tsv" ]; then
    generate_tsv
else
    generate_tsv | column -t -s $'\t' -o '   ' | fuzzel --dmenu --prompt 'Atajos: ' --width 90 --lines 22
fi
