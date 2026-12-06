# Guía de Diseño y Estilo: Fictional User Interfaces/Tactical Cyber-HUD

## 1. Anatomía Visual y Principios de Diseño

1. **Fondo Profundo y Translucidez Controlada:** Las interfaces se asientan sobre fondos azul petróleo muy oscuros o negro azulado con opacidad alta (`85% - 92%`) y desenfoque sutil (_blur_), evitando transparencias que destruyan el contraste del texto.
2. **Geometría Técnica (Bordes y Esquinas):**

- **Radio de borde (`border-radius`):** `2px` máximo. Las esquinas son rectas o con cortes en bisel (_chamfered_), nunca redondeadas estilo Material/macOS.
- **Líneas de encuadre (_Hairlines_):** Bordes finos de `1px` en cian apagado (`#1E4E5F`) para delimitar módulos, combinados con acentos más brillantes (`2px`) en las esquinas o estados activos.
- **Micro-retículas y separadores:** Uso de caracteres técnicos en etiquetas y separadores (`//`, `::`, `[ ]`, `0x01`, `SYS // CORE`).

3. **Jerarquía Basada en Temperatura de Color:**

- **90% Frío (Operación normal):** Cian, turquesa y blanco azulado para lectura constante sin fatiga visual.
- **7% Cálido / Ámbar (Foco y actividad):** Naranja/ámbar para resaltar el elemento seleccionado, carga de CPU/GPU elevada o procesos en curso.
- **3% Crítico / Carmesí (Alertas):** Rojo intenso reservado exclusivamente para errores (`ERROR CODE`), batería crítica o notificaciones urgentes (como en la segunda captura de _Vision Quest_).

---

## 2. Paleta de Colores (Tokens Hex & RGBA)

| Rol Funcional          | Nombre del Token | Hex       | RGBA (para transparencias) | Uso en tu Escritorio                                                     |
| ---------------------- | ---------------- | --------- | -------------------------- | ------------------------------------------------------------------------ |
| **Fondo Base**         | `bg-abyss`       | `#071017` | `rgba(7, 16, 23, 0.90)`    | Fondo principal de Waybar, Rofi, Fuzzel y SwayNC.                        |
| **Superficie / Panel** | `bg-panel`       | `#0D1E2A` | `rgba(13, 30, 42, 0.85)`   | Módulos internos, tarjetas de notificación, campos de búsqueda.          |
| **Borde Inactivo**     | `border-dim`     | `#1B4254` | `rgba(27, 66, 84, 0.70)`   | Bordes de ventanas inactivas en Hyprland y divisores.                    |
| **Acento Primario**    | `cyan-core`      | `#2DE2E6` | `rgba(45, 226, 230, 1.0)`  | Borde ventana activa, workspace actual, iconos principales.              |
| **Acento Secundario**  | `teal-mid`       | `#168794` | `rgba(22, 135, 148, 0.85)` | Barras de progreso, texto secundario técnico, subtítulos.                |
| **Texto Principal**    | `text-ice`       | `#D8F3F8` | `rgba(216, 243, 248, 1.0)` | Lectura principal (blanco con tinte cian, menos agresivo que `#FFF`).    |
| **Texto Apagado**      | `text-slate`     | `#5C8291` | `rgba(92, 130, 145, 1.0)`  | Metadatos, etiquetas de unidades (`%`, `°C`, `GB`), timestamps.          |
| **Foco / Proceso**     | `amber-signal`   | `#FF9E2C` | `rgba(255, 158, 44, 0.95)` | Selección activa en Rofi/Fuzzel, carga alta, estado _Upload/Active_.     |
| **Alerta / Crítico**   | `crimson-alert`  | `#FF2A4B` | `rgba(255, 42, 75, 0.95)`  | Notificaciones críticas en SwayNC, errores, bordes urgentes.             |
| **Estado Nominal**     | `emerald-ok`     | `#2CEAA3` | `rgba(44, 234, 163, 0.90)` | Indicadores `PASS` / `OK` / `ONLINE` (como en la terminal de _Trinity_). |

---

## 3. Tipografías Recomendadas

1. **Titulares, Cabeceras y Workspaces (Display Geométrica / Cuadrada):**

