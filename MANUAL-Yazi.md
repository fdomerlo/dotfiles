# Manual de uso de Yazi (`~/.dotfiles`)

Guía práctica de **Yazi** configurado como gestor de archivos principal sobre
**Hyprland/Wayland** en esta estación Debian Testing, con soporte completo de
previews, integración Git, papelera real, acciones tipo Nautilus y temas
sincronizados (`init-hud` / `init-hud-light`).

---

## 1. Integración con el escritorio

| Acción / Atajo global | Qué hace |
| :--- | :--- |
| `Super+Y` | Abre **Yazi** en Kitty (`--class=yazi --title=Yazi`) |
| `Super+E` / `Super+Shift+F` | Abre **Nautilus** como respaldo gráfico |
| App por defecto de carpetas | `yazi.desktop` (`inode/directory;x-directory/normal;`, `%f`) |
| Diálogo Abrir/Guardar *(opcional)* | `make yazi-portal` activa `xdg-desktop-portal-termfilechooser` |
| Tema visual | Sincronizado automáticamente por `theme-switch.sh` (`init-hud` / `init-hud-light`) |

La configuración vive versionada en `shell/yazi/` y se enlaza de forma
idempotente en `~/.config/yazi/` mediante `make shell`, `make hyprland` o
`devctl refresh` (`scripts/lib/yazi.sh`).

---

## 2. Interfaz y navegación diaria

- **Tres paneles:** padre / actual / preview con proporción `[2, 3, 5]`.
- **Ordenamiento:** alfabético insensible a mayúsculas, carpetas primero,
  `sort_translit = false`, `sort_fallback = "alphabetical"`.
- **Columna de info:** `linemode = "size"` por defecto (`m m` cambia a fecha,
  `m n` limpia, `m s` vuelve a tamaño).
- **Mouse tipo GUI:**
  - Click simple: selecciona.
  - **Doble click izquierdo** (`shell/yazi/init.lua`): entra en carpetas o abre
    archivos (solo en el panel actual).
  - Rueda: desplaza la lista.
- **Bordes y estado Git:** `full-border` redondeado y signos Git en el panel
  actual con colores propios de cada flavor (`[git]` en `init-hud*`).

---

## 3. Atajos personalizados (configurados en `shell/yazi/keymap.toml`)

> Todos los atajos personalizados llevan `desc` en castellano, por lo que se
> listan con su descripción en la ayuda integrada (`~` / `F1`). Los atajos
> nativos que no se pisan conservan la descripción original en inglés (Yazi no
> ofrece traducción de keymaps); `l`, `z` y `Z` se reasignan con descripción en
> castellano.

### Estilo gestor gráfico (GUI)

| Atajo | Acción |
| :--- | :--- |
| `<F2>` | Renombrar (cursor antes de la extensión) |
| `<F3>` | Abrir / previsualizar el elemento bajo el cursor |
| `<F4>` | Abrir con… (selector interactivo de openers) |
| `<F5>` | Copiar (`yank`) |
| `<F6>` | Cortar (`yank --cut`) |
| `<F7>` | Nueva carpeta |
| `<F8>` | Mover a la papelera |
| `<Delete>` | Mover a la papelera |
| `<S-Delete>` | Eliminar permanentemente |
| `<Backspace>` | Subir a la carpeta padre |
| `p` | Pegar inteligente (`smart-paste`: entra si el cursor está en una carpeta) |
| `<C-t>` | Nueva pestaña en la carpeta actual |
| `<C-w>` | Cerrar pestaña |
| `<C-n>` | Nuevo archivo |
| `<C-h>` | Mostrar / ocultar archivos ocultos |
| `<C-l>` | Ir a una ruta (interactivo) |
| `<A-Left>` / `<A-Right>` | Atrás / Adelante en el historial |
| `<A-Up>` | Subir a la carpeta padre |
| `l` | Entrar en carpeta o abrir archivo (`smart-enter`; `l` reasignada) |

### Búsqueda y filtros

| Atajo | Acción |
| :--- | :--- |
| `z` / `<C-p>` | Buscar y saltar con `fzf` (plugin integrado) |
| `Z` / `<C-g>` | Saltar a carpeta frecuente con `zoxide` (plugin integrado) |
| `<C-f>` | Buscar dentro de PDFs y documentos (`rga` / `ripgrep-all`) |
| `F` | Filtro inteligente (`smart-filter`: auto-entra si queda una carpeta única) |

### Preview y vista

| Atajo | Acción |
| :--- | :--- |
| `T` | Mostrar / ocultar el panel de preview (`toggle-pane min-preview`) |
| `+` | Ampliar imagen en el preview (`zoom 1`, requiere ImageMagick) |
| `-` | Reducir imagen en el preview (`zoom -1`, requiere ImageMagick) |

### Git y herramientas de desarrollo

| Atajo | Acción |
| :--- | :--- |
| `g s` | Listar archivos modificados/untracked del repo Git (`vcs-files`) |
| `<A-d>` | Diff (`-Naur`) entre el archivo seleccionado y el hovered (copiado al portapapeles) |
| `g l` | Abrir `lazygit` en la carpeta actual |

