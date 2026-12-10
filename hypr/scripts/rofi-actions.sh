#!/usr/bin/env bash
# ==============================================================================
# Proveedor de pestañas personalizadas para Rofi 2.0 (protocolo script-mode).
#
# Reemplaza el catálogo de acciones sin daemon residente:
#   rofi-actions.sh <dev|capturar|estilo|sistema>
#
# Protocolo Rofi script-mode:
#   ROFI_RETV=0 (o vacío): emite opciones y filas con \0info\x1f<id>\x1fmeta\x1f<keywords>
#   ROFI_RETV=1:           ejecuta la acción identificada por ROFI_INFO en segundo plano
# ==============================================================================
set -euo pipefail

CATEGORY="${1:-}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
SCRIPTS="$CONFIG_HOME/hypr/scripts"
RETV="${ROFI_RETV:-0}"
INFO="${ROFI_INFO:-}"

emit_row() {
    local id="$1" glyph="$2" title="$3" shortcut="$4" keywords="$5"
    local t_esc s_esc display
    t_esc="${title//&/&amp;}"
    t_esc="${t_esc//</&lt;}"
    t_esc="${t_esc//>/&gt;}"
    if [ -n "$shortcut" ]; then
        s_esc="${shortcut//&/&amp;}"
        s_esc="${s_esc//</&lt;}"
        s_esc="${s_esc//>/&gt;}"
        display="${glyph}  ${t_esc}   <span alpha='55%' size='small'>[${s_esc}]</span>"
    else
        display="${glyph}  ${t_esc}"
    fi
    printf '%s\0info\x1f%s\x1fmeta\x1f%s\n' "$display" "$id" "$keywords"
}

detach() {
    setsid -f "$@" >/dev/null 2>&1 </dev/null
}

detach_delayed() {
    local delay="$1"
    shift
    setsid -f bash -c 'sleep "$1"; shift; exec "$@"' _ "$delay" "$@" >/dev/null 2>&1 </dev/null
}

detach_term_hold() {
    local title="$1" cmd="$2"
    setsid -f kitty --class=tui-float --title="◈ $title" -- bash -lc \
        "$cmd; echo; read -n 1 -s -r -p 'Presioná cualquier tecla para cerrar...'" \
        >/dev/null 2>&1 </dev/null
}

