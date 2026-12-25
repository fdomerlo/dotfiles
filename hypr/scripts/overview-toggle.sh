#!/usr/bin/env bash
# ==============================================================================
# Selector visual de ventanas activas y workspaces (Overview en Quickshell o
# tarjetas grandes en Rofi 2.0 según el stack visual del tema activo).
#
# Modos:
#   Workspaces: ventanas agrupadas por workspace, con vacíos opcionales.
#   Recientes: todas las ventanas ordenadas por foco reciente.
#
# Acciones:
#   Enter / clic          Enfocar ventana o ir al workspace
#   Alt+T                 Traer ventana al workspace actual
#   Alt+N                 Mover ventana al siguiente monitor
#   Alt+M                 Alternar flotante
#   Alt+X                 Alternar maximizado
#   Ctrl+X                Cerrar ventana
#   Alt+W                 Alternar Workspaces / Recientes
#   Alt+E                 Mostrar / ocultar workspaces vacíos
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# shellcheck source=hypr/scripts/lib-desktop.sh
source "$SCRIPT_DIR/lib-desktop.sh"

stack="$(desktop_active_stack)"
if [ "$stack" = "quickshell" ] && command -v qs >/dev/null 2>&1; then
    pkill -x fuzzel 2>/dev/null || true
    pkill -x rofi 2>/dev/null || true

    if qs ipc call overview toggle >/dev/null 2>&1; then
        exit 0
    fi

    if [ -x "$SCRIPT_DIR/start-quickshell.sh" ]; then
        setsid "$SCRIPT_DIR/start-quickshell.sh" >/dev/null 2>&1 </dev/null &
        for _ in $(seq 1 30); do
            if qs ipc call overview toggle >/dev/null 2>&1; then
                exit 0
            fi
            sleep 0.1
        done
    fi
fi

command -v rofi >/dev/null 2>&1 || exit 0
command -v hyprctl >/dev/null 2>&1 || exit 0
command -v python3 >/dev/null 2>&1 || exit 0

ACTIVE_THEME="$(desktop_active_theme)"
CARD_FONT="$(desktop_theme_prop "FONT_ROFI" "$ACTIVE_THEME" "Inter 14px")"
THEME="${XDG_CONFIG_HOME:-$HOME/.config}/rofi/overview.rasi"

# Cerrar fuzzel si estuviera abierto y alternar si este selector ya está visible.
pkill -x fuzzel 2>/dev/null || true
if pids="$(pgrep -x rofi 2>/dev/null)"; then
    was_overview=0
    for pid in $pids; do
        if tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "overview.rasi"; then
            was_overview=1
        fi
        kill "$pid" 2>/dev/null || true
    done
    [ "$was_overview" -eq 1 ] && exit 0
    sleep 0.05
fi

exec python3 - "$THEME" "$CARD_FONT" "$SCRIPT_DIR/rofi-focus-guard.py" <<'PY'
import html
import json
import math
import os
import subprocess
import sys
from pathlib import Path

THEME = sys.argv[1]
CARD_FONT = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else "Inter 14px"
FOCUS_GUARD = sys.argv[3] if len(sys.argv) > 3 else ""
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
APPS_CACHE = RUNTIME_DIR / "rofi-apps-cache.json"

# Rofi usa exit 10 + n para kb-custom-n.
ACTIONS = {
    "focus": 0,
    "bring": 11,
    "monitor": 12,
    "float": 13,
    "maximize": 14,
    "close": 15,
    "toggle_view": 16,
    "toggle_empty": 17,
}

