# AGENTS.md — ~/.dotfiles (Workstation Debian Testing)

Instrucciones para agentes de IA al trabajar **dentro del repositorio `~/.dotfiles`** (rama `main`).
El contexto operativo general de la estación para cualquier proyecto vive separado en
`ai/skills/workstation/SKILL.md`.

## Qué es este repositorio

Aprovisionamiento idempotente de **estaciones de trabajo** de ingeniería de
sistemas, desarrollo asistido con IA y DevOps sobre **Debian Testing (rolling)**
(el perfil de servidor [`preseed-server.cfg`](preseed-server.cfg) permanece en **Debian Stable**).
El mismo repositorio se aplica en **varias estaciones**, así que nada debe
asumir un hardware concreto.

- **Escritorio principal:** Hyprland 0.57+ (`hyprland.lua`, Wayland) sobre
  **Quickshell 0.3.2** como stack de escritorio (`quickshell`, `qt6-wayland` y
  `qml6-module-qtquick-shapes`, sin `hyprbars`), con 3 familias de temas en
  `hypr/quickshell/Theme.qml` y `hypr/themes/*/theme.env`:
  - **Cyber-Teal M3** (`qs-dark`, `qs-light`).
  - **INIT // HUD** (`init-dark`, `init-light`).
  - **Retro LCD** (`retro-dark` Olive Phosphor, `retro-light` Sage LCD).
  La escala tipográfica se ajusta vía `Theme.fontScale` /
  `~/.config/quickshell/local.json` / `qs ipc call theme setFontScale`.
  **Fuzzel** permanece como utilidad `dmenu` ligera para scripts CLI puntuales.
  **GNOME estándar** queda como fallback en GDM, sin extensiones.
- **Contenedores:** Podman rootless con `crun` + `pasta`, socket compatible con
  Docker para herramientas que lo esperan.
- **Shell:** Zsh + Oh My Zsh, Starship, Atuin, Zoxide, fzf, tmux, `devctl`.
- **Runtimes en user-space:** `uv` (Python), `fnm` (Node), `sdkman` (JVM), `go` (Go), `rustup` (Rust).
- **Agentes de IA:** OpenCode CLI y Antigravity IDE/CLI.
- **Virtualización opcional:** Quickemu + QEMU/KVM, sin daemon ni autostart.
- **Hardware:** heterogéneo entre estaciones. No fijes CPU, RAM ni GPU en
  scripts ni documentación: si una decisión depende de recursos, medilos en la
  máquina actual (`nproc`, `free -h`, `lspci`, `df -h`). Las diferencias por
  estación (monitores, escala de salida, sensibilidad, tapa/touchpad) van en
  `~/.config/hypr/conf/local.lua` (gitignored), el único override por equipo,
  creado vacío si falta. Los binds de tapa son globales en
  `hypr/conf/keybinds.lua`.
- **Memoria y energía:** el swap corre sobre `zram0` (`systemd-zram-generator`,
  `zram-size = min(ram / 2, 4096)`, `zstd`, `pri=100`) respaldado por un
  `/swapfile` colchón (`2–4 GiB`, `pri=10`) sobre raíz **ext4**; `host/memory.sh`
  (`make memory`) aplica zRAM y sysctls (`swappiness=100`, `page-cluster=0`);
  `host/power.sh` (`make power`) deshabilita la hibernación, limpia residuos
  previos (`99-hibernate.cfg`) y ajusta `/swapfile` dejando solo suspensión a RAM.

## Principio rector

El repositorio es la **fuente de verdad**. `~/.config`, `~/.zshrc`, `~/.gitconfig`
y compañía son **symlinks** al repo. Una vez aprovisionada, cada estación **no se
toca a mano**: se modifica el repo y se re-aplica.

Regla de convivencia: **no refactorizar de más**. Las estaciones funcionan y se
usan a diario; los cambios deben limitarse a lo pedido y no romper la
idempotencia.

## Mapa del repositorio