list_dev() {
    printf '\0prompt\x1fDev & IA\n'
    printf '\0markup-rows\x1ftrue\n'

    local cfg="$CONFIG_HOME/opencode/ai-backend.json"
    local qs_cfg="$CONFIG_HOME/quickshell/local.json"
    local backend="${AI_BACKEND:-}" model="${AI_AGY_MODEL:-}"
    local src=""
    if [ -f "$cfg" ] && [ -f "$qs_cfg" ]; then
        if [ "$qs_cfg" -nt "$cfg" ]; then
            src="$qs_cfg"
        else
            src="$cfg"
        fi
    elif [ -f "$cfg" ]; then
        src="$cfg"
    elif [ -f "$qs_cfg" ]; then
        src="$qs_cfg"
    fi
    if [ -n "$src" ] && { [ -z "$backend" ] || [ -z "$model" ]; } && command -v jq >/dev/null 2>&1; then
        local jq_b="" jq_m=""
        IFS=$'\t' read -r jq_b jq_m < <(jq -r '[(.aiBackend // ""), (.aiAgyModel // "")] | @tsv' "$src" 2>/dev/null || true)
        [ -z "$backend" ] && backend="$jq_b"
        [ -z "$model" ] && model="$jq_m"
    fi

    local is_agy=0 backend_label="OpenCode" open_title="Abrir OpenCode"
    case "${backend,,}" in
        agy|antigravity)
            is_agy=1
            backend_label="Antigravity"
            open_title="Abrir Antigravity"
            ;;
    esac

    local model_label="Hydrogen (auto)"
    case "${model,,}" in
        hydrogen-low|low|flash-low|gemini-4-hydrogen-low)
            model_label="Hydrogen Low" ;;
        hydrogen-medium|hydrogen-med|medium|med|flash-medium|flash-med|gemini-4-hydrogen-medium)
            model_label="Hydrogen Med" ;;
        hydrogen-high|high|flash-high|gemini-4-hydrogen-high)
            model_label="Hydrogen High" ;;
        default|pro)
            model_label="Default (Pro)" ;;
    esac

    local svc_on=0 comm_file proc_name cmdline
    for comm_file in /proc/[0-9]*/comm; do
        [ -O "$comm_file" ] || continue
        IFS= read -r proc_name <"$comm_file" 2>/dev/null || continue
        if [ "$proc_name" = "opencode" ]; then
            cmdline="$(tr '\0' ' ' <"${comm_file%/comm}/cmdline" 2>/dev/null || true)"
            if [[ "$cmdline" =~ (^|/)opencode[[:space:]]+serve[[:space:]]+--service([[:space:]]|$) ]]; then
                svc_on=1
                break
            fi
        fi
    done

    emit_row "ai-ask"        "󰚩" "Preguntar a la IA (prompt rápido)"          ""              "ia ai preguntar ask consulta asistente prompt rapido"
    emit_row "ai-ask-tui"    "󰭹" "Preguntar a la IA (TUI rápida)"             ""              "ia ai preguntar tui mini hydrogen rapido chat"
    emit_row "ai-open"       "󰆍" "$open_title"                                "Super+Shift+I" "opencode antigravity agy agente ia ai terminal code"
    emit_row "ai-explain"    "󰆧" "IA: Explicar texto (selección / clip)"      "Super+Ctrl+I"  "ia explicar seleccion portapapeles texto"
    emit_row "ai-error"      "󰀪" "IA: Explicar error (portapapeles)"          ""              "ia explicar error falla traza log portapapeles"
    emit_row "ai-window"     "󰈈" "IA: Analizar ventana activa"                ""              "ia ventana activa captura screenshot analizar"
    emit_row "ai-image"      "󰋩" "IA: Analizar imagen del portapapeles"       ""              "ia imagen captura portapapeles analizar"
    emit_row "ai-summarize"  "󰊄" "IA: Resumir portapapeles"                   ""              "ia resumir texto viñetas portapapeles"
    emit_row "ai-translate"  "󰗊" "IA: Traducir portapapeles (ES ↔ EN)"        ""              "ia traducir ingles español portapapeles"
    emit_row "ai-diff"       "󰊢" "IA: Revisar cambios Git (repo activo)"      ""              "ia git diff revisar cambios codigo"
    emit_row "ai-commit"     "󰜘" "IA: Generar mensaje de commit"              ""              "ia git commit mensaje conventional"
    emit_row "ai-backend"    "󰔡" "Cambiar motor IA (actual: $backend_label)"  ""              "ia motor backend opencode antigravity cambiar"
    if [ "$is_agy" -eq 1 ]; then
        emit_row "ai-model"  "󰓅" "Modelo Antigravity (actual: $model_label)"  ""              "ia modelo hydrogen pro antigravity"
    fi
    if [ "$is_agy" -eq 0 ] || [ "$svc_on" -eq 1 ]; then
        if [ "$svc_on" -eq 1 ]; then
            emit_row "ai-svc-toggle" "󰐥" "Detener servicio OpenCode"          ""              "opencode servicio service daemon stop detener apagar"
        else
            emit_row "ai-svc-toggle" "󰐊" "Iniciar servicio OpenCode"          ""              "opencode servicio service daemon start iniciar encender"
        fi
    fi

    emit_row "editor"        "󰅩" "Abrir editor (Zed)"                       "Super+C"       "editor zed code vscode nvim codigo abrir"
    emit_row "vm-menu"       "󰍹" "Máquinas virtuales (Quickemu)"            ""              "vm virtual machine quickemu quickget qemu windows kvm"
    emit_row "scratchpad"    "󰆍" "Terminal flotante (Scratchpad)"           "Super+Shift+S" "terminal scratchpad flotante kitty consola"
    emit_row "devctl-doctor" "󰒍" "Diagnóstico de estación (devctl doctor)"  ""              "devctl doctor diagnostico chequeo sistema"
    emit_row "devctl-update" "󰚰" "Actualizar estación (devctl update)"      ""              "devctl update actualizar upgrade"
    emit_row "devctl-clean"  "󰃢" "Limpieza profunda (devctl clean)"         ""              "devctl clean limpiar cache"
    emit_row "btop"          "󰍛" "Monitor de sistema (btop)"                ""              "btop monitor cpu ram procesos htop"
    emit_row "lazydocker"    "󰡨" "Contenedores (lazydocker)"                ""              "lazydocker podman docker contenedores tui"
    emit_row "yazi"          "󰉋" "Gestor de archivos TUI (yazi)"            "Super+Y"       "yazi archivos gestor file manager tui"
}

