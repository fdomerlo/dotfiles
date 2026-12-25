-- ==============================================================================
-- Paleta Hyprland — Init-HUD (FUI ECHO / Territory Studio · Tactical HUD)
-- Sobrescribe geometría (rounding = 2 px), bordes hairline sutiles y cristal
-- azul petróleo sobre la base común de hypr/conf/appearance.lua.
-- ==============================================================================

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = { top = 6, right = 8, bottom = 8, left = 8 },
        border_size = 1,
        col = {
            -- Hairline cian->turquesa ultra-sutil (estética FUI ECHO sin marcos pesados)
            active_border   = { colors = { "rgba(2de2e648)", "rgba(1687941a)" }, angle = 45 },
            inactive_border = "rgba(1b425420)",
        },
    },

    decoration = {
        rounding           = 2,
        active_opacity     = 0.94,
        inactive_opacity   = 0.88,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled        = true,
            range          = 14,
            render_power   = 3,
            offset         = { 0, 4 },
            color          = "rgba(071017aa)",
            color_inactive = "rgba(07101766)",
        },

        blur = {
            enabled           = true,
            size              = 6,
            passes            = 2,
            noise             = 0.012,
            contrast          = 1.08,
            brightness        = 0.92,
            vibrancy          = 0.18,
            vibrancy_darkness = 0.16,
            ignore_opacity    = true,
            popups            = false,
        },
    },
})

-- Curva FUI precisa y rápida
hl.curve("hud_snap", { type = "bezier", points = { { 0.08, 1.0 }, { 0.0, 1.0 } } })
hl.animation({ leaf = "windows",    enabled = true, speed = 3.2, bezier = "hud_snap", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.6, bezier = "hud_snap", style = "popin 94%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.6, bezier = "hud_snap", style = "slide" })

-- Terminales Kitty: texto 100 % nítido usando el alpha nativo de kitty.conf
hl.window_rule({
    name    = "init-hud-kitty-opacity",
    match   = { class = "^(kitty|tui-float|ai-float|scratchpad|nvim|nano)$" },
    opacity = "1.0 override 0.94 override 1.0 override",
})

-- Navegadores: transparencia muy sutil para no lavar contenido web
hl.window_rule({
    name    = "init-hud-browser-opacity",
    match   = { class = "^(firefox|org\\.mozilla\\.firefox|firefox-esr|google-chrome|chromium|brave-browser)$" },
    opacity = "0.97 override 0.92 override 1.0 override",
})

-- Multimedia, juegos y apps sensibles al color: siempre 100 % opacas
hl.window_rule({
    name    = "init-hud-media-opacity",
    match   = { class = "^(mpv|vlc|imv|swappy|loupe|org\\.gnome\\.Loupe|eog|gimp|krita|inkscape|obs|com\\.obsproject\\.Studio|steam_app_.*)$" },
    opacity = "1.0 override 1.0 override 1.0 override",
})

hl.window_rule({
    name    = "init-hud-pip-opacity",
    match   = { title = "^(Picture-in-Picture)$" },
    opacity = "1.0 override 1.0 override 1.0 override",
})

hl.window_rule({
    name    = "init-hud-streaming-opacity",
    match   = { title = ".*(YouTube|Twitch|Netflix|Prime Video|Disney\\+|Vimeo).*" },
    opacity = "1.0 override 1.0 override 1.0 override",
})
