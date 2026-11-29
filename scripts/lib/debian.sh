#!/usr/bin/env bash
# scripts/lib/debian.sh - Utilidades para identificar codename y suite de Debian.

# Devuelve el codename de Debian (p. ej. "trixie") desde /etc/os-release.
debian_codename() {
    local os_release="${OS_RELEASE_FILE:-/etc/os-release}"
    local codename=""

    if [ -r "$os_release" ]; then
        codename=$(awk -F= '/^VERSION_CODENAME=/{gsub(/["'\''[:space:]]/, "", $2); print $2; exit}' "$os_release")
    fi

    if [ -z "$codename" ]; then
        echo "ERROR: No se pudo determinar VERSION_CODENAME desde $os_release" >&2
        return 1
    fi

    printf '%s\n' "$codename"
}

# Devuelve la suite explícita de Backports (p. ej. "trixie-backports").
debian_backports_suite() {
    local codename
    codename="$(debian_codename)" || return 1
    printf '%s-backports\n' "$codename"
}
