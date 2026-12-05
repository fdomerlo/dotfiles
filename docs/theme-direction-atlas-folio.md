# Dirección visual: Atlas y Folio

Propuesta de dos familias temáticas, cada una con polaridad clara y oscura,
para el escritorio Hyprland de este repositorio.

> **Estado:** implementado en `hypr/themes/atlas-{dark,light}` y
> `hypr/themes/folio-{dark,light}`. Este documento fija concepto, tokens y
> reglas; la fuente de verdad visual son los archivos del tema.

---

## 1. Resumen ejecutivo

La personalidad de `soft-*` que vale la pena conservar no está en su paleta,
sino en su **forma de ocupar el espacio**: tipografía humanista, esquinas
generosas, aire entre módulos, isla flotante de Waybar sin divisores y una
sensación editorial y tranquila. Eso se mantiene.

La paleta de `soft-*` se reemplaza porque tiene poca separación semántica:
salvia funciona a la vez como acento, éxito y estado; el grafito cálido puede
ensuciar la lectura de sintaxis; y el durazno compite con las alertas.

De `cyber-*` se toma lo mejor de su disciplina: **neutro en reposo, color solo
en estados reales**, workspace activo por tinte + subrayado en lugar de bloque
saturado, valores numéricos explícitos, severidad por forma además de color y
foco de teclado inequívoco. Se descarta el neón, el exceso de monoespaciado y
los separadores verticales.

Se proponen dos familias:

| Familia | Uso | Concepto | Metáfora |
| :--- | :--- | :--- | :--- |
| **Atlas** (`atlas-dark` / `atlas-light`) | sysadmin, DevOps, fullstack, trabajo asistido por IA | instrumento de precisión | mesa de operaciones silenciosa |
| **Folio** (`folio-dark` / `folio-light`) | estudio, lectura, escritura no técnica | mesa de lectura | papel, tinta y marcador |

**Atlas** es frío, compacto y de alta señal. **Folio** es cálido, amplio y de
baja densidad. No son el mismo tema con otro color: cambian jerarquía,
tipografía, geometría, animación y cantidad de información visible.

---

## 2. Qué se conserva, qué se toma y qué se descarta

### ADN de `soft-*` que se conserva

- Waybar como isla flotante, sin líneas separadoras verticales.
- Módulos tipo píldora y hover por tinte, no por borde.
- Esquinas redondeadas y bordes de 1 px.
- Espaciado generoso, especialmente en Folio.
- Tipografía legible, con personalidad humanista.
- Sombras suaves y blur contenido.
- Sensación editorial: el escritorio no parece un panel de control.

### Préstamos de `cyber-*`

- Color solo para foco, selección, estado y alerta.
- Workspace activo con tinte suave + subrayado, no con relleno saturado.
- Porcentajes explícitos en volumen y batería.
- Números tabulares en módulos dinámicos.
- Alertas críticas con forma (borde/indicador) además de color.
- `follow_mouse = 2` para no cerrar modales al mover el puntero.
- Perfil visual de bajo costo (blur/sombras moderados) disponible.
- Búsqueda con color de coincidencia distinto al acento.

### Descartes conscientes

- Neón cyan sobre carbón: fatiga visual y halación en sesiones largas.
- Monobloque saturado en el workspace activo: compite con el editor.
- Divisores verticales en Waybar: ruido y micro-saltos en hover.
- Bordes de 2 px en todas las ventanas: peso visual innecesario.
- Rojo permanente en el botón de apagado: el color crítico pierde señal.
- Mezclar monoespaciado en toda la UI: vuelve lenta la lectura de menús.

---

## 3. Tema Atlas

### 3.1 Concepto

**Atlas** es el escritorio de quien vive entre terminales, dashboards, logs,
contenedores y agentes de IA. No pretende parecer una película de hackers:
pretende que, después de ocho horas, los ojos sigan frescos y que cualquier
estado anómalo salte a la vista en menos de un segundo.

Personalidad: **preciso, silencioso, cool, con una sola luz azul**. La
geometría sigue siendo suave, pero más compacta que en `soft-*`. La tipografía
es Inter para lectura rápida y JetBrains Mono para lo que debe alinearse.

