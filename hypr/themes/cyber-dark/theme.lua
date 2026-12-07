-- ==============================================================================
-- Apariencia, animaciones e input base (Cyber-Dark · Ergonomía UX/UI)
-- Foco de 2px, Smart Gaps, blur discreto y superficies de alta legibilidad.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 2,
        gaps_out    = 4,
        border_size = 2,
        col = {
            -- Disciplina de color: foco nítido en cyan (#0db7d4), inactivo sobrio.
            active_border   = "rgba(0db7d4ff)",
            inactive_border = "rgba(25363ccc)",
        },
    },

    decoration = {
        rounding         = 6,
        active_opacity   = 1.0,
        inactive_opacity = 0.96,

        shadow = {
            enabled        = true,
            range          = 10,
            render_power   = 3,
            offset         = { 0, 3 },
            color          = "rgba(0a0e10aa)",
            color_inactive = "rgba(0a0e1066)",
        },

        blur = {
            enabled    = true,
            size       = 4,
            passes     = 2,
            noise      = 0.005,
            contrast   = 1.0,
            brightness = 1.0,
            vibrancy   = 0.1,
        },
    },
})

-- Curva Bézier fluida pero seca y reactiva (120-160 ms aprox., respuesta inmediata sin rebote)
hl.curve("fluent_decel", { type = "bezier", points = { { 0.1, 1.0 }, { 0.0, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 2, bezier = "fluent_decel", style = "slide" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2, bezier = "fluent_decel", style = "slide" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 2, bezier = "fluent_decel" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2, bezier = "fluent_decel" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3, bezier = "fluent_decel", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "fluent_decel", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 2, bezier = "fluent_decel", style = "fade" })
