-- ==============================================================================
-- Configuración estructural común de Hyprland 0.57+ (Lua).
-- Compartida por todos los temas independientemente del stack UI (Waybar/Rofi o Quickshell).
-- Los overrides visuales por tema (gaps, bordes, rounding, blur, sombras, curvas)
-- se cargan al final desde `conf/theme.lua` (-> themes/active/theme.lua).
-- ==============================================================================

local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then
    config_home = home .. "/.config"
end
local conf_dir = config_home .. "/hypr/conf"
local scripts = config_home .. "/hypr/scripts"

-- Lee la distribución de teclado del sistema desde /etc/default/keyboard (fallback: "latam").
local function read_system_keyboard()
    local kb = {
        layout  = "latam",
        variant = "",
        model   = "pc105",
        options = "",
    }
    local f = io.open("/etc/default/keyboard", "r")
    if not f then
        return kb
    end
    for line in f:lines() do
        local key, val = line:match('^%s*([A-Z0-9_]+)%s*=%s*"([^"]*)"')
        if not key then
            key, val = line:match("^%s*([A-Z0-9_]+)%s*=%s*'([^']*)'")
        end
        if not key then
            key, val = line:match("^%s*([A-Z0-9_]+)%s*=%s*([^#%s]*)")
        end
        if key == "XKBLAYOUT" and val ~= "" then
            kb.layout = val
        elseif key == "XKBVARIANT" then
            kb.variant = val
        elseif key == "XKBMODEL" and val ~= "" then
            kb.model = val
        elseif key == "XKBOPTIONS" then
            kb.options = val
        end
    end
    f:close()
    return kb
end

local sys_kb = read_system_keyboard()

hl.config({
    general = {
        gaps_in          = 4,
        gaps_out         = { top = 6, right = 8, bottom = 8, left = 8 },
        border_size      = 1,
        layout           = "dwindle",
        resize_on_border = true,
        allow_tearing    = true,
    },

    decoration = {
        rounding           = 12,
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
        kb_layout  = sys_kb.layout,
        kb_variant = sys_kb.variant,
        kb_model   = sys_kb.model,
        kb_options = sys_kb.options,
        -- NumLock encendido al iniciar la sesión (workspaces con el teclado numérico).
        numlock_by_default = true,
        -- Foco "loose": el puntero hace hover y scroll en la ventana bajo el cursor,
        -- pero el foco de teclado solo cambia al hacer clic. Evita que los modales y
        -- menús (DBeaver, fuzzel, rofi, diálogos XWayland) se cierren al mover el mouse.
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
        -- Modo auto: deshabilita HW cursors solo en NVIDIA y los mantiene en AMD/Intel.
        no_hardware_cursors  = 2,
        -- Evita que Hyprland sobreescriba el tema de cursor de GNOME en GSettings/dconf al volver a GNOME.
        sync_gsettings_theme = false,
    },
})

-- Curvas y animaciones Material 3 base (cada theme.lua puede sobrescribirlas)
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

-- Reglas de capas Wayland (namespaces disjuntos para ambos stacks UI)
-- Stack Waybar + Rofi + Fuzzel + SwayNC + SwayOSD
hl.layer_rule({
    name         = "waybar-surface",
    match        = { namespace = "^(waybar)$" },
    blur         = true,
    ignore_alpha = 0.79,
    blur_popups  = true,
    animation    = "slide top",
})

hl.layer_rule({
    name         = "rofi-launcher",
    match        = { namespace = "^(launcher|rofi)$" },
    blur         = true,
    ignore_alpha = 0.2,
    dim_around   = true,
    animation    = "popin 94%",
})

hl.layer_rule({
    name    = "rofi-backdrop-noanim",
    match   = { namespace = "^(rofi-backdrop)$" },
    no_anim = true,
})

hl.layer_rule({
    name         = "fuzzel-launcher",
    match        = { namespace = "^(fuzzel)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "swaync-cc",
    match        = { namespace = "^(swaync-control-center)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "swaync-notif",
    match        = { namespace = "^(swaync-notification-window)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "slide right",
})

hl.layer_rule({
    name         = "swayosd-surface",
    match        = { namespace = "^(swayosd)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "fade",
})

hl.layer_rule({
    name         = "hypr-desktop-widgets",
    match        = { namespace = "^(hypr-desktop-widgets)$" },
    blur         = true,
    ignore_alpha = 0.25,
    no_anim      = true,
})

-- Stack Quickshell
hl.layer_rule({
    name         = "quickshell-bar",
    match        = { namespace = "^(quickshell-bar)$" },
    blur         = true,
    ignore_alpha = 0.2,
    animation    = "slide top",
})

hl.layer_rule({
    name    = "quickshell-popouts-no-anim",
    match   = { namespace = "^(quickshell-backdrop|quickshell-launcher|quickshell-notif-center|quickshell-dashboard|quickshell-power|quickshell-appearance|quickshell-clipboard|quickshell-network|quickshell-vms|quickshell-t3|quickshell-utility)$" },
    no_anim = true,
})

hl.layer_rule({
    name         = "quickshell-popouts-blur",
    match        = { namespace = "^(quickshell-launcher|quickshell-notif-center|quickshell-dashboard|quickshell-power|quickshell-appearance|quickshell-clipboard|quickshell-network|quickshell-vms|quickshell-t3|quickshell-utility|quickshell-desktop-widgets)$" },
    blur         = true,
    ignore_alpha = 0.2,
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

-- Overrides visuales y animaciones propios del tema activo
dofile(conf_dir .. "/theme.lua")

-- Smart Gaps / modo de barra (auto | isla | fija) se carga después de theme.lua
-- para que el modo 'fija' pueda fijar gaps_in/gaps_out a 0 sin ser sobrescrito.
local smart_gaps_cfg = conf_dir .. "/smart-gaps.lua"
local sg_file = io.open(smart_gaps_cfg, "r")
if sg_file then
    sg_file:close()
    dofile(smart_gaps_cfg)
else
    hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
    hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })
    hl.window_rule({ name = "no-gaps-wtv1", match = { float = false, workspace = "w[tv1]" }, border_size = 0, rounding = 0 })
    hl.window_rule({ name = "no-gaps-f1",   match = { float = false, workspace = "f[1]" },   border_size = 0, rounding = 0 })
end
