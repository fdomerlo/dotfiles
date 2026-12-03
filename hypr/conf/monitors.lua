-- Layout de monitores.
-- Se usan nombres de conector (no modelo/serie) para no depender del monitor.
-- Si en otra PC los conectores se llaman distinto, ajustar en conf/local.lua.
--
-- Izquierda: HDMI-A-1
-- Derecha:   HDMI-A-2
--
-- Para intercambiar el orden físico, invertir los nombres de las dos reglas
-- (o intercambiar los cables). Ver salidas disponibles con: hyprctl monitors
--
-- Escala: se deja 1 en todas las salidas.
-- `hypr/scripts/monitor-scale.sh` sigue disponible para casos puntuales.

hl.monitor({
    output   = "HDMI-A-1",
    mode     = "preferred",
    position = "0x0",
    scale    = 1,
})

hl.monitor({
    output   = "HDMI-A-2",
    mode     = "preferred",
    position = "auto-right",
    scale    = 1,
})

-- Fallback para cualquier salida que no tenga una regla explícita.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})
