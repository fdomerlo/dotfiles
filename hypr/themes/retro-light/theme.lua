-- ==============================================================================
-- Paleta Hyprland — Retro Sage LCD (Modo Claro · Quickshell)
-- Geometría seca (rounding 0), bordes 1px tinta LCD y sin blur/sombras.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = { top = 6, right = 8, bottom = 8, left = 8 },
        border_size = 1,
        col = {
            active_border   = "rgba(23291eff)",
            inactive_border = "rgba(667159aa)",
        },
    },

    decoration = {
        rounding           = 0,
        active_opacity     = 1.0,
        inactive_opacity   = 0.96,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled = false,
        },

        blur = {
            enabled = false,
        },
    },
})

-- Curva seca tipo LCD/handheld (sin rebote)
hl.curve("retro_snap", { type = "bezier", points = { { 0.08, 1.0 }, { 0.0, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 2, bezier = "retro_snap", style = "slide" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2, bezier = "retro_snap", style = "slide" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 2, bezier = "retro_snap" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2, bezier = "retro_snap" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 2, bezier = "retro_snap", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2, bezier = "retro_snap", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2, bezier = "retro_snap", style = "fade" })