```text
~/.dotfiles/
├── AGENTS.md                 # Reglas de mantenimiento de este repositorio
├── Makefile                  # Aprovisionamiento inicial: install, base-install,
│                             # full-install, host, memory, power, podman, shell,
│                             # devtools, tooling, devai, virt, hyprland, yazi-portal
│                             # (y wrappers devctl)
├── docs/                     # Documentación técnica (runbook, política de swap) y
│                             # manuales de usuario en docs/manuales/*.md
├── packages/                 # Manifiestos declarativos (una entrada por línea)
│   ├── apt-base.txt          # APT base (host/setup.sh, incluye apt-listbugs y rga)
│   ├── apt-hyprland-core.txt # Núcleo Hyprland (Testing main; incluye quickshell, qt6-wayland y qml6-module-qtquick-shapes)
│   ├── apt-hyprland.txt      # Utilidades del escritorio (fuzzel, kitty, herramientas Wayland)
│   ├── apt-optional.txt      # APT opcional/bajo demanda (incluye Quickemu)
│   ├── flatpak.txt           # Apps Flatpak
│   └── external.txt          # Inventario de binarios fuera de APT
├── host/                     # setup.sh (root): APT Testing; memory.sh: zRAM/sysctls;
│                             # power.sh (swapfile + solo suspensión), podman.sh,
│                             # linger, timeshift.sh
├── scripts/                  # Instaladores modulares y mantenimiento
│   ├── devai.sh              # OpenCode, Antigravity y enlace de skills globales
│   ├── virt.sh               # Quickemu + QEMU/KVM (sin daemon)
│   ├── verify.sh             # Diagnóstico de salud (devctl doctor / make verify)
│   ├── update.sh             # APT --only-upgrade + self-updates user-space
│   ├── hyprland.sh           # Instala y enlaza el escritorio
│   ├── hyprland-refresh.sh   # Re-enlaza configs y recarga la sesión (devctl refresh)
│   └── lib/                  # packages.sh, debian.sh, downloads.sh (SHA256)
├── shell/                    # zshrc, gitconfig, tmux, starship, atuin, devctl,
│                             # nvim, yazi, mc, btop, lazydocker, zathura
├── hypr/                     # hyprland.lua, conf/*.lua, scripts/, quickshell/,
│                             # kitty/, fuzzel/, lockscreens/, themes/
│                             # (artefactos Waybar/Rofi/SwayNC/SwayOSD pendientes de poda)
└── ai/skills/workstation/    # Skill global de la estación (enlazada en OpenCode
                              # y Antigravity mediante scripts/devai.sh)
```

## Invariantes que no se negocian

1. **Idempotencia:** todo target debe poder ejecutarse N veces sin romper nada.
   Los enlaces se crean con `ln -sf` / `ln -sfn`; los archivos se escriben solo
   si cambian.
2. **Sin daemons permanentes nuevos.** Podman rootless ya usa systemd de usuario;
   no agregar servicios always-on (ni `libvirtd`, ni servidores de modelos).
3. **Sin IA local.** Los modelos son cloud vía OpenCode (`/connect`) o
   Antigravity; el repo no despliega servidores de inferencia porque no son
   portables entre estaciones y suman mantenimiento.
4. **Paquetes APT siempre en `packages/*.txt`**, nunca hardcodeados en un script
   (salvo casos dinámicos ya existentes, como Chrome o Neovim).
5. **Instaladores remotos** (OpenCode, Antigravity, Zed, etc.) se ejecutan con
   `run_with_zshrc_guard` para que no ensucien `shell/zshrc`.
6. **No tocar** claves SSH, `gh auth`, `chsh`, linger ni
   registros de Podman desde `update.sh`.
7. **Secretos fuera del repo:** `~/.config/opencode/service.json`,
   `~/.config/opencode/auth.json`, `~/.pi/agent/auth.json`, credenciales de
   `~/.gemini/`, `.env*`.
8. **Configs locales por máquina** van fuera de Git (`hypr/conf/local.lua`,
   `hypr/conf/webapps.lua`, `~/.config/quickshell/local.json`,
   `~/.config/git/local.gitconfig`).
9. **Canal APT siempre `testing` para workstations:** nunca fijar un codename
   (`forky`, `trixie`, etc.) en fuentes APT ni en `preseed.cfg`; el perfil de
   servidor (`preseed-server.cfg`) permanece independiente en Debian Stable.
10. **Quickshell como stack único del escritorio:** toda nueva interfaz, menú,
    widget, notificación, OSD o tema se desarrolla en `hypr/quickshell/`
    consumiendo los tokens de `Theme.qml` (y sincronizando `kitty`, `fuzzel`,
    `hyprlock`, `editorial.colors.conf` y TUIs vía `hypr/scripts/theme-switch.sh`).
    No introducir nuevas dependencias ni cambios de paridad en el stack legado
    (`waybar`, `rofi`, `swaync`, `swayosd`, `hyprbars`, `desktop-widgets-gtk.py`).
    La lógica de sistema compartida sigue viviendo en `hypr/scripts/*.sh`.

## Flujos típicos

### Agregar un paquete APT
1. Agregarlo al manifiesto correcto en `packages/`.
2. Si es del host, `host/setup.sh` lo toma; si es opcional, `apt-optional.txt`
   lo actualiza con `--only-upgrade`.
3. Verificar con `make verify`.

### Agregar un script o comando
- Scripts de usuario: `scripts/<nombre>.sh`, `chmod +x`, target en `Makefile`
  (agregar a `.PHONY` y a `help`).
- Scripts de Hyprland: `hypr/scripts/<nombre>.sh`. Se enlazan solos con
  `make hyprland` o `make refresh`.
- Lógica compartida: `scripts/lib/` o `shell/devctl`.