### Acciones avanzadas tipo Nautilus (`yazi-actions.sh` y plugins)

| Atajo | Acción |
| :--- | :--- |
| `M` | Montar / desmontar discos, USB e ISOs (`plugin mount`) |
| `c m` | Cambiar permisos (`plugin chmod`) |
| `c h` | Calcular `SHA256` de la selección, copiar al portapapeles y notificar |
| `<C-d>` | Arrastrar archivos con ventana Drag & Drop GTK4 (`yazi-drag.py`) |
| `<C-y>` | Copiar como `text/uri-list` para pegar con `Ctrl+V` en otras apps |
| `<C-e>` | Comprimir selección (`.zip`, `.tar.gz`, `.tar.xz`, `.tar.zst`, `.tar.bz2`, `.7z`) |
| `E` | Extraer archivo comprimido en carpeta propia |
| `<A-Return>` | Propiedades (MIME, tamaño, permisos, dueño, fecha; suma `mediainfo`/`exiftool` si están) |
| `<A-t>` | Abrir nueva terminal Kitty en la carpeta actual |
| `<A-w>` | Establecer imagen como fondo de pantalla |

### Navegación rápida y papelera (prefijo `g`)

| Atajo | Acción |
| :--- | :--- |
| `g t` | Abrir la **Papelera integrada** de Yazi (permite restaurar y ver ruta original) |
| `g T` | Vaciar papelera (con confirmación vía Fuzzel) |
| `g b` | Ir a un marcador guardado (`~/.config/yazi/bookmarks`) |
| `g B` | Guardar la carpeta actual como marcador |
| `g r` | Ir a archivos/carpetas recientes (`~/.local/share/recently-used.xbel`) |
| `g m` | Ir a unidades y USB montados |
| `g v` | Ir a recursos de red / MTP (GVFS) |
| `g D` | Ir a Descargas |

> **Regla de keymaps del repo:** no crear atajos compuestos que empiecen con
> teclas individuales ya ocupadas (`d`, `f`, etc.), ni pisar `g g` (ir arriba).
> Los atajos compuestos van con `g` o `c`.

---

## 4. Atajos nativos de Yazi (se conservan intactos)

| Atajo | Acción |
| :--- | :--- |
| `h` / `j` / `k` / flechas | Salir / bajar / subir / entrar (`→` = `enter`; `l` usa `smart-enter`) |
| `g g` / `G` | Ir al primero / último elemento |
| `<Space>` / `v` / `V` | Marcar elemento / modo visual / invertir o limpiar selección |
| `o` / `O` / `<Enter>` | Abrir / abrir interactivo |
| `s` / `S` | Buscar por nombre (`fd`) / por contenido (`rg`) |
| `f` | Filtrar la vista actual |
| `d` / `D` | Mover a papelera / borrar permanentemente |
| `r` / `a` | Renombrar / crear archivo o carpeta (terminando en `/`) |
| `y` / `x` / `P` | Copiar / cortar / pegar nativo |
| `c c` / `c d` / `c f` / `c n` | Copiar ruta / carpeta / nombre / nombre sin extensión |
| `m s` / `m m` / `m n` | Linemode: tamaño / fecha / ninguno |
| `, a` / `, s` / `, m` / `, e` | Ordenar alfabético / tamaño / fecha / extensión |
| `1`–`9` / `[` / `]` | Cambiar de pestaña / pestaña anterior o siguiente |
| `w` | Ver tareas en curso (copias, borrados, descargas) |
| `.` | Alternar archivos ocultos |
| `~` / `F1` | Ayuda integrada / lista de atajos activos |
| `q` / `Q` | Salir (conservando o no el `cwd` del shell wrapper) |

---

## 5. Openers y `F4` (Abrir con…)

Definidos en `shell/yazi/yazi.toml`:

- **Carpetas (`folder/*`):** abre por defecto en **Zed** (primer opener de `edit`).
  Con **`F4`** también ofrece **Neovim**, **VS Code**, **nano**,
  **Dev (tmux: nvim + agy)** (`open-dev`), **Kitty (terminal)** (opener `dir`)
  y `xdg-open`.
- **PDF (`application/pdf`):** **Zathura** o app del sistema.
- **Imágenes (`image/*`):** **imv (Wayland)**, anotar con **Swappy** o app del sistema.
- **Otros:** `xdg-open` y revelar carpeta contenedora.

---

## 6. Previews y herramientas

### Previews y utilidades complementarias

| Tipo | Herramienta | Origen APT |
| :--- | :--- | :--- |
| PDF | `pdftoppm` (`poppler-utils`) | `packages/apt-base.txt` |
| SVG | `resvg` | `packages/apt-hyprland.txt` |
| AVIF / HEIC / JXL y `zoom` | `magick` (`imagemagick`) | `packages/apt-hyprland.txt` |
| Video / audio | `ffmpeg` / `ffprobe` | `packages/apt-base.txt` |
| Comprimidos | `7z` (`7zip`) | `packages/apt-base.txt` |
| Markdown (`*.md`) | `piper` + `glow` *(fallback: `batcat` / `bat` / `head`)* | `packages/apt-base.txt` |
| CSV (`*.csv`) | `piper` + `batcat` *(fallback: `bat` / `head`)* | `packages/apt-base.txt` |
| Metadatos / `Alt+Enter` | `mediainfo`, `exiftool` (`libimage-exiftool-perl`) | `packages/apt-base.txt` |
| Uso de disco / Git TUI | `duf`, `lazygit` (`g l`) | `packages/apt-base.txt` |

