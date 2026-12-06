-- ==============================================================================
-- Reglas de ventanas y optimizaciones gaming (Look & Feel PikaOS).
-- Sintaxis Lua nativa de Hyprland 0.57+.
-- ==============================================================================

local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then
    config_home = home .. "/.config"
end
local webapps_lua = config_home .. "/hypr/conf/webapps.lua"

-- Evita el parpadeo/doble fade al intercambiar superficies de swaybg en capa background.
hl.layer_rule({
    name    = "wallpaper-no-anim",
    match   = { namespace = "^(wallpaper)$" },
    no_anim = true,
})

-- Diálogos y paneles de configuración flotantes
hl.window_rule({
    name  = "float-pavucontrol",
    match = { class = "^(pavucontrol)$" },
    float = true,
    size  = { 900, 600 },
})

hl.window_rule({
    name  = "float-nm-connection-editor",
    match = { class = "^(nm-connection-editor)$" },
    float = true,
    size  = { 900, 600 },
})

hl.window_rule({
    name  = "float-blueman-manager",
    match = { class = "^(blueman-manager)$" },
    float = true,
    size  = { 900, 600 },
})

hl.window_rule({
    name  = "float-seahorse",
    match = { class = "^(org\\.gnome\\.seahorse\\.Application|seahorse)$" },
    float = true,
    size  = { 950, 620 },
})

hl.window_rule({
    name   = "float-calculator",
    match  = { class = "^(org\\.gnome\\.Calculator|gnome-calculator)$" },
    float  = true,
    center = true,
    size   = { 420, 560 },
})

hl.window_rule({
    name   = "float-hyprpolkitagent",
    match  = { class = "^(hyprpolkitagent)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "float-swappy",
    match  = { class = "^(swappy)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "float-archive",
    match = { class = "^(file-roller|ark)$" },
    float = true,
})

-- Selector nativo de archivos en Yazi (xdg-desktop-portal-termfilechooser).
hl.window_rule({
    name       = "float-yazi-filechooser",
    match      = { class = "^(yazi-filechooser)$" },
    float      = true,
    center     = true,
    size       = { "monitor_w * 0.68", "monitor_h * 0.68" },
    dim_around = true,
})

-- Ventana flotante Drag & Drop GTK4 para Yazi (shell/yazi/yazi-drag.py).
hl.window_rule({
    name  = "float-yazi-drag",
    match = { class = "^(org\\.dotfiles\\.yazi-drag|yazi-drag)$" },
    float = true,
    pin   = true,
    size  = { 380, 280 },
})

-- TUIs modales flotantes y centradas (lazydocker).
hl.window_rule({
    name       = "float-tui",
    match      = { class = "^(tui-float)$" },
    float      = true,
    center     = true,
    size       = { "monitor_w * 0.85", "monitor_h * 0.85" },
    dim_around = true,
})

-- Ventanas modales de IA (hypr/scripts/ai.sh con kitty --class=ai-float).
hl.window_rule({
    name       = "float-ai",
    match      = { class = "^(ai-float)$" },
    float      = true,
    center     = true,
    size       = { "monitor_w * 0.72", "monitor_h * 0.72" },
    dim_around = true,
})

-- Scratchpad: terminal flotante en el workspace especial "magic"
hl.window_rule({
    name      = "scratchpad",
    match     = { class = "^(scratchpad)$" },
    workspace = "special:magic silent",
    float     = true,
    size      = { 1000, 600 },
    center    = true,
})

-- Reglas Gaming (PikaOS: Steam, Gamescope, juegos nativos y Proton)
hl.window_rule({
    name  = "steam-webhelper",
    match = { class = "^(steamwebhelper)$" },
    float = true,
})

hl.window_rule({
    name  = "steam-friends",
    match = { title = "^(Friends List)$" },
    float = true,
})

hl.window_rule({
    name       = "steam-games",
    match      = { class = "^(steam_app_.*)$" },
    fullscreen = true,
    immediate  = true,
})

-- Picture-in-Picture
hl.window_rule({
    name  = "pip",
    match = { title = "^(Picture-in-Picture)$" },
    float = true,
    pin   = true,
    size  = { 480, 270 },
})

-- Reglas de Web Apps (PWAs) generadas localmente por webapp-install.sh (no versionado)
local wf = io.open(webapps_lua, "r")
if wf then
    wf:close()
    dofile(webapps_lua)
end
