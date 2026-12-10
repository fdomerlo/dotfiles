-- ==============================================================================
-- Manipulación avanzada con mouse y soporte de plugins (módulo aislado).
-- Cargado desde hyprland.lua antes de local.lua para permitir overrides por
-- estación.
-- ==============================================================================

local mod = "SUPER"
local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then
    config_home = home .. "/.config"
end
local scripts = config_home .. "/hypr/scripts"

-- 1. Ergonomía nativa de ventanas con mouse (Hyprland 0.57+, sin ABI externo)
hl.config({
    general = {
        resize_on_border        = true,
        extend_border_grab_area = 15,
        hover_icon_on_border    = true,
    },
    binds = {
        -- Evita arrastrar ventanas accidentalmente con toques breves de Super+Click.
        drag_threshold = 10,
    },
})

-- Complementos a los binds base de mouse (Super+Click Izq/Der en keybinds.lua):
-- - Super + Alt + Click Izq: redimensionar (cómodo en touchpads sin botón derecho)
-- - Super + Click Medio:     alternar ventana flotante / mosaico
-- - Super + Rueda:           recorrer workspaces entre monitores
hl.bind(mod .. " + ALT + mouse:272", hl.dsp.window.resize(),                 { mouse = true })
hl.bind(mod .. " + mouse:274",       hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + mouse_down",      hl.dsp.exec_cmd(scripts .. "/workspace-cycle.sh next"))
hl.bind(mod .. " + mouse_up",        hl.dsp.exec_cmd(scripts .. "/workspace-cycle.sh prev"))

-- 2. Barra de título FUI (hyprbars) solo para ventanas flotantes / centradas.
-- Carga el binario empaquetado por Debian Testing (con ABI validado por APT)
-- solo si está presente, evitando errores si aún no se instaló el paquete.
-- IMPORTANTE: hl.plugin.load() debe invocarse en cada evaluación de config
-- (no omitirlo si ya figura en hl.get_loaded_plugins()), porque Hyprland
-- reconstruye la lista declarativa de plugins en cada reload y descargaría el
-- plugin si no aparece, provocando un bucle infinito carga/descarga/reload.
local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function load_plugin_if_present(path)
    if not file_exists(path) then
        return false
    end
    local ok = pcall(hl.plugin.load, path)
    return ok
end

local function active_theme_family()
    local candidates = {
        config_home .. "/hypr/themes/active/theme.env",
        home .. "/.dotfiles/hypr/themes/active/theme.env",
    }
    local f = nil
    for _, env_path in ipairs(candidates) do
        f = io.open(env_path, "r")
        if f then
            break
        end
    end
    if not f then
        local handle = io.popen("readlink -f '" .. scripts .. "/theme-switch.sh' 2>/dev/null")
        if handle then
            local resolved = handle:read("*l") or ""
            handle:close()
            local repo_hypr = resolved:match("^(.*)/scripts/theme%-switch%.sh$")
            if repo_hypr then
                f = io.open(repo_hypr .. "/themes/active/theme.env", "r")
            end
        end
    end
    if not f then
        return "init-hud", "dark"
    end
    local fam, pol = "init-hud", "dark"
    for line in f:lines() do
        local k, v = line:match("^([A-Z0-9_]+)=(.+)$")
        if k == "FAMILY" then
            fam = v:gsub('^"(.*)"$', "%1")
        elseif k == "POLARITY" then
            pol = v:gsub('^"(.*)"$', "%1")
        end
    end
    f:close()
    return fam, pol
end

local hyprbars_paths = {
    "/usr/lib/x86_64-linux-gnu/hyprland/plugins/libhyprbars.so",
    "/usr/lib/aarch64-linux-gnu/hyprland/plugins/libhyprbars.so",
    "/usr/lib/hyprland/plugins/libhyprbars.so",
}

local hyprbars_declared = false
for _, p in ipairs(hyprbars_paths) do
    if load_plugin_if_present(p) then
        hyprbars_declared = true
        break
    end
end

if hyprbars_declared and hl.plugin and hl.plugin.hyprbars then
    local fam, pol = active_theme_family()
    local is_hud = (fam == "init-hud" or fam == "qs-init-hud")
    local is_light = (pol == "light")

    -- Chasis cristal Init-HUD: superficie de panel (no la base del abismo) para
    -- que la barra se lea como cabecera incluso sobre apps oscuras.
    local bar_bg = "rgba(13, 30, 42, 0.88)"
    local bar_fg = "rgb(ff9e2c)"
    local bar_font = "JetBrains Mono"
    local inactive_btn = "rgba(0, 0, 0, 0)"

    if is_hud and is_light then
        bar_bg = "rgba(232, 239, 243, 0.90)"
        bar_fg = "rgb(b85600)"
        bar_font = "JetBrains Mono"
        inactive_btn = "rgba(0, 0, 0, 0)"
    elseif not is_hud and is_light then
        bar_bg = "rgba(241, 244, 249, 0.92)"
        bar_fg = "rgb(23, 28, 36)"
        bar_font = "Inter"
        inactive_btn = "rgba(180, 190, 205, 0.55)"
    elseif not is_hud then
        bar_bg = "rgba(17, 21, 28, 0.90)"
        bar_fg = "rgb(230, 236, 244)"
        bar_font = "Inter"
        inactive_btn = "rgba(64, 74, 92, 0.55)"
    end

    -- Geometría HUD (30 px, mono 12 semibold) para Init-HUD; los temas QS
    -- conservan la barra compacta original (24 px, bold 11).
    local bar_height = 30
    local bar_text_size = 12
    local bar_text_weight = "semibold"
    local bar_padding = 14
    local bar_button_padding = 10
    local bar_button_size = 24
    local bar_part_of_window = false
    if not is_hud then
        bar_height = 24
        bar_text_size = 11
        bar_text_weight = "bold"
        bar_padding = 10
        bar_button_padding = 6
        bar_button_size = 14
        bar_part_of_window = true
    end

    hl.config({
        plugin = {
            hyprbars = {
                enabled                    = true,
                bar_height                 = bar_height,
                bar_color                  = bar_bg,
                bar_blur                   = true,
                ["col.text"]               = bar_fg,
                bar_title_enabled          = true,
                bar_text_size              = bar_text_size,
                bar_text_weight            = bar_text_weight,
                bar_text_font              = bar_font,
                bar_text_align             = "left",
                bar_buttons_alignment      = "right",
                bar_part_of_window         = bar_part_of_window,
                bar_precedence_over_border = false,
                bar_padding                = bar_padding,
                bar_button_padding         = bar_button_padding,
                icon_on_hover              = false,
                buttons_on_hover           = false,
                inactive_button_color      = inactive_btn,
                on_double_click            = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
            },
        },
    })

    local transparent = "rgba(0, 0, 0, 0)"
    local close_fg = is_light and "rgb(170, 18, 48)" or "rgb(ff2a4b)"
    local tile_fg  = is_light and "rgb(0, 95, 112)" or "rgb(2de2e6)"

    if is_hud then
        -- Botones R -> L, solo glifo sobre el cristal (sin chips circulares):
        -- Cerrar · Volver a mosaico. Menos cromo, más lectura FUI.
        hl.plugin.hyprbars.add_button({
            bg_color = transparent,
            fg_color = close_fg,
            size     = bar_button_size,
            icon     = "✕",
            action   = "hyprctl dispatch 'hl.dsp.window.close()'",
        })
        hl.plugin.hyprbars.add_button({
            bg_color = transparent,
            fg_color = tile_fg,
            size     = bar_button_size,
            icon     = "◫",
            action   = [[hyprctl dispatch 'hl.dsp.window.float({ action = "toggle" })']],
        })
    else
        -- Temas QS: se conserva el cluster original de tres chips.
        local close_bg = is_light and "rgba(204, 25, 59, 0.16)" or "rgba(255, 42, 75, 0.24)"
        local close_chip_fg = is_light and "rgb(170, 18, 48)" or "rgb(255, 110, 130)"
        local max_bg   = is_light and "rgba(0, 118, 138, 0.16)" or "rgba(45, 226, 230, 0.18)"
        local max_fg   = is_light and "rgb(0, 95, 112)" or "rgb(45, 226, 230)"
        local pin_bg   = is_light and "rgba(184, 86, 0, 0.16)" or "rgba(255, 158, 44, 0.18)"
        local pin_fg   = is_light and "rgb(150, 70, 0)" or "rgb(255, 158, 44)"

        hl.plugin.hyprbars.add_button({
            bg_color = close_bg,
            fg_color = close_chip_fg,
            size     = bar_button_size,
            icon     = "󰖭",
            action   = "hyprctl dispatch 'hl.dsp.window.close()'",
        })
        hl.plugin.hyprbars.add_button({
            bg_color = max_bg,
            fg_color = max_fg,
            size     = bar_button_size,
            icon     = "󰖯",
            action   = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
        })
        hl.plugin.hyprbars.add_button({
            bg_color = pin_bg,
            fg_color = pin_fg,
            size     = bar_button_size,
            icon     = "󰐃",
            action   = [[hyprctl dispatch 'hl.dsp.window.float({ action = "toggle" })']],
        })
    end

    -- Mostrar barra solo en ventanas flotantes/centradas no maximizadas
    hl.window_rule({
        name  = "hyprbars-hide-tiled",
        match = { float = false },
        ["hyprbars:no_bar"] = true,
    })
    hl.window_rule({
        name  = "hyprbars-hide-fullscreen",
        match = { fullscreen = true },
        ["hyprbars:no_bar"] = true,
    })
    hl.window_rule({
        name  = "hyprbars-hide-pip",
        match = { title = "^(Picture-in-Picture)$" },
        ["hyprbars:no_bar"] = true,
    })
    hl.window_rule({
        name  = "hyprbars-hide-yazi-drag",
        match = { class = "^(org\\.dotfiles\\.yazi-drag|yazi-drag)$" },
        ["hyprbars:no_bar"] = true,
    })

    -- Señal de modal transitorio: los TUI de diagnóstico, la consola de IA y el
    -- selector de archivos llevan cristal más denso y un filo ámbar (el borde
    -- activo hace de bottom line bajo la barra al no ser parte de la ventana);
    -- el scratchpad se identifica en cian. Solo aplica a la familia Init-HUD.
    if is_hud then
        local modal_bar    = is_light and "rgba(232, 239, 243, 0.94)" or "rgba(13, 30, 42, 0.94)"
        local modal_border = is_light and "rgba(b85600dd)" or "rgba(ff9e2ccc)"
        local scratch_title = is_light and "rgb(005f70)" or "rgb(2de2e6)"

        hl.window_rule({
            name  = "hyprbars-modal-signal",
            match = { class = "^(tui-float|ai-float|yazi-filechooser)$" },
            ["hyprbars:bar_color"] = modal_bar,
            border_color = { colors = { modal_border, "rgba(2de2e655)" }, angle = 45 },
        })
        hl.window_rule({
            name  = "hyprbars-scratchpad-signal",
            match = { class = "^(scratchpad)$" },
            ["hyprbars:title_color"] = scratch_title,
        })
    end

    -- Apps que ya dibujan su propia headerbar (CSD): al flotarlas con Super+S
    -- no duplicamos el título con una segunda barra. Extender esta lista si
    -- aparece otra app con doble título.
    local csd_classes = {
        "pavucontrol",
        "nm-connection-editor",
        "blueman-manager",
        "org\\.gnome\\.seahorse\\.Application|seahorse",
        "org\\.gnome\\.Calculator|gnome-calculator",
        "file-roller|ark",
        "swappy",
        "hyprpolkitagent",
        "org\\.gnome\\.Nautilus",
        "google-chrome",
        "dev\\.zed\\.Zed",
        "code",
        "firefox|firefox-esr|Navigator",
    }
    for i, cls in ipairs(csd_classes) do
        hl.window_rule({
            name  = "hyprbars-csd-" .. i,
            match = { class = "^(" .. cls .. ")$" },
            ["hyprbars:no_bar"] = true,
        })
    end
end
