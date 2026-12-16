# Plan: mejorar Yazi como reemplazo completo de Nautilus

> Nota: mientras el agente esté en modo plan, este archivo se guarda solo en
> `/home/fdomerlo/.opencode/plan/`. Para llevarlo al repositorio como
> `PLAN-yazi.md` hay que cambiar a un agente de implementación y aplicar los
> cambios.

## Objetivo

Convertir la configuración de Yazi de `~/.dotfiles/shell/yazi/` en un gestor de
archivos más productivo, versátil y completo como reemplazo de Nautilus sobre
Hyprland/Wayland, manteniendo la idempotencia del repositorio y sin daemons
nuevos.

## Estado actual

- Yazi `26.9.1` instalado en `~/.local/bin/yazi` con `ya`.
- Configuración versionada en `shell/yazi/`:
  - `yazi.toml`, `keymap.toml`, `init.lua`, `package.toml`, `theme*.toml`,
    `flavors/`, `yazi-actions.sh`, `yazi-drag.py`, `yazi.desktop`.
- Plugins instalados: `mount`, `chmod`, `smart-paste`.
- Acciones existentes: doble clic, drag&drop GTK4, copiar URI, comprimir,
  extraer, propiedades, abrir terminal, wallpaper, montar/chmod, ir a
  papelera/montajes/GVFS/Descargas, vaciar papelera.
- Previews disponibles: PDF (`pdftoppm`), video (`ffmpeg`/`ffprobe`), archivos
  comprimidos (`7z`), imágenes nativas, fuentes.
- Faltan dependencias para SVG (`resvg`) y formatos AVIF/HEIC/JXL (`magick` de
  `imagemagick`). `ffmpegthumbnailer` y `librsvg2-bin` no los usa esta versión
  de Yazi.
- `g t` hace `cd ~/.local/share/Trash/files`, saltándose el plugin integrado
  `trash` de Yazi (restaurar, ruta original, vaciar con confirmación).
- `Super+E` abre Nautilus, aunque los menús ya anuncian Yazi como gestor.
- `yazi.desktop` usa `%u` (URI) y solo declara `inode/directory`.
- `make shell` enlaza configs de Yazi pero no sincroniza plugins.
- El `Makefile` no enlaza `flavors/init-hud-light.yazi`.
- `hyprland.sh` / `hyprland-refresh.sh` solo enlazan parte de `shell/yazi/`.
- No hay integración Git (`git`, `vcs-files`, `diff`), ni `toggle-pane`,
  `smart-filter`, `full-border`, `mime-ext`.

---

## Fase 0 — Base y previews completos

### 0.1 Paquetes APT

- [ ] `packages/apt-base.txt`
  - Agregar `poppler-utils` para `pdftoppm` (preview de PDF).
- [ ] `packages/apt-hyprland.txt`
  - Agregar `resvg` (preview SVG).
  - Verificar que `imagemagick` quede instalado (`magick` para AVIF/HEIC/JXL).
- [ ] Opcional en `packages/apt-optional.txt`
  - `mediainfo`, `libimage-exiftool-perl` (propiedades enriquecidas).
  - `glow` (preview Markdown con `piper`).
  - `duf` (uso de disco).
- [ ] No agregar `ffmpegthumbnailer` ni `librsvg2-bin`: no son las dependencias
  de Yazi 26.9.1.

### 0.2 Validación y binarios requeridos

- [ ] `scripts/hyprland-packages.sh`
  - Evaluar sumar `resvg` y `magick` a `HYPR_REQUIRED_BINS`.
- [ ] `scripts/verify.sh`
  - Advertir si faltan `resvg`, `magick`, `pdftoppm` o `ffmpeg`.
  - Mantener el chequeo actual de plugins en
    `~/.config/yazi/plugins/`.

### 0.3 Enlaces idempotentes

- [ ] `Makefile`
  - Enlazar también `shell/yazi/flavors/init-hud-light.yazi`.
  - Agregar sincronización de plugins al final de `make shell`:
    `source scripts/lib/yazi.sh && yazi_sync_plugins`.
