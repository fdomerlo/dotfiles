-- ==============================================================================
-- Apariencia, animaciones e input base (Init-HUD · Tactical Cyber-HUD / INIT)
-- Geometría INIT (2px), gradiente cian-turquesa, cristal táctico y Smart Gaps.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 1,
        gaps_out    = { top = 0, right = 2, bottom = 2, left = 2 },
        border_size = 1,
        col = {
            -- Filo táctico FUI legible en foco; tenue en reposo para look de retícula acoplada.
            active_border   = { colors = { "rgba(2de2e680)", "rgba(1687944d)", "rgba(ff9e2c55)" }, angle = 45 },
            inactive_border = "rgba(1b425438)",
        },
    },

    decoration = {
        rounding         = 0,
        active_opacity   = 1.0,
        inactive_opacity = 0.96,

        shadow = {
            enabled        = true,
            range          = 10,
            render_power   = 3,
            offset         = { 0, 2 },
            color          = "rgba(071017cc)",
            color_inactive = "rgba(07101766)",
        },

        blur = {
            enabled           = true,
            size              = 5,
            passes            = 2,
            noise             = 0.015,
            contrast          = 1.06,
            brightness        = 0.88,
            vibrancy          = 0.18,
            vibrancy_darkness = 0.16,
        },
    },
})

-- Curva Bézier táctica seca y reactiva (sin rebote, estilo HUD)
hl.curve("hud_snap", { type = "bezier", points = { { 0.08, 1.0 }, { 0.0, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 2, bezier = "hud_snap", style = "slide" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2, bezier = "hud_snap", style = "slide" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 2, bezier = "hud_snap" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2, bezier = "hud_snap" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3, bezier = "hud_snap", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "hud_snap", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2, bezier = "hud_snap", style = "fade" })
