-- ==============================================================================
-- Apariencia, animaciones e input base (Soft-Dark · Grafito cálido y salvia)
-- Contraparte nocturna cálida y minimalista de soft-light: aire generoso,
-- esquinas de 14 px, bordes casi invisibles de 1 px y blur cremoso.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 8,
        border_size = 1,
        col = {
            -- Borde salvia pastel contenido en foco; discreto en reposo.
            active_border   = "rgba(8fb5a399)",
            inactive_border = "rgba(ece5db12)",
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
            color          = "rgba(0d0b0977)",
            color_inactive = "rgba(0d0b0933)",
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

hl.curve("soft_ease", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 3, bezier = "soft_ease", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3, bezier = "soft_ease", style = "popin 90%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3, bezier = "soft_ease" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3, bezier = "soft_ease" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 4, bezier = "soft_ease", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "soft_ease", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3, bezier = "soft_ease", style = "fade" })