list_capturar() {
    printf '\0prompt\x1fCapturar\n'
    printf '\0markup-rows\x1ftrue\n'

    local rec_glyph="󰑋" rec_title="Grabar pantalla (monitor actual)"
    local rec_state="${XDG_RUNTIME_DIR:-/tmp}/hypr-recording.state"
    if [ -f "$rec_state" ] && pgrep -x wf-recorder >/dev/null 2>&1; then
        rec_glyph="󰓛"
        rec_title="Detener grabación en curso"
    fi

    emit_row "shot-region"   "󰆞" "Captura de región (anotar con Swappy)"    "Print"         "screenshot captura region swappy recortar imagen"
    emit_row "shot-raw"      "󰆟" "Captura de región al portapapeles"        "Ctrl+Print"    "screenshot captura portapapeles raw copiar"
    emit_row "shot-full"     "󰍹" "Captura de pantalla completa"             "Shift+Print"   "screenshot full pantalla completa print"
    emit_row "rec-toggle"    "$rec_glyph" "$rec_title"                      "Super+Shift+R" "grabar video pantalla record wf-recorder detener"
    emit_row "rec-region"    "󰩭" "Grabar región de pantalla"                ""              "grabar video region area slurp wf-recorder"
    emit_row "color-picker"  "󰈊" "Selector de color (Hex)"                  "Super+Shift+P" "color picker hex hyprpicker gotero"
    emit_row "ocr-region"    "󰊄" "OCR de región (extraer texto)"            "Super+Ctrl+O"  "ocr texto tesseract copiar imagen"
}

list_estilo() {
    printf '\0prompt\x1fEstilo\n'
    printf '\0markup-rows\x1ftrue\n'

    local theme_label="ninguno" theme_count=0 theme_keywords=""
    local script_real themes_dir active_target d name
    script_real="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "${BASH_SOURCE[0]}")"
    themes_dir="${script_real%/*/*}/themes"
    if [ -d "$themes_dir" ]; then
        if [ -L "$themes_dir/active" ]; then
            active_target="$(readlink "$themes_dir/active" 2>/dev/null || true)"
            active_target="${active_target%/}"
            active_target="${active_target##*/}"
            [ -n "$active_target" ] && theme_label="$active_target"
        fi
        for d in "$themes_dir"/*/; do
            [ -d "$d" ] || continue
            name="${d%/}"
            name="${name##*/}"
            [ "$name" = "active" ] && continue
            theme_keywords+="${name} "
            theme_count=$((theme_count + 1))
        done
    elif [ -x "$SCRIPTS/theme-switch.sh" ]; then
        theme_label="$("$SCRIPTS/theme-switch.sh" current 2>/dev/null || echo "ninguno")"
        theme_keywords="$("$SCRIPTS/theme-switch.sh" list 2>/dev/null | tr '\n' ' ' || true)"
        theme_count="$("$SCRIPTS/theme-switch.sh" list 2>/dev/null | wc -l | tr -d ' ' || echo "0")"
    fi

    local sg_mode="auto" sg_label="Automático (Smart Gaps)" sg_file="$CONFIG_HOME/hypr/smart-gaps.mode"
    if [ -r "$sg_file" ]; then
        IFS= read -r sg_mode < "$sg_file" || sg_mode="auto"
        sg_mode="${sg_mode//[[:space:]]/}"
    fi
    case "${sg_mode,,}" in
        isla|islands|island|notch|off|false|0)
            sg_label="Siempre Isla (gaps y barra flotante)"
            ;;
    esac

    local nl_title="Activar luz nocturna (4000K)" nl_val=""
    local nl_state="${XDG_RUNTIME_DIR:-/tmp}/hypr-nightlight.state"
    if [ -r "$nl_state" ]; then
        IFS= read -r nl_val < "$nl_state" || nl_val=""
        [ "$nl_val" = "on" ] && nl_title="Desactivar luz nocturna (4000K)"
    fi

    emit_row "appearance-menu" "󰏘" "Apariencia rápida (actual: $theme_label)"    "Super+Shift+T" "apariencia tema claro oscuro smart gaps isla wallpaper quickshell"
    emit_row "theme-polarity"  "󰔎" "Alternar Claro / Oscuro ($theme_label)"       ""              "claro oscuro dark light polaridad tema alternar"
    emit_row "smart-gaps"      "󰕮" "Bordes y barra: $sg_label"                    ""              "smart gaps isla automatico barra waybar quickshell notch bordes redondeo"
    emit_row "theme-menu"      "󰸉" "Elegir paleta (${theme_count} temas · Waybar/QS)" ""           "tema theme quickshell waybar ${theme_keywords}"
    local typo_scale="1.00"
    if [ -r "$CONFIG_HOME/hypr/typography.json" ] && command -v jq >/dev/null 2>&1; then
        typo_scale="$(jq -r '.fontScale // "1.00"' "$CONFIG_HOME/hypr/typography.json" 2>/dev/null || echo "1.00")"
    fi
    emit_row "typography-menu" "󰛖" "Escala tipográfica (actual: ${typo_scale}x)" ""             "tipografia fuente letra escala gnome dpi zoom"
    emit_row "lock-menu"       "󰌾" "Estilo de pantalla de bloqueo"                ""              "lockscreen bloqueo hyprlock candado soc matrix estilo"
    emit_row "wall-next"       "󰸨" "Siguiente wallpaper"                          "Super+W"       "wallpaper fondo pantalla imagen siguiente"
    emit_row "nightlight"      "󰖔" "$nl_title"                                    "Super+Ctrl+N"  "luz nocturna nightlight filtro azul hyprsunset 4000k"
    emit_row "notif-toggle"    "󰂚" "Centro de notificaciones"                     "Super+N"       "notificaciones swaync quickshell panel alertas"
}