CLASS_OVERRIDES: dict[str, tuple[str, str]] = {
    "google-chrome": ("Google Chrome", "󰖟"),
    "chromium": ("Chromium", "󰖟"),
    "firefox": ("Firefox", "󰖟"),
    "firefox-esr": ("Firefox", "󰖟"),
    "brave-browser": ("Brave", "󰖟"),
    "zen": ("Zen Browser", "󰖟"),
    "dev.zed.zed": ("Zed", "󰅩"),
    "code": ("VS Code", "󰅩"),
    "codium": ("VSCodium", "󰅩"),
    "antigravity": ("Antigravity", "󰅩"),
    "cursor": ("Cursor", "󰅩"),
    "kitty": ("Kitty", "󰆍"),
    "alacritty": ("Alacritty", "󰆍"),
    "wezterm": ("WezTerm", "󰆍"),
    "org.wezfurlong.wezterm": ("WezTerm", "󰆍"),
    "tui-float": ("Panel TUI", "󰆍"),
    "ai-float": ("Asistente IA", "󰚩"),
    "scratchpad": ("Scratchpad", "󰆍"),
    "yazi": ("Yazi", "󰉋"),
    "org.gnome.nautilus": ("Archivos", "󰉋"),
    "thunar": ("Thunar", "󰉋"),
    "org.kde.dolphin": ("Dolphin", "󰉋"),
    "org.gnome.calculator": ("Calculadora", "󰪚"),
    "gnome-calculator": ("Calculadora", "󰪚"),
    "pavucontrol": ("Audio", "󰎆"),
    "org.pulseaudio.pavucontrol": ("Audio", "󰎆"),
    "blueman-manager": ("Bluetooth", "󰂯"),
    "nm-connection-editor": ("Redes", "󰤨"),
    "obsidian": ("Obsidian", "󰈙"),
    "org.pwmt.zathura": ("Zathura", "󰈙"),
    "org.gnome.papers": ("Documentos", "󰈙"),
    "org.gnome.evince": ("Documentos", "󰈙"),
    "org.gnome.loupe": ("Imágenes", "󰏘"),
    "loupe": ("Imágenes", "󰏘"),
    "swappy": ("Swappy", "󰏘"),
    "gimp": ("GIMP", "󰏘"),
    "vlc": ("VLC", "󰎆"),
    "mpv": ("mpv", "󰎆"),
    "spotify": ("Spotify", "󰎆"),
    "com.obsproject.studio": ("OBS Studio", "󰎆"),
    "discord": ("Discord", "󰍡"),
    "slack": ("Slack", "󰍡"),
    "thunderbird": ("Thunderbird", "󰍡"),
    "steam": ("Steam", "󰊗"),
    "org.keepassxc.keepassxc": ("KeePassXC", "󰒃"),
    "bitwarden": ("Bitwarden", "󰒃"),
}

APP_GLYPH_HINTS: list[tuple[tuple[str, ...], str]] = [
    (("firefox", "chrome", "chromium", "brave", "vivaldi", "epiphany", "zen"), "󰖟"),
    (("kitty", "alacritty", "wezterm", "tmux", "terminal", "tui-float", "scratchpad"), "󰆍"),
    (("zed", "code", "codium", "nvim", "neovim", "antigravity", "cursor", "sublime"), "󰅩"),
    (("dbeaver", "bruno", "postman", "insomnia", "pgadmin"), "󰆼"),
    (("tshark", "remmina", "rustdesk", "nm-connection"), "󰤨"),
    (("nautilus", "thunar", "dolphin", "nemo", "yazi"), "󰉋"),
    (("obsidian", "libreoffice", "evince", "papers", "okular", "zathura"), "󰈙"),
    (("pavucontrol", "vlc", "mpv", "spotify", "obs", "audacity"), "󰎆"),
    (("gimp", "inkscape", "blender", "krita", "swappy", "loupe", "imv"), "󰏘"),
    (("keepass", "bitwarden", "seahorse"), "󰒃"),
    (("thunderbird", "slack", "discord", "telegram", "signal"), "󰍡"),
    (("blueman",), "󰂯"),
    (("calculator",), "󰪚"),
    (("settings", "control-center", "timeshift", "gparted", "btop"), "󰒓"),
    (("steam", "gamescope", "heroic", "lutris"), "󰊗"),
]


def run_json(cmd: list[str]) -> list[dict]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=2, check=False)
        if res.returncode == 0 and res.stdout.strip():
            data = json.loads(res.stdout)
            if isinstance(data, list):
                return data
    except Exception:
        pass
    return []