Frase guía: *si el escritorio fuera un instrumento de medición, Atlas es su
panel frontal: sin adornos, con una aguja clara y una luz de alarma que solo
se enciende cuando importa.*

### 3.2 Paleta

#### Atlas Dark

| Token | Valor | Uso |
| :--- | :--- | :--- |
| `canvas` | `#0E1317` | fondo base, terminal, ventanas |
| `surface-1` | `#151C21` | Waybar, rofi, paneles |
| `surface-2` | `#1B242A` | inputs, tarjetas, filas |
| `surface-3` | `#233038` | hover, selección secundaria |
| `text-primary` | `#E7EEF2` | texto principal |
| `text-secondary` | `#AAB8C0` | texto de apoyo |
| `text-muted` | `#7D8F98` | metadatos, placeholders |
| `border` | `#2B3A43` | bordes estructurales |
| `border-strong` | `#3B4E58` | foco secundario, separación excepcional |
| `accent` | `#6DA8FF` | foco, selección, enlaces |
| `accent-strong` | `#94C0FF` | hover de acento |
| `accent-soft` | `rgba(109,168,255,0.14)` | fondos de selección y hover |
| `ai` | `#C3A6FF` | servicio de IA activo |
| `ai-soft` | `rgba(195,166,255,0.14)` | estado IA |
| `success` | `#5FD3A6` | conectado, cargando, OK |
| `warning` | `#F0C674` | umbral medio |
| `critical` | `#FF8F8F` | error, batería baja, desconexión |
| `selection` | `#1D3557` | fila seleccionada en listas |

#### Atlas Light

| Token | Valor | Uso |
| :--- | :--- | :--- |
| `canvas` | `#F4F7F9` | fondo base |
| `surface-1` | `#FBFCFD` | Waybar, rofi, paneles |
| `surface-2` | `#EEF3F6` | inputs, tarjetas |
| `surface-3` | `#E4EBF0` | hover, selección secundaria |
| `text-primary` | `#17232B` | texto principal |
| `text-secondary` | `#4E606B` | texto de apoyo |
| `text-muted` | `#5F7079` | metadatos, placeholders (≥ 4.5:1) |
| `border` | `#D5E0E6` | bordes estructurales |
| `border-strong` | `#B9C9D2` | foco secundario |
| `accent` | `#1F5FBF` | foco, selección, enlaces |
| `accent-strong` | `#174A96` | hover de acento |
| `accent-soft` | `rgba(31,95,191,0.10)` | fondos de selección y hover |
| `ai` | `#6B46C1` | servicio de IA activo |
| `ai-soft` | `rgba(107,70,193,0.10)` | estado IA |
| `success` | `#147A5A` | conectado, cargando, OK |
| `warning` | `#8A5A00` | umbral medio |
| `critical` | `#B4232E` | error, batería baja, desconexión |
| `selection` | `#DCE9FF` | fila seleccionada en listas |

**Auditoría de contraste (pares clave):**

| Par | Ratio |
| :--- | ---: |
| Atlas dark, texto principal / canvas | 15.93:1 |
| Atlas dark, texto secundario / canvas | 9.19:1 |
| Atlas dark, muted / canvas | 5.56:1 |
| Atlas dark, acento / canvas | 7.73:1 |
| Atlas light, texto principal / canvas | 14.88:1 |
| Atlas light, texto secundario / canvas | 6.08:1 |
| Atlas light, muted / canvas | 4.78:1 |
| Atlas light, acento / canvas | 5.66:1 |

### 3.3 Tipografía

| Rol | Fuente | Tamaño / peso |
| :--- | :--- | :--- |
| UI general | Inter | 13.5 px / 400–600 |
| Títulos de panel | Inter | 14 px / 600 |
| Metadatos | Inter | 11.5 px / 500 |
| Workspaces | JetBrains Mono | 12.5 px / 500 |
| Terminal | JetBrains Mono | 10.5 px / 400 |
| Reloj de Waybar | Inter tabular | 13.5 px / 600 |
| Reloj de bloqueo | Inter | 64 px / 600 |

Reglas:

- Cifras tabulares en reloj, batería, volumen, brillo y sysmon para evitar
  micro-desplazamientos. Waybar (GTK CSS) **no** soporta
  `font-feature-settings`, así que no se declara: los módulos numéricos usan
  el ancho natural de su fuente y, si se necesita alineación estricta,
  JetBrains Mono.
