#!/usr/bin/env bash
set -euo pipefail
dir="${BASH_SOURCE[0]%/*}"
[ "$dir" = "${BASH_SOURCE[0]}" ] && dir="."
exec "$dir/rofi-actions.sh" capturar "$@"
