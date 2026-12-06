-- ==============================================================================
-- Apariencia, animaciones e input base (Atlas-Light · Instrumento de precisión)
-- Slate mineral claro, foco pizarra, geometría compacta y respuesta seca.
-- Color solo en estados reales; el resto, neutro y silencioso.
-- ==============================================================================

local home = os.getenv("HOME") or ""
local scripts = home .. "/.config/hypr/scripts"

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = 6,
        border_size = 1,
        col = {
            -- Separación serena: borde pizarra contenido en foco; casi invisible en reposo.
            active_border   = "rgba(67, 90, 117, 0.78)",
            inactive_border = "rgba(24, 30, 38, 0.10)",
        },
        layout           = "dwindle",
        resize_on_border = true,
        allow_tearing    = true,
    },

    decoration = {
        rounding         = 12,
        active_opacity   = 1.0,
        inactive_opacity = 0.97,

        shadow = {
            enabled        = true,
            range          = 12,
            render_power   = 3,
            offset         = { 0, 3 },
            color          = "rgba(24, 30, 38, 0.12)",
            color_inactive = "rgba(24, 30, 38, 0.05)",
        },

        blur = {
            enabled    = true,
            size       = 4,
            passes     = 2,
            noise      = 0.004,
            contrast   = 1.0,
            brightness = 1.0,
            vibrancy   = 0.08,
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
        vrr                          = 1,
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
        numlock_by_default = true,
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
        no_hardware_cursors  = true,
        sync_gsettings_theme = false,
    },
})

-- Curva suave y orgánica, sin brusquedad técnica
hl.curve("atlas_ease", { type = "bezier", points = { { 0.2, 1.0 }, { 0.3, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 2, bezier = "atlas_ease", style = "slide 92%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2, bezier = "atlas_ease", style = "slide 92%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 2, bezier = "atlas_ease" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2, bezier = "atlas_ease" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3, bezier = "atlas_ease", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "atlas_ease", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2, bezier = "atlas_ease", style = "fade" })

-- Smart Gaps: aprovecha el 100% del área con una sola ventana en tiling o maximizada
hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })

hl.window_rule({
    name        = "no-gaps-wtv1",
    match       = { float = false, workspace = "w[tv1]" },
    border_size = 0,
    rounding    = 0,
})

hl.window_rule({
    name        = "no-gaps-f1",
    match       = { float = false, workspace = "f[1]" },
    border_size = 0,
    rounding    = 0,
})

-- Capas Wayland con transiciones suaves
hl.layer_rule({
    name         = "atlas-light-waybar",
    match        = { namespace = "^(waybar)$" },
    blur         = true,
    ignore_alpha = 0.2,
    blur_popups  = true,
    animation    = "fade",
})

hl.layer_rule({
    name         = "atlas-light-launcher",
    match        = { namespace = "^(launcher|rofi)$" },
    blur         = true,
    ignore_alpha = 0.2,
    dim_around   = true,
    animation    = "popin 94%",
})

hl.layer_rule({
    name         = "atlas-light-fuzzel",
    match        = { namespace = "^(fuzzel)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "atlas-light-swaync-cc",
    match        = { namespace = "^(swaync-control-center)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "atlas-light-swaync-notif",
    match        = { namespace = "^(swaync-notification-window)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "atlas-light-swayosd",
    match        = { namespace = "^(swayosd)$" },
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
