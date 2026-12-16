#!/usr/bin/env bash
# scripts/clean-system.sh - Limpieza profunda e higienización post-upgrade en Debian.
#
# Diseñado para purgar residuos dejados por actualizaciones de Debian Stable:
#   1. Purga configuraciones residuales (paquetes desinstalados en estado 'rc' de dpkg).
#   2. Purga dependencias huérfanas con autoremove --purge.
#   3. Limpieza de paquetes huérfanos con deborphan si está disponible.
#   4. Vaciado de caché local de paquetes APT (/var/cache/apt/archives).
#   5. Compactación de registros y logs de systemd journal (vacuum).
#   6. Limpieza de temporales en espacio de usuario.
#   7. Purga de metadatos GVFS (~/.local/share/gvfs-metadata) para mitigar bucles
#      de 100% CPU/temperatura en gvfsd-metadata sin deshabilitar el servicio.
#
# ADVERTENCIA (gvfs-metadata): Esta es una mitigación (Enfoque 2). Si el problema
# de CPU/temperatura asociado a gvfsd-metadata vuelve a repetirse, se debe optar
# por el Enfoque 1: enmascarar gvfs-metadata.service en scripts/hyprland.sh y
# scripts/hyprland-refresh.sh.
set -euo pipefail

log() { echo -e "\n==> $1"; }
ok()  { echo "  ✔ $1"; }
warn(){ echo "  ⚠️ $1"; }

# 1. Tareas con privilegios de root (APT / dpkg / systemd)
clean_root() {
    log "1. Purgando archivos de configuración residuales (estado 'rc' en dpkg)..."
    local rc_pkgs
    rc_pkgs=$(dpkg -l 2>/dev/null | awk '/^rc/ {print $2}' || true)
    if [ -n "$rc_pkgs" ]; then
        echo "  Paquetes residuales encontrados:"
        echo "$rc_pkgs" | sed 's/^/    - /'
        # shellcheck disable=SC2086
        dpkg --purge $rc_pkgs 2>/dev/null || warn "Algunos paquetes no pudieron ser purgados."
        ok "Configuraciones residuales eliminadas."
    else
        ok "Sin configuraciones residuales pendientes."
    fi

    log "2. Purgando dependencias y paquetes huérfanos (autoremove --purge)..."
    apt-get autoremove --purge -y 2>/dev/null || warn "autoremove devolvió advertencias."
    ok "Dependencias huérfanas purgadas."

    log "3. Verificando librerías y paquetes huérfanos (deborphan)..."
    if command -v deborphan &>/dev/null; then
        local orphan_pkgs
        orphan_pkgs=$(deborphan --guess-all 2>/dev/null || true)
        if [ -n "$orphan_pkgs" ]; then
            echo "  Librerías huérfanas detectadas:"
            echo "$orphan_pkgs" | sed 's/^/    - /'
            echo "$orphan_pkgs" | xargs -r apt-get purge -y || warn "Error al purgar paquetes de deborphan."
            ok "Librerías huérfanas eliminadas."
        else
            ok "No se detectaron librerías huérfanas."
        fi
    else
        ok "deborphan no instalado (opcional, omitido)."
    fi

    log "4. Limpiando caché local de descargas APT..."
    apt-get clean
    ok "Caché de paquetes vaciada."

    log "5. Compactando registros del sistema (journalctl vacuum)..."
    if command -v journalctl &>/dev/null; then
        journalctl --vacuum-time=3d 2>/dev/null || true
        ok "Logs del sistema compactados a los últimos 3 días."
    fi
}

# 2. Tareas en espacio de usuario
clean_user() {
    local target_user target_home gvfs_dir
    if [ "$EUID" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        target_user="$SUDO_USER"
        target_home="$(getent passwd "$target_user" | cut -d: -f6 2>/dev/null || true)"
        target_home="${target_home:-$HOME}"
    else
        target_user="${USER:-$(id -un)}"
        target_home="$HOME"
    fi

    log "6. Limpiando temporales en espacio de usuario..."
    rm -rf "$target_home/.oh-my-zsh.tmp" 2>/dev/null || true
    rm -rf "$target_home/.cache/thumbnails" 2>/dev/null || true
    ok "Temporales de usuario limpios."

    # Mitigación térmica (Enfoque 2): gvfsd-metadata puede entrar en bucle de 100% CPU
    # cuando ~/.local/share/gvfs-metadata se corrompe. Detenemos el servicio y purgamos
    # la base sin deshabilitarlo para que D-Bus la regenere limpia bajo demanda.
    # ADVERTENCIA: Si esto no evita nuevos incidentes de temperatura/CPU, pasar al
    # Enfoque 1 y enmascarar gvfs-metadata.service (ver scripts/hyprland.sh).
    log "7. Purgando almacén de metadatos GVFS (mitigación gvfsd-metadata)..."
    if [ "$EUID" -ne 0 ] && command -v systemctl >/dev/null 2>&1; then
        systemctl --user stop gvfs-metadata.service 2>/dev/null || true
    fi
    pkill -u "$target_user" -x gvfsd-metadata 2>/dev/null || true
    gvfs_dir="${XDG_DATA_HOME:-$target_home/.local/share}/gvfs-metadata"
    if [ -e "$gvfs_dir" ]; then
        rm -rf "$gvfs_dir" 2>/dev/null || true
        ok "Metadatos GVFS purgados ($gvfs_dir)."
    else
        ok "Sin metadatos GVFS residuales ($gvfs_dir)."
    fi
}

echo "================================================================="
echo "==> Limpieza Profunda del Sistema Debian (Post-Upgrade)"
echo "================================================================="

if [ "${1:-}" = "--root-only" ]; then
    if [ "$EUID" -eq 0 ]; then
        clean_root
        exit 0
    fi
    warn "Se requieren privilegios de root para ejecutar --root-only."
    exit 1
fi

if [ "$EUID" -eq 0 ]; then
    clean_root
    clean_user
else
    can_sudo=0
    if sudo -n true 2>/dev/null; then
        can_sudo=1
    elif sudo -v 2>/dev/null; then
        can_sudo=1
    fi

    if [ "$can_sudo" -eq 1 ]; then
        sudo bash "$0" --root-only
    else
        warn "Sin elevación sudo disponible en este entorno: ejecutando tareas de limpieza en user-space."
        warn "Para ejecutar la purga completa a nivel sistema, corre: sudo bash scripts/clean-system.sh"
    fi
    clean_user
fi

echo -e "\n================================================================="
echo "✔ Limpieza finalizada."
echo "================================================================="