- Inter en toda la UI; JetBrains Mono solo donde la alineación importa
  (workspaces, terminal, código).
- Marca de lanzador: `◈`.
- Workspaces con formato `[{name}]` en mono, como guiño técnico sin gritar.
- No usar mayúsculas forzadas ni tracking amplio: Atlas no es un HUD militar.

### 3.4 Geometría y espaciado

| Elemento | Valor |
| :--- | :--- |
| `gaps_in` | 4 px |
| `gaps_out` | 6 px |
| `border_size` | 1 px |
| Redondeo de ventanas | 12 px |
| Redondeo de paneles | 16 px |
| Redondeo de controles | 8 px |
| Redondeo de píldoras | 999 px |
| Altura de Waybar | 38 px |
| Margen de Waybar | `4px 6px 0 6px` |
| Padding interno de Waybar | `3px 10px` |
| Escala de spacing | 4 / 8 / 12 / 16 / 24 |

Criterio: densidad compacta pero con aire. Atlas puede permitirse más módulos
que Folio, pero no más ruido.

### 3.5 Waybar

- Isla flotante, radio 14 px, borde 1 px, sin separadores verticales.
- Fondo dark `rgba(21,28,33,0.92)`; light `rgba(251,252,253,0.94)`.
- Borde dark `rgba(109,168,255,0.22)`; light `rgba(31,95,191,0.16)`.
- Hover: tinte neutro, nunca borde.
- Workspace activo: fondo `accent-soft` + subrayado inferior de 2 px en
  `accent`. Sin bloque saturado.
- Módulos pasivos en `text-muted`; solo cambian de color cuando hay estado.
- Volumen con porcentaje explícito: `{icon} {volume}%`.
- Batería con porcentaje explícito.
- Sysmon compacto con CPU/RAM en cifras tabulares.
- Servicio de IA: punto o glifo en `ai` solo cuando está activo; en reposo,
  `text-muted` al 55 %.
- Botón de energía neutro en reposo; rojo solo en hover.
- Tooltip: fondo `surface-1` al 98 %, borde de acento al 28 %, radio 12 px.
- Layout por defecto: launcher, workspaces, media, ventana; sysmon, perfil de
  energía, idle, brillo, batería, volumen, red, VPN, bluetooth,
  notificaciones, IA, luz nocturna, grabación, reloj, bandeja y energía.

### 3.6 Movimiento

| Parámetro | Valor |
| :--- | :--- |
| Curva | `atlas_ease` `{0.2, 1.0}, {0.3, 1.0}` |
| Ventanas | `slide 92%`, speed 2 |
| Cierre | `slide 92%`, speed 2 |
| Fade | speed 2 |
| Workspaces | `slide`, speed 3 |
| Capas | `fade`, speed 2 |
| Blur | size 4, passes 2, noise 0.004, vibrancy 0.08 |
| Sombra | range 12, power 3, offset `{0, 3}` |
| Opacidad | activa 1.0 / inactiva 0.97 |

Sensación: respuesta inmediata, sin rebote. El movimiento no debe llamar la
atención; debe confirmar que algo ocurrió.

### 3.7 Componentes

- **Rofi:** radio 16 px, fondo `surface-1` al 97 %, borde de acento al 20 %,
  selección con `accent-soft` y texto principal. Coincidencia de búsqueda en
  `warning` para separarla del acento.
- **Fuzzel:** radio 16 px, selección radio 8 px, padding 24/20, borde 1 px.
- **SwayNC:** radio 16 px, notificación 14 px, padding compacto. Crítica:
  borde izquierdo de 3 px en `critical` + icono. Warning: borde ámbar de 2 px.
  MPRIS con overlay correcto también en modo claro.
- **SwayOSD:** píldora 999 px, borde 1 px, icono en acento, 160 ms.
- **Kitty:** fondo `canvas`, texto `text-primary`, cursor `accent`,
  selección `selection`. Paleta ANSI fría y semántica.
- **Hyprlock:** tarjeta grafito, radio 20 px, reloj mono/Inter grande, línea
  discreta `usuario · host` en muted. Acento azul solo en el campo de entrada.
- **GTK/libadwaita:** acento `blue`, `prefer-dark` o `prefer-light` según
  polaridad; fuente UI Inter.

