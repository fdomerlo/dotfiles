-- ==============================================================================
-- Apariencia, animaciones e input base (Atlas-Dark · Material 3 Dark Scheme)
-- Superficies slate azulado tonales, foco azul acero (#9bcbfb) y curvas M3.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = 6,
        border_size = 1,
        col = {
            -- Borde acero sutil en foco; casi imperceptible en reposo.
            active_border   = "rgba(b9c8da55)",
            inactive_border = "rgba(e0e2e812)",
        },
    },

    decoration = {
        rounding         = 14,
        active_opacity   = 1.0,
        inactive_opacity = 0.97,

        shadow = {
            enabled        = true,
            range          = 12,
            render_power   = 3,
            offset         = { 0, 3 },
            color          = "rgba(00000066)",
            color_inactive = "rgba(0000002e)",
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
})

-- Curvas Material 3 Expressive (deceleration + expressive)
hl.curve("m3_decel",      { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1.0 } } })
hl.curve("m3_expressive", { type = "bezier", points = { { 0.16, 1.0 }, { 0.24, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 2, bezier = "m3_expressive", style = "slide 92%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2, bezier = "m3_decel",      style = "slide 92%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 2, bezier = "m3_expressive" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2, bezier = "m3_decel" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3, bezier = "m3_expressive", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "m3_expressive", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2, bezier = "m3_decel",      style = "fade" })
