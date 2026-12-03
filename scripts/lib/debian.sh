#!/usr/bin/env bash
# scripts/lib/debian.sh - Utilidades para identificar suite y codename de Debian.

# Devuelve el codename de Debian (p. ej. "forky") desde /etc/os-release.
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

# Devuelve la suite explícita de Backports (solo aplica a Debian Stable).
debian_backports_suite() {
    local codename
    codename="$(debian_codename)" || return 1
    printf '%s-backports\n' "$codename"
}

# Retorna 0 si el sistema corre Debian Testing (detección dinámica sin codename fijo).
debian_is_testing() {
    local policy="" deb_ver="${DEBIAN_VERSION_FILE:-/etc/debian_version}"
    if command -v apt-cache >/dev/null 2>&1; then
        policy="$(LC_ALL=C apt-cache policy 2>/dev/null || true)"
        if grep -q 'o=Debian,a=testing,' <<<"$policy"; then
            return 0
        fi
    fi
    if [ -r "$deb_ver" ] && grep -qE '/sid$' "$deb_ver"; then
        return 0
    fi
    return 1
}

# Retorna 0 si el sistema corre Debian Stable.
debian_is_stable() {
    local policy="" deb_ver="${DEBIAN_VERSION_FILE:-/etc/debian_version}"
    if command -v apt-cache >/dev/null 2>&1; then
        policy="$(LC_ALL=C apt-cache policy 2>/dev/null || true)"
        if grep -q 'o=Debian,a=stable,' <<<"$policy"; then
            return 0
        fi
    fi
    if [ -r "$deb_ver" ] && grep -qE '^[0-9]+\.[0-9]+' "$deb_ver"; then
        return 0
    fi
    return 1
}

# Imprime la suite Debian detectada: "testing", "stable" o "unknown".
debian_suite() {
    if debian_is_testing; then
        printf 'testing\n'
    elif debian_is_stable; then
        printf 'stable\n'
    else
        printf 'unknown\n'
    fi
}

# Retorna 0 si las fuentes APT activas apuntan al canal rolling "testing"
# (en lugar de fijar un codename concreto como forky o trixie).
debian_sources_tracks_testing() {
    local sources_d="${APT_SOURCES_D:-/etc/apt/sources.list.d}"
    local sources_list="${APT_SOURCES_LIST:-/etc/apt/sources.list}"

    if [ -r "$sources_d/debian.sources" ] && \
       grep -vE '^[[:space:]]*(#|$)' "$sources_d/debian.sources" | grep -qE '^Suites:.*\btesting\b'; then
        return 0
    fi
    if [ -r "$sources_list" ] && \
       grep -vE '^[[:space:]]*(#|$)' "$sources_list" | grep -qE '^[[:space:]]*deb(-src)?[[:space:]]+[^#]*[[:space:]]testing([[:space:]]|$)'; then
        return 0
    fi
    return 1
}