---

## 4. Tema Folio

### 4.1 Concepto

**Folio** es el escritorio de la lectura, el estudio y la escritura no técnica.
No es un escritorio "apagado": es un escritorio que baja el volumen. La
información técnica no desaparece, pero deja de estar en primer plano. La
metáfora es una mesa junto a una ventana: papel cálido, tinta violeta, un
marcador y mucho aire.

Personalidad: **cálido, editorial, lento, con un solo acento de tinta**.
La geometría es más amplia que en `soft-*`, la tipografía vuelve a Atkinson
Hyperlegible y el reloj de bloqueo usa una serif de verdad (EB Garamond) para
los momentos contemplativos. La UI densa sigue en sans para no sacrificar
legibilidad.

Frase guía: *si el escritorio fuera una mesa de lectura, Folio es el papel, la
lámpara y el marcador; no el estante entero.*

### 4.2 Paleta

#### Folio Light

| Token | Valor | Uso |
| :--- | :--- | :--- |
| `canvas` | `#F6F2E9` | papel cálido de fondo |
| `surface-1` | `#FCF9F2` | Waybar, rofi, paneles |
| `surface-2` | `#EFE9DD` | inputs, tarjetas |
| `surface-3` | `#E5DED0` | hover, selección secundaria |
| `text-primary` | `#2B2825` | tinta principal |
| `text-secondary` | `#5C564E` | texto de apoyo |
| `text-muted` | `#746C61` | metadatos, placeholders (≥ 4.5:1) |
| `border` | `#DCD3C4` | bordes finos |
| `border-strong` | `#C4B9A8` | foco secundario |
| `accent` | `#4B3F72` | tinta violeta, foco y selección |
| `accent-strong` | `#3A305A` | hover de acento |
| `accent-soft` | `rgba(75,63,114,0.10)` | fondos de selección |
| `success` | `#3F6B52` | musgo, conectado/OK |
| `warning` | `#8A5A1F` | bronce, umbral medio |
| `critical` | `#9B3A3A` | ladrillo, error |
| `selection` | `#E7E1F2` | fila seleccionada |

#### Folio Dark

| Token | Valor | Uso |
| :--- | :--- | :--- |
| `canvas` | `#17151A` | tinta nocturna, fondo base |
| `surface-1` | `#1E1B22` | Waybar, rofi, paneles |
| `surface-2` | `#252129` | inputs, tarjetas |
| `surface-3` | `#2E2933` | hover, selección secundaria |
| `text-primary` | `#EDE7DC` | marfil principal |
| `text-secondary` | `#B9B0A3` | texto de apoyo |
| `text-muted` | `#91887C` | metadatos, placeholders |
| `border` | `#3A3440` | bordes finos |
| `border-strong` | `#4C4553` | foco secundario |
| `accent` | `#C0AEEB` | lavanda de tinta, foco y selección |
| `accent-strong` | `#D6C8F5` | hover de acento |
| `accent-soft` | `rgba(192,174,235,0.14)` | fondos de selección |
| `success` | `#8FC9A8` | musgo claro |
| `warning` | `#E2B878` | bronce claro |
| `critical` | `#E58F8F` | ladrillo claro |
| `selection` | `#3A3148` | fila seleccionada |

**Auditoría de contraste (pares clave):**

| Par | Ratio |
| :--- | ---: |
| Folio light, texto principal / canvas | 13.12:1 |
| Folio light, texto secundario / canvas | 6.49:1 |
| Folio light, muted / canvas | 4.63:1 |
| Folio light, acento / canvas | 8.34:1 |
| Folio dark, texto principal / canvas | 14.73:1 |
| Folio dark, texto secundario / canvas | 8.46:1 |
| Folio dark, muted / canvas | 5.19:1 |
| Folio dark, acento / canvas | 9.06:1 |

### 4.3 Tipografía

| Rol | Fuente | Tamaño / peso |
| :--- | :--- | :--- |
| UI general | Atkinson Hyperlegible | 14 px / 400–700 |
| Títulos de panel | Atkinson Hyperlegible | 14 px / 700 |
| Metadatos | Atkinson Hyperlegible | 11.5 px / 400 |
| Workspaces | Atkinson Hyperlegible | 14 px / 500 |
| Terminal | JetBrains Mono | 10.5 px / 400 |
| Reloj de Waybar | Atkinson Hyperlegible | 14.5 px / 500 |
| Reloj de bloqueo | EB Garamond | 72 px / 500 |
| Fecha de bloqueo | EB Garamond | 20 px / 400 |

