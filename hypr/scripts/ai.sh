#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/ai.sh - IA integrada en Hyprland (OpenCode CLI / Antigravity CLI).
#
# Acciones rápidas sobre selección, portapapeles, pipes y repo Git activo, sin
# daemons automáticos ni modelos locales. El motor activo se elige con
# AI_BACKEND=opencode|agy, `~/.config/opencode/ai-backend.json` /
# `~/.config/quickshell/local.json` (.aiBackend) o `ai.sh backend`.
#
# Uso:
#   ai.sh menu        # abrir menú de acciones (Quickshell Dev & IA o fuzzel)
#   ai.sh open        # abrir TUI del motor activo en el repo (Super+Shift+I)
#   ai.sh explain     # explicar selección primaria o portapapeles (Super+Ctrl+I)
#   ai.sh ask [texto] # preguntar (prompt rápido con streaming y continuación, o CLI/stdin)
#   ai.sh ask-tui     # preguntar abriendo TUI ligera (Hydrogen Low / opencode mini)
#   ai.sh error|summarize|translate|window|image|diff|commit
#   ai.sh backend [opencode|agy|toggle|status]  # motor activo
#   ai.sh model [status|hydrogen|hydrogen-low|hydrogen-medium|hydrogen-high|default|<id>]
#   ai.sh service start|stop|toggle|status      # servicio de fondo opcional de OpenCode
#   ai.sh __run <mode> <title> <prompt-file> [attach]   # interno
#
# En OpenCode usa `--standalone` por defecto y reutiliza el servicio de fondo
# solo si ya está activo. En Antigravity (`agy`) usa por defecto los modelos
# Hydrogen (`gemini-4-hydrogen-low` / `gemini-4-hydrogen-medium`) y
# `--disable-slash-commands` (con fallback a OpenCode para imágenes).
# Los nombres `flash*` se aceptan como alias heredados de `hydrogen*`.
# ==============================================================================
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
DOTFILES="${DOTFILES_DIR:-$HOME/.dotfiles}"
LOCAL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/ai-backend.json"
QS_LOCAL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/local.json"
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/fnm:/usr/local/bin:$PATH"

# shellcheck source=hypr/scripts/lib-desktop.sh
[ -r "$SCRIPT_DIR/lib-desktop.sh" ] && source "$SCRIPT_DIR/lib-desktop.sh"

_CLEANUP_FILES=()
register_cleanup() {
    local f
    for f in "$@"; do
        if [ -n "$f" ]; then
            _CLEANUP_FILES+=("$f")
        fi
    done
}

cleanup_tmp() {
    if [ "${#_CLEANUP_FILES[@]}" -gt 0 ]; then
        rm -rf "${_CLEANUP_FILES[@]}" 2>/dev/null || true
    fi
}
trap cleanup_tmp EXIT HUP INT TERM

notify() {
    command -v notify-send >/dev/null 2>&1 &&
        notify-send -a "IA" "$@" 2>/dev/null || true
}

die() { notify "IA" "$1"; echo "$1" >&2; exit 1; }

require_terminal() {
    if ! command -v kitty >/dev/null 2>&1; then
        die "No se encontró kitty para mostrar el resultado."
    fi
}

require_opencode() {
    command -v opencode >/dev/null 2>&1 ||
        die "OpenCode no está instalado (ejecutá 'make devai')."
}

require_agy() {
    command -v agy >/dev/null 2>&1 ||
        die "Antigravity CLI (agy) no está instalado (ejecutá 'make devai')."
}

read_stdin() {
    if [ ! -t 0 ] && { [ -p /dev/stdin ] || [ -f /dev/stdin ]; }; then
        cat
    fi
}

clipboard_text() {
    if command -v wl-paste >/dev/null 2>&1; then
        wl-paste --no-newline 2>/dev/null || true
    elif command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -o 2>/dev/null || true
    fi
}

primary_or_clipboard_text() {
    local text=""
    if command -v wl-paste >/dev/null 2>&1; then
        text="$(wl-paste --primary --no-newline 2>/dev/null || true)"
    elif command -v xclip >/dev/null 2>&1; then
        text="$(xclip -selection primary -o 2>/dev/null || true)"
    fi
    if [ -n "${text//[[:space:]]/}" ]; then
        printf '%s' "$text"
        return 0
    fi
    clipboard_text
}

# Detecta el repo Git actual (CLI) o el de la ventana enfocada en Hyprland.
active_git_repo() {
    local top=""
    top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    if [ -n "$top" ]; then
        printf '%s\n' "$top"
        return 0
    fi

    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        local pid cpid candidate
        pid="$(hyprctl activewindow -j 2>/dev/null | jq -r '.pid // empty' 2>/dev/null || true)"
        if [[ "$pid" =~ ^[0-9]+$ ]]; then
            for cpid in $(pgrep -P "$pid" 2>/dev/null || true) "$pid"; do
                candidate="$(readlink -f "/proc/$cpid/cwd" 2>/dev/null || true)"
                [ -d "$candidate" ] || continue
                top="$(git -C "$candidate" rev-parse --show-toplevel 2>/dev/null || true)"
                if [ -n "$top" ]; then
                    printf '%s\n' "$top"
                    return 0
                fi
            done
        fi
    fi

    return 1
}

# Servicio de fondo de OpenCode: `service_running` detecta por proceso sin
# levantar el binario; `service_url` consulta la URL solo si está corriendo.
service_running() {
    pgrep -u "${USER:-$(id -un)}" -f '(^|/)opencode[[:space:]]+serve[[:space:]]+--service([[:space:]]|$)' >/dev/null 2>&1
}

service_url() {
    service_running || return 1
    command -v opencode >/dev/null 2>&1 || return 1
    local status
    status="$(opencode service status 2>/dev/null | head -n1 | tr -d '\r' || true)"
    [[ "$status" =~ ^https?:// ]] || return 1
    printf '%s\n' "$status"
}

signal_waybar_ai() {
    pkill -RTMIN+9 waybar 2>/dev/null || true
    if command -v qs >/dev/null 2>&1 && pgrep -x qs >/dev/null 2>&1; then
        qs ipc call system refresh >/dev/null 2>&1 || true
    fi
}

normalize_backend() {
    local b="${1:-}"
    b="${b,,}"
    case "$b" in
        agy|antigravity) printf 'agy\n' ;;
        *) printf 'opencode\n' ;;
    esac
}

_read_json_key() {
    local file="$1" key="$2"
    [ -f "$file" ] || return 0
    if command -v jq >/dev/null 2>&1; then
        jq -r --arg k "$key" '.[$k] // empty' "$file" 2>/dev/null || true
    elif command -v python3 >/dev/null 2>&1; then
        python3 -c 'import json,sys; d=json.load(open(sys.argv[1],encoding="utf-8")); v=d.get(sys.argv[2],""); print("" if v is None else v)' "$file" "$key" 2>/dev/null || true
    fi
}

