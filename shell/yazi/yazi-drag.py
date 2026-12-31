#!/usr/bin/env python3
"""
yazi-drag.py - Ventana flotante Drag & Drop nativa (GTK4 / Wayland) sin compilar.

Provee tanto `Gdk.FileList` (apps GTK/Wayland nativas y portal) como
`text/uri-list` (Firefox, Chrome, Electron, Discord, Slack, Zed, etc.).
Se adapta automáticamente al tema activo del escritorio (hud-dark, hud-light, notch-dark, notch-light, retro-dark, retro-light).
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Pango  # noqa: E402


def detect_active_theme() -> str:
    env_theme = os.environ.get("DOTFILES_THEME", "").strip()
    if env_theme:
        return env_theme

    candidates = [
        Path.home() / ".dotfiles" / "hypr" / "themes" / "active",
        Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "hypr" / "themes" / "active",
    ]
    for link in candidates:
        try:
            if link.is_symlink() or link.exists():
                return link.resolve().name
        except OSError:
            pass
    return "hud-dark"


def theme_css(theme: str) -> bytes:
    if theme == "hud-dark":
        bg = "rgba(7, 16, 23, 0.94)"
        panel = "rgba(13, 30, 42, 0.90)"
        border = "rgba(45, 226, 230, 0.45)"
        accent = "#2de2e6"
        amber = "#ff9e2c"
        fg = "#d8f3f8"
        muted = "#5c8291"
        radius = "2px"
    elif theme == "hud-light":
        bg = "rgba(232, 239, 243, 0.96)"
        panel = "rgba(243, 247, 249, 0.96)"
        border = "rgba(0, 118, 138, 0.45)"
        accent = "#00768a"
        amber = "#b85600"
        fg = "#0f212b"
        muted = "#4f6f7e"
        radius = "2px"
    elif theme == "retro-light":
        bg = "rgba(180, 191, 162, 0.98)"
        panel = "rgba(194, 204, 178, 0.98)"
        border = "#23291e"
        accent = "#1b2017"
        amber = "#5b512c"
        fg = "#1b2017"
        muted = "#414b37"
        radius = "0px"
    elif theme == "retro-dark":
        bg = "rgba(24, 28, 21, 0.98)"
        panel = "rgba(34, 40, 29, 0.98)"
        border = "#8c9479"
        accent = "#c5ccb2"
        amber = "#c3a568"
        fg = "#cfd5bc"
        muted = "#80886d"
        radius = "0px"
    elif theme.endswith("-light"):
        bg = "rgba(233, 237, 241, 0.96)"
        panel = "rgba(255, 255, 255, 0.96)"
        border = "rgba(0, 108, 127, 0.35)"
        accent = "#006c7f"
        amber = "#0f7b5b"
        fg = "#171f26"
        muted = "#60707e"
        radius = "12px"
    else:
        bg = "rgba(13, 19, 23, 0.95)"
        panel = "rgba(24, 34, 40, 0.94)"
        border = "rgba(34, 211, 238, 0.35)"
        accent = "#22d3ee"
        amber = "#7dd3c8"
        fg = "#f0f6f8"
        muted = "#91a8b0"
        radius = "12px"

    css = f"""
    window {{
        background-color: {bg};
        color: {fg};
        border: 1px solid {border};
        border-radius: {radius};
    }}
    .hud-header {{
        padding: 10px 14px 6px 14px;
        border-bottom: 1px solid {border};
    }}
    .hud-title {{
        font-weight: 700;
        font-size: 13px;
        color: {accent};
    }}
    .hud-sub {{
        font-size: 11px;
        color: {muted};
    }}
    .drag-all {{
        background-color: {panel};
        color: {fg};
        border: 1px solid {border};
        border-radius: {radius};
        padding: 10px 12px;
        margin: 8px 12px 4px 12px;
    }}
    .drag-all:hover {{
        border-color: {amber};
    }}
    .drag-item {{
        background-color: {panel};
        color: {fg};
        border: 1px solid {border};
        border-radius: {radius};
        padding: 8px 10px;
        margin: 3px 12px;
    }}
    .drag-item:hover {{
        border-color: {accent};
    }}
    .drag-hint {{
        font-size: 11px;
        color: {amber};
        font-weight: 600;
    }}
    .close-btn {{
        background: transparent;
        color: {muted};
        border: 1px solid {border};
        border-radius: {radius};
        padding: 2px 8px;
        min-height: 22px;
    }}
    .close-btn:hover {{
        color: {fg};
        border-color: {accent};
    }}
    """
    return css.encode("utf-8")


def make_content_provider(paths: list[Path]) -> Gdk.ContentProvider:
    gfiles = [Gio.File.new_for_path(str(p)) for p in paths]
    file_list = Gdk.FileList.new_from_list(gfiles)
    uri_lines = "\r\n".join(gf.get_uri() for gf in gfiles) + "\r\n"
    return Gdk.ContentProvider.new_union([
        Gdk.ContentProvider.new_for_value(file_list),
        Gdk.ContentProvider.new_for_bytes("text/uri-list", GLib.Bytes.new(uri_lines.encode("utf-8"))),
    ])


class DragWindow(Gtk.ApplicationWindow):
    def __init__(self, app: Gtk.Application, paths: list[Path], auto_close: bool) -> None:
        super().__init__(application=app, title="Arrastrar archivos — Yazi")
        self.auto_close = auto_close
        self.set_default_size(360, min(420, 120 + len(paths) * 46))
        self.set_resizable(True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.set_child(root)

        # Header
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        header.add_css_class("hud-header")

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        title_box.set_hexpand(True)
        lbl_title = Gtk.Label(
            label="DRAG // ARRASTRAR ARCHIVOS"
            if detect_active_theme() in ("hud-dark", "hud-light")
            else "Arrastrar archivos"
        )
        lbl_title.set_xalign(0)
        lbl_title.add_css_class("hud-title")
        lbl_sub = Gtk.Label(label="Arrastrá hacia Firefox, Chrome, Discord o carpeta · Esc para cerrar")
        lbl_sub.set_xalign(0)
        lbl_sub.set_ellipsize(Pango.EllipsizeMode.END)
        lbl_sub.add_css_class("hud-sub")
        title_box.append(lbl_title)
        title_box.append(lbl_sub)

        btn_close = Gtk.Button(label="Cerrar")
        btn_close.add_css_class("close-btn")
        btn_close.connect("clicked", lambda *_: self.close())

        header.append(title_box)
        header.append(btn_close)
        root.append(header)

        # Opción grupal si hay varios archivos
        if len(paths) > 1:
            all_box = self._build_drag_row(
                paths,
                f"Arrastrar selección completa ({len(paths)} elementos)",
                "Selección múltiple",
                "drag-all",
                icon_name="document-multiple",
            )
            root.append(all_box)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        list_box.set_margin_top(4)
        list_box.set_margin_bottom(10)

        for p in paths:
            icon = "folder" if p.is_dir() else "text-x-generic"
            row = self._build_drag_row([p], p.name, str(p.parent), "drag-item", icon_name=icon)
            list_box.append(row)

        scrolled.set_child(list_box)
        root.append(scrolled)

        # Escape / q para cerrar rápido
        key_ctrl = Gtk.EventControllerKey()
        key_ctrl.connect("key-pressed", self._on_key_pressed)
        self.add_controller(key_ctrl)

    def _on_key_pressed(self, _ctrl, keyval: int, _keycode: int, _state: Gdk.ModifierType) -> bool:
        if keyval in (Gdk.KEY_Escape, Gdk.KEY_q, Gdk.KEY_Q):
            self.close()
            return True
        return False

    def _build_drag_row(
        self,
        paths: list[Path],
        primary_text: str,
        secondary_text: str,
        css_class: str,
        icon_name: str,
    ) -> Gtk.Box:
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        box.add_css_class(css_class)

        img = Gtk.Image.new_from_icon_name(icon_name)
        img.set_pixel_size(22)
        box.append(img)

        text_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        text_col.set_hexpand(True)

        lbl_main = Gtk.Label(label=primary_text)
        lbl_main.set_xalign(0)
        lbl_main.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
        text_col.append(lbl_main)

        lbl_sec = Gtk.Label(label=secondary_text)
        lbl_sec.set_xalign(0)
        lbl_sec.set_ellipsize(Pango.EllipsizeMode.START)
        lbl_sec.add_css_class("hud-sub")
        text_col.append(lbl_sec)
        box.append(text_col)

        hint = Gtk.Label(label="⠿")
        hint.add_css_class("drag-hint")
        box.append(hint)

        drag = Gtk.DragSource()
        drag.set_actions(Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK)
        drag.connect("prepare", lambda _src, _x, _y: make_content_provider(paths))
        drag.connect("drag-end", self._on_drag_end)
        box.add_controller(drag)

        return box

    def _on_drag_end(self, _src: Gtk.DragSource, _drag: Gdk.Drag, delete_data: bool) -> None:
        if self.auto_close:
            GLib.timeout_add(150, self._close_timeout)

    def _close_timeout(self) -> bool:
        self.close()
        return False


def main() -> int:
    args = sys.argv[1:]
    auto_close = True
    raw_paths: list[str] = []
    for arg in args:
        if arg == "--keep":
            auto_close = False
        else:
            raw_paths.append(arg)

    paths: list[Path] = []
    for raw in raw_paths:
        p = Path(raw).expanduser().resolve()
        if p.exists():
            paths.append(p)

    if not paths:
        print("Uso: yazi-drag.py [--keep] <archivo1> [archivo2 ...]", file=sys.stderr)
        return 1

    app = Gtk.Application(
        application_id="org.dotfiles.yazi-drag",
        flags=Gio.ApplicationFlags.NON_UNIQUE,
    )

    def on_activate(gtk_app: Gtk.Application) -> None:
        provider = Gtk.CssProvider()
        provider.load_from_data(theme_css(detect_active_theme()))
        display = Gdk.Display.get_default()
        if display is not None:
            Gtk.StyleContext.add_provider_for_display(
                display,
                provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )
        win = DragWindow(gtk_app, paths, auto_close=auto_close)
        win.present()

    app.connect("activate", on_activate)
    return app.run(None)


if __name__ == "__main__":
    raise SystemExit(main())
