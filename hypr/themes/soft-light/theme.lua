-- ==============================================================================
-- Apariencia, animaciones e input base (Soft-Light · Papel cálido y salvia)
-- Contrapropuesta orgánica y minimalista: aire generoso, esquinas de 14 px,
-- bordes casi invisibles de 1 px y jerarquía por luz, sombra difusa y blur.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 8,
        border_size = 1,
        col = {
            -- Separación serena: borde salvia contenido en foco; casi invisible en reposo.
            active_border   = "rgba(95, 133, 117, 0.72)",
            inactive_border = "rgba(43, 39, 35, 0.10)",
        },
    },

    decoration = {
        rounding         = 14,
        active_opacity   = 1.0,
        inactive_opacity = 0.96,

        shadow = {
            enabled        = true,
            range          = 18,
            render_power   = 4,
            offset         = { 0, 5 },
            color          = "rgba(43, 39, 35, 0.14)",
            color_inactive = "rgba(43, 39, 35, 0.06)",
        },

        blur = {
            enabled    = true,
            size       = 6,
            passes     = 3,
            noise      = 0.004,
            contrast   = 0.98,
            brightness = 1.0,
            vibrancy   = 0.14,
        },
    },
})

-- Curva suave y orgánica, sin brusquedad técnica
hl.curve("soft_ease", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 3, bezier = "soft_ease", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3, bezier = "soft_ease", style = "popin 90%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3, bezier = "soft_ease" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3, bezier = "soft_ease" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 4, bezier = "soft_ease", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "soft_ease", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3, bezier = "soft_ease", style = "fade" })