read_local_config_key() {
    local key="$1" primary="" secondary="" val=""
    if [ -f "$LOCAL_CONFIG" ] && [ -f "$QS_LOCAL_CONFIG" ]; then
        if [ "$QS_LOCAL_CONFIG" -nt "$LOCAL_CONFIG" ]; then
            primary="$QS_LOCAL_CONFIG"
            secondary="$LOCAL_CONFIG"
        else
            primary="$LOCAL_CONFIG"
            secondary="$QS_LOCAL_CONFIG"
        fi
    elif [ -f "$LOCAL_CONFIG" ]; then
        primary="$LOCAL_CONFIG"
    elif [ -f "$QS_LOCAL_CONFIG" ]; then
        primary="$QS_LOCAL_CONFIG"
    fi

    if [ -n "$primary" ]; then
        val="$(_read_json_key "$primary" "$key")"
    fi
    if [ -n "$val" ]; then
        printf '%s\n' "$val"
        return 0
    fi
    if [ -n "$secondary" ]; then
        val="$(_read_json_key "$secondary" "$key")"
        [ -n "$val" ] && printf '%s\n' "$val"
    fi
}

write_local_config_key() {
    local key="$1" val="$2" target
    for target in "$LOCAL_CONFIG" "$QS_LOCAL_CONFIG"; do
        python3 - "$target" "$key" "$val" <<'PY'
import json, os, sys
p, k, v = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(os.path.dirname(p), exist_ok=True)
try:
    with open(p, encoding="utf-8") as f:
        d = json.load(f)
    if not isinstance(d, dict):
        d = {}
except Exception:
    d = {}
d[k] = v
tmp = p + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
os.replace(tmp, p)
PY
    done
}

resolve_backend() {
    if [ -n "${AI_BACKEND:-}" ]; then
        normalize_backend "$AI_BACKEND"
        return 0
    fi
    normalize_backend "$(read_local_config_key aiBackend)"
}

AGY_MODEL_HYDROGEN_LOW="gemini-4-hydrogen-low"
AGY_MODEL_HYDROGEN_MEDIUM="gemini-4-hydrogen-medium"
AGY_MODEL_HYDROGEN_HIGH="gemini-4-hydrogen-high"

normalize_agy_model_pref() {
    local pref="${1:-}" lower
    lower="${pref,,}"
    case "$lower" in
        ""|auto|hydrogen|flash) printf 'hydrogen\n' ;;
        hydrogen-low|low|flash-low) printf 'hydrogen-low\n' ;;
        hydrogen-medium|hydrogen-med|medium|med|flash-medium|flash-med) printf 'hydrogen-medium\n' ;;
        hydrogen-high|high|flash-high) printf 'hydrogen-high\n' ;;
        default|pro) printf 'default\n' ;;
        *) printf '%s\n' "$pref" ;;
    esac
}

