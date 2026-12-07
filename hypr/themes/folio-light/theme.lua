-- ==============================================================================
-- Apariencia, animaciones e input base (Folio-Light · Mesa de lectura diurna)
-- Papel marfil, tinta violeta, aire amplio, sombras difusas y calma.
-- Menos datos en pantalla; el movimiento acompaña, no interrumpe.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 6,
        gaps_out    = 10,
        border_size = 1,
        col = {
            -- Separación serena: borde lavanda contenido en foco; casi invisible en reposo.
            active_border   = "rgba(75, 63, 114, 0.78)",
            inactive_border = "rgba(43, 40, 37, 0.10)",
        },
    },

    decoration = {
        rounding         = 18,
        active_opacity   = 1.0,
        inactive_opacity = 0.98,

        shadow = {
            enabled        = true,
            range          = 20,
            render_power   = 4,
            offset         = { 0, 5 },
            color          = "rgba(43, 40, 37, 0.12)",
            color_inactive = "rgba(43, 40, 37, 0.05)",
        },

        blur = {
            enabled    = true,
            size       = 8,
            passes     = 3,
            noise      = 0.003,
            contrast   = 0.98,
            brightness = 1.0,
            vibrancy   = 0.12,
        },
    },
})

-- Curva suave y orgánica, sin brusquedad técnica
hl.curve("folio_ease", { type = "bezier", points = { { 0.25, 1.0 }, { 0.5, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 3, bezier = "folio_ease", style = "popin 96%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3, bezier = "folio_ease", style = "popin 96%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3, bezier = "folio_ease" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3, bezier = "folio_ease" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 4, bezier = "folio_ease", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "folio_ease", style = "slidevert" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3, bezier = "folio_ease", style = "fade" })