Reglas:

- Atkinson en toda la UI; es la firma humanista de `soft-*` y funciona muy
  bien en lectura de menús, notificaciones y textos largos.
- EB Garamond solo en momentos editoriales: reloj y fecha de bloqueo,
  eventualmente un saludo. No en Waybar ni en Rofi.
- JetBrains Mono en terminal, con `line-height` 1.3 y tamaño 10.5 px (escala de `cyber-*`).
- Marca de lanzador: `✧`.
- Workspaces con formato `{name}` en Atkinson, sin corchetes.
- Sin mayúsculas forzadas; sin tracking negativo.

### 4.4 Geometría y espaciado

| Elemento | Valor |
| :--- | :--- |
| `gaps_in` | 6 px |
| `gaps_out` | 10 px |
| `border_size` | 1 px |
| Redondeo de ventanas | 18 px |
| Redondeo de paneles | 20 px |
| Redondeo de controles | 12 px |
| Redondeo de píldoras | 999 px |
| Altura de Waybar | 40 px |
| Margen de Waybar | `6px 8px 0 8px` |
| Padding interno de Waybar | `4px 12px` |
| Escala de spacing | 6 / 10 / 16 / 24 / 32 |

Criterio: el aire es parte del tema. Folio no debe verse "vacío", sino
**despejado**. Los bloques se separan por tono y espacio, no por líneas.

### 4.5 Waybar

- Isla flotante, radio 18 px, borde 1 px, sin separadores verticales.
- Fondo dark `rgba(30,27,34,0.93)`; light `rgba(252,249,242,0.94)`.
- Borde dark `rgba(192,174,235,0.18)`; light `rgba(75,63,114,0.14)`.
- Hover: tinte de acento muy bajo, sin cambio de geometría.
- Workspace activo: fondo `accent-soft` + subrayado inferior de 2 px al 35 %
  de opacidad. Se lee como marcador de libro, no como alerta.
- Módulos pasivos en `text-muted`; el reloj es el único elemento con peso
  visual constante.
- Layout por defecto, deliberadamente reducido:
  - izquierda: launcher, workspaces, ventana;
  - derecha: batería, volumen, red, notificaciones, reloj, energía.
- Sysmon, IA, VPN, grabación, luz nocturna, perfil de energía, idle y bandeja
  no se muestran por defecto. Quien los necesite cambia a Atlas o los habilita
  en `waybar/local.jsonc`. La bandeja se puede reactivar localmente.
- Tooltip: fondo `surface-1` al 98 %, borde de acento al 24 %, radio 14 px.
- Sin porcentaje en volumen por defecto: en Folio el icono alcanza; el dato
  exacto está en el tooltip. La excepción es batería, que sí muestra `%`.

### 4.6 Movimiento

| Parámetro | Valor |
| :--- | :--- |
| Curva | `folio_ease` `{0.25, 1.0}, {0.5, 1.0}` |
| Ventanas | `popin 96%`, speed 3 |
| Cierre | `popin 96%`, speed 3 |
| Fade | speed 3 |
| Workspaces | `slide`, speed 4 |
| Capas | `fade`, speed 3 |
| Blur | size 8, passes 3, noise 0.003, vibrancy 0.12 |
| Sombra | range 20, power 4, offset `{0, 5}` |
| Opacidad | activa 1.0 / inactiva 0.98 |

Sensación: transiciones más largas y difusas, pero sin rebote ni parallax.
El escritorio debe sentirse "pesado" de una forma agradable, como pasar una
página.

### 4.7 Componentes

- **Rofi:** radio 20 px, padding 30 px, fondo `surface-1` al 97 %, selección
  `accent-soft` con texto principal. Coincidencia en `warning` (bronce).
- **Fuzzel:** radio 18 px, selección radio 12 px, padding 30/26, borde 1 px.
- **SwayNC:** radio 20 px, notificación 16 px, padding amplio. Crítica: borde
  izquierdo de 2 px en `critical` + punto; warning: 2 px en `warning`.
  Sin sombras duras. MPRIS con overlay claro/oscuro correcto.