resolve_agy_model_pref() {
    if [ -n "${AI_AGY_MODEL:-}" ]; then
        printf '%s\n' "$AI_AGY_MODEL"
        return 0
    fi
    if [ -n "${AI_MODEL:-}" ] && [[ "$AI_MODEL" != opencode/* ]]; then
        printf '%s\n' "$AI_MODEL"
        return 0
    fi
    local val
    val="$(read_local_config_key aiAgyModel)"
    printf '%s\n' "${val:-hydrogen}"
}

agy_model_label() {
    case "$(normalize_agy_model_pref "${1:-}")" in
        hydrogen)        printf 'Hydrogen (auto)\n' ;;
        hydrogen-low)    printf 'Hydrogen Low\n' ;;
        hydrogen-medium) printf 'Hydrogen Med\n' ;;
        hydrogen-high)   printf 'Hydrogen High\n' ;;
        default)         printf 'Default (Pro)\n' ;;
        *)               printf '%s\n' "$1" ;;
    esac
}

next_agy_model_pref() {
    case "$(normalize_agy_model_pref "${1:-}")" in
        hydrogen)        printf 'hydrogen-low\n' ;;
        hydrogen-low)    printf 'hydrogen-medium\n' ;;
        hydrogen-medium) printf 'hydrogen-high\n' ;;
        hydrogen-high)   printf 'default\n' ;;
        *)               printf 'hydrogen\n' ;;
    esac
}

agy_model_for_mode() {
    local mode="$1" pref
    pref="$(normalize_agy_model_pref "$(resolve_agy_model_pref)")"
    case "$pref" in
        default)
            printf '\n'
            ;;
        hydrogen-low)
            printf '%s\n' "$AGY_MODEL_HYDROGEN_LOW"
            ;;
        hydrogen-medium)
            printf '%s\n' "$AGY_MODEL_HYDROGEN_MEDIUM"
            ;;
        hydrogen-high)
            printf '%s\n' "$AGY_MODEL_HYDROGEN_HIGH"
            ;;
        hydrogen)
            case "$mode" in
                error|diff) printf '%s\n' "$AGY_MODEL_HYDROGEN_MEDIUM" ;;
                ask|explain|summarize|translate|commit|*) printf '%s\n' "$AGY_MODEL_HYDROGEN_LOW" ;;
            esac
            ;;
        *)
            printf '%s\n' "$pref"
            ;;
    esac
}

agy_effort_for_mode() {
    local mode="$1" pref
    if [ -n "${AI_AGY_EFFORT:-}" ]; then
        printf '%s\n' "$AI_AGY_EFFORT"
        return 0
    fi
    pref="$(normalize_agy_model_pref "$(resolve_agy_model_pref)")"
    case "$pref" in
        hydrogen-high)   printf 'high\n' ;;
        hydrogen-medium) printf 'medium\n' ;;
        hydrogen)
            case "$mode" in
                error|diff) printf 'medium\n' ;;
                *)          printf 'low\n' ;;
            esac
            ;;
        *)
            printf 'low\n'
            ;;
    esac
}

# Modelo configurado en OpenCode (~/.config/opencode/opencode.json).
# Se usa como default para texto y código, de modo que cambiar el modelo en la
# configuración no quede pisado por un id hardcodeado en este script.
opencode_config_model() {
    local cfg="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/opencode.json"
    [ -f "$cfg" ] || cfg="$DOTFILES/ai/opencode/opencode.json"
    [ -f "$cfg" ] || return 0
    if command -v jq >/dev/null 2>&1; then
        jq -r '.model // empty' "$cfg" 2>/dev/null || true
    elif command -v python3 >/dev/null 2>&1; then
        python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8")).get("model", ""))' \
            "$cfg" 2>/dev/null || true
    fi
}

model_for_mode() {
    local mode="$1" cfg_model=""
    if [ -n "${AI_MODEL:-}" ]; then
        printf '%s\n' "$AI_MODEL"
        return 0
    fi
    cfg_model="$(opencode_config_model)"
    case "$mode" in
        window|image)
            printf '%s\n' "${AI_MODEL_VISION:-opencode/nemotron-3.5-super-vl-free}"
            ;;
        diff|commit|error)
            printf '%s\n' "${AI_MODEL_CODE:-${cfg_model:-opencode/deepseek-v4.1-flash-free}}"
            ;;
        ask|explain|summarize|translate|*)
            printf '%s\n' "${AI_MODEL_TEXT:-${cfg_model:-opencode/deepseek-v4.1-flash-free}}"
            ;;
    esac
}

OPENCODE_ARGS=()
OPENCODE_MODEL=""
OPENCODE_TRANSPORT=""

prepare_opencode_run_args() {
    local mode="$1" attach="${2:-}" session_id="${3:-}"
    OPENCODE_ARGS=(run --archived --format json)
    OPENCODE_MODEL="$(model_for_mode "$mode")"

    if service_running; then
        # En OpenCode v2.3.0, omitir --standalone conecta al servicio activo
        # usando sus credenciales gestionadas (evita pedir OPENCODE_PASSWORD).
        OPENCODE_TRANSPORT="servicio cálido"
    else
        OPENCODE_ARGS+=(--standalone)
        OPENCODE_TRANSPORT="standalone"
    fi

    if [ -n "$session_id" ]; then
        OPENCODE_ARGS+=(--session "$session_id")
    fi
    OPENCODE_ARGS+=(--model "$OPENCODE_MODEL")
    if [ -n "$attach" ] && [ -f "$attach" ]; then
        OPENCODE_ARGS+=(--file "$attach")
    fi
}

BACKEND_USED=""
BACKEND_FORMAT=""
BACKEND_LABEL=""
BACKEND_WORK_DIR=""
BACKEND_CMD=()

prepare_backend_cmd() {
    local mode="$1" attach="${2:-}" session_id="${3:-}" requested effort model
    requested="$(resolve_backend)"
    BACKEND_CMD=()
    BACKEND_WORK_DIR=""
    BACKEND_FORMAT="raw"

    if [ "$requested" = "agy" ]; then
        if [ -n "$attach" ] && [ -f "$attach" ]; then
            if command -v opencode >/dev/null 2>&1; then
                prepare_opencode_run_args "$mode" "$attach" "$session_id"
                BACKEND_USED="opencode"
                BACKEND_FORMAT="opencode-json"
                BACKEND_LABEL="opencode · $OPENCODE_MODEL (fallback visión)"
                BACKEND_CMD=(opencode "${OPENCODE_ARGS[@]}")
                return 0
            fi
            notify "IA" "El análisis de imágenes requiere OpenCode (ejecutá 'make devai')."
            echo "El análisis de imágenes requiere OpenCode (ejecutá 'make devai')." >&2
            return 1
        fi

        if ! command -v agy >/dev/null 2>&1; then
            notify "IA" "Antigravity CLI (agy) no está instalado (ejecutá 'make devai')."
            echo "Antigravity CLI (agy) no está instalado (ejecutá 'make devai')." >&2
            return 1
        fi

        model="$(agy_model_for_mode "$mode")"
        effort="$(agy_effort_for_mode "$mode")"
        BACKEND_USED="agy"
        BACKEND_FORMAT="agy-stream-json"
        BACKEND_CMD=(agy --output-format stream-json --disable-slash-commands --effort "$effort")
        if [ -n "$model" ]; then
            BACKEND_CMD+=(--model "$model")
            BACKEND_LABEL="agy · $model (effort=$effort)"
        else
            BACKEND_LABEL="agy · default (effort=$effort)"
        fi
        if [ -n "$session_id" ]; then
            BACKEND_CMD+=(--conversation "$session_id")
        fi
        BACKEND_CMD+=(-p)
        BACKEND_WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ai-agy-wd.XXXXXX")"
        register_cleanup "$BACKEND_WORK_DIR"
        return 0
    fi

    if ! command -v opencode >/dev/null 2>&1; then
        notify "IA" "OpenCode no está instalado (ejecutá 'make devai')."
        echo "OpenCode no está instalado (ejecutá 'make devai')." >&2
        return 1
    fi

    prepare_opencode_run_args "$mode" "$attach" "$session_id"
    BACKEND_USED="opencode"
    BACKEND_FORMAT="opencode-json"
    BACKEND_LABEL="$OPENCODE_MODEL ($OPENCODE_TRANSPORT)"
    BACKEND_CMD=(opencode "${OPENCODE_ARGS[@]}")
    return 0
}

monitor_window_size() {
    local pct_w="$1" pct_h="${2:-$1}"
    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        local mw mh
        read -r mw mh <<<"$(hyprctl monitors -j 2>/dev/null |
            jq -r '.[] | select(.focused) | "\(.width) \(.height)"' 2>/dev/null | head -n1 || true)"
        if [[ "${mw:-}" =~ ^[0-9]+$ ]] && [[ "${mh:-}" =~ ^[0-9]+$ ]]; then
            printf '%sx%s\n' "$((mw * pct_w / 100))" "$((mh * pct_h / 100))"
            return 0
        fi
    fi
    return 1
}

launch_ai_terminal() {
    local title="$1" pct_w="$2" pct_h="$3"
    shift 3

    if ! command -v kitty >/dev/null 2>&1; then
        notify "IA" "No se encontró kitty para mostrar el resultado."
        echo "No se encontró kitty para mostrar el resultado." >&2
        return 1
    fi

    local size w h
    size="$(monitor_window_size "$pct_w" "$pct_h" || true)"
    local -a common_args=(--class=ai-float --title="◈ $title")
    if [ -n "$size" ]; then
        w="${size%x*}"
        h="${size#*x}"
        common_args+=(
            -o remember_window_size=no
            -o "initial_window_width=$w"
            -o "initial_window_height=$h"
        )
    fi

    setsid kitty "${common_args[@]}" -- "$@" >/dev/null 2>&1 </dev/null &
    return 0
}

render_markdown() {
    local file="$1"
    if command -v batcat >/dev/null 2>&1; then
        batcat --language=md --style=plain --paging=never --color=always "$file"
    elif command -v bat >/dev/null 2>&1; then
        bat --language=md --style=plain --paging=never --color=always "$file"
    else
        cat "$file"
    fi
}

run_backend_streaming() {
    local fmt="$1" output_file="$2" err_file="$3" metrics_file="$4" work_dir="$5" stream_flag="$6"
    shift 6
    [ "${1:-}" = "--" ] && shift

    python3 - "$fmt" "$output_file" "$err_file" "$metrics_file" "$work_dir" "$stream_flag" "$@" <<'PY'
import json
import os
import subprocess
import sys
import time

fmt, output_file, err_file, metrics_file, work_dir, stream_flag = sys.argv[1:7]
cmd = sys.argv[7:]
stream = stream_flag == "1"

t0 = time.monotonic()
ttft = None
first_chunk = False
ends_nl = True
session_id = ""
is_tty = sys.stdout.isatty()


def emit_text(text_str, out_f):
    global ttft, first_chunk, ends_nl
    if not text_str:
        return
    data = text_str.encode("utf-8", "replace")
    if not first_chunk:
        ttft = time.monotonic() - t0
        first_chunk = True
        if stream and is_tty:
            sys.stdout.buffer.write(b"\033[1A\033[K")
            sys.stdout.buffer.flush()
    out_f.write(data)
    out_f.flush()
    if stream:
        sys.stdout.buffer.write(data)
        sys.stdout.buffer.flush()
    ends_nl = data.endswith(b"\n")


with open(output_file, "wb") as out_f, open(err_file, "wb") as err_f:
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=err_f,
        cwd=work_dir or None,
    )
    if fmt in ("agy-stream-json", "opencode-json"):
        for raw_line in proc.stdout:
            line = raw_line.decode("utf-8", "replace").strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except Exception:
                continue

            if fmt == "agy-stream-json":
                ev = obj.get("event")
                if ev == "init":
                    session_id = obj.get("conversation_id") or session_id
                elif ev == "step_update":
                    su = obj.get("step_update") or {}
                    session_id = su.get("conversation_id") or session_id
                    if su.get("step_type") == "agent_response":
                        emit_text(su.get("text_delta") or "", out_f)
                elif ev == "result":
                    res = obj.get("result") or {}
                    session_id = res.get("conversation_id") or session_id
                    if not first_chunk and res.get("response"):
                        emit_text(res.get("response") or "", out_f)
                    if res.get("status") != "SUCCESS" and res.get("error"):
                        err_f.write((str(res.get("error")) + "\n").encode("utf-8", "replace"))
                        err_f.flush()
            else:
                session_id = obj.get("sessionID") or session_id
                ev_type = obj.get("type")
                if ev_type == "text":
                    part = obj.get("part") or {}
                    emit_text(part.get("text") or "", out_f)
                elif ev_type == "error":
                    err_obj = obj.get("error") or {}
                    msg = err_obj.get("message") or str(err_obj)
                    if msg:
                        err_f.write((msg + "\n").encode("utf-8", "replace"))
                        err_f.flush()
    else:
        fd = proc.stdout.fileno()
        while True:
            chunk = os.read(fd, 1024)
            if not chunk:
                break
            if not first_chunk:
                ttft = time.monotonic() - t0
                first_chunk = True
                if stream and is_tty:
                    sys.stdout.buffer.write(b"\033[1A\033[K")
                    sys.stdout.buffer.flush()
            out_f.write(chunk)
            out_f.flush()
            if stream:
                sys.stdout.buffer.write(chunk)
                sys.stdout.buffer.flush()
            ends_nl = chunk.endswith(b"\n")

    proc.stdout.close()
    rc = proc.wait()

total = time.monotonic() - t0
if ttft is None:
    ttft = total

if stream:
    if first_chunk and not ends_nl:
        sys.stdout.buffer.write(b"\n")
        sys.stdout.buffer.flush()
    elif not first_chunk and is_tty:
        sys.stdout.buffer.write(b"\033[1A\033[K")
        sys.stdout.buffer.flush()

with open(metrics_file, "w", encoding="utf-8") as mf:
    mf.write(f"{ttft:.2f}|{total:.2f}|{1 if first_chunk else 0}|{session_id}\n")

sys.exit(rc)
PY
}

run_inline() {
    local mode="$1" prompt="$2"
    prepare_backend_cmd "$mode" "" || return 1

    local output err_output metrics_file rc=0 stream_flag=0
    local ttft="0.00" total="0.00" streamed="0" session_id=""
    output="$(mktemp "${TMPDIR:-/tmp}/ai-out.XXXXXX")"
    err_output="$(mktemp "${TMPDIR:-/tmp}/ai-err.XXXXXX")"
    metrics_file="$(mktemp "${TMPDIR:-/tmp}/ai-metrics.XXXXXX")"
    register_cleanup "$output" "$err_output" "$metrics_file"

    [ -t 1 ] && stream_flag=1
    run_backend_streaming "$BACKEND_FORMAT" "$output" "$err_output" "$metrics_file" "$BACKEND_WORK_DIR" "$stream_flag" -- "${BACKEND_CMD[@]}" "$prompt" || rc=$?
    IFS='|' read -r ttft total streamed session_id <"$metrics_file" || true

    if [ "$rc" -ne 0 ]; then
        if [ "${streamed:-0}" != "1" ] && [ -s "$output" ]; then
            cat "$output" >&2
        fi
        if [ -s "$err_output" ]; then
            cat "$err_output" >&2
        fi
        return "$rc"
    fi

    if [ "$stream_flag" -eq 1 ]; then
        case "$mode" in
            commit|translate)
                if [ -s "$output" ] && command -v wl-copy >/dev/null 2>&1; then
                    wl-copy <"$output" 2>/dev/null && printf '\n\033[2m(copiado al portapapeles)\033[0m\n' >&2 || true
                fi
                ;;
        esac
        printf '\n\033[2m⏱ %ss primer token · %ss total · %s\033[0m\n' "${ttft:-0.00}" "${total:-0.00}" "$BACKEND_LABEL" >&2
    else
        cat "$output"
        if [ -s "$output" ] && [ "$(tail -c1 "$output" | wc -l)" -eq 0 ]; then
            printf '\n'
        fi
    fi
}

# Ejecuta el motor activo en una terminal flotante (`ai-float`) y mantiene el resultado en pantalla.
run_in_terminal() {
    local mode="$1" title="$2" prompt="$3" attach="${4:-}"
    local prompt_file
    prompt_file="$(mktemp "${TMPDIR:-/tmp}/ai-prompt.XXXXXX")"
    printf '%s' "$prompt" >"$prompt_file"

    if ! launch_ai_terminal "$title" 72 72 "$SCRIPT_PATH" __run "$mode" "$title" "$prompt_file" "$attach"; then
        rm -f "$prompt_file"
        if [ -n "$attach" ]; then
            rm -f "$attach"
        fi
        exit 1
    fi
}

exec_session_tui() {
    local backend="$1" session_id="$2" start_dir="$3"
    [ -d "$start_dir" ] || start_dir="$HOME"
    if [ "$backend" = "agy" ]; then
        if [ -n "$session_id" ]; then
            exec env -C "$start_dir" agy -r "$session_id"
        fi
        exec env -C "$start_dir" agy
    fi

    local -a oc_cmd=(opencode)
    if ! service_running; then
        oc_cmd+=(--standalone)
    fi
    if [ -n "$session_id" ]; then
        oc_cmd+=(-s "$session_id")
    fi
    oc_cmd+=("$start_dir")
    exec "${oc_cmd[@]}"
}

__run() {
    local mode="$1" title="$2" prompt_file="$3" attach="${4:-}"
    register_cleanup "$prompt_file" "$attach"

    local prompt output err_output metrics_file rc=0 tui_dir
    local ttft="0.00" total="0.00" streamed="0" session_id="" next_session_id=""
    prompt="$(cat "$prompt_file")"
    rm -f "$prompt_file"
    tui_dir="$(active_git_repo || printf '%s\n' "$HOME")"

    output="$(mktemp "${TMPDIR:-/tmp}/ai-out.XXXXXX")"
    err_output="$(mktemp "${TMPDIR:-/tmp}/ai-err.XXXXXX")"
    metrics_file="$(mktemp "${TMPDIR:-/tmp}/ai-metrics.XXXXXX")"
    register_cleanup "$output" "$err_output" "$metrics_file"

    printf '\033[1;36m%s\033[0m\n' "$title"

    while true; do
        rc=0
        : >"$output"
        : >"$err_output"
        : >"$metrics_file"

        if ! prepare_backend_cmd "$mode" "$attach" "$session_id"; then
            printf '\n[Enter para cerrar]'
            read -r _ || true
            exit 1
        fi

        printf '\033[2mConsultando %s...\033[0m\n' "$BACKEND_LABEL"
        run_backend_streaming "$BACKEND_FORMAT" "$output" "$err_output" "$metrics_file" "$BACKEND_WORK_DIR" 1 -- "${BACKEND_CMD[@]}" "$prompt" || rc=$?
        IFS='|' read -r ttft total streamed next_session_id <"$metrics_file" || true
        [ -n "${next_session_id:-}" ] && session_id="$next_session_id"

        if [ "$rc" -ne 0 ]; then
            if [ "${streamed:-0}" != "1" ] && [ -s "$output" ]; then
                cat "$output"
            fi
            if [ -s "$err_output" ]; then
                cat "$err_output" >&2
            fi
            if [ "$BACKEND_USED" = "agy" ]; then
                printf '\n\033[1;31m[Antigravity CLI terminó con estado %s]\033[0m\n' "$rc"
                printf 'Verificá tu sesión ejecutando "agy" en una terminal.\n'
            else
                printf '\n\033[1;31m[OpenCode terminó con estado %s]\033[0m\n' "$rc"
                printf 'Verificá la conexión del proveedor con "/connect" dentro de OpenCode.\n'
            fi
            printf '\n[Enter para cerrar]'
            read -r _ || true
            break
        fi

        case "$mode" in
            commit|translate)
                if [ -s "$output" ] && command -v wl-copy >/dev/null 2>&1; then
                    wl-copy <"$output" 2>/dev/null && printf '\n\033[2m(copiado al portapapeles)\033[0m\n' || true
                fi
                ;;
        esac
        printf '\n\033[2m⏱ %ss primer token · %ss total · %s\033[0m\n' "${ttft:-0.00}" "${total:-0.00}" "$BACKEND_LABEL"

        local hint="" has_clip=0 do_followup=0 followup=""
        command -v wl-copy >/dev/null 2>&1 && [ -s "$output" ] && has_clip=1
        if [ -n "$session_id" ]; then
            hint="[r] repreguntar · [t] TUI"
        fi
        if [ "$has_clip" -eq 1 ]; then
            hint="${hint:+$hint · }[c] copiar"
        fi
        hint="${hint:+$hint · }[Enter] cerrar"

        printf '\n\033[2m%s\033[0m ' "$hint"
        local key=""
        while IFS= read -r -n1 -s key; do
            case "$key" in
                c|C)
                    if [ "$has_clip" -eq 1 ] && wl-copy <"$output" 2>/dev/null; then
                        printf '\r\033[K\033[32m✔ Copiado al portapapeles\033[0m  \033[2m%s\033[0m ' "$hint"
                    fi
                    ;;
                r|R)
                    if [ -n "$session_id" ]; then
                        do_followup=1
                        printf '\n'
                        break
                    fi
                    ;;
                t|T)
                    if [ -n "$session_id" ]; then
                        printf '\n'
                        exec_session_tui "$BACKEND_USED" "$session_id" "$tui_dir"
                    fi
                    ;;
                ""|$'\n'|$'\r'|$'\x1b'|q|Q)
                    printf '\n'
                    return 0
                    ;;
            esac
        done

        [ "$do_followup" -eq 1 ] || break
        attach=""
        IFS= read -r -e -p "> " followup || break
        [ -n "${followup//[[:space:]]/}" ] || break
        prompt="$followup"
        printf '\n'
    done
}

__chat_agy() {
    local start_dir="$1" model="$2" effort="$3" label="$4" py_code=""
    IFS= read -r -d '' py_code <<'PY' || true
import json
import os
import readline  # noqa: F401
import shutil
import subprocess
import sys
import termios
import time
import tty

start_dir, model, effort, label = sys.argv[1:5]
cmd = [
    "agy",
    "--input-format", "stream-json",
    "--output-format", "stream-json",
    "--disable-slash-commands",
    "--effort", effort,
]
if model:
    cmd.extend(["--model", model])

proc = subprocess.Popen(
    cmd,
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    cwd=start_dir or None,
    text=True,
    bufsize=1,
)

conv_id = ""
last_response = ""
has_wl_copy = shutil.which("wl-copy") is not None


def close_proc():
    try:
        if proc.stdin and not proc.stdin.closed:
            proc.stdin.close()
    except Exception:
        pass
    try:
        proc.wait(timeout=2)
    except Exception:
        proc.terminate()


def read_key():
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        ch = os.read(fd, 1).decode("utf-8", "ignore")
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
    return ch


def copy_last():
    if not (has_wl_copy and last_response):
        return False
    res = subprocess.run(["wl-copy"], input=last_response, text=True, stderr=subprocess.DEVNULL)
    return res.returncode == 0


print(f"\033[1;36mIA · Preguntar\033[0m  \033[2m({label})\033[0m")
print("\033[2mEnter enviar · vacío o Ctrl+D para cerrar\033[0m")

try:
    while True:
        try:
            prompt = input("> ")
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not prompt.strip():
            break
        if proc.poll() is not None:
            print("\033[1;31m[La sesión de Antigravity se cerró inesperadamente]\033[0m")
            err_txt = proc.stderr.read().strip() if proc.stderr else ""
            if err_txt:
                print(err_txt, file=sys.stderr)
            input("[Enter para cerrar]")
            break

        t0 = time.monotonic()
        ttft = None
        first_chunk = False
        ends_nl = True
        chunks = []
        turn_ok = False
        turn_err = ""

        print("\033[2mConsultando...\033[0m", flush=True)
        payload = {"event": "user", "message": {"content": prompt}}
        proc.stdin.write(json.dumps(payload) + "\n")
        proc.stdin.flush()

        while True:
            line = proc.stdout.readline()
            if not line:
                break
            s = line.strip()
            if not s:
                continue
            try:
                obj = json.loads(s)
            except Exception:
                continue

            ev = obj.get("event")
            if ev == "init":
                conv_id = obj.get("conversation_id") or conv_id
            elif ev == "step_update":
                su = obj.get("step_update") or {}
                conv_id = su.get("conversation_id") or conv_id
                st = su.get("step_type")
                if st == "agent_response":
                    delta = su.get("text_delta") or ""
                    if delta:
                        if not first_chunk:
                            ttft = time.monotonic() - t0
                            first_chunk = True
                            sys.stdout.write("\033[1A\033[K")
                            sys.stdout.flush()
                        chunks.append(delta)
                        sys.stdout.write(delta)
                        sys.stdout.flush()
                        ends_nl = delta.endswith("\n")
            elif ev == "result":
                res = obj.get("result") or {}
                conv_id = res.get("conversation_id") or conv_id
                if not first_chunk and res.get("response"):
                    ttft = time.monotonic() - t0
                    first_chunk = True
                    sys.stdout.write("\033[1A\033[K")
                    txt = res.get("response") or ""
                    chunks.append(txt)
                    sys.stdout.write(txt)
                    sys.stdout.flush()
                    ends_nl = txt.endswith("\n")
                turn_ok = res.get("status") == "SUCCESS"
                turn_err = res.get("error") or ""
                break

        total = time.monotonic() - t0
        if ttft is None:
            ttft = total

        if first_chunk and not ends_nl:
            sys.stdout.write("\n")
            sys.stdout.flush()
        elif not first_chunk:
            sys.stdout.write("\033[1A\033[K")
            sys.stdout.flush()

        last_response = "".join(chunks)
        if not turn_ok:
            if turn_err:
                print(f"\033[1;31m{turn_err}\033[0m")
            else:
                print("\033[1;31m[Error al consultar Antigravity]\033[0m")
            input("\n[Enter para cerrar]")
            break

        print(f"\n\033[2m⏱ {ttft:.2f}s primer token · {total:.2f}s total · {label}\033[0m")
        hint = "[r] seguir · [t] TUI"
        if has_wl_copy and last_response:
            hint += " · [c] copiar"
        hint += " · [Enter] cerrar"

        sys.stdout.write(f"\n\033[2m{hint}\033[0m ")
        sys.stdout.flush()

        action = "close"
        while True:
            k = read_key()
            if k in ("c", "C") and has_wl_copy and last_response:
                if copy_last():
                    sys.stdout.write(f"\r\033[K\033[32m✔ Copiado al portapapeles\033[0m  \033[2m{hint}\033[0m ")
                    sys.stdout.flush()
            elif k in ("r", "R"):
                action = "follow"
                break
            elif k in ("t", "T"):
                action = "tui"
                break
            elif k in ("\r", "\n", "\x1b", "q", "Q", "\x03", "\x04"):
                action = "close"
                break

        sys.stdout.write("\n")
        sys.stdout.flush()
        if action == "tui":
            close_proc()
            os.chdir(start_dir or os.path.expanduser("~"))
            tui_cmd = ["agy", "-r", conv_id] if conv_id else ["agy"]
            os.execvp("agy", tui_cmd)
        if action != "follow":
            break
finally:
    close_proc()
PY
    python3 -c "$py_code" "$start_dir" "$model" "$effort" "$label"
}

__chat() {
    local start_dir="${1:-$HOME}" backend model effort label
    [ -d "$start_dir" ] || start_dir="$HOME"

    backend="$(resolve_backend)"
    if [ "$backend" = "agy" ]; then
        require_agy
        model="$(agy_model_for_mode ask)"
        effort="$(agy_effort_for_mode ask)"
        label="agy · ${model:-default}, effort=$effort"
        __chat_agy "$start_dir" "$model" "$effort" "$label"
        return 0
    fi

    require_opencode
    local prompt="" output err_output metrics_file rc=0 session_id="" next_session_id=""
    local ttft="0.00" total="0.00" streamed="0"
    output="$(mktemp "${TMPDIR:-/tmp}/ai-out.XXXXXX")"
    err_output="$(mktemp "${TMPDIR:-/tmp}/ai-err.XXXXXX")"
    metrics_file="$(mktemp "${TMPDIR:-/tmp}/ai-metrics.XXXXXX")"
    register_cleanup "$output" "$err_output" "$metrics_file"

    prepare_backend_cmd ask "" "" || exit 1
    printf '\033[1;36mIA · Preguntar\033[0m  \033[2m(%s)\033[0m\n' "$BACKEND_LABEL"
    printf '\033[2mEnter enviar · vacío o Ctrl+D para cerrar\033[0m\n'

    while true; do
        IFS= read -r -e -p "> " prompt || break
        [ -n "${prompt//[[:space:]]/}" ] || break

        rc=0
        : >"$output"
        : >"$err_output"
        : >"$metrics_file"
        prepare_backend_cmd ask "" "$session_id" || exit 1

        printf '\033[2mConsultando %s...\033[0m\n' "$BACKEND_LABEL"
        run_backend_streaming "$BACKEND_FORMAT" "$output" "$err_output" "$metrics_file" "$start_dir" 1 -- "${BACKEND_CMD[@]}" "$prompt" || rc=$?
        IFS='|' read -r ttft total streamed next_session_id <"$metrics_file" || true
        [ -n "${next_session_id:-}" ] && session_id="$next_session_id"

        if [ "$rc" -ne 0 ]; then
            [ "${streamed:-0}" != "1" ] && [ -s "$output" ] && cat "$output"
            [ -s "$err_output" ] && cat "$err_output" >&2
            printf '\n\033[1;31m[OpenCode terminó con estado %s]\033[0m\n[Enter para cerrar]' "$rc"
            read -r _ || true
            break
        fi

        printf '\n\033[2m⏱ %ss primer token · %ss total · %s\033[0m\n' "${ttft:-0.00}" "${total:-0.00}" "$BACKEND_LABEL"
        local hint="[r] seguir · [t] TUI" has_clip=0 do_follow=0 key=""
        if command -v wl-copy >/dev/null 2>&1 && [ -s "$output" ]; then
            has_clip=1
            hint="$hint · [c] copiar"
        fi
        hint="$hint · [Enter] cerrar"
        printf '\n\033[2m%s\033[0m ' "$hint"
        while IFS= read -r -n1 -s key; do
            case "$key" in
                c|C)
                    if [ "$has_clip" -eq 1 ] && wl-copy <"$output" 2>/dev/null; then
                        printf '\r\033[K\033[32m✔ Copiado al portapapeles\033[0m  \033[2m%s\033[0m ' "$hint"
                    fi
                    ;;
                r|R)
                    do_follow=1
                    printf '\n'
                    break
                    ;;
                t|T)
                    printf '\n'
                    exec_session_tui opencode "$session_id" "$start_dir"
                    ;;
                ""|$'\n'|$'\r'|$'\x1b'|q|Q)
                    printf '\n'
                    return 0
                    ;;
            esac
        done
        [ "$do_follow" -eq 1 ] || break
    done
}

action_ask() {
    local stdin_text="" query="" prompt=""
    stdin_text="$(read_stdin)"
    [ "$#" -gt 0 ] && query="$*"

    if [ -n "${stdin_text//[[:space:]]/}" ] && [ -n "$query" ]; then
        prompt="$query

$stdin_text"
    elif [ -n "${stdin_text//[[:space:]]/}" ]; then
        prompt="$stdin_text"
    elif [ -n "$query" ]; then
        prompt="$query"
    fi

    if [ -n "$prompt" ]; then
        run_inline ask "$prompt"
        return 0
    fi

    require_terminal
    local start_dir
    start_dir="$(active_git_repo || true)"
    if [ -z "$start_dir" ] || [ ! -d "$start_dir" ]; then
        start_dir="$HOME"
    fi

    launch_ai_terminal "IA · Preguntar" 72 72 "$SCRIPT_PATH" __chat "$start_dir"
}

action_ask_tui() {
    require_terminal
    local start_dir backend model effort
    local -a cmd=()
    start_dir="$(active_git_repo || true)"
    if [ -z "$start_dir" ] || [ ! -d "$start_dir" ]; then
        start_dir="$HOME"
    fi

    backend="$(resolve_backend)"
    if [ "$backend" = "agy" ]; then
        require_agy
        model="$(agy_model_for_mode ask)"
        effort="$(agy_effort_for_mode ask)"
        cmd=(agy --effort "$effort")
        if [ -n "$model" ]; then
            cmd+=(--model "$model")
        fi
        launch_ai_terminal "IA · Preguntar (TUI)" 72 72 env -C "$start_dir" "${cmd[@]}"
        return 0
    fi

    require_opencode
    model="$(model_for_mode ask)"
    cmd=(opencode mini)
    if ! service_running; then
        cmd+=(--standalone)
    fi
    if [ -n "$model" ]; then
        cmd+=(--model "$model")
    fi
    launch_ai_terminal "IA · Preguntar (TUI)" 72 72 env -C "$start_dir" "${cmd[@]}"
}

run_text_action() {
    local mode="$1" title="$2" use_primary="$3" instruction="$4"
    local text inline=0

    text="$(read_stdin)"
    if [ -n "${text//[[:space:]]/}" ]; then
        inline=1
    elif [ "$use_primary" = "1" ]; then
        text="$(primary_or_clipboard_text)"
        [ -n "${text//[[:space:]]/}" ] || die "La selección y el portapapeles están vacíos."
    else
        text="$(clipboard_text)"
        [ -n "${text//[[:space:]]/}" ] || die "El portapapeles está vacío."
    fi

    local prompt="$instruction

$text"
    if [ "$inline" -eq 1 ]; then
        run_inline "$mode" "$prompt"
    else
        run_in_terminal "$mode" "$title" "$prompt"
    fi
}

action_explain() {
    run_text_action explain "IA · Explicar selección" 1 \
        "Explicá de forma clara y breve el siguiente texto. Respondé en español y sé concreto:"
}

action_error() {
    run_text_action error "IA · Explicar error" 0 \
        "Explicá el siguiente error o salida de consola: causa probable, impacto y pasos concretos para solucionarlo. Respondé en español y evitá relleno:"
}

action_summarize() {
    run_text_action summarize "IA · Resumir portapapeles" 0 \
        "Resumí el siguiente texto en 5 viñetas como máximo, conservando datos, cifras y nombres propios. Respondé en español:"
}

action_translate() {
    run_text_action translate "IA · Traducir portapapeles" 0 \
        "Traducí el siguiente texto al inglés si está en español, o al español si está en inglés. Mantené formato, nombres técnicos y código. Devolvé solo la traducción:"
}

action_window() {
    require_terminal
    command -v grim >/dev/null 2>&1 || die "grim no está instalado (make hyprland)."
    command -v hyprctl >/dev/null 2>&1 || die "hyprctl no está disponible."
    command -v jq >/dev/null 2>&1 || die "jq no está instalado."

    local geometry
    geometry="$(hyprctl activewindow -j 2>/dev/null |
        jq -r 'select(.address != null) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' 2>/dev/null || true)"
    [ -n "$geometry" ] || die "No hay una ventana activa para capturar."

    local image
    image="$(mktemp "${TMPDIR:-/tmp}/ai-window.XXXXXX.png")"
    if ! grim -g "$geometry" "$image" 2>/dev/null || [ ! -s "$image" ]; then
        rm -f "$image"
        die "No se pudo capturar la ventana activa."
    fi

    run_in_terminal window "IA · Ventana activa" \
        "Describí qué se ve en esta captura, explicá el contenido relevante y señalá errores o detalles importantes. Respondé en español y sé concreto." "$image"
}

action_image() {
    require_terminal
    command -v wl-paste >/dev/null 2>&1 || die "wl-paste no está disponible."

    local mime ext image
    mime="$(wl-paste --list-types 2>/dev/null | grep -m1 '^image/' || true)"
    [ -n "$mime" ] || die "No hay una imagen en el portapapeles."

    case "$mime" in
        image/png) ext="png" ;;
        image/jpeg) ext="jpg" ;;
        image/webp) ext="webp" ;;
        *) ext="img" ;;
    esac

    image="$(mktemp "${TMPDIR:-/tmp}/ai-clip.XXXXXX.$ext")"
    if ! wl-paste --type "$mime" >"$image" 2>/dev/null || [ ! -s "$image" ]; then
        rm -f "$image"
        die "No se pudo leer la imagen del portapapeles."
    fi

    run_in_terminal image "IA · Imagen del portapapeles" \
        "Describí la imagen adjunta, extraé el texto o los datos relevantes y señalá cualquier detalle importante. Respondé en español." "$image"
}

action_diff() {
    local stdin_diff=""
    stdin_diff="$(read_stdin)"
    if [ -n "${stdin_diff//[[:space:]]/}" ]; then
        run_inline diff "Revisá este diff. Señalá errores, riesgos, efectos secundarios e inconsistencias. Priorizá lo accionable y respondé en español:

$stdin_diff"
        return 0
    fi

    local repo repo_name diff
    repo="$(active_git_repo || printf '%s\n' "$DOTFILES")"
    repo_name="$(basename "$repo")"
    diff="$(git -C "$repo" diff 2>/dev/null || true)"
    [ -n "$diff" ] || diff="$(git -C "$repo" diff --staged 2>/dev/null || true)"
    [ -n "$diff" ] || die "El repo '$repo_name' no tiene cambios sin commitear."

    run_in_terminal diff "IA · Revisar cambios ($repo_name)" \
        "Revisá este diff del repo '$repo_name'. Señalá errores, riesgos, efectos secundarios e inconsistencias con el estilo del repo. Priorizá lo accionable y respondé en español:

$diff"
}

action_commit() {
    local stdin_diff=""
    stdin_diff="$(read_stdin)"
    if [ -n "${stdin_diff//[[:space:]]/}" ]; then
        run_inline commit "Generá SOLO un mensaje de commit en español con formato Conventional Commits, en una sola línea de 72 caracteres como máximo. No agregues explicaciones, comillas ni bloques de código. Si el cambio mezcla cosas, elegí el tipo principal:

$stdin_diff"
        return 0
    fi

    local repo repo_name diff
    repo="$(active_git_repo || printf '%s\n' "$DOTFILES")"
    repo_name="$(basename "$repo")"
    diff="$(git -C "$repo" diff --staged 2>/dev/null || true)"
    [ -n "$diff" ] || diff="$(git -C "$repo" diff 2>/dev/null || true)"
    [ -n "$diff" ] || die "No hay cambios para describir en el repo '$repo_name'."

    run_in_terminal commit "IA · Mensaje de commit ($repo_name)" \
        "Generá SOLO un mensaje de commit en español con formato Conventional Commits, en una sola línea de 72 caracteres como máximo. No agregues explicaciones, comillas ni bloques de código. Si el cambio mezcla cosas, elegí el tipo principal:

$diff"
}

action_open() {
    local start_dir backend
    start_dir="$(active_git_repo || true)"
    if [ -z "$start_dir" ] || [ ! -d "$start_dir" ]; then
        start_dir="${XDG_PROJECTS_DIR:-$HOME/Proyectos}"
        [ -d "$start_dir" ] || start_dir="$HOME"
    fi

    backend="$(resolve_backend)"
    if [ "$backend" = "agy" ]; then
        require_agy
        launch_ai_terminal "Antigravity" 85 85 bash -c 'cd "$1" && exec agy' _ "$start_dir"
        return 0
    fi

    require_opencode
    if service_running; then
        launch_ai_terminal "OpenCode" 85 85 opencode "$start_dir"
    else
        launch_ai_terminal "OpenCode" 85 85 opencode --standalone "$start_dir"
    fi
}

action_backend() {
    local action="${1:-status}" current next label
    current="$(resolve_backend)"
    case "$action" in
        status)
            if [ "$current" = "agy" ]; then
                printf 'Motor activo: agy (Antigravity CLI)\n'
            else
                printf 'Motor activo: opencode (OpenCode CLI)\n'
            fi
            return 0
            ;;
        toggle)
            if [ "$current" = "agy" ]; then
                next="opencode"
            else
                next="agy"
            fi
            ;;
        opencode|agy|antigravity)
            next="$(normalize_backend "$action")"
            ;;
        *)
            echo "Uso: $(basename "$0") backend {opencode|agy|toggle|status}" >&2
            return 2
            ;;
    esac

    write_local_config_key aiBackend "$next"
    signal_waybar_ai
    if [ "$next" = "agy" ]; then
        label="Antigravity (agy)"
    else
        label="OpenCode (opencode)"
    fi
    notify "IA" "Motor activo: $label"
    printf 'Motor activo: %s\n' "$next"
}

action_model() {
    local arg="${1:-status}" pref ask_m err_m next label
    if [ "$arg" = "status" ]; then
        pref="$(normalize_agy_model_pref "$(resolve_agy_model_pref)")"
        ask_m="$(agy_model_for_mode ask)"
        err_m="$(agy_model_for_mode error)"
        printf 'Modelo Antigravity: %s (ask=%s, error=%s)\n' \
            "$pref" "${ask_m:-default}" "${err_m:-default}"
        return 0
    fi

    case "$arg" in
        next|cycle|toggle)
            next="$(next_agy_model_pref "$(resolve_agy_model_pref)")"
            ;;
        *)
            next="$(normalize_agy_model_pref "$arg")"
            ;;
    esac
    write_local_config_key aiAgyModel "$next"
    signal_waybar_ai
    label="$(agy_model_label "$next")"
    notify "IA" "Modelo Antigravity: $label"
    printf 'Modelo Antigravity: %s\n' "$next"
}

action_service() {
    local action="${1:-status}"
    require_opencode

    case "$action" in
        start)
            if [ -n "$(service_url || true)" ]; then
                notify "IA" "El servicio de OpenCode ya está activo."
                signal_waybar_ai
                return 0
            fi
            opencode service start >/dev/null 2>&1 ||
                die "No se pudo iniciar el servicio de OpenCode."
            signal_waybar_ai
            notify "IA" "Servicio de OpenCode iniciado."
            ;;
        stop)
            opencode service stop >/dev/null 2>&1 || true
            signal_waybar_ai
            notify "IA" "Servicio de OpenCode detenido."
            ;;
        toggle)
            if [ -n "$(service_url || true)" ]; then
                action_service stop
            else
                action_service start
            fi
            ;;
        status)
            local url
            url="$(service_url || true)"
            if [ -n "$url" ]; then
                printf 'Servicio de OpenCode: activo en %s\n' "$url"
            else
                printf 'Servicio de OpenCode: detenido\n'
            fi
            ;;
        *)
            echo "Uso: $(basename "$0") service {start|stop|toggle|status}" >&2
            return 2
            ;;
    esac
}

menu() {
    if declare -F desktop_active_stack >/dev/null 2>&1 \
        && [ "$(desktop_active_stack)" = "quickshell" ] \
        && command -v qs >/dev/null 2>&1 \
        && qs ipc call ai toggle >/dev/null 2>&1; then
        return 0
    fi
    command -v fuzzel >/dev/null 2>&1 || die "No se encontró fuzzel."

    local backend backend_label open_label model_label svc_on=0 lines choice
    backend="$(resolve_backend)"
    if [ "$backend" = "agy" ]; then
        backend_label="Antigravity"
        open_label="󰆍  Abrir Antigravity"
    else
        backend_label="OpenCode"
        open_label="󰆍  Abrir OpenCode"
    fi
    model_label="$(agy_model_label "$(resolve_agy_model_pref)")"
    [ -n "$(service_url || true)" ] && svc_on=1

    local -a opts=(
        "󰚩  Preguntar a la IA (prompt rápido)"
        "󰭹  Preguntar a la IA (TUI rápida)"
        "$open_label"
        "󰆧  Explicar texto (selección / clip)"
        "󰀪  Explicar error (portapapeles)"
        "󰈈  Analizar ventana activa"
        "󰋩  Analizar imagen del portapapeles"
        "󰊄  Resumir portapapeles"
        "󰗊  Traducir portapapeles (ES ↔ EN)"
        "󰊢  Revisar cambios Git (repo activo)"
        "󰜘  Generar mensaje de commit"
        "󰔡  Cambiar motor IA (actual: $backend_label)"
    )

    if [ "$backend" = "agy" ]; then
        opts+=("󰓅  Modelo Antigravity (actual: $model_label)")
    fi
    if [ "$backend" != "agy" ] || [ "$svc_on" -eq 1 ]; then
        if [ "$svc_on" -eq 1 ]; then
            opts+=("󰐥  Detener servicio OpenCode")
        else
            opts+=("󰐊  Iniciar servicio OpenCode")
        fi
    fi

    lines="${#opts[@]}"
    [ "$lines" -gt 15 ] && lines=15

    choice="$(printf '%s\n' "${opts[@]}" | fuzzel --dmenu --prompt "Menú · IA: " --width 48 --lines "$lines")" || exit 0
    [ -n "$choice" ] || exit 0

    case "$choice" in
        "󰚩 "*) action_ask ;;
        "󰭹 "*) action_ask_tui ;;
        "󰆍 "*) action_open ;;
        "󰆧 "*) action_explain ;;
        "󰀪 "*) action_error ;;
        "󰈈 "*) sleep 0.18; action_window ;;
        "󰋩 "*) action_image ;;
        "󰊄 "*) action_summarize ;;
        "󰗊 "*) action_translate ;;
        "󰊢 "*) action_diff ;;
        "󰜘 "*) action_commit ;;
        "󰔡 "*) action_backend toggle ;;
        "󰓅 "*) action_model next ;;
        "󰐥 "*) action_service stop ;;
        "󰐊 "*) action_service start ;;
    esac
}

usage() {
    echo "Uso: $(basename "$0") {menu|ask|ask-tui|explain|error|summarize|translate|window|image|diff|commit|open|backend|model|service}"
}

case "${1:-}" in
    menu) menu ;;
    ask) shift; action_ask "$@" ;;
    ask-tui) action_ask_tui ;;
    explain) action_explain ;;
    error) action_error ;;
    summarize) action_summarize ;;
    translate) action_translate ;;
    window) action_window ;;
    image) action_image ;;
    diff) action_diff ;;
    commit) action_commit ;;
    open) action_open ;;
    backend) shift; action_backend "${1:-status}" ;;
    model) shift; action_model "${1:-status}" ;;
    service) shift; action_service "${1:-status}" ;;
    __run) shift; __run "$@" ;;
    __chat) shift; __chat "$@" ;;
    -h|--help|"") usage ;;
    *)
        usage >&2
        exit 2
        ;;
esac
