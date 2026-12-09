#!/usr/bin/env python3
"""
Cierra Rofi 2.0 ante pérdida de foco o clic fuera de su ventana en Hyprland.

En Wayland (wlr-layer-shell), Rofi 2.0 no implementa exit-on-keyboard-focus-loss
y `click-to-exit` no recibe clics fuera de su superficie. Este guard ligero vive
solo mientras dura la instancia de Rofi (sin daemon permanente ni demora al abrir):
  1. Observa `socket2` de Hyprland (cambio de ventana activa, monitor, workspace o
     apertura de otra capa interactiva).
  2. Coloca una superficie invisible Layer.TOP (`rofi-backdrop`, por debajo de
     Layer.OVERLAY donde vive Rofi) que cierra Rofi si se hace clic fuera, incluso
     sobre la ventana que ya estaba activa o sobre el fondo de pantalla.
  3. Termina automáticamente vía `pidfd_open` en cuanto Rofi se cierra.
"""

from __future__ import annotations

import ctypes
import os
import signal
import socket
import sys
import time
from typing import Any

# gtk4-layer-shell debe cargarse antes que libwayland-client (importado por Gtk/Gdk).
try:
    ctypes.CDLL("libgtk4-layer-shell.so.0", mode=ctypes.RTLD_GLOBAL)
except OSError:
    pass

import gi  # noqa: E402

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

try:
    gi.require_version("GLibUnix", "2.0")
    from gi.repository import GLibUnix  # type: ignore  # noqa: E402
except (ImportError, ValueError):
    GLibUnix = None  # type: ignore

try:
    gi.require_version("Gtk4LayerShell", "1.0")
    from gi.repository import Gtk4LayerShell  # type: ignore  # noqa: E402

    HAS_LAYER_SHELL = True
except (ImportError, ValueError):
    Gtk4LayerShell = None  # type: ignore
    HAS_LAYER_SHELL = False

CSS_BACKDROP = """
window.rofi-backdrop-win,
window.rofi-backdrop-win.background {
    background: none;
    background-color: transparent;
    border: none;
    box-shadow: none;
}
"""

IGNORED_LAYERS = {
    "",
    "rofi",
    "rofi-backdrop",
    "notifications",
    "swaync-notification-window",
    "swayosd",
    "hypr-desktop-widgets",
}


