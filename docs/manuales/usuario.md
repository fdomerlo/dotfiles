# 01. Manual de usuario — Debian Workstation (Hyprland)
## Guía de operación diaria de la estación ya aprovisionada: escritorio, atajos, apariencia, widgets, IA, terminal y mantenimiento. 

Para instalar o re-aplicar
capas del repositorio, consulta el [README](../../README.md).

> **Regla de oro:** el repositorio es la fuente de verdad. Los archivos de
> `~/.config` son symlinks al repo; los ajustes por máquina van en los archivos
> `local.*` indicados en [Personalización por estación](#14-personalización-por-estación).
> Después de cambiar el repo: `devctl refresh`.

## Índice

1. [Primer inicio de sesión](#1-primer-inicio-de-sesión)
2. [Temas](#2-temas)
3. [Lanzador, dashboard y overview](#3-lanzador-dashboard-y-overview)
4. [Ventanas y workspaces](#4-ventanas-y-workspaces)
5. [Apariencia, temas y tipografía](#5-apariencia-temas-y-tipografía)
6. [Widgets de escritorio (telemetría Bento)](#6-widgets-de-escritorio-telemetría-bento)
7. [Notificaciones, portapapeles y OSD](#7-notificaciones-portapapeles-y-osd)
8. [Capturas, grabación y utilidades](#8-capturas-grabación-y-utilidades)
9. [Energía, bloqueo y sesión](#9-energía-bloqueo-y-sesión)
10. [IA integrada (OpenCode / Antigravity)](#10-ia-integrada-opencode--antigravity)
11. [Terminal, archivos, contenedores y runtimes](#11-terminal-archivos-contenedores-y-runtimes)
12. [Máquinas virtuales (Quickemu)](#12-máquinas-virtuales-quickemu)
13. [Mantenimiento y actualización](#13-mantenimiento-y-actualización)
14. [Personalización por estación](#14-personalización-por-estación)
15. [Problemas frecuentes](#15-problemas-frecuentes)
16. [Referencia rápida de atajos](#16-referencia-rápida-de-atajos)
17. [Rutas útiles](#17-rutas-útiles)

---

## 1. Primer inicio de sesión

1. En **GDM** elige la sesión **Hyprland**. **GNOME** queda disponible como
   fallback intacto.
2. Al entrar debería aparecer la barra superior y el lanzador responder a
   **Super**. La primera vez, prueba **Super+F1** para abrir el cheatsheet de
   atajos activos.
3. Verifica el estado de la estación:

   ```bash
   devctl status      # resumen local
   devctl doctor      # diagnóstico completo
   ```

4. Si la barra, las notificaciones o los widgets no aparecen, ejecuta:

   ```bash
   devctl refresh
   devctl doctor
   ```

El audio se repara automáticamente al iniciar la barra (`audio-init.sh`). Si
aun así no hay salida, revisa `wpctl status` y vuelve a iniciar sesión.

---

## 2. Temas

La estación usa un único stack de interfaz. No hay que iniciar ni detener nada
a mano: el tema activo solo cambia la paleta y los symlinks de estilo.

| Stack | Temas | Componentes principales |
| :--- | :--- | :--- |
| **Waybar** | `init-hud`, `init-hud-light` | Waybar + Rofi 2.0 + Fuzzel + SwayNC + SwayOSD + widgets GTK4 |

Comandos útiles:

```bash
~/.config/hypr/scripts/theme-switch.sh                 # tema activo
~/.config/hypr/scripts/theme-switch.sh list            # temas disponibles
~/.config/hypr/scripts/theme-switch.sh menu            # selector de temas (Super+Shift+T abre el menú de apariencia, que lo incluye)
~/.config/hypr/scripts/theme-switch.sh toggle          # siguiente tema
~/.config/hypr/scripts/theme-switch.sh toggle-polarity # claro ↔ oscuro
devctl theme init-hud-light                            # fijar un tema puntual
```

Los temas `init-hud*` usan Waybar/Rofi. Cambiar de tema mueve los symlinks de
`hypr/themes/active` y recarga la sesión.

---

## 3. Lanzador, dashboard y overview

| Acción | Atajo | Qué abre |
| :--- | :--- | :--- |
| Lanzador / Centro Unificado | `Super` (un toque), `Super+D` o `Super+Space` | Buscador con pestañas **Todo, Apps, Dev & IA, Capturar, Estilo, Sistema, Ayuda** (Rofi 2.0) |
| Dashboard | `Super+I` | Panel de indicadores (calendario, media, sistema) en el Centro Unificado |
| Overview | `Super+A` | Selector visual de ventanas y workspaces; filtra por texto, gestiona ventanas y alterna vacíos/recientes |
| Ayuda | Pestaña **Ayuda** del lanzador | Guías de usuario (estación, Neovim, Yazi, TShark, …) renderizadas con `glow` en terminal flotante |
| Cheatsheet | `Super+F1` | Todos los atajos activos, incluidos mouse y teclado numérico |

- Escribe para filtrar, `↑`/`↓` para elegir, `Enter` para ejecutar y `Esc` para
  cerrar. Volver a pulsar el mismo atajo cierra el panel.
- En el **overview** (`Super+A`), los vacíos se muestran compactos. Puedes
  gestionar la ventana seleccionada con `Alt+T` (traer al workspace actual),
  `Alt+N` (mover a otro monitor), `Alt+M` (flotante), `Alt+X` (maximizar) y
  `Ctrl+X` (cerrar). `Alt+W` alterna entre Workspaces y Recientes, y `Alt+E`
  muestra u oculta los workspaces vacíos.
- En Waybar, las categorías del lanzador son accesos directos:
  `Super+Shift+A` abre **Dev & IA**; desde el menú también puedes ir a
  **Capturar**, **Estilo**, **Sistema** o **Ayuda**.
- La pestaña **Ayuda** lista automáticamente los archivos de
  `docs/manuales/`; al elegir uno se abre con `glow` en un Kitty flotante.
  También se puede abrir desde el selector de Fuzzel (`manuals.sh`).

---

## 4. Ventanas y workspaces

Hyprland usa **tiling** por defecto, con ventanas flotantes bajo demanda.

| Acción | Atajo |
| :--- | :--- |
| Cerrar ventana | `Super+Q` |
| Matar ventana (forzar cierre) | `Super+Ctrl+Q` |
| Pantalla completa / maximizar | `Super+F` / `Super+M` |
| Alternar flotante (centrado y proporcional) | `Super+S` o `Super+Shift+Space` |
| Enfocar ventana | `Super+flechas` o `Super+h/j/k` (`Super+L` está reservado para bloquear) |
| Mover ventana | `Super+Shift+flechas` |
| Redimensionar | `Super+Ctrl+flechas` |
| Mover / redimensionar con mouse | `Super+click izquierdo` / `Super+click derecho` |
| Alternar con la última ventana | `Super+Ctrl+Tab` |
| Ciclar ventanas | `Alt+Tab` / `Alt+Shift+Tab` |
| Agrupar ventanas en tabs | `Super+G`; siguiente/anterior grupo `Super+Alt+Tab` / `Super+Alt+Shift+Tab` |
| Mover ventana dentro/fuera del grupo | `Super+Ctrl+G` / `Super+Shift+G` |
| Scratchpad (terminal flotante persistente) | `Super+Shift+S` |
| Enviar ventana al scratchpad | `Super+Ctrl+S` |
| Recargar configuración de Hyprland | `Super+Escape` |
| Cerrar sesión | `Super+Shift+Q` o `Super+Shift+E` |

### Workspaces

- Hay **5 workspaces por monitor**, asignados dinámicamente de izquierda a
  derecha: un monitor usa `1–5`; dos monitores usan `1–5` y `6–10`. Así los
  dígitos `1–9` enfocan su workspace directo y `0` enfoca el 10.
- `Super+1..0` cambia de workspace y `Super+Shift+1..0` mueve la ventana sin
  seguirla. El teclado numérico funciona con y sin NumLock.
- `Super+Tab` / `Super+Shift+Tab` (o `Av.Pág` / `Re.Pág`) recorren todos los
  workspaces de todos los monitores; con `Shift` mueven la ventana.
- **Touchpad de 3 dedos:** horizontal cambia workspace, arriba abre el Centro
  Unificado y abajo el selector de ventanas.

---

## 5. Apariencia, temas y tipografía

El menú rápido de apariencia (`Super+Shift+T`, también `Super+Alt+T`) reúne:

- alternar **claro ↔ oscuro** en la familia activa;
- **Smart Gaps**: `Automático` (una ventana sin márgenes) o `Siempre Isla`
  (gaps y barra flotante);
- siguiente **wallpaper** y **luz nocturna** (4000 K);
- mostrar/ocultar y **editar** los widgets de escritorio;
- selector directo de todos los temas disponibles.

### Temas

| Tema | Estilo |
| :--- | :--- |
| `init-hud` | HUD táctico oscuro FUI ECHO, acento teal |
| `init-hud-light` | Variante clara del HUD táctico |

### Wallpapers

- Se combinan la colección del repo (`hypr/wallpapers`), la del usuario
  (`~/.config/hypr/wallpapers/`) y opcionalmente
  `~/.config/hypr/wallpapers/<tema>/`.
- `Super+W` cambia al siguiente wallpaper; el daemon rota cada 30 minutos.
- Formatos: `.png`, `.jpg`, `.jpeg`, `.webp`.

### Luz nocturna y bloqueo

- `Super+Ctrl+N` alterna el filtro cálido de 4000 K (`hyprsunset` solo corre
  mientras está activo).
- `Super+L` bloquea la pantalla (`hyprlock`).
- El estilo del bloqueo se elige desde **Estilo → Estilo de pantalla de bloqueo**
  o con `~/.config/hypr/scripts/lockscreen-switch.sh menu`:
  - **Login Panel**: terminal HUD central con reloj, telemetría y autenticación.
    Usa fondo sólido (sin captura ni blur), feed cada 5 s y reloj sin segundos,
    para que el compositor quede en reposo mientras la pantalla está bloqueada.
  - **Editorial**: composición luminosa y tipográfica, sin telemetría.

### Tipografía y escala de pantalla

Todos los temas usan un **estándar único estilo GNOME (11 pt / 14 px)** sin
reescritura de CSS en runtime:

- **GTK / Qt:** `Inter 11` (`JetBrains Mono 11` monoespaciada).
- **Kitty:** `JetBrains Mono 11.0` unificado en todos los temas.
- **Waybar, SwayNC, SwayOSD, Rofi y Fuzzel:** `14 px` (o `11 pt` en Fuzzel).
- **Widgets Bento:** calibrados directamente a esa base fija.

Las diferencias físicas entre monitores (por ejemplo, laptop HiDPI frente a
monitor de escritorio) se resuelven, si hace falta, únicamente con `scale` por
salida en `~/.config/hypr/conf/local.lua`, que el compositor aplica de forma
proporcional a todo el escritorio. Los tamaños de fuente no se adaptan
automáticamente al monitor.

---

## 6. Widgets de escritorio (telemetría Bento)

Son tarjetas flotantes click-through en la capa inferior del escritorio, pensadas
para ver cuellos de botella mientras trabajas. No reservan espacio y quedan
detrás de las ventanas maximizadas.

| Tarjeta | Contenido |
| :--- | :--- |
| **CPU** | Uso, frecuencia, temperatura, load average, uptime, hilos y sparkline |
| **MEM** | RAM usada/total, caché, disponible, zRAM/swap y paginación |
| **PSI & TÉRMICA** | Presión CPU/memoria/I/O, temperaturas CPU, GPU y NVMe |
| **NVME & DISCO** | Lectura/escritura y uso de la raíz |
| **RED & SERVICIOS** | Tráfico RX/TX y estado de servicios críticos |
| **GPU & VRAM** | VRAM, uso de core, temperatura y consumo (si hay dGPU) |
| **PROC** | Carga y procesos principales por CPU/RAM |

### Mostrar, ocultar y consultar

```bash
~/.config/hypr/scripts/widgets-toggle.sh toggle       # mostrar/ocultar
~/.config/hypr/scripts/widgets-toggle.sh show
~/.config/hypr/scripts/widgets-toggle.sh hide
~/.config/hypr/scripts/widgets-toggle.sh status       # JSON de estado
~/.config/hypr/scripts/widgets-toggle.sh alerts-test  # alerta de prueba
```

También están en **Apariencia → Mostrar/Ocultar widgets de escritorio**
(`Super+Shift+T`). El toggle persiste en `~/.config/hypr/widgets.json`.

### Editor visual Bento

```bash
~/.config/hypr/scripts/widgets-toggle.sh edit
```

Abre el **Bento Layout Editor**. Permite:

- arrastrar el cuerpo de una tarjeta para moverla y los bordes para
  redimensionarla;
- seleccionar tarjetas (incluidas las ocultas) desde los chips inferiores;
- editar columna, fila, ancho en columnas, alto en filas, alto mínimo y
  visibilidad en el inspector derecho;
- alinear horizontalmente (`← Izq`, `↔ Centro`, `Der →`) o usar **Auto** para
  devolver la altura nominal;
- elegir entre las plantillas *Asimétrico 5F*, *Cascada 4F*, *Escalonado 3F* y
  *Bloque Rectangular*;
- **Espejar H**, cambiar ancho completo, ancho máximo, gap, monitor, márgenes y
  opacidad (mínimo 60 %);
- **Aplicar en vivo** (sin cerrar) o **Guardar y Cerrar**;
- **Restaurar** vuelve a la plantilla por defecto.

El editor permite ajustar las tarjetas del escritorio y guarda los cambios en
`~/.config/hypr/widgets.json`.

### Archivo de configuración (Waybar/GTK)

`~/.config/hypr/widgets.json` (archivo local, no versionado):

| Clave | Valores | Uso |
| :--- | :--- | :--- |
| `showDesktopWidgets` | `true` / `false` | Visibilidad global |
| `desktopWidgetsMonitor` | `primary`, `secondary`, `all` o conector (`DP-1`, `eDP-1`, …) | Monitor destino |
| `desktopWidgetsPosition` | `right` / `left` | Anclaje horizontal |
| `desktopWidgetsLayout` | `bento` / `strip` | Grilla Bento o tira lateral |
| `desktopWidgetsMarginX/Y` | píxeles | Separación del borde (Y mínimo 48) |
| `bentoFullWidth` | `true` / `false` | Ocupar todo el ancho útil |
| `bentoMaxWidth` | 720–7680 px | Ancho máximo si no es full width |
| `bentoGap` | 4–24 px | Separación entre tarjetas |
| `widgetOpacity` | 0.60–1.00 | Opacidad de las tarjetas |
| `alertsEnabled` | `true` / `false` | Alertas críticas |
| `bentoCards` | objeto por tarjeta | `col`, `row`, `colSpan`, `rowSpan`, `minHeight`, `visible` |

**Monitor en una sola pantalla:** el valor por defecto `secondary` cae al único
monitor en el stack Waybar. Si querés forzarlo, usa `primary` o `all`; también
podes indicar el conector exacto (`DP-1`, etc.).

### Alertas

Con `alertsEnabled: true`, el daemon envía notificaciones críticas con
histéresis y cooldown (3–5 min) para:

- VRAM ≥ 92 % (recupera por debajo de 85 %);
- presión de memoria PSI ≥ 15 (recupera por debajo de 6);
- saturación de disco PSI I/O ≥ 25 (recupera por debajo de 10);
- throttling térmico de CPU y temperaturas altas de CPU/GPU/NVMe.

La prueba manual es `widgets-toggle.sh alerts-test`. El motor es
`desktop-widgets-gtk.py`.

### Si los widgets no aparecen

1. Ejecuta `devctl doctor`. Debe decir **`gir1.2-gtk4layershell-1.0 presente`**.
2. Si falta:

   ```bash
   sudo apt-get install -y gir1.2-gtk4layershell-1.0
   devctl refresh
   ```

3. Confirma la superficie en la capa inferior:

   ```bash
   hyprctl layers | grep -i hypr-desktop-widgets
   ```

4. Revisa que `showDesktopWidgets` sea `true` y que el monitor configurado
   exista. Los widgets están en la capa `bottom`: una ventana maximizada los
   tapa por diseño.

---

## 7. Notificaciones, portapapeles y OSD

- **Notificaciones:** `Super+N` abre/cierra el centro; `Super+Shift+N` alterna
  **No Molestar**. El icono de la barra muestra el estado y abre el panel con
  clic.
- **Portapapeles:** `Super+V` (o `Super+Shift+V`) abre el historial (`cliphist` +
  Fuzzel). Permite buscar, copiar y borrar entradas; también está en
  **Sistema → Historial del portapapeles**.
- **OSD:** volumen, micrófono, brillo y bloqueos de Mayúsculas/NumLock muestran
  un indicador en pantalla (SwayOSD). Las teclas multimedia funcionan aunque la
  pantalla esté bloqueada.

---

## 8. Capturas, grabación y utilidades

| Acción | Atajo | Resultado |
| :--- | :--- | :--- |
| Captura de región + anotar | `Print` | Guarda en `~/Imágenes/Screenshots` y abre Swappy |
| Captura de región al portapapeles | `Ctrl+Print` | Sin abrir Swappy |
| Captura de pantalla completa | `Shift+Print` | Guarda y copia al portapapeles |
| Grabar / detener monitor actual | `Super+Shift+R` | MP4 en `~/Vídeos/Grabaciones` |
| Grabar región | **Capturar → Grabar región** | Selección con `slurp` |
| Selector de color HEX | `Super+Shift+P` | Copia el color al portapapeles |
| OCR de región | `Super+Ctrl+O` | Extrae texto (español + inglés) al portapapeles |
| Buscar archivos | `Super+Ctrl+F` | Búsqueda con `fd` |
| Calculadora | `Super+Shift+C` | GNOME Calculator |

La grabación muestra un indicador en la barra y se detiene de forma ordenada
para cerrar el MP4.

---

## 9. Energía, bloqueo y sesión

- `Super+L`: bloquea con `hyprlock`.
- `Super+X`: menú de sesión con **Bloquear, Cerrar sesión, Suspender, Reiniciar
  y Apagar**.
- **Idle:** a los 5 minutos se bloquea la sesión; a los 15 minutos suspende a RAM
  con batería y a los 20 minutos con corriente. La hibernación está
  deshabilitada por política (`host/power.sh`).
- **Perfil de energía:** desde **Sistema → Perfil de energía** o
  `~/.config/hypr/scripts/power-profile.sh cycle` (Rendimiento / Equilibrado /
  Ahorro).
- **Memoria:** `devctl memory` muestra zRAM, swap y sysctls. La política completa
  está en [memory-swap-policy.md](../memory-swap-policy.md).

---

## 10. IA integrada (OpenCode / Antigravity)

La estación **no ejecuta modelos locales**: todas las acciones usan **OpenCode
como único backend** con modelos cloud. Antigravity y otras TUIs instaladas se
abren como accesos directos desde el menú, sin ser backend de las acciones. El
servicio de fondo de OpenCode está apagado por defecto y se enciende solo
cuando lo pedís.

| Acción | Cómo |
| :--- | :--- |
| Pestaña **Dev & IA** | `Super+Shift+A` |
| Menú IA independiente | Click izquierdo en el indicador **IA** de Waybar, o **Menú IA** desde **Dev & IA** |
| Preguntar a la IA (TUI mini flotante) | `ai ask-tui`, desde el menú IA, o click derecho en el indicador **IA** |
| Abrir TUI completa de OpenCode (ventana normal) | `Super+Shift+I` (o click medio en el indicador **IA**) |
| Abrir TUI de Antigravity (ventana normal) | Desde el menú IA o **Dev & IA** (`ai open-antigravity`, requiere `agy`) |
| Explicar selección o portapapeles | `Super+Ctrl+I` |
| Continuar sesión / TUI mínima | `cc` / `cm` (`c` abre OpenCode standalone) |
| Servicio de fondo | `oc-on`, `oc-off`, `oc-st` |
| Forzar un modelo puntual | `AI_MODEL=provider/modelo ai ...` |

El menú IA independiente concentra las acciones propias de IA (siempre con
OpenCode): explicar texto o error, analizar la ventana activa o una imagen del
portapapeles, resumir, traducir, revisar el diff del repo Git activo y generar
un mensaje de commit. Incluye además la TUI mini (`opencode mini`), la apertura
de la TUI completa de OpenCode y el acceso a la TUI de Antigravity si está
instalada. La pestaña global **Dev & IA** conserva la apertura de OpenCode y
Antigravity y el control del servicio. Las acciones también funcionan por pipe:

```bash
git diff | ai commit
comando | ai explain
```

Las credenciales viven fuera del repo. Para autenticar, usa `/connect` dentro de
OpenCode (Antigravity conserva su propio login si se abre su TUI).

---

## 11. Terminal, archivos, contenedores y runtimes

- **Terminal:** `Super+Return` abre Kitty; `Super+Shift+Return` abre/retoma una
  sesión `tmux` llamada `main`.
- **Archivos:** `Super+Y` abre Yazi; `Super+E` (o `Super+Shift+F`) abre Nautilus como respaldo gráfico.
- **Búsqueda y monitoreo:** `Super+Ctrl+F` (archivos), `btop`, `lazydocker`.
- **Aliases de Zsh:** `p`/`d` (podman), `pc`/`dc` (podman compose), `lzd`,
  `pdir` (`~/Proyectos`), `adir` (`~/Aplicaciones`), `v`/`vim` (Neovim).
- **Contenedores:** Podman rootless con `crun` + `pasta` y socket compatible con
  Docker. Ejemplo:

  ```bash
  podman run --rm -it debian:testing bash
  lazydocker
  ```

- **Runtimes en user-space:** `uv` (Python), `fnm` (Node), `sdkman` (JVM) y Go
  (`GOPATH=~/.go`). No requieren root ni modifican el Python del sistema.
- **Web Apps:** `devctl webapp menu` (instalar, listar, abrir o quitar PWAs
  aisladas en Chrome).

### t3: tareas, notas rápidas y timers

`t3` es el gestor de tareas y time-tracking (`~/.local/bin/t3`), con estado en
Waybar y accesos en el menú **Dev & IA**.

| Acción | Cómo |
| :--- | :--- |
| Abrir la TUI de t3 | `Super+Ctrl+T` (o click izquierdo en el indicador `t3` de Waybar) |
| Nota rápida en `INBOX` | `Super+Alt+N`; escribir `PROYECTO: texto` para otro proyecto (p. ej. `DOTS: revisar keybinds`) |
| Menú rápido | `Super+T`: nota rápida, agenda, revisión diaria, iniciar/detener timer, completar tarea y abrir TUI |
| Detener timer activo | Click medio en Waybar o desde el menú rápido |
| Aliases de Zsh | `t3n` (`t3 add -p INBOX`), `t3a` (`t3 agenda`), `t3r` (`t3 review`), `t3s` (`t3 status`) |

- `t3-quick-menu --open|--note|--agenda|--review` permite invocar cada flujo
  por separado; `--note` usa `T3_NOTE_PROJECT` si se define.
- Las notas rápidas son tareas nuevas en `t3` (no un sistema de notas aparte):
  el título se crea con `t3 add --project ...`.
- No editar `data.db` a mano: los agentes usan el servidor MCP de `t3` según
  `ai/skills/t3-manager/SKILL.md`.
- El indicador `t3` de Waybar muestra el timer activo y alerta vencimientos.

---

## 12. Máquinas virtuales (Quickemu)

Opcional, sin `libvirtd` ni autostart: cada VM es un proceso QEMU que termina al
apagarla.

```bash
make virt                              # instala Quickemu + QEMU/KVM
quickget windows 10                    # o ubuntu 24.04, zorin 17, fedora <release>
quickemu --vm ~/VMs/windows-10.conf
quickemu --vm ~/VMs/windows-10.conf --snapshot create base
```

Las imágenes viven en `~/VMs` (override con `VMS_DIR`). Conviene una VM liviana a
la vez y verificar la RAM libre antes de levantarla.

---

## 13. Mantenimiento y actualización

| Comando | Cuándo usarlo |
| :--- | :--- |
| `devctl status` | Resumen rápido del estado local |
| `devctl doctor` | Diagnóstico integral (scripts, enlaces, drivers, Podman, IA, Hyprland) |
| `devctl update` | APT `--only-upgrade` + herramientas user-space + Flatpak |
| `devctl refresh` | Re-enlazar configs/scripts y recargar Hyprland + stack UI |
| `devctl sync` | `git pull --ff-only` en `~/.dotfiles` + `devctl refresh` |
| `devctl clean [--deep]` | Limpieza estándar o profunda de APT, huérfanos, logs y cachés |
| `devctl memory` | Estado de zRAM, swap y sysctls (sin root) |

Notas:

- Los wrappers `make verify`, `make update`, `make refresh`, `make clean` y
  `make clean-deep` son equivalentes.
- En Debian Testing, `devctl update` usa `--only-upgrade` y avisa si quedan
  paquetes retenidos para un `sudo apt full-upgrade` manual revisado con
  `apt-listbugs`.
- `devctl sync` requiere un árbol Git limpio; haz commit o stash antes.
- **Timeshift** es opcional y no crea snapshots automáticos al instalar:
  `make timeshift`.
- Después de modificar archivos del repo, aplica con `devctl refresh`; no edites
  `~/.config` a mano.

---

## 14. Personalización por estación

Estos archivos son locales y no se versionan:

| Archivo | Qué controla | Cómo se aplica |
| :--- | :--- | :--- |
| `~/.config/git/local.gitconfig` | Identidad Git, firma | Inmediato |
| `~/.config/hypr/conf/local.lua` | Monitores, escala de salida, binds y ajustes por equipo | `devctl refresh` o `hyprctl reload` |
| `~/.config/hypr/widgets.json` | Widgets GTK/Waybar (posición, monitor, Bento, opacidad, alertas) | `widgets-toggle.sh` o editor Bento |
| `~/.config/waybar/local.jsonc` | Módulos o formato de Waybar | `devctl refresh` |
| `~/.config/hypr/wallpapers/` | Wallpapers propios (opcional por tema) | `Super+W` / daemon de rotación |

Overrides locales de Hyprland (`~/.config/hypr/conf/local.lua`):

```bash
$EDITOR ~/.config/hypr/conf/local.lua
devctl refresh
```

`local.lua` se crea vacío en la primera aplicación de Hyprland y es el único
punto de personalización por estación: monitores, escala de salida, sensibilidad
y binds propios. Los secretos (`auth.json`, tokens, `.env*`) nunca van al repo.

---

## 15. Problemas frecuentes

### No aparecen los widgets de escritorio

1. `devctl doctor` debe reportar `gir1.2-gtk4layershell-1.0 presente`.
2. Si falta, instala el paquete y reinicia el escritorio:

   ```bash
   sudo apt-get install -y gir1.2-gtk4layershell-1.0
   devctl refresh
   hyprctl layers | grep -i hypr-desktop-widgets
   ```

3. Verifica `showDesktopWidgets: true` y que el monitor configurado exista.
4. Recuerda que viven en la capa inferior: una ventana maximizada los cubre.

### No aparece Waybar o SwayNC

```bash
devctl refresh
devctl doctor
pgrep -x waybar; pgrep -x swaync
```

`devctl status` muestra si Waybar y SwayNC están activos.

### Sin audio o salida “Dummy”

```bash
wpctl status
~/.config/hypr/scripts/audio-init.sh
```

Si persiste, cierra sesión y vuelve a entrar (WirePlumber se reinicia al iniciar
la barra).

### Escala o monitores incorrectos

```bash
hyprctl monitors
devctl refresh
```

Ajusta `~/.config/hypr/conf/local.lua` (reglas `hl.monitor(...)`) y recargá con
`devctl refresh` o `hyprctl reload`.

### La IA no responde o pide autenticación

```bash
ai service status
opencode auth login    # o /connect dentro de OpenCode
```

Revisa el modelo configurado en `~/.config/opencode/opencode.json` y prueba
`ai ask-tui` o una acción con `AI_MODEL=<provider/modelo> ai explain`.

### Compartir pantalla no funciona

El portal de Hyprland ya queda configurado por el repo. Si una app no ve las
pantallas, verifica `xdg-desktop-portal` y reinicia la sesión; `devctl doctor`
comprueba el portal.

### Volver a GNOME

Elige **GNOME** en GDM. Si además querés quitar los symlinks del escritorio
Hyprland, usa el bloque de rollback del
[README](../../README.md#rollback-a-gnome).

### `devctl sync` falla

El árbol Git tiene cambios locales. Haz commit o guarda temporalmente:

```bash
git -C ~/.dotfiles status
git -C ~/.dotfiles stash
devctl sync
git -C ~/.dotfiles stash pop
```

---

## 16. Referencia rápida de atajos

| Atajo | Acción |
| :--- | :--- |
| `Super`, `Super+D`, `Super+Space` | Lanzador / Centro Unificado |
| `Super+I` | Dashboard / Centro de indicadores |
| `Super+A` | Overview de ventanas y workspaces |
| `Super+F1` | Cheatsheet de atajos |
| `Super+Return` / `Super+Shift+Return` | Kitty / Kitty con sesión `tmux` |
| `Super+B` / `Super+Shift+B` | Navegador predeterminado |
| `Super+Y` | Yazi (gestor de archivos principal) |
| `Super+E` / `Super+Shift+F` | Nautilus (respaldo gráfico) |
| `Super+C` | Editor (Zed, con fallback a VS Code/Nvim) |
| `Super+Alt+C` | Notas rápidas (editor flotante `micro`) |
| `Super+Shift+C` | Calculadora |
| `Super+Q` / `Super+Ctrl+Q` | Cerrar / matar ventana |
| `Super+F` / `Super+M` / `Super+S` | Pantalla completa / maximizar / flotante centrado |
| `Super+Shift+Space` | Alternar flotante centrado |
| `Super+G` / `Super+Alt+Tab` | Agrupar / siguiente grupo de ventanas |
| `Super+Shift+S` / `Super+Ctrl+S` | Scratchpad / enviar al scratchpad |
| `Super+V` / `Super+Shift+V` | Historial del portapapeles |
| `Super+N` / `Super+Shift+N` | Notificaciones / No Molestar |
| `Super+Shift+T` / `Super+Alt+T` | Menú de apariencia |
| `Super+Ctrl+N` / `Super+W` | Luz nocturna / siguiente wallpaper |
| `Super+Shift+A` / `Super+Shift+I` / `Super+Ctrl+I` | Dev & IA / TUI de IA / explicar |
| `Super+T` / `Super+Ctrl+T` / `Super+Alt+N` | `t3`: menú rápido / abrir TUI / nota rápida en `INBOX` |
| `Print` / `Ctrl+Print` / `Shift+Print` | Captura con Swappy / al portapapeles / completa |
| `Super+Shift+R` / `Super+Shift+P` / `Super+Ctrl+O` | Grabar / color HEX / OCR |
| `Super+Ctrl+F` | Buscar archivos |
| `Super+L` / `Super+X` | Bloquear / menú de energía |
| `Super+Escape` / `Super+Shift+Q` | Recargar Hyprland / cerrar sesión |
| `Super+1..0` / `Super+Shift+1..0` | Cambiar workspace / mover ventana |
| `Super+Tab` / `Super+Shift+Tab` | Siguiente / anterior workspace (todos los monitores) |
| `Super+Page_Down` / `Super+Page_Up` | Ciclar workspaces (con `Shift`, mover ventana) |
| `Super+flechas` / `Super+Shift+flechas` / `Super+Ctrl+flechas` | Enfocar / mover / redimensionar |
| `Super+h/j/k` | Enfocar izquierda/abajo/arriba (`Super+L` bloquea) |
| `Super+Ctrl+Tab` | Alternar con la última ventana |
| `Alt+Tab` / `Alt+Shift+Tab` | Ciclar ventanas |
| `Super+click izquierdo` / `Super+click derecho` | Mover / redimensionar con mouse |
| `Super` + 3 dedos (touchpad) | Horizontal: workspaces · Arriba: Centro Unificado · Abajo: selector de ventanas |
| Teclas multimedia | Volumen, mute, mic mute, brillo, play/pausa, siguiente/anterior |

---

## 17. Rutas útiles

| Ruta | Contenido |
| :--- | :--- |
| `~/.dotfiles` | Repositorio (fuente de verdad) |
| `~/.dotfiles/docs/manuales/` | Guías de ayuda (se listan en la pestaña **Ayuda** del lanzador) |
| `~/.config/hypr/scripts/` | Scripts del escritorio (`widgets-toggle.sh`, `theme-switch.sh`, `ai.sh`, …) |
| `~/.config/hypr/conf/` | Configuración Lua de Hyprland y `local.lua` |
| `~/.config/hypr/themes/active` | Symlink al tema activo |
| `~/.config/hypr/widgets.json` | Configuración local de widgets GTK/Waybar |
| `~/.config/opencode/` | Configuración y credenciales de OpenCode (fuera de Git) |
| `~/Proyectos` | Directorio de proyectos (`pdir`) |
| `~/Aplicaciones` | AppImages y binarios portables (`adir`) |
| `~/Imágenes/Screenshots` | Capturas de pantalla |
| `~/Vídeos/Grabaciones` | Grabaciones de pantalla |
| `~/VMs` | Máquinas virtuales de Quickemu |
| `$XDG_RUNTIME_DIR/hypr/<instancia>/hyprland.log` | Log de la sesión de Hyprland |
| `$XDG_RUNTIME_DIR/hypr/hypr-nightlight.state` | Estado de la luz nocturna |
| `$XDG_RUNTIME_DIR/hypr-recording.state` | Grabación en curso |

> Para diagnóstico: `devctl doctor`, `hyprctl configerrors` y
> `journalctl --user -b`. Si algo del escritorio no responde, `devctl refresh`
> resuelve la mayoría de los casos sin reiniciar la sesión.
