#!/usr/bin/env bash
# ==============================================================================
# Selector visual de ventanas activas y workspaces (Overview en Quickshell o
# tarjetas grandes en Rofi 2.0 según el stack visual del tema activo).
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
CARD_FONT="$(desktop_scaled_font_desc "$(desktop_theme_prop "FONT_ROFI" "$ACTIVE_THEME" "Inter 13px")")"
THEME="${XDG_CONFIG_HOME:-$HOME/.config}/rofi/overview.rasi"

# Cerrar fuzzel si estuviera abierto y alternar si este selector ya está visible.
pkill -x fuzzel 2>/dev/null || true
if pids="$(pgrep -x rofi 2>/dev/null)"; then
    was_overview=0
    for pid in $pids; do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "overview.rasi"; then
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
CARD_FONT = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else "Inter 13px"
FOCUS_GUARD = sys.argv[3] if len(sys.argv) > 3 else ""
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
APPS_CACHE = RUNTIME_DIR / "rofi-apps-cache.json"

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
    (("wireshark", "remmina", "rustdesk", "nm-connection"), "󰤨"),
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
    elif n <= 10 and mon_w >= 1560:
        cols, lines, width = 5, 2, 1340
    elif n <= 12 and mon_w >= 1560:
        # 6 columnas = 1 fila por monitor (WS 1-6 arriba, WS 7-12 abajo)
        cols, lines, width = 6, 2, 1460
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
    if lines <= 1:
        return 285
    if lines == 2:
        return 450
    return min(620, max(450, int(mon_h * 0.84)))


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


def run_rofi(args: list[str], options_str: str) -> str:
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
    return (out or "").strip()