class RofiFocusGuard:
    def __init__(self, rofi_pid: int) -> None:
        self.rofi_pid = rofi_pid
        self.start_ts = time.monotonic()
        self.closed = False
        self.loop = GLib.MainLoop()
        self.windows: list[Gtk.Window] = []
        self._sock: socket.socket | None = None
        self._sock_buf = ""
        self._pidfd: int | None = None

    def _fd_add(self, fd: int, cond: Any, cb: Any) -> int:
        if GLibUnix is not None:
            return GLibUnix.fd_add_full(GLib.PRIORITY_DEFAULT, fd, cond, cb)
        return GLib.unix_fd_add_full(GLib.PRIORITY_DEFAULT, fd, cond, cb)

    def _pid_alive(self) -> bool:
        try:
            os.kill(self.rofi_pid, 0)
            return True
        except OSError:
            return False

    def close_rofi(self, *_args: Any) -> None:
        if not self.closed:
            self.closed = True
            try:
                os.kill(self.rofi_pid, signal.SIGTERM)
            except OSError:
                pass
        self.shutdown()

    def shutdown(self, *_args: Any) -> bool:
        for win in self.windows:
            try:
                win.close()
            except Exception:
                pass
        self.windows.clear()
        if self._sock is not None:
            try:
                self._sock.close()
            except OSError:
                pass
            self._sock = None
        if self._pidfd is not None:
            try:
                os.close(self._pidfd)
            except OSError:
                pass
            self._pidfd = None
        if self.loop.is_running():
            self.loop.quit()
        return False

    def _setup_pid_watch(self) -> None:
        if hasattr(os, "pidfd_open"):
            try:
                self._pidfd = os.pidfd_open(self.rofi_pid)
                self._fd_add(
                    self._pidfd,
                    GLib.IOCondition.IN | GLib.IOCondition.ERR | GLib.IOCondition.HUP,
                    self._on_pid_exit,
                )
                return
            except OSError:
                pass
        GLib.timeout_add(120, self._poll_pid)

    def _on_pid_exit(self, *_args: Any) -> bool:
        self.shutdown()
        return False

    def _poll_pid(self) -> bool:
        if not self._pid_alive():
            self.shutdown()
            return False
        return True

    def _setup_socket2(self) -> None:
        sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
        rt = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
        if not sig:
            return
        sock_path = os.path.join(rt, "hypr", sig, ".socket2.sock")
        if not os.path.exists(sock_path):
            return
        try:
            sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            sock.connect(sock_path)
            sock.setblocking(False)
            self._sock = sock
            self._fd_add(
                sock.fileno(),
                GLib.IOCondition.IN | GLib.IOCondition.HUP | GLib.IOCondition.ERR,
                self._on_socket_data,
            )
        except OSError:
            pass

    def _on_socket_data(self, *_args: Any) -> bool:
        if self._sock is None:
            return False
        try:
            chunk = self._sock.recv(4096)
        except BlockingIOError:
            return True
        except OSError:
            return False

        if not chunk:
            return False

        self._sock_buf += chunk.decode("utf-8", "ignore")
        while "\n" in self._sock_buf:
            line, self._sock_buf = self._sock_buf.split("\n", 1)
            self._handle_event(line.strip())
        return True

    def _handle_event(self, line: str) -> None:
        if not line or ">>" not in line:
            return
        ev, payload = line.split(">>", 1)

        if ev == "closelayer" and payload.strip() == "rofi":
            self.shutdown()
            return

        # Evitar falsos disparos en los primeros 150ms mientras otro popup cierra
        if (time.monotonic() - self.start_ts) < 0.15:
            return

        if ev in ("activewindowv2", "focusedmon", "workspace", "activespecial"):
            self.close_rofi()
            return

        if ev == "openlayer":
            ns = payload.strip()
            if ns not in IGNORED_LAYERS:
                self.close_rofi()

    def _setup_backdrop(self) -> None:
        if not HAS_LAYER_SHELL:
            return
        Gtk.init()
        if not Gtk4LayerShell.is_supported():
            return

        dpy = Gdk.Display.get_default()
        if dpy is None:
            return

        provider = Gtk.CssProvider()
        provider.load_from_string(CSS_BACKDROP) if hasattr(provider, "load_from_string") else provider.load_from_data(CSS_BACKDROP.encode("utf-8"))
        Gtk.StyleContext.add_provider_for_display(
            dpy, provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
        )

        model = dpy.get_monitors()
        for i in range(model.get_n_items()):
            mon = model.get_item(i)
            if mon is None:
                continue
            win = Gtk.Window()
            win.add_css_class("rofi-backdrop-win")
            win.set_decorated(False)
            backdrop_da = Gtk.DrawingArea()
            backdrop_da.set_hexpand(True)
            backdrop_da.set_vexpand(True)
            backdrop_da.set_draw_func(
                lambda _a, cr, _w, _h: (cr.set_source_rgba(0.0, 0.0, 0.0, 0.004), cr.paint())
            )
            win.set_child(backdrop_da)

            Gtk4LayerShell.init_for_window(win)
            Gtk4LayerShell.set_namespace(win, "rofi-backdrop")
            Gtk4LayerShell.set_layer(win, Gtk4LayerShell.Layer.TOP)
            Gtk4LayerShell.set_keyboard_mode(win, Gtk4LayerShell.KeyboardMode.NONE)
            Gtk4LayerShell.set_exclusive_zone(win, -1)
            Gtk4LayerShell.set_monitor(win, mon)
            for edge in (
                Gtk4LayerShell.Edge.TOP,
                Gtk4LayerShell.Edge.BOTTOM,
                Gtk4LayerShell.Edge.LEFT,
                Gtk4LayerShell.Edge.RIGHT,
            ):
                Gtk4LayerShell.set_anchor(win, edge, True)

            click = Gtk.GestureClick()
            click.set_button(0)  # cualquier botón del mouse
            click.connect("pressed", self.close_rofi)
            win.add_controller(click)

            win.present()
            self.windows.append(win)

    def run(self) -> int:
        if not self._pid_alive():
            return 0
        sig_add = GLibUnix.signal_add if GLibUnix is not None else GLib.unix_signal_add
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, self.shutdown)
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, self.shutdown)
        self._setup_pid_watch()
        self._setup_socket2()
        self._setup_backdrop()
        if not self._pid_alive():
            self.shutdown()
            return 0
        self.loop.run()
        return 0


def main() -> int:
    if len(sys.argv) != 2 or not sys.argv[1].isdigit():
        return 1
    return RofiFocusGuard(int(sys.argv[1])).run()


if __name__ == "__main__":
    raise SystemExit(main())