list_sistema() {
    printf '\0prompt\x1fSistema\n'
    printf '\0markup-rows\x1ftrue\n'

    local pp_prof="" pp_raw="" pp_label="n/d" pp_glyph="󰾅"
    if command -v busctl >/dev/null 2>&1; then
        pp_raw="$(busctl get-property org.freedesktop.UPower.PowerProfiles \
            /org/freedesktop/UPower/PowerProfiles \
            org.freedesktop.UPower.PowerProfiles ActiveProfile 2>/dev/null || true)"
        if [[ "$pp_raw" == s\ \"*\" ]]; then
            pp_prof="${pp_raw#s \"}"
            pp_prof="${pp_prof%\"}"
        fi
    fi
    if [ -z "$pp_prof" ] && [ -x "$SCRIPTS/power-profile.sh" ]; then
        pp_prof="$("$SCRIPTS/power-profile.sh" current 2>/dev/null || echo "n/d")"
    fi
    case "$pp_prof" in
        performance) pp_label="Rendimiento"; pp_glyph="󰓅" ;;
        balanced)    pp_label="Equilibrado"; pp_glyph="󰾅" ;;
        power-saver) pp_label="Ahorro";      pp_glyph="󰌪" ;;
        *)           pp_label="${pp_prof:-n/d}"; pp_glyph="󰾅" ;;
    esac

    emit_row "network"       "󰤨" "Red y VPN (NetworkManager)"               ""              "red wifi network vpn nmcli internet"
    emit_row "audio"         "󰕾" "Audio (pavucontrol)"                      ""              "audio volumen sonido microfono pavucontrol pipewire"
    emit_row "bluetooth"     "󰂯" "Bluetooth (blueman)"                      ""              "bluetooth auriculares dispositivos blueman"
    emit_row "power-profile" "$pp_glyph" "Perfil de energía (actual: $pp_label)" ""             "energia perfil power performance balanced ahorro rendimiento cpu"
    emit_row "clipboard"     "󰅌" "Historial del portapapeles"               "Super+V"       "portapapeles clipboard historial pegar cliphist"
    emit_row "file-search"   "󰈞" "Buscar archivos"                          "Super+Ctrl+F"  "buscar archivos ficheros fd search"
    emit_row "webapps"       "󰖟" "Web Apps / PWAs (instalar, abrir, quitar)" ""             "webapp pwa chrome instalar abrir quitar web"
    emit_row "monitor-scale" "󰍺" "Escala y PPI de monitores"                ""              "monitor escala ppi dpi pantalla resolucion"
    emit_row "keybinds"      "󰌌" "Cheatsheet de atajos"                     "Super+F1"      "atajos keybinds teclas ayuda shortcuts"
    emit_row "hypr-reload"   "󰑐" "Recargar configuración Hyprland"          "Super+Esc"     "recargar reload hyprland configuracion"
    emit_row "powermenu"     "󰐥" "Energía y sesión"                         "Super+X"       "energia sesion apagar reiniciar suspender hibernar bloquear power logout hibernate"
}