def main() -> None:
    clients_raw = run_json(["hyprctl", "clients", "-j"])
    workspaces_raw = run_json(["hyprctl", "workspaces", "-j"])
    monitors = run_json(["hyprctl", "monitors", "-j"])

    mon_w, mon_h = focused_monitor_size(monitors)
    enabled_monitors = [m for m in monitors if not m.get("disabled")]
    mon_count = len(enabled_monitors)

    active_ws_ids: set[int] = set()
    for m in enabled_monitors:
        aw = m.get("activeWorkspace") or {}
        if isinstance(aw.get("id"), int):
            active_ws_ids.add(aw["id"])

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

    for ws_list in clients_by_ws.values():
        ws_list.sort(key=lambda c: c.get("focusHistoryID") if c.get("focusHistoryID") is not None else 9999)
    special_clients.sort(key=lambda c: c.get("focusHistoryID") if c.get("focusHistoryID") is not None else 9999)

    ws_meta: dict[int, dict] = {}
    for w in workspaces_raw:
        wid = w.get("id")
        if isinstance(wid, int) and wid > 0:
            ws_meta[wid] = w
    for wid in clients_by_ws:
        ws_meta.setdefault(wid, {"id": wid, "name": str(wid), "monitor": ""})

    normal_ws_ids = sorted(ws_meta.keys())

    # Estimar límite de caracteres según columnas previstas antes de generar tarjetas
    est_items = sum(max(1, len(clients_by_ws.get(wid, []))) for wid in normal_ws_ids) + len(special_clients)
    cols, lines, width = compute_grid(max(est_items, 1), mon_w, mon_h)
    title_limit = 18 if cols >= 6 else (20 if cols == 5 else (24 if cols == 4 else 26))
    app_limit = 15 if cols >= 6 else (17 if cols == 5 else (20 if cols == 4 else 22))

    cache = load_app_cache()
    cards: list[str] = []
    targets: list[tuple[str, str]] = []
    active_indices: list[int] = []
    empty_indices: list[int] = []
    focused_win_idx: int | None = None
    best_prev_idx: int | None = None
    best_prev_hist = 10**9

    def append_window_card(c: dict, ws_label: str, is_ws_visible: bool) -> None:
        nonlocal focused_win_idx, best_prev_idx, best_prev_hist
        idx = len(cards)
        addr = c.get("address", "")
        targets.append(("window", addr))

        fhist = c.get("focusHistoryID")
        if fhist == 0:
            active_indices.append(idx)
            if focused_win_idx is None:
                focused_win_idx = idx
        elif isinstance(fhist, int) and fhist > 0 and fhist < best_prev_hist:
            best_prev_hist = fhist
            best_prev_idx = idx

        app_name, glyph = resolve_app(c, cache)
        grouped = c.get("grouped") or []
        if isinstance(grouped, list) and len(grouped) > 1:
            names = [app_name]
            for g_addr in grouped:
                gc = by_addr.get(g_addr)
                if gc and g_addr != addr:
                    g_name, _ = resolve_app(gc, cache)
                    if g_name not in names:
                        names.append(g_name)
            if len(names) > 1:
                app_label = " + ".join(names[:2]) + (f" (+{len(names) - 2})" if len(names) > 2 else "")
            else:
                app_label = f"{app_name} · {len(grouped)} tabs"
        else:
            app_label = app_name

        raw_title = clean_text(c.get("title") or c.get("initialTitle") or "(sin título)")
        if raw_title == app_name:
            raw_title = "Ventana principal"

        badges = [ws_label]
        if fhist == 0:
            badges.append("activa")
        elif c.get("hidden") is True:
            badges.append("en grupo")
        elif is_ws_visible:
            badges.append("visible")

        cards.append(
            format_card(
                glyph,
                truncate(clean_text(app_label), app_limit),
                truncate(raw_title, title_limit),
                " · ".join(badges),
            )
        )

    for wid in normal_ws_ids:
        ws_clients = clients_by_ws.get(wid, [])
        is_visible = wid in active_ws_ids
        if ws_clients:
            for c in ws_clients:
                append_window_card(c, f"WS {wid}", is_visible)
        else:
            idx = len(cards)
            targets.append(("workspace", str(wid)))
            mon_name = clean_text(str(ws_meta[wid].get("monitor") or ""))
            if is_visible:
                active_indices.append(idx)
                glyph = "󰍹"
                subtitle = "En pantalla · libre"
            else:
                empty_indices.append(idx)
                glyph = "󰖲"
                subtitle = "Inactivo · libre"

            badge = f"{mon_name} · Enter" if (mon_count > 1 and mon_name) else "Enter para ir"
            cards.append(format_card(glyph, f"Workspace {wid}", subtitle, badge))

    for c in special_clients:
        ws_name = str((c.get("workspace") or {}).get("name") or "especial")
        ws_label = ws_name.removeprefix("special:")
        append_window_card(c, f"[{ws_label}]", False)

    if not cards:
        header = (
            "<b>Ventanas y workspaces</b>\n"
            "<span size='small' alpha='72%'>Esc o Enter para cerrar</span>"
        )
        run_rofi(
            [
                "-p",
                "Ventanas",
                "-mesg",
                header,
                "-theme-str",
                "window { width: 380px; height: 285px; } listview { columns: 1; lines: 1; }",
            ],
            format_card("󰖲", "Sin workspaces", "No se detectaron salidas activas", "Esc para cerrar"),
        )
        return

    n = len(cards)
    cols, lines, width = compute_grid(n, mon_w, mon_h)
    win_h = compute_window_height(lines, mon_h)
    win_count = len(clients)
    ws_count = len(normal_ws_ids)

    if win_count >= 2 and best_prev_idx is not None:
        selected_row = best_prev_idx
    elif focused_win_idx is not None:
        selected_row = focused_win_idx
    else:
        selected_row = 0

    win_txt = "1 ventana" if win_count == 1 else f"{win_count} ventanas"
    header = (
        f"<b>{win_txt} · {ws_count} workspaces</b>\n"
        "<span size='small' alpha='72%'>← → ↑ ↓ elegir · Enter ir/enfocar · Esc cerrar</span>"
    )

    extra_args = [
        "-p",
        "Ventanas",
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

    choice = run_rofi(extra_args, "|".join(cards))
    if not choice.isdigit():
        return
    chosen_idx = int(choice)
    if 0 <= chosen_idx < len(targets):
        kind, val = targets[chosen_idx]
        if kind == "window" and val:
            dsp = f"hl.dsp.focus({{ window = 'address:{val}' }})"
        else:
            dsp = f"hl.dsp.focus({{ workspace = {val} }})"
        subprocess.Popen(
            ["hyprctl", "dispatch", dsp],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )


if __name__ == "__main__":
    main()
PY
