-- ==============================================================================
-- Apariencia, animaciones e input base (Init-HUD Light · Tactical Daylight HUD)
-- Geometría INIT (2px), acento teal profundo (#00768a) + ámbar (#b85600),
-- superficies mineral-papel anti-glare (#e8eff3 / #f3f7f9) y Smart Gaps.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = { top = 0, right = 8, bottom = 10, left = 8 },
        border_size = 1,
        col = {
            active_border   = { colors = { "rgba(00768a77)", "rgba(b8560044)" }, angle = 45 },
            inactive_border = "rgba(6e98a836)",
        },
    },

    decoration = {
        rounding         = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.98,

        shadow = {
            enabled        = true,
            range          = 12,
            render_power   = 3,
            offset         = { 0, 3 },
            color          = "rgba(0f212b26)",
            color_inactive = "rgba(0f212b12)",
        },

        blur = {
            enabled           = true,
            size              = 6,
            passes            = 2,
            noise             = 0.010,
            contrast          = 1.03,
            brightness        = 1.00,
            vibrancy          = 0.08,
            vibrancy_darkness = 0.0,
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