- [ ] `scripts/hyprland.sh` y `scripts/hyprland-refresh.sh`
  - Centralizar el enlace de todos los archivos de `shell/yazi/`
    (`yazi.toml`, `keymap.toml`, `init.lua`, `theme.toml`, `package.toml`,
    `yazi-actions.sh`, `yazi-drag.py`, `yazi.desktop` y `flavors/`), para que
    `devctl refresh` no dependa de `make shell`.

---

## Fase 1 — Plugins oficiales y productividad

### 1.1 Plugins (`shell/yazi/package.toml`)

Agregar con `ya pkg add` para fijar `rev`/`hash` en `package.toml`:

- [ ] `yazi-rs/plugins:full-border`
- [ ] `yazi-rs/plugins:smart-filter`
- [ ] `yazi-rs/plugins:toggle-pane`
- [ ] `yazi-rs/plugins:git`
- [ ] `yazi-rs/plugins:diff`
- [ ] `yazi-rs/plugins:vcs-files`
- [ ] `yazi-rs/plugins:mime-ext`
- [ ] Opcionales: `smart-enter`, `jump-to-char`, `piper`, `zoom`.

Evitar por ahora `compress` y `rclone`: sus README piden Yazi nightly y la
estación usa 26.9.1 estable. El script propio de compresión cubre lo necesario.

Verificar después de `ya pkg add` que `~/.config/yazi/package.toml` siga siendo
symlink al repo y no un archivo regular.

### 1.2 `shell/yazi/init.lua`

- [ ] Mantener el doble clic actual (`Entity:click`).
- [ ] Agregar helper con `pcall(require, ...)` para no romper el arranque si
  falta un plugin:
  - `full-border` → `setup { set = "rounded" }`
  - `git` → `setup { order = 1500 }`
  - `mime-ext` → `setup()`
  - `smart-enter` opcional → `setup { open_multi = false }`
- [ ] Opcional: `term-cwd` → `setup()`.

### 1.3 `shell/yazi/yazi.toml`

- [ ] Agregar fetchers de Git:
  ```toml
  [[plugin.prepend_fetchers]]
  url   = "*"
  run   = "git"
  group = "git"

  [[plugin.prepend_fetchers]]
  url   = "*/"
  run   = "git"
  group = "git"
  ```
- [ ] Agregar explícitos:
  ```toml
  sort_translit = false
  sort_fallback = "alphabetical"
  ```
- [ ] Opcional: traducir `[input]`, `[confirm]` y `[pick]` al español.
- [ ] Corregir el comentario de `ratio`: menciona `[1,4,5]` pero la config usa
  `[2,3,5]`.

### 1.4 `shell/yazi/keymap.toml`

- [ ] Corregir `g t` → `plugin trash` (papelera real con restaurar/ruta
  original).
- [ ] `g T` → mantener script actual o usar `shell -- ya pub trash-empty`
  (confirmación integrada).
- [ ] Agregar:
  - `T` → `plugin toggle-pane min-preview` (o `max-preview`).
  - `F` → `plugin smart-filter`.
  - `g s` → `plugin vcs-files`.
  - `<Delete>` → `remove`.
  - `<S-Delete>` → `remove --permanently`.
  - `<BackSpace>` → `leave`.
  - `<A-d>` → `plugin diff`.
  - `'` → `plugin jump-to-char` (opcional).
  - `<C-o>` → `plugin visual-pivot` (opcional).
  - `l` → `plugin smart-enter` (opcional; abre archivo si no es carpeta).
- [ ] Cuidar la regla del repo: no crear chords que empiecen con teclas que ya
  tienen acción directa (`d`, `f`, etc.).

### 1.5 `shell/yazi/yazi-actions.sh`

- [ ] `checksum` (`c h`): `sha256sum` de la selección, resultado a `wl-copy` +
  notificación.
- [ ] `bookmarks` (`g b` / `g B`): lista `~/.config/yazi/bookmarks` con fuzzel,
  agregar directorio actual.
- [ ] `recent` (`g r`): leer `~/.local/share/recently-used.xbel` y saltar con
  fuzzel.
- [ ] `compress`: soportar también `.tar.xz`, `.tar.zst` y `.tar.bz2`.
- [ ] `props`: enriquecer con `mediainfo` / `exiftool` si están instalados.
- [ ] `goto`: fallback a `$HOME/.local/bin/ya` si `ya` no está en `PATH`.
- [ ] Opcional: `disk-usage` (`g u`) con `duf` o `du`.

