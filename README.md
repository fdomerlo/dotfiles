![status](https://img.shields.io/badge/status-active-success)
![platform](https://img.shields.io/badge/platform-Debian%20Testing%20(rolling)-red)
![shell](https://img.shields.io/badge/shell-zsh-green)
![podman](https://img.shields.io/badge/podman-rootless-purple)
![apps](https://img.shields.io/badge/apps-Flatpak%20%7C%20AppImage-blue)

# Debian Workstation — Hyprland & Dev Environment

Aprovisionamiento idempotente para estaciones de trabajo de desarrollo, DevOps e IA sobre **Debian Testing (rolling)** (variante de pruebas en rama `testing-quickshell` con **Quickshell** y **Hyprland 0.57+ Lua**). Incluye **Hyprland como escritorio principal** (con **GNOME estándar** como fallback limpio en GDM), contenedores **Podman Rootless**, shell productiva y runtimes aislados en user-space.

> El perfil de servidor ([`preseed-server.cfg`](preseed-server.cfg)) permanece independiente en **Debian Stable**. Para el perfil recomendado sin Quickshell, ver la rama `testing`.

![Dashboard de Quickshell sobre Hyprland](assets/hyprland-dashboard.png)

*Hyprland con Quickshell: barra superior multi-monitor y Dashboard unificado (rendimiento, calendario, audio, red y energía) sobre el tema `dark`.*

---

## ⚡ Quick Start

### 1. Instalar sobre Debian Testing existente

```bash
sudo apt update && sudo apt install -y git make
git clone -b testing-quickshell https://github.com/fdomerlo/dotfiles.git ~/.dotfiles
cd ~/.dotfiles

# Instalación estándar (estación completa + Hyprland, GNOME como fallback)
make install

# Otras variantes:
make full-install    # Estación completa + Hyprland + Quickemu + snapshots Timeshift
make base-install    # Solo estación base + GNOME estándar (sin Hyprland)
```

> Todos los targets son idempotentes y pueden re-ejecutarse de forma segura. Ejecuta `make help` para ver todas las opciones.

### 2. Configuración inicial de usuario y validación

```bash
make gitconfig       # Configura user.name / user.email en ~/.config/git/local.gitconfig (sin tocar el repo)
make github-auth     # Autenticación SSH + GitHub CLI (opcional)
devctl doctor        # Chequeo integral de estado del sistema (alias: make verify)
```

### 3. Instalación desatendida desde cero (opcional: `preseed.cfg` / `preseed-server.cfg`)

Para aprovisionar una estación nueva sobre **Debian Testing (rolling)** usando `debian-testing-amd64-netinst.iso` y [`preseed.cfg`](preseed.cfg), reemplaza antes en una copia local los placeholders (para migrar desde Stable, ver [`docs/stable-to-testing-runbook.md`](docs/stable-to-testing-runbook.md)):
- `<WIFI_SSID>` y `<WIFI_PASSWORD>`
- `<TU_NOMBRE_COMPLETO>` y `<TU_USUARIO>`
- `<PASSWORD_HASH_SHA512>` (generado con `openssl passwd -6`)

Para aprovisionar un servidor **Debian Stable** minimal de **pull-backup desde Proxmox sobre SSH**, usa [`preseed-server.cfg`](preseed-server.cfg) junto con `debian-13.8.0-amd64-netinst.iso` en [`ventoy/ventoy.json`](ventoy/ventoy.json).

---

## 🧰 Qué incluye

| Capa | Herramientas principales |
| :--- | :--- |
| **Escritorio (Hyprland + GNOME fallback)** | `hyprland`, `quickshell` (shell residente unificado estilo Material 3: Barra superior multi-monitor, Quick Settings acoplado con esquinas cóncavas, Centro de Notificaciones y toasts, OSD de volumen/brillo/bloqueos, Calendario, Lanzador Unificado y Overview/Actividades), `fuzzel` (`--dmenu` para submenús), `kitty`, `hyprlock`/`hypridle`, `grim`+`slurp`+`swappy`, `wf-recorder`, `tesseract-ocr`, tema único **Cyber-Teal Material 3** (`dark` / `light` en caliente), fuentes Debian (`Inter`, `Atkinson Hyperlegible`, `JetBrains Mono`) y cursor `Bibata-Modern-Classic` |
| **Sistema & Contenedores** | Debian Testing (rolling) + `apt-listbugs`, `zRAM` (`zstd`, `min(RAM/2, 4 GiB)`, `pri=100`) + `/swapfile` colchón (`2–4 GiB`, `pri=10`) sobre **ext4**, energía solo suspensión (`host/power.sh`), Podman Rootless (`crun` + `pasta`, socket Docker-compat), `Timeshift` (rsync sobre ext4, opcional), Flatpak + Flathub, AppImage (`~/Aplicaciones` en `$PATH`) |
| **Shell & CLI** | Zsh + Oh My Zsh, `starship`, `atuin`, `zoxide`, `tmux`, `ripgrep`, `ripgrep-all`, `fd`, `fzf`, `bat`, `btop`, `yazi`, `mc`, `lazydocker`, `direnv`, `devctl` |
| **Runtimes (user-space)** | Python ([uv](https://astral.sh/uv)), Node.js ([fnm](https://github.com/Schniz/fnm)), Java ([sdkman](https://sdkman.io)) |
| **Navegadores, Editores & IA** | Firefox (Flatpak, predeterminado), Google Chrome (soporte PWA), VS Code, Zed, Neovim (`lazy.nvim`), OpenCode CLI con asistente integrado en Hyprland (`Super+Shift+A` / `Super+Shift+I`), Antigravity IDE/CLI, DBeaver, Bruno, Remmina, Wireshark, Obsidian, LibreOffice |

---

## 🛠️ Aprovisionamiento inicial (`Makefile`) y operación diaria (`devctl`)

`Makefile` se reserva para el aprovisionamiento inicial (o sumar capas en `~/.dotfiles`), mientras que **`devctl`** funciona desde cualquier directorio como centro de mando diario.

### Operación diaria (`devctl`)

| Comando | Uso |
| :--- | :--- |
| `devctl doctor` | Verifica salud del entorno, enlaces, Podman, ShellCheck y Hyprland (`make verify`) |
| `devctl status` | Resumen local instantáneo (repo, perfil, tema, Hyprland/Quickshell, Podman e IA) |
| `devctl update` | Actualiza paquetes APT (`packages/`), herramientas user-space y Flatpaks (`make update`) |
| `devctl refresh [--no-reload]` | Re-enlaza configs/scripts de Hyprland y recarga la sesión (`make refresh`) |
| `devctl sync [--no-reload]` | `git pull --ff-only` en `~/.dotfiles` + `devctl refresh` |
| `devctl clean [--deep]` | Limpieza estándar o profunda post-upgrade (`rc`, huérfanos, logs, cachés) |
| `devctl memory` | Estado de zRAM, swap y sysctls de memoria (sin root) |
| `devctl theme [dark\|light\|toggle\|menu]` | Consulta o alterna el modo visual unificado |
| `devctl profile [detect\|desktop\|laptop\|auto]` | Detecta o aplica el perfil local en `~/.config/hypr/conf/local.lua` |
| `devctl webapp <install\|list\|remove\|menu>` | Gestiona Web Apps (PWAs) aisladas en Chrome |
| `devctl ai [subcomando...]` | Atajos, backend (`opencode`/`agy`), modelo y servicio del asistente IA |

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
| `make devtools` | Instala `gh`, `uv`, `fnm`, `sdkman`, `yazi`, `lazydocker` (con SHA256) y sincroniza SSH de GitHub |
| `make tooling` | Instala navegadores, editores y suite sysadmin/productividad (incluye Flatpaks) |
| `make devai` | Instala OpenCode, Antigravity y las skills globales de la estación |
| `make virt` | (Opcional) Instala Quickemu + QEMU/KVM para VMs sin daemon ni autostart |
| `make desktop` | Mantiene GNOME Shell estándar (sin extensiones) y los directorios de trabajo |
| `make timeshift` | (Opcional) Instala y configura Timeshift sin snapshots automáticos iniciales |
| `make hyprland` | Instala o re-aplica solo el stack y la configuración de Hyprland |

### Memoria y swap (zRAM + swapfile)

La estación replica el **comportamiento** de Fedora Workstation (zRAM + swap pequeño + snapshots) sobre **ext4 + Timeshift (rsync)**, sin btrfs + snapper: el particionado btrfs en Debian no compensaba el costo para este perfil.

- `zram0` con `zstd`, `zram-size = min(ram / 2, 4096)` y `pri=100`.
- `/swapfile` colchón de `2–4 GiB` con `pri=10`; hibernación desactivada.
- `vm.swappiness=100`, `page-cluster=0` y watermarks ajustados para zRAM.
- `make memory` aplica zRAM/sysctls y `devctl memory` muestra el estado; `make power` gestiona el swapfile.
- Detalle y monitoreo: [`docs/memory-swap-policy.md`](docs/memory-swap-policy.md).

---

## 🤖 IA integrada (OpenCode)

La estación **no ejecuta modelos locales**. OpenCode consume modelos cloud
(OpenCode Zen/Console, Google AI Studio u otro proveedor conectado con
`/connect`) y la integración con el escritorio es una capa de curaduría:
atajos, menús y una skill con el contexto del repo.

| Acción | Cómo |
| :--- | :--- |
| Menú de acciones IA | `Super+Shift+A` (o `Dev & IA` en el Centro Unificado / Lanzador) |
| Abrir TUI de OpenCode | `Super+Shift+I` (o `c` en terminal; `Super+Shift+A` abre el menú) |
| Explicar selección o portapapeles | `Super+Ctrl+I` |
| Continuar sesión / TUI mínima | `cc` / `cm` (`opencode mini --standalone`) |
| Pipes en Zsh | `git diff \| ai commit` o `cmd \| ai explain` |
| Encender/apagar servicio de fondo | `oc-on`, `oc-off`, `oc-st` (o `ai.sh service toggle`) |
| Forzar un modelo puntual | `AI_MODEL=provider/modelo ai ...` |

`hypr/scripts/ai.sh` permite preguntar, explicar selección primaria o
portapapeles, analizar errores, resumir, traducir, capturar ventanas o
imágenes, revisar el diff del repo Git activo y generar mensajes de commit
(también desde `stdin` por pipe en Zsh). Sus diálogos corren en `kitty`
flotante (`ai-float`) con salida renderizada en Markdown (`batcat`). Por
defecto usa `opencode run --archived --standalone` (servidor efímero que muere
con el proceso); solo reutiliza `opencode service` cuando ya está encendido, sin
auto-iniciarlo, y rutea el modelo por tarea salvo override con `AI_MODEL`.

Así, el servicio de fondo de OpenCode queda **apagado** por defecto. El
indicador `󰚩 IA` de la barra de Quickshell está siempre visible: atenuado cuando
el servicio está apagado y en verde cuando corre. El clic izquierdo abre la
pestaña `Dev & IA` del Centro Unificado, el clic derecho lanza una pregunta
rápida (`ai.sh ask`) y el clic medio abre la TUI de OpenCode. El servicio se
enciende bajo demanda con `oc-on` o `ai.sh service start`, y se apaga con
`oc-off` (`oc-st` muestra su estado). Los alias `c`, `cc` y `cm` pasan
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

Tras ejecutar `make install` (o `make hyprland`), elige **Hyprland** en GDM. **GNOME estándar** queda intacto en el selector de sesión como fallback.

### Atajos esenciales

| Atajo | Acción |
| :--- | :--- |
| `Super` / `Super+D` / `Super+Space` | **Centro Unificado** (`Apps`, `Dev & IA`, `Dashboard`, `Media`, `Sistema` — `Tab` cambia de pestaña y las flechas navegan el contenido) |
| `Super+Alt+1..5` | Abrir el **Dashboard** directo en `Apps`, `Dev & IA`, `Dashboard`, `Media` o `Sistema` |
| `Super+Alt+T` | **Apariencia**: popout de tema, barra y wallpapers |
| `Super+A` | **Actividades / Overview** (workspaces + previews en vivo + búsqueda de ventanas abiertas) |
| `Super+F1` | **Cheatsheet interactivo** con todos los atajos activos (teclado + mouse) |
| `Super+Return` / `Super+Shift+Return` | Terminal (`kitty`) / terminal con sesión `tmux` persistente |
| `Super+B` / `Super+Shift+B` / `Super+E` / `Super+Y` | Navegador predeterminado (`firefox`) / segundo atajo del navegador / archivos (`nautilus`) / `yazi` TUI |
| `Super+C` | Editor de código predeterminado (`zed`, con respaldo `code` y `nvim` en Kitty) |
| `Super+Shift+S` / `Super+Ctrl+S` | Mostrar/ocultar terminal flotante (scratchpad) / enviar ventana al scratchpad |
| `Super+Q` / `Super+F` / `Super+M` / `Super+S` | Cerrar / pantalla completa / maximizar / alternar flotante |
| `Super+Ctrl+Q` / `Super+Shift+Q` | Matar ventana por clic (`hyprctl kill`) / salir de la sesión |
| `Super+G` / `Super+Tab` / `Super+Shift+G` | Agrupar ventanas en tabs / cambiar de tab / sacar ventana del grupo |
| `Super+I` | Abrir/cerrar el **Dashboard** (panel central de indicadores) |
| `Super+Shift+C` / `Super+Ctrl+Tab` | Calculadora / alternar con la última ventana |
| `Super+Escape` | Recargar la configuración de Hyprland |
| `Super+1..0` / `Super+Shift+1..0` | Cambiar de workspace / mover ventana (`1–6` monitor 1, `7–0` monitor 2; `11–12` con `Av.Pág` o Actividades) |
| `Super+Av.Pág` / `Super+Re.Pág` | Ciclar workspaces cubriendo todos los monitores |
| `Super+V` / `Super+Shift+T` / `Super+W` | Historial portapapeles / cambiar tema / siguiente wallpaper |
| `Print` / `Ctrl+Print` / `Shift+Print` | Captura + `swappy` / captura directa al portapapeles / pantalla completa |
| `Super+Shift+R` / `Super+Shift+P` / `Super+Ctrl+O` | Grabar pantalla / selector color HEX / OCR de región |
| `Super+Shift+A` / `Super+Shift+I` / `Super+Ctrl+I` | Menú del asistente IA / abrir TUI de OpenCode / explicar selección o portapapeles |
| `Super+X` | Menú de energía (apagar, reiniciar, suspender, cerrar sesión) |
| `Super+L` / `Super+N` / `Super+Shift+N` | Bloquear pantalla / panel de notificaciones / alternar No molestar (DND) |
| `Super+Ctrl+N` | Luz nocturna (`4000K`) |
| **Touchpad (3 dedos)** | Horizontal: workspaces · Arriba: Centro Unificado · Abajo: Actividades |

### Tema único (Cyber-Teal Material 3 · Oscuro / Claro) y wallpapers

```bash
~/.config/hypr/scripts/theme-switch.sh toggle     # Alterna dark <-> light en caliente (Super+Shift+T)
~/.config/hypr/scripts/theme-switch.sh menu       # Selector interactivo (Fuzzel)
```

- **Diseño unificado:** geometría, animaciones Material 3, tipografía (`Inter` + `JetBrains Mono`) y barra superior con popouts acoplados mediante esquinas cóncavas (`QtQuick.Shapes`) viven en una sola base (`hypr/conf/appearance.lua` + `hypr/quickshell/Theme.qml`). Al alternar entre `dark` y `light`, Quickshell transiciona en caliente (`ColorAnimation` por IPC, sin reinicio) y acompaña GTK/libadwaita (`teal`), Qt6CT, Kitty, Fuzzel, Hyprlock, Neovim (`tokyonight-day` / `tokyonight-night`) y los bordes de Hyprland.
- **`dark` (por defecto):** superficies grafito/pizarra tonales + acento cyan-teal (`#22d3ee`) y wallpaper [`dark-wall.jpg`](hypr/themes/dark/wallpapers/dark-wall.jpg).
- **`light`:** superficies hielo/niebla tonales + acento petrol-teal (`#006d80`) y wallpaper [`light-wall.jpg`](hypr/themes/light/wallpapers/light-wall.jpg).
- **Yazi:** flavors `cyber-teal-dark` / `cyber-teal-light`; Yazi detecta el fondo del terminal (OSC 11) y elige la paleta de mayor contraste.
- **Wallpapers propios:** coloca imágenes en `~/.config/hypr/wallpapers/` y, si querés separarlas por polaridad, en `~/.config/hypr/wallpapers/dark/` o `light/`. Esas carpetas y las de `hypr/themes/<modo>/wallpapers/` se suman al pool de rotación; rota con `Super+W` (`wallpaper.sh --next`).

### Personalización local (sin ensuciar Git)

- **Git:** `~/.config/git/local.gitconfig` (`user.name`, `user.email`, firma, etc.).
- **Hyprland por equipo:** `~/.config/hypr/conf/local.lua` (monitores, sensibilidad, binds locales; inicializado con `make hypr-desktop` / `make hypr-laptop`).
- **Quickshell:** `~/.config/quickshell/local.json` (altura de barra u opciones locales por equipo).
- **Paquetes:** edita los manifiestos en [`packages/`](packages/) si haces un fork para tu equipo.

### Rollback a GNOME

Hyprland no modifica tu sesión GNOME: basta con elegir **GNOME** en GDM. Si además quieres quitar los symlinks del escritorio Hyprland:

```bash
find ~/.config/hypr ~/.config/fuzzel ~/.config/kitty ~/.config/quickshell ~/.config/swappy ~/.config/fontconfig/conf.d \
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
├── scripts/          # Instaladores modulares, update.sh, verify.sh y librerías (scripts/lib/)
├── shell/            # Dotfiles de zsh, git, tmux, nvim, yazi, mc, btop, zathura y CLI devctl
├── ai/               # Configuración base (opencode.json) y skills globales para OpenCode y Antigravity
└── hypr/             # Escritorio Hyprland (conf, quickshell, kitty, fuzzel, temas, scripts)
```
