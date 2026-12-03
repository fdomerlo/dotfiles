-- ==============================================================================
-- Apariencia, animaciones Material 3 e input base (Tema único Cyber-Teal M3)
-- Los colores por polaridad (dark / light) viven en hypr/themes/<modo>/colors.lua
-- y se cargan al final mediante ~/.config/hypr/conf/colors.lua.
-- ==============================================================================

local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then
    config_home = home .. "/.config"
end
local conf_dir = config_home .. "/hypr/conf"
local scripts = config_home .. "/hypr/scripts"

local function load_optional(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        dofile(path)
    end
end

hl.config({
    general = {
        gaps_in          = 4,
        gaps_out         = { top = 6, right = 8, bottom = 8, left = 8 },
        border_size      = 1,
        layout           = "dwindle",
        resize_on_border = true,
        allow_tearing    = false,
    },

    decoration = {
        rounding           = 12,
        -- Valores base; cada polaridad (dark / light) sobrescribe opacidad y blur
        -- en hypr/themes/<modo>/colors.lua.
        active_opacity     = 1.0,
        inactive_opacity   = 0.94,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 22,
            render_power = 3,
            offset       = { 0, 6 },
        },

        blur = {
            enabled = true,
            size    = 6,
            passes  = 3,
            noise   = 0.01,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
        smart_resizing = true,
    },

    misc = {
        -- VRR desactivado por defecto: evita parpadeos en escritorio AMD/NVIDIA;
        -- puede sobreescribirse a vrr = 2 (solo fullscreen) en conf/local.lua.
        vrr                          = 0,
        force_default_wallpaper      = 0,
        disable_hyprland_logo        = true,
        disable_splash_rendering     = true,
        focus_on_activate            = true,
        animate_manual_resizes       = true,
        animate_mouse_windowdragging = true,
        -- XDG_CURRENT_DESKTOP se define como "Hyprland:GNOME" en env.lua (intencional,
        -- para los portales de GNOME). Esto silencia el aviso de "gestionado externamente".
        disable_xdg_env_checks       = true,
    },

    input = {
        kb_layout  = "latam",
        kb_variant = "",
        kb_model   = "pc105",
        kb_options = "",
        -- NumLock encendido al iniciar la sesión (workspaces con el teclado numérico).
        numlock_by_default          = true,
        -- Foco "loose": el puntero hace hover y scroll en la ventana bajo el cursor,
        -- pero el foco de teclado solo cambia al hacer clic.
        follow_mouse                = 2,
        float_switch_override_focus = 0,
        sensitivity                 = 0,

        touchpad = {
            natural_scroll          = true,
            tap_to_click            = true,
            tap_and_drag            = true,
            clickfinger_behavior    = true,
            disable_while_typing    = true,
            middle_button_emulation = false,
        },
    },

    gestures = {
        workspace_swipe_distance                 = 300,
        workspace_swipe_invert                   = true,
        workspace_swipe_min_speed_to_force       = 30,
        workspace_swipe_cancel_ratio             = 0.5,
        workspace_swipe_create_new               = true,
        workspace_swipe_direction_lock           = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_forever                  = true,
    },

    cursor = {
        -- Modo auto: deshabilita HW cursors solo en NVIDIA y los mantiene en AMD/Intel
        no_hardware_cursors  = 2,
        -- Evita que Hyprland sobreescriba el tema de cursor de GNOME en GSettings/dconf al volver a GNOME.
        sync_gsettings_theme = false,
    },
})

-- Curvas Material 3 suaves y fluidas (sin cortes abruptos)
hl.curve("m3_decel", { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1.0 } } })
hl.curve("m3_soft",  { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })
hl.curve("m3_std",   { type = "bezier", points = { { 0.2,  0.0 }, { 0.0, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 4.5, bezier = "m3_decel", style = "popin 86%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3.6, bezier = "m3_soft",  style = "popin 90%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 4.2, bezier = "m3_decel" })
hl.animation({ leaf = "fade",             enabled = true, speed = 4,   bezier = "m3_soft" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 5,   bezier = "m3_decel", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4.5, bezier = "m3_decel", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3.8, bezier = "m3_decel", style = "fade" })

-- Smart Gaps ("no gaps when only"): gestionado dinámicamente según el modo de barra
-- (activo en bar/auto, desactivado en notch vía hypr/scripts/smart-gaps-sync.sh).
load_optional(conf_dir .. "/smart-gaps.lua")

-- Pulido visual de capas Wayland (Hyprland 0.57+: superficies Quickshell + Fuzzel)
hl.layer_rule({
    name      = "quickshell-bar",
    match     = { namespace = "^(quickshell-bar)$" },
    animation = "slide top",
})

hl.layer_rule({
    name         = "fuzzel-launcher",
    match        = { namespace = "^(launcher|fuzzel)$" },
    blur         = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name       = "launcher-dim-anim",
    match      = { namespace = "^(launcher)$" },
    dim_around = true,
    animation  = "popin 90%",
})

-- Los popouts acoplados, notificaciones y OSD animan en QML:
-- desactivar la animación del compositor evita saltos y doble animación.
-- La barra y los desplegables modales usan superficie opaca homogénea (sin blur).
hl.layer_rule({
    name    = "quickshell-popouts-no-anim",
    match   = { namespace = "^(quickshell-backdrop|quickshell-launcher|quickshell-notif-center|quickshell-dashboard|quickshell-power|quickshell-appearance|quickshell-clipboard)$" },
    no_anim = true,
})

hl.layer_rule({
    name    = "quickshell-notif-no-anim",
    match   = { namespace = "^(quickshell-notifications|quickshell-workspace-preview)$" },
    no_anim = true,
})

hl.layer_rule({
    name         = "quickshell-osd",
    match        = { namespace = "^(quickshell-osd)$" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-overview",
    match        = { namespace = "^(quickshell-overview)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

-- Gestos Touchpad estilo GNOME (Hyprland 0.57+)
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({
    fingers   = 3,
    direction = "up",
    action    = function()
        hl.exec_cmd(scripts .. "/launcher-toggle.sh")
    end,
})
hl.gesture({
    fingers   = 3,
    direction = "down",
    action    = function()
        hl.exec_cmd(scripts .. "/overview-toggle.sh")
    end,
})

-- Colores activos del modo actual (dark / light)
dofile(conf_dir .. "/colors.lua")