### Cambiar un atajo, panel o tema
- Atajos: `hypr/conf/keybinds.lua` (usar `mod = "SUPER"` y API `hl.bind` / `hl.dsp.*`).
- Shell y popups (Quickshell): `hypr/quickshell/*.qml` (`shell.qml`, `Theme.qml`,
  `BarWindow.qml`, `DashboardPopup.qml`, `AppearancePopup.qml`,
  `NotificationCenter.qml`, `OsdWindow.qml`, `DesktopWidgetsWindow.qml`, etc.).
- Wrappers de control (`hypr/scripts/`): `launcher-toggle.sh`, `dashboard-toggle.sh`,
  `overview-toggle.sh`, `appearance-toggle.sh`, `notifications-toggle.sh`,
  `clipboard.sh`, `powermenu.sh`, `osd.sh`, `theme-switch.sh`.
- Después: `make refresh` (re-enlaza y recarga Hyprland y Quickshell).

### Agregar una guía de ayuda
- Crear `docs/manuales/<tema>.md` (minúsculas, sin prefijo `MANUAL-`).
- El título de la primera línea (`# ...`) se usa como nombre en el menú.
- Aparece automáticamente en la pestaña **Ayuda** del Centro Unificado y
  en `hypr/scripts/manuals.sh` (`list`, `menu`, `open <id>`); no hay que
  registrar nada en scripts ni configuración.
- Después de agregarlo: `devctl refresh` si faltan symlinks de scripts.

### Agregar una skill global de IA
- Crear `ai/skills/<id>/SKILL.md` con frontmatter YAML (`name` y `description`).
- Redactarla agnóstica al agente (sirve tanto para OpenCode como Antigravity).
- Ejecutar `make devai` para enlazarla en `~/.config/opencode/skills/` y en las
  rutas globales de Antigravity (`~/.gemini/config/skills/` y perfiles activos).

### Ajustar memoria o swap
- zRAM y sysctls: `host/memory.sh` (`make memory`); estado sin root: `devctl memory`.
- Swapfile colchón y hibernación: `host/power.sh` (`make power`).
- El layout soportado es **ext4 + Timeshift (rsync)**; btrfs/snapper no es el
  camino por defecto. Ver `docs/memory-swap-policy.md`.

### Actualizar o diagnosticar (centro de mando diario: `devctl`)
- `devctl doctor` (`make verify`): sintaxis, ShellCheck, manifiestos, drivers,
  symlinks, Podman, skills de IA, keyring y errores de Hyprland.
- `devctl status`: resumen rápido local (repo, perfil, tema, Hyprland, Podman, IA).
- `devctl update` (`make update`): APT `--only-upgrade` + herramientas
  user-space + Flatpak (en Testing avisa si quedan paquetes retenidos para
  `sudo apt full-upgrade` manual revisado por `apt-listbugs`).
- `devctl refresh` / `devctl sync`: re-enlaza y recarga Hyprland y el
  stack UI activo (`sync` hace `git pull --ff-only` previo).
- `devctl clean` / `devctl clean --deep`: limpieza estándar o profunda de APT,
  huérfanos, logs y cachés.
- `devctl memory`: estado de zRAM, swap y sysctls (sin root).
- `devctl theme` / `devctl webapp` / `devctl ai`: operación
  cotidiana del escritorio desde cualquier ruta.

## Convenciones de código

- Bash estricto: `#!/usr/bin/env bash`, `set -euo pipefail`.
- Scripts de usuario **no** se ejecutan como root; usan `sudo -n true` y avisan
  si falta elevación (ver `scripts/tooling.sh` y `scripts/virt.sh`).
- Mensajes en español, con `ok()` / `warn()` / `step()` cuando el script ya los
  define.
- Rutas relativas al repo con `SCRIPT_DIR` y `REPO_DIR`; nunca asumir `$PWD`.
- En `hypr/scripts/`, usar `notify-send` y `fuzzel` para dmenus rápidos; usar
  `LC_ALL=C` cuando se parsea salida de `apt-cache policy`.
- Los prompts de Fuzzel que deban cerrarse con toggle vía `toggle-menu.sh`
  coinciden exactamente con el patrón pasado al wrapper.

## Qué NO hacer

- No agregar modelos locales, LlamaFile, GGUF ni servidores de inferencia.
- No instalar GNOME Boxes ni `libvirt` salvo pedido explícito y justificado.
- No reemplazar Podman por Docker ni agregar el daemon de Docker.
- No editar archivos en `~/.config` directamente: editar el repo y `make refresh`.
- No agregar Flatpaks o AppImages sin registrarlos en su manifiesto.
- No ejecutar `make install` para un cambio menor: usar el target específico.
- No commitear credenciales, tokens ni archivos de estado runtime.
- No reformatear ni "mejorar" código ajeno al alcance del pedido.
- No fijar requisitos de hardware (RAM, CPU, GPU, disco) en scripts ni docs:
  el repo se aplica en varias estaciones.