Todos estos paquetes se instalan automáticamente durante el aprovisionamiento
(`make host` / `make hyprland`).

---

## 7. Plugins instalados (`shell/yazi/package.toml`)

Todos provienen de `yazi-rs/plugins` y se fijan por `rev`/`hash`:

- `mount`, `chmod`, `smart-paste`
- `full-border`, `smart-filter`, `toggle-pane`
- `git`, `diff`, `vcs-files`, `mime-ext`
- `piper`, `zoom`, `smart-enter`

Además, Yazi 26.9.1 incluye **plugins integrados** (preset, no van en
`package.toml` ni necesitan `ya pkg`): `fzf`, `zoxide`, `trash` y los que usa
internamente (previewers, `dds`, `clipboard`, etc.). Por eso `z`/`<C-p>`
(`fzf`), `Z`/`<C-g>` (`zoxide`) y `g t` (papelera) funcionan sin instalación
extra; solo requieren los binarios `fzf` y `zoxide` en `PATH` (ambos presentes).

No se instalan `compress` ni `rclone` porque requieren Yazi nightly y esta
estación usa la rama estable (`26.9.1`). En `shell/yazi/init.lua`, `full-border`,
`git` y `mime-ext` se cargan mediante `pcall(require, ...)` para no bloquear el
arranque si faltara algún plugin.

---

## 8. Flujos de trabajo rápidos

### Revisar cambios de un repositorio Git
1. Abrí el repo (`Super+Y` o `z`/`<C-g>`): el estado aparece en cada fila.
2. Pulsá `g s` para listar solo archivos modificados / untracked.
3. Para comparar dos archivos: marcá uno con `<Space>`, posicionate en el otro
   y pulsá `<A-d>` (el diff `-Naur` queda en el portapapeles).
4. Para gestionar commits/branches: `g l` (si `lazygit` está instalado).

### Compartir o empaquetar archivos
- Pegar en otra app (navegador, Slack, correo): `<C-y>` y luego `Ctrl+V`.
- Arrastrar a una ventana gráfica: `<C-d>` y arrastrar desde la mini ventana GTK4.
- Comprimir varios archivos: marcalos con `<Space>`, pulsá `<C-e>`, elegí formato
  y nombre.
- Verificar integridad: `c h` copia el SHA256 y lo muestra en una notificación.

### Recuperar algo de la papelera
1. Pulsá `g t` para abrir la papelera integrada de Yazi.
2. Usá las opciones nativas de restaurar/eliminar.
3. Para vaciarla completa con confirmación: `g T`.

### Saltos rápidos a carpetas habituales
- Carpeta nueva que visitás seguido: `g B` para guardarla, `g b` para saltar.
- Algo que acabás de abrir en otra app: `g r` lee `recently-used.xbel`.
- Buscar por contenido en documentos/PDFs: `<C-f>` (`rga`).

---

## 9. Mantenimiento y diagnóstico

```bash
devctl yazi         # Versión, plugins, previews, opcionales, MIME, portal y flavors rotos
devctl doctor       # Diagnóstico integral (incluye plugins, previews y MIME de carpetas)
devctl refresh      # Re-enlaza configs de Yazi/Hyprland y sincroniza plugins
ya pkg install      # Restaura plugins a las revisiones fijadas en package.toml
```

Si necesitás diálogos nativos Abrir/Guardar usando Yazi en lugar del selector
GTK:

```bash
make yazi-portal
```

---

## 10. Archivos clave del repositorio

| Archivo | Función |
| :--- | :--- |
| `shell/yazi/yazi.toml` | Configuración general, openers, reglas MIME, fetchers Git y previewers `piper` |
| `shell/yazi/keymap.toml` | Atajos personalizados sobre los defaults de Yazi |
| `shell/yazi/init.lua` | Doble click y carga defensiva (`pcall`) de plugins |
| `shell/yazi/package.toml` | Plugins fijados con `rev`/`hash` |
| `shell/yazi/yazi-actions.sh` | Acciones tipo Nautilus (URI, drag, compress, extract, props, checksum, bookmarks, recent, trash, goto) |
| `shell/yazi/yazi-drag.py` | Mini ventana Drag & Drop GTK4 |
| `shell/yazi/yazi.desktop` | Entrada de escritorio y MIME `inode/directory` |
| `shell/yazi/flavors/init-hud*.yazi/flavor.toml` | Paletas oscuro/claro incluyendo `[git]` |
| `scripts/lib/yazi.sh` | Enlaces idempotentes (`yazi_link_configs`) y sync de plugins (`yazi_sync_plugins`) |