run_action() {
    case "$1" in
        # Dev & IA
        ai-ask)        detach "$SCRIPTS/ai.sh" ask ;;
        ai-ask-tui)    detach "$SCRIPTS/ai.sh" ask-tui ;;
        ai-open)       detach "$SCRIPTS/ai.sh" open ;;
        ai-explain)    detach "$SCRIPTS/ai.sh" explain ;;
        ai-error)      detach "$SCRIPTS/ai.sh" error ;;
        ai-window)     detach_delayed 0.22 "$SCRIPTS/ai.sh" window ;;
        ai-image)      detach "$SCRIPTS/ai.sh" image ;;
        ai-summarize)  detach "$SCRIPTS/ai.sh" summarize ;;
        ai-translate)  detach "$SCRIPTS/ai.sh" translate ;;
        ai-diff)       detach "$SCRIPTS/ai.sh" diff ;;
        ai-commit)     detach "$SCRIPTS/ai.sh" commit ;;
        ai-backend)    detach "$SCRIPTS/ai.sh" backend toggle ;;
        ai-model)      detach "$SCRIPTS/ai.sh" model next ;;
        ai-svc-toggle) detach "$SCRIPTS/ai.sh" service toggle ;;
        editor)        detach "$SCRIPTS/editor.sh" ;;
        vm-menu)       detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'VMs:' "$SCRIPTS/vm-menu.sh" ;;
        scratchpad)    detach "$SCRIPTS/scratchpad.sh" ;;
        devctl-doctor) detach_term_hold "devctl doctor" "devctl doctor" ;;
        devctl-update) detach_term_hold "devctl update" "devctl update" ;;
        devctl-clean)  detach_term_hold "devctl clean"  "devctl clean" ;;
        btop)          detach kitty --class=tui-float -- btop ;;
        lazydocker)    detach "$SCRIPTS/tui-float.sh" lazydocker ;;
        yazi)          detach kitty --class=yazi --title=Yazi -- yazi ;;

        # Capturar
        shot-region)   detach_delayed 0.22 "$SCRIPTS/screenshot-region.sh" ;;
        shot-raw)      detach_delayed 0.22 "$SCRIPTS/screenshot-region.sh" --raw ;;
        shot-full)     detach_delayed 0.26 "$SCRIPTS/screenshot-full.sh" ;;
        rec-toggle)    detach_delayed 0.18 "$SCRIPTS/screen-record.sh" ;;
        rec-region)    detach_delayed 0.22 "$SCRIPTS/screen-record.sh" --region ;;
        color-picker)  detach_delayed 0.22 "$SCRIPTS/color-picker.sh" ;;
        ocr-region)    detach_delayed 0.22 "$SCRIPTS/ocr-region.sh" ;;

        # Estilo
        appearance-menu) detach_delayed 0.09 "$SCRIPTS/appearance-toggle.sh" ;;
        theme-polarity)  detach "$SCRIPTS/theme-switch.sh" toggle-polarity ;;
        smart-gaps)      detach "$SCRIPTS/smart-gaps-sync.sh" toggle ;;
        theme-menu)      detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Temas' "$SCRIPTS/theme-switch.sh" menu ;;
        typography-menu) detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Tipografía' "$SCRIPTS/typography.sh" menu ;;
        lock-menu)       detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Lockscreen' "$SCRIPTS/lockscreen-switch.sh" menu ;;
        wall-next)       detach "$SCRIPTS/wallpaper.sh" --next ;;
        nightlight)      detach "$SCRIPTS/nightlight-toggle.sh" ;;
        notif-toggle|swaync-toggle) detach_delayed 0.04 "$SCRIPTS/notifications-toggle.sh" ;;

        # Sistema
        network)       detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Red:' "$SCRIPTS/network-menu.sh" ;;
        audio)         detach pavucontrol ;;
        bluetooth)     detach blueman-manager ;;
        power-profile) detach "$SCRIPTS/power-profile.sh" cycle ;;
        clipboard)     detach_delayed 0.09 "$SCRIPTS/clipboard.sh" ;;
        file-search)   detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Archivo:' "$SCRIPTS/file-search.sh" ;;
        webapps)       detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Web Apps' "$SCRIPTS/webapp-install.sh" menu ;;
        monitor-scale) detach_term_hold "Escala de monitores" "\"$SCRIPTS/monitor-scale.sh\" --lua" ;;
        keybinds)      detach_delayed 0.09 "$SCRIPTS/toggle-menu.sh" 'Atajos' "$SCRIPTS/keybinds.sh" ;;
        hypr-reload)
            detach bash -c "if hyprctl reload >/dev/null 2>&1; then notify-send -a Hyprland 'Hyprland' 'Configuración recargada'; else notify-send -u critical -a Hyprland 'Hyprland' 'Error al recargar configuración'; fi"
            ;;
        powermenu)     detach_delayed 0.09 "$SCRIPTS/powermenu.sh" ;;
    esac
}

if [ "$RETV" = "1" ] && [ -n "$INFO" ]; then
    run_action "$INFO"
    exit 0
fi

case "$CATEGORY" in
    dev)      list_dev ;;
    capturar) list_capturar ;;
    estilo)   list_estilo ;;
    sistema)  list_sistema ;;
    *)
        printf '\0message\x1fCategoría desconocida: %s\n' "$CATEGORY"
        ;;
esac