def load_app_cache() -> dict[str, tuple[str, str]]:
    mapping: dict[str, tuple[str, str]] = {}
    try:
        cached = json.loads(APPS_CACHE.read_text(encoding="utf-8"))
        for e in cached.get("entries", []):
            name = (e.get("name") or "").strip()
            glyph = (e.get("glyph") or "").strip() or "󱂬"
            path_str = e.get("path") or ""
            if not name or not path_str:
                continue
            stem = Path(path_str).stem.lower()
            mapping.setdefault(stem, (name, glyph))
            if "." in stem:
                mapping.setdefault(stem.rsplit(".", 1)[-1], (name, glyph))
    except Exception:
        pass
    return mapping


def glyph_for_class(cls: str) -> str:
    low = cls.lower()
    for needles, glyph in APP_GLYPH_HINTS:
        if any(n in low for n in needles):
            return glyph
    return "󱂬"


def resolve_app(client: dict, cache: dict[str, tuple[str, str]]) -> tuple[str, str]:
    raw_cls = (client.get("class") or client.get("initialClass") or "Ventana").strip()
    low = raw_cls.lower()

    if low in CLASS_OVERRIDES:
        return CLASS_OVERRIDES[low]
    if low in cache:
        return cache[low]
    if "." in low:
        tail = low.rsplit(".", 1)[-1]
        if tail in cache:
            return cache[tail]
        if tail in CLASS_OVERRIDES:
            return CLASS_OVERRIDES[tail]

    glyph = glyph_for_class(raw_cls)
    if low.startswith("chrome-") or low.startswith("msedge-"):
        return ("Web App", "󰖟")
    if "." in raw_cls:
        pretty = raw_cls.rsplit(".", 1)[-1]
    else:
        pretty = raw_cls
    pretty = pretty.replace("-", " ").replace("_", " ").strip()
    if pretty and pretty.islower():
        pretty = pretty.title()
    return (pretty or "Ventana", glyph)


def clean_text(s: str) -> str:
    return " ".join(s.replace("|", "·").split())


def truncate(s: str, limit: int) -> str:
    if len(s) <= limit:
        return s
    return s[: limit - 1].rstrip() + "…"


def focused_monitor_size(monitors: list[dict]) -> tuple[int, int]:
    for m in monitors:
        if m.get("focused"):
            scale = float(m.get("scale") or 1.0) or 1.0
            w = int((m.get("width") or 1920) / scale)
            h = int((m.get("height") or 1080) / scale)
            return (max(w, 640), max(h, 480))
    return (1920, 1080)


def compute_grid(n: int, mon_w: int, mon_h: int) -> tuple[int, int, int]:
    max_rows = 2 if mon_h < 820 else 3
    if n <= 1:
        cols, lines, width = 1, 1, 380
    elif n == 2:
        cols, lines, width = 2, 1, 680
    elif n == 3:
        cols, lines, width = 3, 1, 960
    elif n == 4:
        cols, lines, width = 2, 2, 680
    elif n <= 6:
        cols, lines, width = 3, 2, 960
    elif n <= 8:
        if mon_w >= 1320:
            cols, lines, width = 4, 2, 1160
        else:
            cols, lines, width = 3, min(max_rows, math.ceil(n / 3)), 960
    elif n <= 10 and mon_w >= 1320:
        # 5 columnas = 1 fila por monitor (WS 1-5 arriba, WS 6-10 abajo)
        cols, lines, width = 5, 2, 1340
    else:
        if mon_w >= 1560:
            cols, width = 6, 1460
        elif mon_w >= 1320:
            cols, width = 4, 1160
        else:
            cols, width = 3, 960
        lines = min(max_rows, math.ceil(n / cols))

    max_w = max(360, int(mon_w * 0.88))
    return (cols, lines, min(width, max_w))


