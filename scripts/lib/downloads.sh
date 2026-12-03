#!/usr/bin/env bash
# scripts/lib/downloads.sh - Verificación de integridad SHA256 para descargas externas.

# Verifica el SHA256 de un archivo local consultando una o más URLs de checksums.
# Uso: verify_sha256_url <archivo_local> <nombre_asset> <url_checksum_1> [url_checksum_2 ...]
#   - Retorna 0 si el hash coincide o si upstream no publica checksum oficial (aviso).
#   - Retorna 1 si el hash esperado no coincide con el archivo descargado.
verify_sha256_url() {
    local local_file="$1"
    local asset_name="$2"
    shift 2

    if [ ! -r "$local_file" ]; then
        echo "  ✘ Archivo a verificar no legible: $local_file" >&2
        return 1
    fi

    if ! command -v sha256sum >/dev/null 2>&1; then
        echo "  ⚠️ sha256sum no disponible; omitiendo verificación SHA256 de $asset_name." >&2
        return 0
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "  ⚠️ curl no disponible; omitiendo verificación SHA256 de $asset_name." >&2
        return 0
    fi

    local url tmp_sum expected="" actual=""
    for url in "$@"; do
        [ -n "$url" ] || continue
        tmp_sum=$(mktemp)
        if curl -fsSL "$url" -o "$tmp_sum" 2>/dev/null && [ -s "$tmp_sum" ]; then
            expected=$(awk -v asset="$asset_name" '
                {
                    gsub(/\r/, "")
                    sub(/^[[:space:]]+/, "")
                    sub(/[[:space:]]+$/, "")
                    if ($0 == "" || $0 ~ /^#/) next
                    n = split($0, parts, /[[:space:]]+/)
                    hash = tolower(parts[1])
                    if (hash !~ /^[0-9a-f]{64}$/) next
                    valid_lines++
                    if (n == 1) {
                        single_hashes++
                        single_hash = hash
                        next
                    }
                    file = parts[2]
                    sub(/^\*/, "", file)
                    sub(/^\.\//, "", file)
                    base = file
                    sub(/^.*\//, "", base)
                    if (file == asset || base == asset) {
                        print hash
                        found = 1
                        exit 0
                    }
                }
                END {
                    if (!found && valid_lines == 1 && single_hashes == 1) {
                        print single_hash
                    }
                }
            ' "$tmp_sum")
            rm -f "$tmp_sum"
            [ -n "$expected" ] && break
        else
            rm -f "$tmp_sum"
        fi
    done

    if [ -z "$expected" ]; then
        echo "  ⚠️ Sin archivo de checksum oficial para $asset_name; continuando sin verificación SHA256."
        return 0
    fi

    actual=$(sha256sum "$local_file" | awk '{print tolower($1)}')
    if [ "$actual" != "$expected" ]; then
        echo "  ✘ Error de integridad SHA256 para $asset_name (esperado: $expected, obtenido: $actual)" >&2
        return 1
    fi

    echo "  ✔ SHA256 verificado ($asset_name)"
    return 0
}
