![status](https://img.shields.io/badge/status-active-success)
![platform](https://img.shields.io/badge/platform-Debian%20Testing%20(rolling)-red)
![shell](https://img.shields.io/badge/shell-zsh-green)
![podman](https://img.shields.io/badge/podman-rootless-purple)
![apps](https://img.shields.io/badge/apps-Flatpak%20%7C%20AppImage-blue)

# Debian Workstation — Hyprland & Dev Environment

Aprovisionamiento idempotente para estaciones de trabajo de desarrollo, DevOps e IA sobre **Debian Testing (rolling)**. Incluye **Hyprland 0.57+ (Lua) como escritorio principal** (con **GNOME estándar** como fallback limpio en GDM), **Rofi 2.0** nativo en Wayland, contenedores **Podman Rootless**, shell productiva y runtimes aislados en user-space.

> El perfil de servidor ([`preseed-server.cfg`](preseed-server.cfg)) permanece independiente y fijado a **Debian Stable**.

📖 **Ayuda:** [`docs/manuales/`](docs/manuales/) — [usuario](docs/manuales/usuario.md), [Neovim](docs/manuales/neovim.md), [Yazi](docs/manuales/yazi.md) y [TShark](docs/manuales/tshark.md). También disponibles desde la pestaña **Ayuda** del Centro Unificado.

![Tiling en Hyprland con Zed, btop y Bruno](assets/hyprland-tiling.png)

*Captura de referencia en Hyprland con Waybar, Zed, `btop` y Bruno en tiling.*

---

## ⚡ Quick Start

### 1. Instalar sobre un netinstall mínimo de Debian Testing (flujo recomendado, sin `preseed.cfg`)

**Cómo instalar Debian Testing idealmente con la ISO oficial [`debian-testing-amd64-netinst.iso`](https://cdimage.debian.org/cdimage/weekly-builds/amd64/iso-cd/debian-testing-amd64-netinst.iso):**
- **Particionado:** GPT + EFI (`1 GiB`, `fat32`) + `/` (`ext4`). **Opcional:** sin partición swap en disco (el repo crea `zRAM` + `/swapfile` de `2–4 GiB`). Si el instalador crea una partición swap, `host/power.sh` la **reutiliza** con `pri=10` detrás de `zRAM` (`pri=100`) y no crea `/swapfile`.
- **Cuentas:** dejá la contraseña de `root` **vacía** para que el instalador instale `sudo` y agregue tu usuario automáticamente.
- **Software (`tasksel`):** solo **utilidades estándar del sistema** (sin escritorio). El aprovisionamiento (`make install`, `make base-install` y `make full-install`) instala automáticamente **`gnome-core` + `gdm3`** como sesión de recuperación junto con **Hyprland**, sin necesitar `preseed.cfg`.
- **Locale, teclado y zona horaria:** elegí los tuyos; Hyprland lee `XKBLAYOUT` automáticamente desde `/etc/default/keyboard` (fallback `latam`).

> Para migrar una estación existente en Debian Stable, ver [`docs/stable-to-testing-runbook.md`](docs/stable-to-testing-runbook.md).

**Al iniciar en la TTY tras instalar Debian Testing:**

Si definiste contraseña de `root` (y no tenés `sudo`), prepará lo mínimo como `root`:
```bash
su -c "apt-get update && apt-get install -y sudo git curl make ca-certificates && usermod -aG sudo $USER"
exit   # volver a iniciar sesión para activar el grupo sudo
```
*(Alternativa desde un clon existente: `su -c "bash bootstrap.sh $USER"`.)*

Luego, como tu usuario normal:
```bash
sudo apt update && sudo apt install -y git curl make ca-certificates
git clone https://github.com/fdomerlo/dotfiles.git ~/.dotfiles
cd ~/.dotfiles

# Instalación estándar (Hyprland + GNOME estándar y GDM3 como fallback)
make install

# Otras variantes:
make full-install    # Igual que install + Quickemu + configuración Timeshift
make base-install    # Solo GNOME estándar (GDM3) + CLI/Tooling/Podman (sin Hyprland)
make gnome-fallback  # Instala/rehabilita gnome-core + gdm3 (útil para volver desde greetd)
```

> Al terminar `make install`, reiniciá: **GDM3** iniciará con desbloqueo automático de keyring (`libpam-gnome-keyring`) y podrás elegir entre **Hyprland** y **GNOME** (fallback). Si querés la suite creativa, instalala por APT (`sudo apt install blender gimp inkscape`) o Flathub (`flatpak install flathub org.blender.Blender org.gimp.GIMP org.inkscape.Inkscape`); los paquetes APT ya quedan registrados en [`packages/apt-optional.txt`](packages/apt-optional.txt) para actualizarse con `devctl update`.

> Todos los targets son idempotentes y pueden re-ejecutarse de forma segura. Ejecuta `make help` para ver todas las opciones.

### 2. Configuración inicial de usuario y validación

```bash
make gitconfig       # Configura user.name / user.email en ~/.config/git/local.gitconfig (sin tocar el repo)
make github-auth     # Autenticación SSH + GitHub CLI (opcional)
devctl doctor        # Chequeo integral de estado del sistema (alias: make verify)
```

### 3. Instalación desatendida avanzada (opcional: `preseed.cfg` / `preseed-server.cfg`)

Si igualmente preferís un arranque automatizado con Ventoy ([`ventoy/ventoy.json`](ventoy/ventoy.json)) y [`preseed.cfg`](preseed.cfg), reemplazá antes en una copia local los placeholders (`<WIFI_SSID>`, `<WIFI_PASSWORD>`, `<TU_NOMBRE_COMPLETO>`, `<TU_USUARIO>`, `<PASSWORD_HASH_SHA512>` generado con `openssl passwd -6`).

Para aprovisionar un servidor **Debian Stable** minimal de **pull-backup desde Proxmox sobre SSH**, usa [`preseed-server.cfg`](preseed-server.cfg) junto con `debian-13.8.0-amd64-netinst.iso` en [`ventoy/ventoy.json`](ventoy/ventoy.json).

---

## 🧰 Qué incluye

| Capa | Herramientas principales |
| :--- | :--- |
| **Escritorio (Hyprland + GNOME fallback)** | `hyprland` 0.57+ (`hyprland.lua`) con stack dual **Waybar + Rofi 2.0 + SwayNC + SwayOSD** (`init-dark`, `init-light`) y **Quickshell 0.3.2** (`qt6-wayland` + `qml6-module-qtquick-shapes`; `qs-dark`, `qs-light`), además de `fuzzel`, `kitty`, `hyprlock`/`hypridle`, `grim`+`slurp`+`swappy`, `wf-recorder`, `tesseract-ocr`, fuentes Debian y cursor `Bibata-Modern-Classic` |
| **Sistema & Contenedores** | Debian Testing (rolling) + `apt-listbugs`, `zRAM` (`zstd`, `min(RAM/2, 4 GiB)`, `pri=100`) + `/swapfile` colchón (`2–4 GiB`, `pri=10`) sobre **ext4**, energía solo suspensión (`host/power.sh`), Podman Rootless (`crun` + `pasta`, socket Docker-compat), `Timeshift` (rsync sobre ext4, opcional), Flatpak + Flathub, AppImage (`~/Aplicaciones` en `$PATH`) |
| **Shell & CLI** | Zsh + Oh My Zsh, `starship`, `atuin`, `zoxide`, `tmux`, `ripgrep`, `ripgrep-all`, `fd`, `fzf`, `bat`, `btop`, `yazi`, `mc`, `lazydocker`, `direnv`, `devctl`, `t3` (tareas y time-tracking) |
| **Runtimes (user-space)** | Python ([uv](https://astral.sh/uv)), Node.js ([fnm](https://github.com/Schniz/fnm)), Java ([sdkman](https://sdkman.io)), Go (`~/.local/share/go`, `GOPATH=~/.go`), Rust ([rustup](https://rustup.rs)) |
| **Navegadores, Editores & IA** | Firefox (Mozilla APT, predeterminado), Google Chrome (soporte PWA), VS Code, Zed, Neovim (`lazy.nvim`), OpenCode CLI con asistente integrado en Hyprland (`Super+Shift+A` / `Super+Shift+I`), Antigravity IDE/CLI, DBeaver, Bruno, Remmina, Tshark, Obsidian, LibreOffice |

---

## 🛠️ Aprovisionamiento inicial (`Makefile`) y operación diaria (`devctl`)

`Makefile` se reserva para el aprovisionamiento inicial (o sumar capas en `~/.dotfiles`), mientras que **`devctl`** funciona desde cualquier directorio como centro de mando diario.

### Operación diaria (`devctl`)

| Comando | Uso |
| :--- | :--- |
| `devctl doctor` | Verifica salud del entorno, enlaces, Podman, ShellCheck y Hyprland (`make verify`) |
| `devctl status` | Resumen local instantáneo (repo, config local, tema, Hyprland, Podman e IA) |
| `devctl update` | Actualiza paquetes APT (`packages/`), herramientas user-space y Flatpaks (`make update`) |
| `devctl refresh [--no-reload]` | Re-enlaza configs/scripts de Hyprland y recarga la sesión (`make refresh`) |
| `devctl sync [--no-reload]` | `git pull --ff-only` en `~/.dotfiles` + `devctl refresh` |
| `devctl clean [--deep]` | Limpieza estándar o profunda post-upgrade (`rc`, huérfanos, logs, cachés) |
| `devctl memory` | Estado de zRAM, swap y sysctls de memoria (sin root) |
| `devctl theme [tema\|toggle\|menu]` | Consulta o cambia el tema visual (`init-dark`, `init-light`, `qs-dark`, `qs-light`) |
| `devctl webapp <install\|list\|remove\|menu>` | Gestiona Web Apps (PWAs) aisladas en Chrome |
| `devctl ai [subcomando...]` | Atajos, TUI mini/completa, acciones OpenCode y servicio del asistente IA |

### Aprovisionamiento inicial (`Makefile`)

| Comando | Uso |
| :--- | :--- |
| `make install` | Aprovisionamiento completo con Hyprland y GNOME estándar como fallback |
| `make full-install` | Igual que `make install` más Quickemu y configuración de snapshots Timeshift |
| `make base-install` | Estación base sin Hyprland (solo GNOME estándar + CLI/Tooling/Podman) |
| `make host` | Configura APT (Debian Testing rolling), CLI moderna, AppImage, Flatpak, subuid/linger y memoria (zRAM + sysctls) |
| `make memory` | Configura zRAM (`zstd`, `min(RAM/2, 4 GiB)`, `pri=100`) y sysctls de swap (`swappiness=100`) |
| `make power` | Configura energía en solo suspensión a RAM, deshabilita hibernación, ajusta el `/swapfile` colchón y limpia residuos previos |
| `make podman` | Configura Podman rootless con `crun` + `pasta` (systemd de usuario) |
| `make shell` | Configura Zsh + Oh My Zsh y enlaza los dotfiles de `shell/` (incluye `devctl`) |
| `make devtools` | Instala `gh`, `uv`, `fnm`, `sdkman`, `go`, `rustup`, `yazi`, `lazydocker` (con SHA256) y sincroniza SSH de GitHub |
| `make tooling` | Instala navegadores, editores y suite sysadmin/productividad (incluye Flatpaks) |
| `make devai` | Instala OpenCode, Antigravity y las skills globales de la estación |
| `make virt` | (Opcional) Instala Quickemu + QEMU/KVM para VMs sin daemon ni autostart |
| `make desktop` | Mantiene GNOME Shell estándar (si está instalado) y los directorios de trabajo |
| `make gnome-fallback` | Instala/rehabilita `gnome-core` + `gdm3` como sesión gráfica de recuperación (incluido en `install`/`base-install`/`full-install`) |
| `make timeshift` | (Opcional) Instala y configura Timeshift sin snapshots automáticos iniciales |
| `make hyprland` | Instala o re-aplica solo el stack y la configuración de Hyprland |
| `make yazi-portal` | (Opcional) Activa Yazi como diálogo Abrir/Guardar vía `xdg-desktop-portal-termfilechooser` |

### Memoria y swap (zRAM + swapfile)

La estación replica el **comportamiento** de Fedora Workstation (zRAM + swap pequeño + snapshots) sobre **ext4 + Timeshift (rsync)**, sin btrfs + snapper: el particionado btrfs en Debian no compensaba el costo para este perfil.

- `zram0` con `zstd`, `zram-size = min(ram / 2, 4096)` y `pri=100`.
- `/swapfile` colchón de `2–4 GiB` con `pri=10`; hibernación desactivada.
- `vm.swappiness=100`, `page-cluster=0` y watermarks ajustados para zRAM.
- `make memory` aplica zRAM/sysctls y `devctl memory` muestra el estado; `make power` gestiona el swapfile.
- Detalle y monitoreo: [`docs/memory-swap-policy.md`](docs/memory-swap-policy.md).

---

## 🤖 IA integrada (OpenCode / Antigravity)

La estación **no ejecuta modelos locales**. El menú IA y todas las acciones de `ai.sh`
usan **OpenCode como único backend** (modelos cloud); Antigravity y otras TUIs
instaladas se abren como accesos directos, sin actuar como motor de las acciones.
La integración con el escritorio es una capa de curaduría: atajos, menús y una skill
con el contexto del repo.

| Acción | Cómo |
| :--- | :--- |
| Pestaña `Dev & IA` (accesos globales de IA) | `Super+Shift+A` (o `Dev & IA` en el Centro Unificado / Lanzador) |
| Menú IA independiente (acciones `IA: ...`) | Click izquierdo en el indicador `󰚩 IA` de Waybar (o **Menú IA** desde `Dev & IA`) |
| Preguntar a la IA (TUI mini de OpenCode) | `ai ask-tui`, desde el menú IA, o click derecho en el indicador `󰚩 IA` |
| Abrir TUI completa de OpenCode (ventana normal) | `Super+Shift+I` (o `c` en terminal; click medio en el indicador `󰚩 IA`) |
| Abrir TUI de Antigravity (ventana normal, si `agy` está instalado) | Desde el menú IA o **Dev & IA** (`ai open-antigravity`) |
| Explicar selección o portapapeles | `Super+Ctrl+I` |
| Continuar sesión / TUI mínima en terminal | `cc` / `cm` (`opencode mini --standalone`) |
| Pipes en Zsh | `git diff \| ai commit` o `cmd \| ai explain` |
| Encender/apagar servicio de fondo | `oc-on`, `oc-off`, `oc-st` (o desde `Dev & IA`) |
| Forzar un modelo puntual | `AI_MODEL=provider/modelo ai ...` |

`hypr/scripts/ai.sh` permite explicar selección primaria o portapapeles,
analizar errores, resumir, traducir, capturar ventanas o imágenes, revisar el
diff del repo Git activo y generar mensajes de commit (también desde `stdin` por
pipe en Zsh). Sus diálogos corren en `kitty` flotante (`ai-float`) con salida
renderizada en Markdown (`batcat`). Por defecto usa
`opencode run --archived --standalone` (servidor efímero que muere con el
proceso); solo reutiliza `opencode service` cuando ya está encendido, sin
auto-iniciarlo, y rutea el modelo por tarea salvo override con `AI_MODEL`.
La TUI mini (`ai.sh ask-tui`) ejecuta `opencode mini`.

Así, el servicio de fondo de OpenCode queda **apagado** por defecto. El
indicador `󰚩 IA` de Waybar está siempre visible: atenuado cuando trabaja en
modo independiente y en verde cuando el servicio corre. El clic izquierdo abre
el menú IA independiente (`ai-menu.sh`), con la TUI mini, la apertura de
OpenCode y Antigravity y las acciones `IA: ...`; el clic medio abre la TUI
completa (`ai.sh open`) y el clic derecho abre la TUI mini (`ai.sh ask-tui`).
Desde `Dev & IA` se mantiene el acceso global al menú IA, junto con la apertura
de OpenCode/Antigravity y el control del servicio bajo demanda con
`oc-on`/`oc-off` o `ai.sh service`. Los alias `c`, `cc` y `cm` pasan
`--standalone` para no levantar el servicio accidentalmente.

`make devai` enlaza `ai/opencode/opencode.json` en `~/.config/opencode/opencode.json`
para fijar la configuración base entre estaciones, junto con cada skill en
`ai/skills/<id>/SKILL.md` (`workstation/SKILL.md` + reglas propias del repo en
`AGENTS.md`), tanto en OpenCode (`~/.config/opencode/skills/<id>`) como en
Antigravity (`~/.gemini/config/skills/<id>` y perfiles activos).

### Otros agentes (no aprovisionados)

El repo no instala Claude Code, Codex CLI ni Pi: se solapan con OpenCode y
Antigravity y agregarían runtimes y mantenimiento sin aportar valor al
aprovisionamiento base. Si los necesitás, se instalan aparte con su instalador
oficial y su propio login:

```bash
curl -fsSL https://claude.ai/install.sh | bash         # Claude Code
curl -fsSL https://chatgpt.com/codex/install.sh | sh   # Codex CLI
curl -fsSL https://pi.dev/install.sh | sh              # Pi (requiere Node 22.19+)
```

---

## ✅ t3 (tareas, notas rápidas y timers)

`t3` es el gestor de tareas y time-tracking en `~/.local/bin/t3`, integrado en
Waybar, Hyprland y el menú **Dev & IA**.

| Acción | Cómo |
| :--- | :--- |
| Abrir la TUI de t3 | `Super+Ctrl+T` (o click izquierdo en el indicador `t3` de Waybar) |
| Nota rápida en `INBOX` | `Super+Alt+N` (Fuzzel; admite `PROYECTO: texto`, p. ej. `DOTS: revisar keybinds`) |
| Menú rápido (agenda, revisión, timer, done) | `Super+T` (o click derecho en Waybar) |
| Detener timer activo | Click medio en Waybar o desde el menú rápido |
| Aliases en Zsh | `t3n` (`t3 add -p INBOX`), `t3a` (`t3 agenda`), `t3r` (`t3 review`), `t3s` (`t3 status`) |
| Acceso desde menús | Pestaña **Dev & IA** (`Super+Shift+A`) del Centro Unificado y menú rápido `t3` |

El script `hypr/scripts/t3-quick-menu` acepta `--open`, `--note`, `--agenda` y
`--review`; `--note` usa `T3_NOTE_PROJECT` si se define. Los agentes de IA
operan `t3` vía MCP (`ai/skills/t3-manager/SKILL.md`), nunca sobre `data.db`.

---

## 🖥️ Virtualización opcional (Quickemu)

Para pruebas esporádicas de software, drivers y paridad con estaciones
Windows/Ubuntu/Zorin/Fedora, **sin libvirtd ni daemons permanentes**:

```bash
make virt
quickget windows 10        # o ubuntu 24.04, zorin 17, fedora <release>
quickemu --vm ~/VMs/windows-10.conf
quickemu --vm ~/VMs/windows-10.conf --snapshot create base
```

Cada VM es un proceso QEMU del usuario que termina al apagarla. Las imágenes
viven en `~/VMs` (override con `VMS_DIR`) y no hay autostart ni red NAT
administrada. La capacidad depende de cada estación: conviene una VM liviana a
la vez y verificar la RAM libre antes de levantarla. Windows 11 no es un
objetivo realista.

---

## 🪟 Guía rápida de Hyprland

Tras ejecutar `make install` (o `make hyprland`), elige **Hyprland** en GDM. **GNOME estándar** queda intacto en el selector de sesión como fallback. El detalle de cada flujo (lanzador, workspaces, widgets, capturas, IA y diagnóstico) está en el [manual de usuario](docs/manuales/usuario.md).

### Atajos esenciales

| Atajo | Acción |
| :--- | :--- |
| `Super` / `Super+D` / `Super+Space` | **Lanzador / Centro Unificado** (`Rofi 2.0`) |
| `Super+I` | **Dashboard rápido** (pestaña `Dashboard` del Centro Unificado) |
| `Super+A` | **Overview / selector visual de ventanas y workspaces** (tarjetas en Rofi 2.0); dentro: escribir filtra, `Alt+T` trae, `Alt+N` mueve de monitor, `Alt+M` alterna flotante, `Alt+X` maximiza, `Ctrl+X` cierra, `Alt+W` cambia Workspaces/Recientes y `Alt+E` muestra vacíos |
| `Super+F1` | **Cheatsheet interactivo** con todos los atajos activos (teclado + mouse) |
| `Super+Return` / `Super+Shift+Return` | Terminal (`kitty`) / terminal con sesión `tmux` persistente |
| `Super+B` / `Super+Y` / `Super+E` (`Super+Shift+F`) | Navegador predeterminado (`firefox`) / Yazi TUI / Nautilus (respaldo gráfico) |
| `Super+C` | Editor de código predeterminado (`zed`, con respaldo `code` y `nvim` en Kitty) |
| `Super+Shift+S` / `Super+Ctrl+S` | Mostrar/ocultar terminal flotante (scratchpad) / enviar ventana al scratchpad |
| `Super+Q` / `Super+F` / `Super+M` / `Super+S` | Cerrar / pantalla completa / maximizar / alternar flotante |
| `Super+Shift+C` / `Super+Ctrl+Tab` | Calculadora / alternar con la última ventana |
| `Super+1..0` / `Super+Shift+1..0` | Cambiar de workspace / mover ventana (`1–5` monitor 1, `6–10` monitor 2; `1–9` directos y `0` para el 10) |
| `Super+Tab` / `Super+Shift+Tab` (`Av.Pág`/`Re.Pág`) | Ciclar workspaces cubriendo todos los monitores |
| `Super+V` / `Super+Shift+T` (`Super+Alt+T`) / `Super+W` | Historial portapapeles / menú de apariencia y temas / siguiente wallpaper |
| `Print` / `Ctrl+Print` / `Shift+Print` | Captura + `swappy` / captura directa al portapapeles / pantalla completa |
| `Super+Shift+R` / `Super+Shift+P` / `Super+Ctrl+O` | Grabar pantalla / selector color HEX / OCR de región |
| `Super+Shift+A` / `Super+Shift+I` / `Super+Ctrl+I` | Pestaña `Dev & IA` (acciones IA) / abrir TUI de OpenCode / explicar selección o portapapeles |
| `Super+T` / `Super+Ctrl+T` / `Super+Alt+N` | `t3`: menú rápido / abrir TUI / nota rápida en `INBOX` |
| `Super+L` / `Super+X` / `Super+N` / `Super+Ctrl+N` | Bloquear pantalla / menú de energía y sesión / notificaciones / luz nocturna (`4000K`) |
| **Touchpad (3 dedos)** | Horizontal: workspaces · Arriba: Centro Unificado · Abajo: Selector de ventanas |

### Temas y wallpapers

```bash
~/.config/hypr/scripts/theme-switch.sh toggle     # Alterna entre los temas
~/.config/hypr/scripts/theme-switch.sh menu       # Selector interactivo (Super+Shift+T)
```

- **`init-dark` / `init-light`:** tema táctico HUD (estética FUI ECHO) oscuro y diurno sobre el stack **Waybar + Rofi 2.0 + Fuzzel + SwayNC + SwayOSD** (con barras flotantes `hyprbars` y widgets laterales GTK4), tipografía `Inter` / `JetBrains Mono` y acento GTK `teal`.
- **`qs-dark` / `qs-light`:** temas sobre **Quickshell 0.3.2** (shell QML unificado con barra/notch, menú maestro con `HudWaveGraph` de CPU/Memoria en todos los `qs-*`, OpenCode mini único en **Dev & IA**, notificaciones, portapapeles, OSD y overview; sin `hyprbars` ni widgets laterales). Escala tipográfica ajustable en caliente sin afectar a Waybar: `qs ipc call theme setFontScale 0.90` (persistida en `~/.config/quickshell/local.json`).
- **Sincronización CLI/TUI:** al cambiar de tema, `theme-switch.sh` también sincroniza `btop`, `mc`, `tmux`, `micro`, Neovim (`tokyonight-day` / `tokyonight-night`) y Yazi (`init-dark` / `init-light`).
- **Wallpapers propios:** coloca imágenes en `~/.config/hypr/wallpapers/` y, si querés agruparlas por tema, en `~/.config/hypr/wallpapers/<tema>/`. Ambas carpetas se suman al pool de rotación; rota con `Super+W`.
- **Bloqueo de pantalla (`Super+L`):** dos estilos seleccionables desde **Estilo → Estilo de pantalla de bloqueo** o `lockscreen-switch.sh menu`: `login-panel` (terminal HUD central con reloj, telemetría y autenticación, de bajo consumo: fondo sólido, feed cada 5 s y reloj sin segundos) y `editorial` (composición luminosa y tipográfica, sin telemetría).

### Personalización local (sin ensuciar Git)

- **Git:** `~/.config/git/local.gitconfig` (`user.name`, `user.email`, firma, etc.).
- **Hyprland por equipo:** `~/.config/hypr/conf/local.lua` (monitores, escala de salida, sensibilidad y binds locales) es el único override por estación. Se crea vacío automáticamente al aplicar Hyprland (`make hyprland` o `devctl refresh`) y se edita a mano.
- **Waybar:** `~/.config/waybar/local.jsonc` (módulos o formato por equipo).
- **Quickshell:** `~/.config/quickshell/local.json` (`barStyle`, `barHeight`, `fontScale`).
- **Paquetes:** edita los manifiestos en [`packages/`](packages/) si haces un fork para tu equipo.

### Rollback a GNOME

Hyprland no modifica tu sesión GNOME: basta con elegir **GNOME** en GDM. Si además quieres quitar los symlinks del escritorio Hyprland:

```bash
find ~/.config/hypr ~/.config/waybar ~/.config/rofi ~/.config/fuzzel ~/.config/kitty ~/.config/swappy ~/.config/swaync ~/.config/swayosd ~/.config/fontconfig/conf.d \
  -maxdepth 2 -type l -lname '*/.dotfiles/hypr/*' -delete 2>/dev/null || true
```

---

## 📂 Estructura del repositorio

```text
~/.dotfiles/
├── Makefile          # Orquestador de instalación, actualización y perfiles
├── preseed.cfg       # Instalador desatendido de Debian Testing rolling (workstation)
├── preseed-server.cfg # Instalador desatendido de Debian Stable Server (pull-backup Proxmox)
├── packages/         # Listas declarativas de paquetes (apt, flatpak, externos)
├── host/             # setup.sh (sistema base), memory.sh (zRAM/sysctls), power.sh (swapfile + energía), podman.sh y timeshift.sh
├── docs/             # Runbook Stable→Testing, política de memoria/swap y manual de usuario
├── scripts/          # Instaladores modulares, actualización (update.sh), salud (verify.sh) y scripts/lib/
├── shell/            # Dotfiles de zsh, git, tmux, nvim, yazi, mc, btop, zathura y CLI devctl
├── ai/               # Configuración base (opencode.json) y skills globales para OpenCode y Antigravity
└── hypr/             # Escritorio Hyprland 0.57 Lua (conf, rofi, waybar, kitty, fuzzel, swaync, swayosd, temas, scripts)
```