- **Principales:** _Rajdhani_ (SemiBold/Bold), _Chakra Petch_ (SemiBold) o _Orbitron_ (solo para números grandes o reloj). Alternativas: Inter, Roboto o Barlow.
- **Uso:** Números de workspaces en Waybar, títulos de ventanas en Rofi, cabeceras de notificaciones en SwayNC y reloj del sistema. Se recomienda usar **MAYÚSCULAS (`text-transform: uppercase`)** con un leve espaciado entre letras (`letter-spacing: 1.5px`).

2. **Datos, Telemetría y Terminal (Monoespaciada Técnica):**

- **Principales:** _JetBrains Mono_, _IBM Plex Mono_, _Hack_ o _Source Code Pro_ (parcheadas con **Nerd Fonts** para los glifos).
- **Uso:** Métricas de CPU/RAM/Red en Waybar, resultados de búsqueda en Fuzzel/Rofi, cuerpo de notificaciones y terminal.

_(En Debian Testing podés instalar varias directamente con `sudo apt install fonts-jetbrains-mono fonts-ibm-plex fonts-chakra-petch` o descargar Rajdhani desde Google Fonts)._

---

## 4. Guía de Implementación en tu Stack de Hyprland

### A. Hyprland (`hyprland.conf`)

Eliminá el redondeo, activá un borde fino con gradiente cian-turquesa y mantené el _blur_ sutil para lograr el efecto de cristal táctico:

```ini
general {
    gaps_in = 4
    gaps_out = 8
    border_size = 1
    # Gradiente cian brillante a turquesa oscuro para la ventana activa
    col.active_border = rgba(2de2e6ee) rgba(168794aa) 45deg
    col.inactive_border = rgba(1b425488)
    layout = dwindle
}

decoration {
    rounding = 0
    blur {
        enabled = true
        size = 5
        passes = 2
        new_optimizations = true
    }
    shadow {
        enabled = true
        range = 12
        render_power = 3
        color = rgba(071017cc)
    }
}

```

### B. Waybar (`style.css` y `config.jsonc`)

- **Estructura:** Usá módulos rectangulares separados por `4px`, cada uno con fondo `rgba(13, 30, 42, 0.85)` y `border: 1px solid #1B4254`.
- **Detalle FUI:** En lugar de texto plano, formateá las etiquetas con prefijos técnicos en el `config.jsonc`:
- `"format": "CPU // {usage}%"`
- `"format": "MEM :: {used:0.1f}G"`
- `"format": "NET // {bandwidthDownBits}"`

- **Estado activo:** Al workspace activo dale `border-bottom: 2px solid #2DE2E6;` y texto en `#2DE2E6` o `#FF9E2C`.

### C. Fuzzel (`fuzzel.ini`) y Rofi (`theme.rasi`)

Para que el lanzador parezca un prompt de comandos como los de _Trinity_:

- **Fuzzel (`~/.config/fuzzel/fuzzel.ini`):**

```ini
[main]
font=JetBrainsMono Nerd Font:size=11
prompt="SYS // "
icons-enabled=no
width=45
lines=10
horizontal-pad=16
vertical-pad=12

[colors]
background=071017eb
text=d8f3f8ff
match=2de2e6ff
selection=16879466
selection-text=ff9e2cff
selection-match=ff9e2cff
border=2de2e6cc

[border]
width=1
radius=0

```

- **Rofi:** Usá una ventana centrada con `border: 1px solid #2DE2E6`, `border-radius: 0px`, un encabezado superior con barra de título (`// COMMAND_EXEC`) y la fila seleccionada resaltada con fondo `#0D1E2A`, borde izquierdo de `3px` en `#FF9E2C` (ámbar) y texto en `#FF9E2C`.

### D. SwayNC (`style.css`)

- **Centro de control y popups:** `border-radius: 0px`, fondo `rgba(7, 16, 23, 0.92)`, borde `1px solid #1B4254`.
- **Niveles de urgencia (clave del estilo):**
- `.notification.low` / `.normal`: Borde izquierdo de `3px solid #2DE2E6`.
- `.notification.critical`: Inspirado en la pantalla roja de _Vision Quest_ — fondo `rgba(45, 10, 18, 0.92)`, borde completo `1px solid #FF2A4B` y cabecera en rojo `#FF2A4B` con texto en mayúsculas.

---