- **SwayOSD:** radio 18 px, borde 1 px, 240 ms, icono en acento.
- **Kitty:** fondo `canvas`, texto `text-primary`, cursor `accent`,
  selección `selection`. Paleta ANSI cálida pero con semántica clara.
- **Hyprlock:** tarjeta papel, radio 24 px, reloj EB Garamond 72 px, fecha en
  EB Garamond 20 px, campo de contraseña tipo píldora. Sin datos técnicos
  salvo `usuario · host` en muted.
- **GTK/libadwaita:** acento `purple`, `prefer-dark` o `prefer-light` según
  polaridad; fuente UI Atkinson.

---

## 5. Reglas comunes

### 5.1 Disciplina cromática

| Rol | Atlas | Folio |
| :--- | :--- | :--- |
| Neutro | todo lo inactivo | todo lo inactivo |
| Acento | foco, selección, enlaces | foco, selección, enlaces |
| IA | solo servicio/asistente IA | no se usa |
| Éxito | conectado, cargando, OK | conectado, cargando, OK |
| Warning | umbral medio | umbral medio |
| Crítico | error real, batería baja, desconexión | error real, batería baja, desconexión |
| Urgente | workspace/notificación urgente | workspace/notificación urgente |

Reglas:

- El color crítico no se usa de forma permanente en botones pasivos.
- El acento no se usa para decorar iconos en reposo.
- El acento de IA no se usa para nada que no sea IA.
- El éxito no se usa para "está encendido"; se usa para "está bien".
- La severidad se comunica con color **y** forma/texto: borde, icono,
  porcentaje o etiqueta.

### 5.2 Accesibilidad

- Texto principal ≥ 7:1; texto de apoyo ≥ 4.5:1; metadatos ≥ 4.5:1 en
  light. Los ratios de la sección 3.2 y 4.2 están calculados sobre el canvas.
- No usar negro puro ni blanco puro.
- No codificar estado solo por color: volumen muteado lleva icono, batería
  baja lleva porcentaje, notificación crítica lleva borde e icono.
- Foco visible: borde de 1 px en acento + tinte de fondo en componentes CSS.
- Movimiento 160–240 ms, sin bounce. La única animación repetitiva permitida
  es el indicador de grabación, y en Folio está oculto por defecto.
- Folio: cuerpo 14 px / 1.45; terminal 10.5 px / 1.3; evitar texto muted para
  información esencial.

### 5.3 Waybar sin separadores

- Prohibido `border-left` / `border-right` como separador entre módulos.
- La separación se logra con `margin`, `padding` y hover por tinte.
- En hover, la geometría no cambia: nada de ocultar bordes que provoquen
  micro-saltos.
- El workspace activo no se llena con color saturado; se tiñe y se subraya.
- Los grupos de módulos se leen por proximidad, no por líneas.

### 5.4 Smart Gaps

Ambos temas conservan:

- `w[tv1]` y `f[1]` con `gaps_out = 0`, `gaps_in = 0`, `border_size = 0`,
  `rounding = 0`.
- Waybar adapta su forma en `solo` / `fullscreen`: se acopla, pierde radio y
  conserva solo una línea inferior muy sutil.

---

## 6. Mapeo al repositorio

Cada tema debe ser un directorio completo en `hypr/themes/` con los 11
archivos que exige `hypr/scripts/theme-switch.sh`:

```text
hypr/themes/atlas-dark/
hypr/themes/atlas-light/
hypr/themes/folio-dark/
hypr/themes/folio-light/
├── appearance.lua
├── hyprlock.conf
├── kitty/kitty.conf
├── fuzzel/fuzzel.ini
├── rofi/theme.rasi
├── rofi/powermenu.rasi
├── rofi/overview.rasi
├── swaync/style.css
├── swayosd/style.css
├── waybar/config.jsonc
└── waybar/style.css
```

Archivos adicionales a tocar:

| Archivo | Cambio |
| :--- | :--- |
| `hypr/scripts/theme-switch.sh` | docstring y comentario de temas disponibles |
| `hypr/scripts/session-gsettings.sh` | `atlas-*` → acento `blue`; `folio-*` → acento `purple`; fuente UI por tema |
| `hypr/scripts/wallpaper.sh` | colores de respaldo para `atlas-*` y `folio-*` |
| `hypr/conf/keybinds.lua` | comentario del intercambiador de temas |
| `README.md` | lista de temas y descripciones |
| `packages/apt-hyprland.txt` | agregar `fonts-ebgaramond` si se adopta Folio |

Notas de implementación:

- `theme-switch.sh` detecta polaridad por el sufijo `*light*`; los nombres
  propuestos funcionan sin cambios.
- `session-gsettings.sh` hoy fija `font-name` en Inter para todos los temas.
  Para Folio conviene elegir Atkinson como fuente UI y dejar Inter para Atlas.
- `btop`, `mc`, `tmux`, Neovim y Yazi hoy solo distinguen claro/oscuro. En una
  primera fase alcanza con la polaridad; una segunda fase puede agregar
  variantes por familia si se justifica.
- No hace falta tocar `theme-switch.sh` para listar los temas: se listan solos
  al crear los directorios.

---

## 7. Plan de implementación

### Fase 0 — Aprobación

- Confirmar nombres `atlas-*` / `folio-*`.
- Confirmar paletas y elección tipográfica de Folio (EB Garamond vs Noto Serif).
- Confirmar si Folio oculta módulos técnicos por defecto.

### Fase 1 — Atlas

1. Crear `atlas-dark` y `atlas-light` con los 11 archivos.
2. Ajustar `appearance.lua`, Waybar, Rofi, Fuzzel, SwayNC, SwayOSD, Kitty,
   Hyprlock.
3. Validar con `theme-switch.sh --no-reload atlas-dark` y `atlas-light`.
4. Revisar contraste y hover en ambos modos.

### Fase 2 — Folio

1. Crear `folio-dark` y `folio-light`.
2. Agregar `fonts-ebgaramond` al manifiesto si se usa.
3. Ajustar el layout reducido de Waybar.
4. Validar con `theme-switch.sh --no-reload folio-dark` y `folio-light`.

### Fase 3 — Integración

1. Actualizar `session-gsettings.sh`, `wallpaper.sh`, README y comentarios.
2. Sincronizar btop/mc/tmux por polaridad.
3. Opcional: wallpapers propios y capturas para el README.

### Validación

```bash
hypr/scripts/theme-switch.sh --no-reload atlas-dark
hypr/scripts/theme-switch.sh --no-reload atlas-light
hypr/scripts/theme-switch.sh --no-reload folio-dark
hypr/scripts/theme-switch.sh --no-reload folio-light
devctl doctor
```

Checklist manual:

- Waybar sin separadores y sin saltos en hover.
- Workspace activo legible sin competir con la ventana.
- Volumen/batería legibles de un vistazo.
- Crítico detectable sin mirar el color solamente.
- Rofi/Fuzzel con coincidencia de búsqueda distinguible.
- Notificaciones críticas con forma además de color.
- Hyprlock legible en ambos modos.
- Ningún texto esencial por debajo de 4.5:1.

---

## 8. Decisiones abiertas

1. **Acento de Atlas:** azul cobalto (`#6DA8FF` / `#1F5FBF`) vs jade frío.
   Recomendación: azul, porque separa semánticamente el acento del éxito y
   evita la asociación directa con `soft-*`.
2. **Serif de Folio:** EB Garamond (paquete Debian disponible) vs Noto Serif
   (ya instalada). Recomendación: EB Garamond, solo para reloj/bloqueo.
3. **Densidad de Folio:** ocultar módulos técnicos por defecto. Recomendación:
   sí; el usuario técnico tiene Atlas, y Folio debe proteger la atención.
4. **Bandeja de Folio:** oculta por defecto, reactivable en `local.jsonc`.
   Recomendación: oculta.
5. **Wallpapers:** abstracto topográfico frío para Atlas; textura de papel o
   luz de ventana para Folio. Se pueden dejar para una fase posterior.

---

## 9. Resumen de una línea por tema

- **Atlas:** instrumento de precisión, frío y silencioso; una sola luz azul
  para saber dónde estás y qué requiere atención.
- **Folio:** mesa de lectura, papel cálido y tinta violeta; menos datos, más
  aire, un marcador que señala la página.