def compute_window_height(lines: int, mon_h: int) -> int:
    # El inputbar y el encabezado de hints ocupan ~160px; por debajo de 450px
    # Rofi colapsa la listview aunque tenga filas (fixed-height: true).
    if lines <= 1:
        return min(460, max(420, int(mon_h * 0.48)))
    if lines == 2:
        return min(650, max(520, int(mon_h * 0.64)))
    return min(760, max(620, int(mon_h * 0.84)))


def format_card(glyph: str, title: str, subtitle: str, badge: str) -> str:
    # Fijar la fuente y altura exacta en px para no heredar el tamaño dummy de element-text.
    return (
        f"<span font_desc='{CARD_FONT}'>"
        f"<span font_desc='Symbols Nerd Font 30'>{html.escape(glyph)}</span>\n"
        f"<span weight='bold'>{html.escape(title)}</span>\n"
        f"<span alpha='84%'>{html.escape(subtitle)}</span>\n"
        f"<span alpha='72%'>{html.escape(badge)}</span>"
        "</span>"
    )


def run_rofi(args: list[str], options_str: str) -> tuple[int, str]:
    cmd = [
        "rofi",
        "-no-config",
        "-dmenu",
        "-i",
        "-no-custom",
        "-markup-rows",
        "-format",
        "i",
        "-sep",
        "|",
        "-kb-move-char-back",
        "Control+b",
        "-kb-move-char-forward",
        "Control+f",
        "-kb-row-left",
        "Left,ISO_Left_Tab",
        "-kb-row-right",
        "Right,Tab",
        "-kb-mode-next",
        "",
        "-kb-mode-previous",
        "",
        "-kb-row-tab",
        "",
        "-kb-element-next",
        "",
        "-kb-element-prev",
        "",
        "-kb-custom-1",
        "Alt+t",
        "-kb-custom-2",
        "Alt+n",
        "-kb-custom-3",
        "Alt+m",
        "-kb-custom-4",
        "Alt+x",
        "-kb-custom-5",
        "Control+x",
        "-kb-custom-6",
        "Alt+w",
        "-kb-custom-7",
        "Alt+e",
        "-hover-select",
        "-me-select-entry",
        "",
        "-me-accept-entry",
        "MousePrimary",
        "-theme",
        THEME,
        *args,
    ]
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    if FOCUS_GUARD and os.path.exists(FOCUS_GUARD):
        subprocess.Popen(
            [sys.executable, FOCUS_GUARD, str(proc.pid)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    out, _ = proc.communicate(options_str)
    return (proc.returncode, (out or "").strip())


def hypr_dispatch(expr: str) -> None:
    subprocess.Popen(
        ["hyprctl", "dispatch", expr],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def normalized_address(address: str) -> str:
    address = address.strip()
    return address if address.startswith("0x") else f"0x{address}"


def window_record(c: dict, ws_label: str, is_ws_visible: bool, app: tuple[str, str]) -> dict:
    return {
        "kind": "window",
        "client": c,
        "ws_label": ws_label,
        "ws_visible": is_ws_visible,
        "app": app,
        "app_label": app[0],
    }


def render_window_card(
    rec: dict,
    mon_names: dict[int, str],
    mon_count: int,
    app_limit: int,
    title_limit: int,
) -> str:
    c = rec["client"]
    glyph = rec["app"][1]
    app_name = rec["app"][0]
    app_label = rec.get("app_label") or app_name

    raw_title = clean_text(c.get("title") or c.get("initialTitle") or "(sin título)")
    if raw_title == app_name:
        raw_title = "Ventana principal"

    fhist = c.get("focusHistoryID")
    badges = [rec["ws_label"]]
    if fhist == 0:
        badges.append("activa")
    if c.get("hidden") is True:
        badges.append("en grupo")
    elif rec["ws_visible"]:
        badges.append("visible")
    if c.get("floating") is True:
        badges.append("flotante")
    if isinstance(c.get("fullscreen"), int) and c.get("fullscreen", 0) > 0:
        badges.append("fullscreen")
    if c.get("pinned") is True:
        badges.append("fijada")
    if mon_count > 1:
        mon_name = mon_names.get(c.get("monitor"), "")
        if mon_name:
            badges.append(mon_name)

    return format_card(
        glyph,
        truncate(clean_text(app_label), app_limit),
        truncate(raw_title, title_limit),
        " · ".join(badges),
    )


def main() -> None:
    clients_raw = run_json(["hyprctl", "clients", "-j"])
    workspaces_raw = run_json(["hyprctl", "workspaces", "-j"])
    monitors = run_json(["hyprctl", "monitors", "-j"])

    mon_w, mon_h = focused_monitor_size(monitors)
    enabled_monitors = [m for m in monitors if not m.get("disabled")]
    mon_count = len(enabled_monitors)
    mon_by_id = {m.get("id"): m for m in enabled_monitors}
    mon_names = {
        m.get("id"): clean_text(str(m.get("name") or m.get("description") or "Monitor"))
        for m in enabled_monitors
    }

    active_ws_ids: set[int] = set()
    active_ws_by_mon: dict[int, int] = {}
    focused_ws = 0
    for m in enabled_monitors:
        aw = m.get("activeWorkspace") or {}
        aw_id = aw.get("id")
        if isinstance(aw_id, int):
            active_ws_ids.add(aw_id)
            active_ws_by_mon[m.get("id")] = aw_id
            if m.get("focused"):
                focused_ws = aw_id

    clients = [c for c in clients_raw if c.get("mapped") is True]
    by_addr = {c.get("address"): c for c in clients if c.get("address")}

    clients_by_ws: dict[int, list[dict]] = {}
    special_clients: list[dict] = []
    for c in clients:
        ws_id = (c.get("workspace") or {}).get("id", 0)
        if isinstance(ws_id, int) and ws_id > 0:
            clients_by_ws.setdefault(ws_id, []).append(c)
        else:
            special_clients.append(c)

    def focus_sort_key(c: dict) -> int:
        fhist = c.get("focusHistoryID")
        return fhist if isinstance(fhist, int) and fhist >= 0 else 9999

    for ws_list in clients_by_ws.values():
        ws_list.sort(key=focus_sort_key)
    special_clients.sort(key=focus_sort_key)

    ws_meta: dict[int, dict] = {}
    for w in workspaces_raw:
        wid = w.get("id")
        if isinstance(wid, int) and wid > 0:
            ws_meta[wid] = w
    for wid in clients_by_ws:
        ws_meta.setdefault(wid, {"id": wid, "name": str(wid), "monitor": ""})

    normal_ws_ids = sorted(ws_meta.keys())
    empty_ws_ids = [wid for wid in normal_ws_ids if not clients_by_ws.get(wid)]
    cache = load_app_cache()

    # Los nombres de grupo se resuelven en una sola pasada para evitar repetir
    # consultas a la caché de aplicaciones por cada tarjeta.
    group_labels: dict[str, str] = {}
    for c in clients:
        grouped = c.get("grouped") or []
        if not isinstance(grouped, list) or len(grouped) <= 1:
            continue
        names: list[str] = []
        for g_addr in grouped:
            gc = by_addr.get(g_addr)
            if not gc:
                continue
            g_name, _ = resolve_app(gc, cache)
            if g_name not in names:
                names.append(g_name)
        if len(names) > 1:
            label = " + ".join(names[:2]) + (f" (+{len(names) - 2})" if len(names) > 2 else "")
        else:
            label = f"{resolve_app(c, cache)[0]} · {len(grouped)} tabs"
        group_labels[str(c.get("address") or "")] = label

    view_mode = "workspaces"
    # Abrir con todos los workspaces visibles para que el panorama sea completo.
    # Alt+E compacta la vista mostrando solo las ventanas.
    show_empty = True

    while True:
        records: list[dict] = []
        active_indices: list[int] = []
        empty_indices: list[int] = []
        focused_win_idx: int | None = None
        best_prev_idx: int | None = None
        best_prev_hist = 10**9

        if view_mode == "recent":
            recent_clients = sorted(clients, key=focus_sort_key)
            for c in recent_clients:
                ws_id = (c.get("workspace") or {}).get("id", 0)
                ws_name = str((c.get("workspace") or {}).get("name") or "especial")
                label = f"WS {ws_id}" if isinstance(ws_id, int) and ws_id > 0 else f"[{ws_name.removeprefix('special:')}]"
                records.append(window_record(c, label, ws_id in active_ws_ids, resolve_app(c, cache)))
        else:
            for wid in normal_ws_ids:
                ws_clients = clients_by_ws.get(wid, [])
                is_visible = wid in active_ws_ids
                if ws_clients:
                    for c in ws_clients:
                        records.append(window_record(c, f"WS {wid}", is_visible, resolve_app(c, cache)))
                elif show_empty or not clients:
                    records.append({
                        "kind": "workspace",
                        "workspace": wid,
                        "monitor_name": clean_text(str(ws_meta[wid].get("monitor") or "")),
                        "visible": is_visible,
                    })

            # Los workspaces especiales (scratchpad, etc.) siempre se muestran
            # como tarjetas de ventana, igual que en la versión original.
            for c in special_clients:
                ws_name = str((c.get("workspace") or {}).get("name") or "especial")
                ws_label = ws_name.removeprefix("special:")
                records.append(window_record(c, f"[{ws_label}]", False, resolve_app(c, cache)))

        if not records:
            header = (
                "<b>Ventanas y workspaces</b>\n"
                "<span size='small' alpha='72%'>Sin ventanas · Alt+E compactar workspaces · Esc cerrar</span>"
            )
            run_rofi(
                [
                    "-p",
                    "Overview",
                    "-mesg",
                    header,
                    "-theme-str",
                    "window { width: 560px; height: 320px; } listview { columns: 1; lines: 1; }",
                ],
                format_card("󰖲", "Sin ventanas", "No hay ventanas abiertas", "Alt+E para compactar workspaces"),
            )
            return

        n = len(records)
        cols, lines, width = compute_grid(n, mon_w, mon_h)
        win_h = compute_window_height(lines, mon_h)
        title_limit = 18 if cols >= 6 else (20 if cols == 5 else (24 if cols == 4 else 26))
        app_limit = 15 if cols >= 6 else (17 if cols == 5 else (20 if cols == 4 else 22))

        cards: list[str] = []
        targets: list[dict] = []
        for idx, rec in enumerate(records):
            if rec["kind"] == "window":
                c = rec["client"]
                addr = str(c.get("address") or "")
                rec["app_label"] = group_labels.get(addr, rec["app_label"])
                cards.append(render_window_card(rec, mon_names, mon_count, app_limit, title_limit))
                targets.append({
                    "kind": "window",
                    "address": addr,
                    "workspace": (c.get("workspace") or {}).get("id", 0),
                    "monitor": c.get("monitor"),
                })
                fhist = c.get("focusHistoryID")
                if fhist == 0:
                    active_indices.append(idx)
                    if focused_win_idx is None:
                        focused_win_idx = idx
                elif isinstance(fhist, int) and fhist > 0 and fhist < best_prev_hist:
                    best_prev_hist = fhist
                    best_prev_idx = idx
            else:
                wid = rec["workspace"]
                mon_name = rec["monitor_name"]
                if rec["visible"]:
                    active_indices.append(idx)
                    glyph = "󰍹"
                    subtitle = "En pantalla · libre"
                else:
                    empty_indices.append(idx)
                    glyph = "󰖲"
                    subtitle = "Inactivo · libre"
                badge = f"{mon_name} · Enter" if (mon_count > 1 and mon_name) else "Enter para ir"
                cards.append(format_card(glyph, f"Workspace {wid}", subtitle, badge))
                targets.append({"kind": "workspace", "workspace": wid})

        win_count = len(clients)
        ws_count = len(normal_ws_ids)
        win_txt = "1 ventana" if win_count == 1 else f"{win_count} ventanas"
        if view_mode == "recent":
            header_title = f"{win_txt} · Recientes"
        else:
            header_title = f"{win_txt} · {ws_count} workspaces"
        free_txt = ""
        if view_mode == "workspaces" and empty_ws_ids and not show_empty:
            free_txt = f" · Libres: {', '.join(str(w) for w in empty_ws_ids)}"
        hints = (
            "↑↓←→ navegar · Enter enfocar · Alt+T traer · Alt+N monitor · Alt+W vista\n"
            "Alt+M flotante · Alt+X maximizar · Ctrl+X cerrar · Alt+E compactar · Escribir filtra"
        )
        header = (
            f"<b>{html.escape(header_title)}{html.escape(free_txt)}</b>\n"
            f"<span size='small' alpha='72%'>{hints}</span>"
        )

        if win_count >= 2 and best_prev_idx is not None:
            selected_row = best_prev_idx
        elif focused_win_idx is not None:
            selected_row = focused_win_idx
        else:
            selected_row = 0

        extra_args = [
            "-p",
            "Overview",
            "-mesg",
            header,
            "-selected-row",
            str(selected_row),
            "-theme-str",
            f"window {{ width: {width}px; height: {win_h}px; }} listview {{ columns: {cols}; lines: {lines}; }}",
        ]
        if active_indices:
            extra_args.extend(["-a", ",".join(str(i) for i in active_indices)])
        if empty_indices:
            extra_args.extend(["-u", ",".join(str(i) for i in empty_indices)])

        rc, choice = run_rofi(extra_args, "|".join(cards))
        if not choice.isdigit():
            return
        chosen_idx = int(choice)
        if not (0 <= chosen_idx < len(targets)):
            return

        target = targets[chosen_idx]
        if rc == ACTIONS["toggle_view"]:
            view_mode = "recent" if view_mode == "workspaces" else "workspaces"
            continue
        if rc == ACTIONS["toggle_empty"]:
            show_empty = not show_empty
            continue
        if target["kind"] != "window":
            if rc == ACTIONS["focus"]:
                hypr_dispatch(f"hl.dsp.focus({{ workspace = {target['workspace']} }})")
            return

        addr = normalized_address(str(target["address"]))
        win_sel = f"'address:{addr}'"
        current_ws = focused_ws if isinstance(focused_ws, int) and focused_ws > 0 else target["workspace"]

        if rc == ACTIONS["bring"]:
            hypr_dispatch(f"hl.dsp.window.move({{ workspace = {current_ws}, window = {win_sel} }})")
            hypr_dispatch(f"hl.dsp.focus({{ window = {win_sel} }})")
        elif rc == ACTIONS["monitor"]:
            mon_ids = sorted(mon_by_id.keys())
            if len(mon_ids) > 1:
                try:
                    pos = mon_ids.index(target["monitor"])
                except ValueError:
                    pos = 0
                dest_mon = mon_by_id[mon_ids[(pos + 1) % len(mon_ids)]]
                dest_ws = active_ws_by_mon.get(dest_mon.get("id"))
                if not isinstance(dest_ws, int):
                    dest_ws = target["workspace"]
                hypr_dispatch(f"hl.dsp.window.move({{ workspace = {dest_ws}, window = {win_sel} }})")
                if target["workspace"] in active_ws_ids:
                    hypr_dispatch(f"hl.dsp.focus({{ window = {win_sel} }})")
        elif rc == ACTIONS["float"]:
            hypr_dispatch(f"hl.dsp.window.float({{ action = 'toggle', window = {win_sel} }})")
        elif rc == ACTIONS["maximize"]:
            hypr_dispatch(f"hl.dsp.window.fullscreen({{ mode = 'maximized', action = 'toggle', window = {win_sel} }})")
        elif rc == ACTIONS["close"]:
            hypr_dispatch(f"hl.dsp.window.close({{ window = {win_sel} }})")
        else:
            hypr_dispatch(f"hl.dsp.focus({{ window = {win_sel} }})")
        return


if __name__ == "__main__":
    main()
PY
chmod +x hypr/scripts/overview-toggle.sh