---

## Fase 2 — Integración con el escritorio (reemplazo real)

### 2.1 Desktop entry

- [ ] `shell/yazi/yazi.desktop`
  - `Exec=kitty --class=yazi --title=Yazi -e yazi %f` (no `%u`).
  - `MimeType=inode/directory;x-directory/normal;`
  - `TryExec=kitty`
  - `StartupNotify=true`

### 2.2 MIME por defecto y portal

- [ ] `scripts/yazi-portal.sh`
  - `xdg-mime default yazi.desktop inode/directory x-directory/normal`.
  - Mantener `make yazi-portal` como opcional para diálogos Abrir/Guardar.
- [ ] Opcional: nuevo target `make yazi-default` que solo enlace el `.desktop`
  y fije el MIME por defecto, sin compilar el portal.

### 2.3 Atajos Hyprland

- [ ] `hypr/conf/keybinds.lua`
  - `Super+E` → Yazi como gestor principal.
  - `Super+Shift+F` → Nautilus como respaldo.
  - `Super+Y` → Yazi (se conserva).
  - `Super+Shift+E` sigue siendo salir.

### 2.4 Menús y documentación

- [ ] `hypr/scripts/rofi-actions.sh`: fila de Yazi con `Super+E`.
- [ ] `scripts/hyprland.sh`: ayuda `Super+E / Super+Y yazi`.
- [ ] `README.md`: tabla de atajos y descripción de Yazi.
- [ ] `docs/manual-usuario.md`: líneas de `Super+E`, `Super+Shift+F`,
  `Super+Y`.
- [ ] `AGENTS.md`: actualizar solo si se agregan targets o cambian flujos.

---

## Fase 3 — Extras opcionales

- [ ] `piper` + `glow`/`batcat` para preview de Markdown/CSV.
- [ ] `zoom` con ImageMagick para ampliar imágenes.
- [ ] `lsar` con `unar` solo si aparecen problemas con archivos CJK.
- [ ] `rclone` para nube/WebDAV/S3 (requiere nightly; documentar como opcional).
- [ ] Acción externa con `lazygit`.
- [ ] `term-cwd` para informar el directorio actual al terminal.
- [ ] Colores `[git]` en cada flavor de `shell/yazi/flavors/*/flavor.toml`.
- [ ] `devctl yazi` o chequeo en `devctl doctor` para plugins, previews y MIME
  por defecto.

---

## Cosas que evitar

- No reemplazar `yazi-actions.sh` por completo: las acciones actuales funcionan
  y son idempotentes.
- No agregar `ffmpegthumbnailer` ni `librsvg2-bin`: no son las dependencias de
  Yazi 26.9.1.
- No instalar `compress`/`rclone` mientras se use versión estable.
- No quitar `nautilus` del sistema; dejarlo como fallback en `Super+Shift+F`.
- No cambiar `linemode = "size"` por defecto sin medir: en directorios enormes
  puede ser más lento; ya existe `m n`/`m s` para alternar.

---

## Verificación

1. Aplicar cambios y ejecutar:
   - `ya pkg install`
   - `make shell` o `make refresh`
2. Ejecutar `make verify` (sintaxis, ShellCheck, plugins, binarios requeridos).
3. Checklist manual:
   - Previews: PDF, imagen, video, SVG, AVIF/HEIC, archivo comprimido, fuente.
   - Papelera: `g t`, restaurar, vaciar.
   - `F2`–`F8`, doble clic, `F4` abrir con, `M` montar, `c m` chmod.
   - Drag&drop, `Ctrl+Y` copiar URI, `Ctrl+E` comprimir, `E` extraer,
     `Alt+Enter` propiedades.
   - `s`/`S` búsqueda, `f` filtro, `z` fzf, `Z` zoxide, pestañas, tareas (`w`).
   - Git: estado en linemode, `g s`, diff, `g b` bookmarks, `g r` recientes.
   - `Super+E` abre Yazi; `Super+Shift+F` abre Nautilus; portal Abrir/Guardar
     con `make yazi-portal`.

## Orden recomendado

1. **Fase 0 + Fase 1**: impacto alto, bajo riesgo.
2. **Fase 2**: consolidar Yazi como gestor predeterminado.
3. **Fase 3**: extras según necesidad.
