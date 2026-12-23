-- Layout genérico de monitores (portable entre estaciones).
-- Los layouts específicos por equipo (orden físico, conectores, escala o
-- tasas de refresco) van en ~/.config/hypr/conf/local.lua (no versionado).
--
-- Ver salidas conectadas en esta estación con: hyprctl monitors
--
-- Ejemplo para ~/.config/hypr/conf/local.lua (estación de doble monitor):
--   hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "0x0",        scale = 1 })
--   hl.monitor({ output = "HDMI-A-2", mode = "preferred", position = "auto-right", scale = 1 })

-- Fallback genérico para cualquier salida sin regla explícita en local.lua.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})
