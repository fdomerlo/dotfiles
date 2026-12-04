# Decisiones de diseño rescatables de `mr-robot` y `mr-robot-light`

Análisis comparativo realizado sobre `hypr/themes/mr-robot/` y
`hypr/themes/mr-robot-light/` antes de su retiro, frente a los temas vigentes
`cyber-dark` y `cyber-light` (antes `cyber-teal` / `cyber-teal-light`).

> **Nota de estado:** La sintaxis de workspaces con corchetes (`"[{name}]"`),
> tipografía monoespaciada y el indicador activo por borde inferior (punto 3)
> ya fueron adoptados en `cyber-dark` y `cyber-light`.
> Los puntos siguientes quedan documentados para evaluar su adopción progresiva
> en `cyber-*` o como insumos de contraste al diseñar un futuro segundo tema
> minimalista/estilizado.

---

## 1. HUD oscuro constante en Waybar durante el modo claro (`mr-robot-light`)

- **Qué hacía `mr-robot-light/waybar/style.css`:** mantenía la barra superior como un HUD oscuro semiopaco (`rgba(10, 16, 21, 0.88)`) con una línea inferior de `1 px`, incluso con el resto del escritorio en polaridad clara (`gtk`/`kitty`/`rofi`/`swaync`).
- **Diferencia frente a `cyber-light`:** `cyber-light` usa una barra clara (`rgba(220, 230, 234, 0.94)`).
- **Por qué funciona:**
  - Evita que la barra superior se funda visualmente con cabeceras blancas/claras de navegadores, editores o apps GTK en modo día.
  - Mantiene los íconos de estado y del *system tray* (muchos diseñados para fondo oscuro) con contraste constante bajo luz solar o pantallas con mucho brillo.
  - Simplifica el mantenimiento cromático de alertas en barra sin perder la lectura diurna en las ventanas de trabajo.

---

## 2. Disciplina cromática estricta: neutro en reposo, color solo en estados y alertas

- **Qué hacían `mr-robot` y `mr-robot-light` (`waybar/style.css`):**
  - Módulos pasivos o destructivos en reposo (`#custom-power`, `#custom-notification`, `#custom-sysmon`, `#power-profiles-daemon`) se mostraban en gris acero neutro (`#8fa6b5` / `#9bb2bf`).
  - El rojo/carmesí (`#c83434` / `#e04f4f`) y el ámbar (`#c9a227` / `#d9b443`) aparecían **únicamente** cuando ocurría un evento real: `:hover` en `#custom-power`, notificación pendiente (`#custom-notification.notification`), micrófono/audio mudo, red desconectada, batería baja o umbral de CPU/RAM en warning/critical.
- **Diferencia frente a `cyber-*`:** en `cyber-dark` / `cyber-light`, `#custom-power` lleva rojo permanente (`#f7768e` / `#b5233d`) y varios módulos conservan acentos intensos en estado normal.
- **Por qué funciona:** reduce el ruido periférico en sesiones largas; cuando aparece un punto rojo o ámbar en la barra, el ojo detecta al instante que algo requiere atención real.

---

## 3. Indicador de workspace por subrayado + tinte sutil *(adoptado en `cyber-*`)*

- **Qué hacían `mr-robot*` (`waybar/style.css`):** `#workspaces button.active` combinaba un relleno translúcido suave (`rgba(46, 116, 145, 0.24)`) con un borde inferior marcado (`border-bottom: 2px solid #4f9fbf`) y `:hover` con subrayado tenue.
- **Diferencia frente a `cyber-*`:** `cyber-*` rellena el botón activo completo con `#0db7d4` / `#005f73` en forma de píldora.
- **Por qué funciona:** mantiene una jerarquía clara sin colocar un bloque saturado fijo en la esquina superior izquierda compitiendo con el editor o la terminal. Funciona especialmente bien junto al formato `[{name}]`.

---

## 4. Rejilla continua en Waybar (`spacing: 0`) y porcentaje explícito en audio

- **Qué hacían `mr-robot*` (`waybar/config.jsonc` y `style.css`):**
  - `spacing: 0` con márgenes uniformes (`margin: 3px 0`) y separadores `border-left: 1px solid` continuos; en `:hover` la celda conserva su geometría sin redondearse ni ocultar el divisor izquierdo.
  - `pulseaudio` usaba `"format": "{icon} {volume}%"` (en `cyber-*` el porcentaje está comentado), permitiendo leer el volumen exacto de un vistazo sin hacer hover.
- **Por qué funciona:** elimina micro-saltos visuales al pasar el puntero sobre la barra derecha y evita tener que inspeccionar el tooltip para confirmar el nivel de volumen.

---

