# Runbook: migración in-place de Debian Stable (`trixie`) a Debian Testing (rolling)

Guía paso a paso para migrar una estación existente de **Debian 13 (`trixie` + `trixie-backports`)** a **Debian Testing (`Suites: testing` rolling permanente)** con **Hyprland 0.57+ Lua** (rama `testing` por defecto, o rama `testing-quickshell` para pruebas con Quickshell).

> **Alcance:** solo workstations. Los servidores permanecen siempre en Debian Stable ([`preseed-server.cfg`](../preseed-server.cfg)).

---

## 1. Preparación y respaldo (en GNOME fallback, NO en Hyprland)

1. Creá un snapshot de respaldo con Timeshift antes de tocar APT:
   ```bash
   sudo timeshift --create --comments "Pre-Testing $(date +%F)" --tags O
   ```
2. Respaldá tus overrides locales por si querés consultarlos tras el salto a Lua:
   ```bash
   mkdir -p ~/backup-hypr-stable
   cp -a ~/.config/hypr/conf/local.conf ~/.config/hypr/conf/webapps.conf ~/backup-hypr-stable/ 2>/dev/null || true
   ```
3. **Cerrá sesión de Hyprland** y entrá en **GNOME** en GDM (o en una TTY), para no actualizar el compositor mientras está en ejecución.

---

## 2. Pasar fuentes APT a `Suites: testing` (rolling permanente)

> **Importante:** usar `testing` (y **no** fijar `forky`) garantiza que la estación siga en el canal rolling continuo de Debian Testing.

1. Eliminá `debian-backports.sources` heredado de Stable:
   ```bash
   sudo rm -f /etc/apt/sources.list.d/debian-backports.sources
   ```
2. Reescribí `/etc/apt/sources.list.d/debian.sources` en formato DEB822 canónico (`testing` + `testing-security`; en Testing no se usa `testing-updates`):
   ```bash
   sudo tee /etc/apt/sources.list.d/debian.sources >/dev/null <<'EOF'
   Types: deb
   URIs: http://deb.debian.org/debian/
   Suites: testing
   Components: main contrib non-free non-free-firmware
   Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

   Types: deb
   URIs: http://security.debian.org/debian-security/
   Suites: testing-security
   Components: main contrib non-free non-free-firmware
   Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
   EOF
   ```
   *(Si existía un `/etc/apt/sources.list` no vacío, vacialo o respaldalo para evitar fuentes duplicadas.)*
3. Verificá que no queden referencias a `trixie` ni `backports` en `/etc/apt/`:
   ```bash
   grep -rniE 'trixie|backports' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null || echo "Fuentes limpias"
   ```

---

## 3. Upgrade del sistema en dos fases

```bash
sudo apt update
sudo apt install -y apt-listbugs
sudo apt upgrade --without-new-pkgs
sudo apt full-upgrade
```

- Revisá con atención las alertas de `apt-listbugs` y el resumen de paquetes antes de confirmar `full-upgrade`.
- **Si la estación usa GPU NVIDIA propietaria** (p. ej. Pascal GTX 1050 Ti con rama `550`), verificá antes de reiniciar que DKMS haya compilado el módulo para el nuevo kernel:
  ```bash
  dkms status
  ```
- Verificá que no queden errores en `dpkg` y reiniciá entrando de nuevo en **GNOME**:
  ```bash
  sudo dpkg --audit
  sudo reboot
  ```

---

## 4. Desplegar el escenario elegido en `~/.dotfiles`

### Escenario B (recomendado, rama `testing`: Waybar + Rofi 2.0 + SwayNC + SwayOSD)

```bash
cd ~/.dotfiles
git fetch origin
git checkout testing
make host
make power
make hyprland
make shell
make refresh
```

Opcional: purgar los paquetes Qt/Quickshell heredados de Trixie si no vas a usar el Escenario A:
```bash
sudo apt purge -y quickshell qt5ct qt6ct qtwayland5 gnome-themes-extra 2>/dev/null || true
rm -rf ~/.config/qt6ct ~/.config/quickshell
devctl clean --deep
```

### Escenario A (pruebas, rama `testing-quickshell`: Quickshell + Hyprland 0.57 Lua)

Para probar el escritorio Quickshell sobre la misma base Debian Testing:
```bash
cd ~/.dotfiles
git checkout testing-quickshell
make host
make power
make hyprland
make shell
make refresh
```

---

## 5. Migrar overrides locales (`.conf` → `.lua`)

1. Aplicá o regenerá tu perfil local:
   ```bash
   devctl profile auto --force   # o: devctl profile desktop / laptop
   ```
2. Si tenías monitores o escalas personalizadas en `~/backup-hypr-stable/local.conf`, pasalos a `~/.config/hypr/conf/local.lua` con sintaxis `hl.monitor(...)`, o generá bloques sugeridos con:
   ```bash
   ~/.config/hypr/scripts/monitor-scale.sh --lua
   ```
3. Si tenías Web Apps en `webapps.conf`, recrealas con `devctl webapp menu` para que se generen en `~/.config/hypr/conf/webapps.lua`.

---

## 6. Validación final en sesión Hyprland

1. Cerrá la sesión de GNOME y elegí **Hyprland** en GDM.
2. En una terminal (`Super+Return`), verificá:
   ```bash
   devctl status
   devctl doctor
   hyprctl configerrors
   ```
3. Cuando todo esté verificado, podés borrar `~/backup-hypr-stable`.

## Rollback rápido

- **Fallback inmediato de escritorio:** en GDM elegí **GNOME** (permanece stock y sin extensiones).
- **Restauración completa a Stable:** `sudo timeshift --restore` y `git -C ~/.dotfiles checkout main`.
