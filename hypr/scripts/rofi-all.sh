#!/usr/bin/env bash
# ==============================================================================
# Pestaña global "Todo" para Rofi 2.0 (script-mode).
#
# Agrega en un solo buscador: Apps + Ventanas + Dev + Capturar + Estilo + Sistema,
# reutilizando los scripts existentes en paralelo (~35-45 ms, 0 MB en reposo)
# con markup Pango intacto y despacho directo a cada proveedor.
# ==============================================================================
set -euo pipefail

exec python3 - "$@" <<'PY'
import os
import subprocess
import sys

RETV = os.environ.get("ROFI_RETV", "0")
INFO = os.environ.get("ROFI_INFO", "")
SCRIPTS = os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"),
    "hypr/scripts",
)

SOURCES = [
    ("app", None,       [os.path.join(SCRIPTS, "rofi-apps.sh")],                "app aplicacion"),
    ("win", "Ventana",  [os.path.join(SCRIPTS, "rofi-windows.sh")],             "ventana window"),
    ("dev", "Dev",      [os.path.join(SCRIPTS, "rofi-actions.sh"), "dev"],      "dev ia"),
    ("cap", "Capturar", [os.path.join(SCRIPTS, "rofi-actions.sh"), "capturar"], "capturar captura"),
    ("est", "Estilo",   [os.path.join(SCRIPTS, "rofi-actions.sh"), "estilo"],   "estilo tema"),
    ("sis", "Sistema",  [os.path.join(SCRIPTS, "rofi-actions.sh"), "sistema"],  "sistema"),
    ("man", "Ayuda",    [os.path.join(SCRIPTS, "rofi-actions.sh"), "manuales"], "ayuda manpage guia"),
]

CAT_MAP = {"dev": "dev", "cap": "capturar", "est": "estilo", "sis": "sistema", "man": "manuales"}


def dispatch(info: str) -> None:
    env = os.environ.copy()
    env["ROFI_RETV"] = "1"
    if info.startswith("app:"):
        env["ROFI_INFO"] = info[4:]
        subprocess.run([os.path.join(SCRIPTS, "rofi-apps.sh")], env=env, check=False)
    elif info.startswith("win:"):
        env["ROFI_INFO"] = info[4:]
        subprocess.run([os.path.join(SCRIPTS, "rofi-windows.sh")], env=env, check=False)
    elif info.startswith("act:"):
        cat, _, act_id = info[4:].partition(":")
        if cat and act_id:
            env["ROFI_INFO"] = act_id
            subprocess.run([os.path.join(SCRIPTS, "rofi-actions.sh"), cat], env=env, check=False)


def parse_rows(kind: str, badge: str | None, extra_meta: str, stdout: str) -> list[str]:
    rows: list[str] = []
    for line in stdout.splitlines():
        if not line or line.startswith("\0"):
            continue
        display, sep, rest = line.partition("\0")
        if not sep:
            continue

        fields = rest.split("\x1f")
        kv: dict[str, str] = {}
        for i in range(0, len(fields) - 1, 2):
            kv[fields[i]] = fields[i + 1]

        orig_info = kv.get("info", "")
        if not orig_info:
            continue

        if kind == "app":
            new_info = f"app:{orig_info}"
        elif kind == "win":
            new_info = f"win:{orig_info}"
        else:
            new_info = f"act:{CAT_MAP[kind]}:{orig_info}"

        orig_meta = kv.get("meta", "")
        meta = f"{orig_meta} {extra_meta}".strip()

        if badge and kind not in ("app", "win"):
            display = f"{display}  <span alpha='38%' size='small'>· {badge}</span>"

        rows.append(f"{display}\0info\x1f{new_info}\x1fmeta\x1f{meta}\n")
    return rows


def main() -> None:
    if RETV == "1" and INFO:
        dispatch(INFO)
        return

    sys.stdout.write("\0prompt\x1fTodo\n")
    sys.stdout.write("\0markup-rows\x1ftrue\n")

    env = os.environ.copy()
    env["ROFI_RETV"] = "0"
    env.pop("ROFI_INFO", None)

    procs = []
    for src in SOURCES:
        try:
            p = subprocess.Popen(
                src[2],
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
            )
            procs.append((src, p))
        except Exception:
            procs.append((src, None))

    out: list[str] = []
    for (kind, badge, _cmd, extra_meta), p in procs:
        if p is None:
            continue
        try:
            stdout, _ = p.communicate(timeout=2)
        except Exception:
            p.kill()
            continue
        if p.returncode == 0 and stdout:
            out.extend(parse_rows(kind, badge, extra_meta, stdout))

    sys.stdout.write("".join(out))


if __name__ == "__main__":
    main()
PY