## 5. Perfil opcional "sin blur ni sombras" y transiciones cortas (rendimiento / batería)

- **Qué hacían `mr-robot*` (`appearance.lua`):**
  - `decoration.shadow.enabled = false` y `decoration.blur.enabled = false`.
  - Curva Bézier seca (`terminal`) con `speed = 3–4` (frente a `fluent_decel` con `speed = 2` en `cyber-*`).
- **Por qué funciona:** en portátiles con iGPU o trabajando a batería, desactivar el *dual-kawase blur* y las sombras por ventana reduce pasadas de composición y consumo energético, además de dar respuesta prácticamente instantánea al cambiar de workspace o abrir terminales. Vale la pena conservar esta idea como un eventual modo/preset "plano" o de ahorro de energía.

---

## 6. Mayor separación de opacidad entre foco e inactivo en modo claro (`mr-robot-light`)

- **Qué hacía `mr-robot-light/appearance.lua`:** `active_opacity = 0.97` e `inactive_opacity = 0.92` (delta `0.05`, frente a `1.0` / `0.96` en `cyber-light`).
- **Por qué funciona:** bajo luz diurna intensa, los bordes de `2 px` entre ventanas claras pierden algo de protagonismo. Aumentar ligeramente la diferencia de opacidad permite identificar la ventana con foco de teclado de forma inmediata.

---

## 7. Contraste semántico en coincidencias de búsqueda (`fuzzel`, `rofi`) y cursor de terminal (`kitty`)

- **Qué hacían `mr-robot*`:**
  - En `fuzzel/fuzzel.ini` y `rofi/theme.rasi`, el texto coincidente (`match` / `highlight`) usaba carmesí de alto contraste (`#c83434ff` / `#b52323ff`) distinto al color del prompt y al borde de selección. En `cyber-dark`, `match` (`#73dacaff`) queda muy próximo al `accent` (`#0db7d4ff`), y en `cyber-light` repite el petrol oscuro (`#004f5fff`).
  - En `kitty/kitty.conf`, `cursor` usaba rojo/carmesí (`#c83434` / `#b52323`) separado de `url_color` (`#4f9fbf` / `#1d617d`).
- **Por qué funciona:** durante búsquedas fuzzy rápidas o al leer salida densa en terminal con URLs y prompts cyan, separar cromáticamente el cursor y los caracteres coincidentes acelera el escaneo visual.

---

## 8. Jerarquía de severidad inmediata en `swaync` (y corrección pendiente en modo claro)

- **Qué hacían `mr-robot*` (`swaync/style.css`):**
  - `.control-center` incorporaba un acento superior de `2 px` (`border-top: 2px solid @critical`) como ancla visual del panel.
  - `.notification.critical` sumaba `border-left: 2px solid @critical` además del color de borde, facilitando distinguir alertas críticas por forma/grosor y no solo por matiz.
  - `mr-robot-light/swaync/style.css` redefinió el bloque MPRIS para modo claro (`@define-color mpris-album-art-overlay rgba(223, 230, 236, 0.92)` con `album-art` en `opacity: 0.25`).
- **Hallazgo colateral en `cyber-light`:** `hypr/themes/cyber-light/swaync/style.css` todavía conserva `@define-color mpris-album-art-overlay rgba(0, 0, 0, 0.55)` oscuro sobre texto oscuro (`@text-color`). Conviene tomar la solución de `mr-robot-light` cuando se ajuste `cyber-light`.

---

## 9. Sintaxis técnica uniforme y dígitos tabulares en metadatos (`JetBrains Mono`)

- **Qué hacían `mr-robot*`:**
  - Usaban marcadores ASCII consistentes (`>_`, `>> {text}` en `custom/media`, `[ SESSION LOCKED // PAM ARMED ]`, `[ Autenticación requerida ]`, prompt `>` en Fuzzel/Rofi) con fuerte cohesión "cyber / consola".
  - Aplicaban `JetBrains Mono` de forma uniforme en *tooltips*, `swayosd`, `swaync` y módulos numéricos de Waybar (`#custom-sysmon`, `#custom-clock`).
- **Diferencia frente a `cyber-*`:** `cyber-*` mantiene `Inter` en la UI general (lo cual aporta mejor legibilidad en menús con texto largo como Rofi y SwayNC), pero aplicarlo también en módulos numéricos dinámicos (`#custom-sysmon`, `#custom-clock`, `#battery`, `#backlight`) puede producir micro-desplazamientos horizontales si la fuente no fuerza cifras tabulares. Combinar `Inter` para texto largo y `JetBrains Mono` para indicadores numéricos/técnicos (como ya se adoptó en `#custom-launcher` y ahora en `#workspaces button`) toma lo mejor de ambos enfoques.
