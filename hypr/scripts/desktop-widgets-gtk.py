#!/usr/bin/env python3
"""
Tarjetas flotantes de telemetría (GTK4 + Cairo + gtk4-layer-shell) y motor de
alertas por histéresis para el stack Waybar + Rofi + Fuzzel + SwayNC (init-hud).

Aislado por completo de Quickshell:
  - Consume hypr/scripts/telemetry-collector.py vía stdout NDJSON
  - Mantiene snapshot en tmpfs (/dev/shm/hypr-telemetry-$UID.json) para que
    Waybar lea VRAM, mini-PSI y servicios con coste casi nulo
  - Dibuja 6 tarjetas independientes (WlrLayer.BOTTOM, click-through) en el
    monitor secundario en multi-monitor (fallback al único monitor)
  - Dispara alertas críticas con histéresis vía notify-send hacia SwayNC

Uso:
  desktop-widgets-gtk.py [--preview] [--alerts-only] [--interval 2.0]
"""

from __future__ import annotations

import argparse
import collections
import ctypes
import fcntl
import json
import math
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
from typing import Any

# gtk4-layer-shell exige cargarse ANTES que libwayland-client (importado por Gtk/Gdk)
try:
    ctypes.CDLL("libgtk4-layer-shell.so.0", mode=ctypes.RTLD_GLOBAL)
except OSError:
    pass

import cairo
import gi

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


SCRIPT_DIR = os.path.dirname(os.path.realpath(__file__))
COLLECTOR_PATH = os.path.join(SCRIPT_DIR, "telemetry-collector.py")
CONFIG_HOME = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
WIDGETS_CFG_PATH = os.path.join(CONFIG_HOME, "hypr", "widgets.json")
SHM_TELEMETRY_PATH = f"/dev/shm/hypr-telemetry-{os.getuid()}.json"
PID_FILE = os.path.join(RUNTIME_DIR, "hypr-desktop-widgets.pid")
LOCK_FILE = os.path.join(RUNTIME_DIR, "hypr-desktop-widgets.lock")

# Paleta INIT // HUD (exacta a init-hud / Theme.qml)
C_BG_CARD = (13 / 255.0, 30 / 255.0, 42 / 255.0, 0.90)
C_CYAN = (45 / 255.0, 226 / 255.0, 230 / 255.0)
C_EMERALD = (44 / 255.0, 234 / 255.0, 163 / 255.0)
C_AMBER = (255 / 255.0, 158 / 255.0, 44 / 255.0)
C_CRIMSON = (255 / 255.0, 42 / 255.0, 75 / 255.0)
C_OUTLINE = (27 / 255.0, 66 / 255.0, 84 / 255.0)
C_FG = (216 / 255.0, 243 / 255.0, 248 / 255.0)
C_FG_MUTED = (152 / 255.0, 190 / 255.0, 201 / 255.0)
C_FG_SUBTLE = (92 / 255.0, 130 / 255.0, 145 / 255.0)

CSS_STYLES = """
window.desktop-widgets-win,
window.desktop-widgets-win.background,
window.desktop-widgets-win > box {
    background: none;
    background-color: transparent;
    border: none;
    box-shadow: none;
}

.hud-card {
    background-color: rgba(13, 30, 42, 0.90);
    border: 1px solid rgba(45, 226, 230, 0.28);
    border-radius: 2px;
    padding: 20px;
}

.hud-hdr {
    font-family: "JetBrains Mono", "Inter", monospace;
    font-size: 13px;
    font-weight: 700;
}
.hdr-primary { color: #2de2e6; }
.hdr-secondary { color: #2ceaa3; }
.hdr-amber { color: #ff9e2c; }
.hdr-crimson { color: #ff2a4b; }

.hud-badge {
    font-family: "JetBrains Mono", monospace;
    font-size: 12px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #98bec9;
}

.hud-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 11px;
    font-variant-numeric: tabular-nums;
    color: #98bec9;
}

.hud-subtle {
    font-family: "JetBrains Mono", monospace;
    font-size: 11px;
    font-variant-numeric: tabular-nums;
    color: #5c8291;
}

.hud-model {
    font-family: "Inter", "JetBrains Mono", sans-serif;
    font-size: 11px;
    color: #98bec9;
}

.hud-big {
    font-family: "JetBrains Mono", monospace;
    font-size: 24px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #d8f3f8;
}

.hud-med {
    font-family: "JetBrains Mono", monospace;
    font-size: 20px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #d8f3f8;
}

.hud-donut-val {
    font-family: "JetBrains Mono", monospace;
    font-size: 15px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #d8f3f8;
}

.hud-donut-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 10px;
    font-variant-numeric: tabular-nums;
    color: #98bec9;
}

.hud-donut-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 9px;
    font-weight: 600;
    letter-spacing: 1px;
    color: #5c8291;
}

.hud-therm-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 10px;
    font-weight: 700;
    letter-spacing: 0.6px;
    color: #5c8291;
}

.hud-therm-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 10px;
    font-weight: 500;
    font-variant-numeric: tabular-nums;
    color: #98bec9;
}

.hud-therm-val {
    font-family: "JetBrains Mono", monospace;
    font-size: 20px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: #d8f3f8;
}

.hud-pill {
    border-radius: 2px;
    padding: 4px 9px;
    border: 1px solid rgba(27, 66, 84, 0.70);
    background-color: rgba(10, 22, 32, 0.90);
}
.hud-pill.ok {
    border-color: rgba(44, 234, 163, 0.36);
    background-color: rgba(19, 41, 57, 0.95);
}
.hud-pill.down {
    border-color: #ff2a4b;
    background-color: #3b0a16;
}
.hud-pill-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 11px;
    font-weight: 600;
    letter-spacing: 0.4px;
    color: #5c8291;
}
.hud-pill.ok .hud-pill-lbl { color: #d8f3f8; }
.hud-pill.down .hud-pill-lbl { color: #ffd6dc; font-weight: 700; }

.hud-pill-det {
    font-family: "JetBrains Mono", monospace;
    font-size: 10px;
    font-variant-numeric: tabular-nums;
    color: #98bec9;
}
.hud-pill.down .hud-pill-det { color: #ffd6dc; }

.text-ok { color: #2ceaa3; }
.text-primary { color: #2de2e6; }
.text-amber { color: #ff9e2c; }
.text-crimson { color: #ff2a4b; }
.hud-vsep { background-color: rgba(45, 226, 230, 0.22); }
flowboxchild { padding: 0; margin: 0; background: transparent; }
"""


def rgba(rgb: tuple[float, float, float], alpha: float = 1.0) -> tuple[float, float, float, float]:
    return (rgb[0], rgb[1], rgb[2], alpha)


def load_widgets_config() -> dict[str, Any]:
    cfg: dict[str, Any] = {
        "showDesktopWidgets": True,
        "desktopWidgetsMonitor": "secondary",
        "desktopWidgetsPosition": "right",
        "alertsEnabled": True,
    }
    try:
        with open(WIDGETS_CFG_PATH, "r", encoding="utf-8") as f:
            raw = json.load(f)
        if isinstance(raw, dict):
            for k in cfg:
                if k in raw:
                    cfg[k] = raw[k]
    except Exception:
        pass
    return cfg


def fmt_rate_kb(kbs: float) -> str:
    v = float(kbs or 0.0)
    if v >= 1024.0:
        return f"{v / 1024.0:.1f} M/s"
    if v >= 100.0:
        return f"{round(v)} K/s"
    return f"{v:.1f} K/s"


def fmt_disk_mb(mbs: float) -> str:
    v = float(mbs or 0.0)
    if v >= 100.0:
        return f"{round(v)} MB/s"
    return f"{v:.1f} MB/s"


def fmt_gib_from_mib(mib: float) -> str:
    return f"{float(mib or 0.0) / 1024.0:.1f}"


def set_label_state(lbl: Gtk.Label, state_cls: str | None) -> None:
    for cls in ("text-ok", "text-primary", "text-amber", "text-crimson"):
        lbl.remove_css_class(cls)
    if state_cls:
        lbl.add_css_class(state_cls)


# ------------------------------------------------------------------------------
# Motor de alertas por histéresis hacia SwayNC (notify-send -u critical)
# ------------------------------------------------------------------------------


class AlertWatcher:
    def __init__(self) -> None:
        self.enabled: bool = True
        self._since: dict[str, float] = {}
        self._active: dict[str, bool] = {}
        self._last_sent: dict[str, float] = {}

    def _evaluate(
        self,
        key: str,
        triggered: bool,
        recovered: bool,
        hold_sec: float,
        cooldown_sec: float,
        title: str,
        body: str,
        now_ms: float,
    ) -> None:
        if triggered:
            if key not in self._since:
                self._since[key] = now_ms
            if (now_ms - self._since[key]) >= hold_sec * 1000.0:
                last = self._last_sent.get(key, 0.0)
                if not self._active.get(key, False) and (now_ms - last) >= cooldown_sec * 1000.0:
                    self._active[key] = True
                    self._last_sent[key] = now_ms
                    self.send_alert(title, body)
        else:
            self._since.pop(key, None)
            if recovered and self._active.get(key, False):
                self._active[key] = False

    def send_alert(self, title: str, body: str) -> None:
        if not shutil.which("notify-send"):
            return
        try:
            subprocess.Popen(
                ["notify-send", "-u", "critical", "-a", "Sistema", "-t", "7000", title, body],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            pass

    def trigger_test(self) -> None:
        self.send_alert(
            "Prueba de alerta de telemetría",
            "Sistema de alertas con histéresis activo hacia SwayNC.",
        )

    def process(self, data: dict[str, Any]) -> None:
        if not self.enabled:
            return
        now_ms = time.monotonic() * 1000.0

        # 1. VRAM crítica (>= 92%, recupera < 85%)
        gpu_ok = bool(data.get("gpuAvailable"))
        vram_pct = int(data.get("gpuVramPct") or 0)
        self._evaluate(
            "vram",
            gpu_ok and vram_pct >= 92,
            not gpu_ok or vram_pct < 85,
            4.0,
            180.0,
            f"VRAM crítica ({vram_pct}%)",
            f"{fmt_gib_from_mib(data.get('gpuVramUsedMiB', 0))} / {fmt_gib_from_mib(data.get('gpuVramTotalMiB', 0))} GiB — riesgo de offloading a RAM.",
            now_ms,
        )

        # 2. PSI Memoria (>= 15.0, recupera < 6.0)
        psi_mem = float(data.get("psiMemAvg10") or 0.0)
        self._evaluate(
            "psi_mem",
            psi_mem >= 15.0,
            psi_mem < 6.0,
            4.0,
            180.0,
            f"Presión de memoria alta (PSI {psi_mem:.1f})",
            f"RAM disponible: {float(data.get('memAvailableGiB') or 0):.1f} GiB · Swap I/O ↑{round(float(data.get('swapOutKBs') or 0))} K/s",
            now_ms,
        )

        # 3. PSI I/O (>= 25.0, recupera < 10.0)
        psi_io = float(data.get("psiIoAvg10") or 0.0)
        self._evaluate(
            "psi_io",
            psi_io >= 25.0,
            psi_io < 10.0,
            4.0,
            180.0,
            f"Saturación de disco (PSI I/O {psi_io:.1f})",
            f"NVMe R {float(data.get('diskReadMBs') or 0):.1f} / W {float(data.get('diskWriteMBs') or 0):.1f} MB/s",
            now_ms,
        )

        # 4. CPU throttling
        throttling = bool(data.get("cpuThrottling"))
        self._evaluate(
            "cpu_throt",
            throttling,
            not throttling,
            4.0,
            240.0,
            "Throttling térmico en CPU",
            f"Frecuencia actual {float(data.get('cpuFreqGhz') or 0):.2f} GHz · Temp {int(data.get('cpuTempC') or -1)}°C",
            now_ms,
        )

        # 5. Térmica CPU / GPU (>= 86°C, recupera <= 78°C)
        cpu_t = int(data.get("cpuTempC") or -1)
        gpu_t = int(data.get("gpuTempC") or -1) if gpu_ok else -1
        hot_t = max(cpu_t, gpu_t)
        hot_src = "GPU" if (gpu_ok and gpu_t >= cpu_t) else "CPU"
        self._evaluate(
            "thermal_core",
            hot_t >= 86,
            0 <= hot_t <= 78,
            5.0,
            240.0,
            f"Temperatura alta en {hot_src} ({hot_t}°C)",
            "Sesión prolongada cerca del límite térmico.",
            now_ms,
        )

        # 6. Térmica NVMe (>= 72°C, recupera <= 64°C)
        nvme_t = int(data.get("nvmeTempC") or -1)
        self._evaluate(
            "thermal_nvme",
            nvme_t >= 72,
            0 <= nvme_t <= 64,
            5.0,
            300.0,
            f"NVMe caliente ({nvme_t}°C)",
            "La controladora NVMe puede degradar velocidad secuencial.",
            now_ms,
        )

        # 7. Servicios críticos caídos
        down_svcs = [
            str(s.get("label") or "")
            for s in (data.get("services") or [])
            if isinstance(s, dict) and s.get("critical") and s.get("status") == "down"
        ]
        self._evaluate(
            "svc_down",
            len(down_svcs) > 0,
            len(down_svcs) == 0,
            4.0,
            300.0,
            f"Servicio crítico caído: {', '.join(down_svcs)}" if down_svcs else "Servicio crítico caído",
            "Revisar estado con systemctl --user o devctl status.",
            now_ms,
        )


# ------------------------------------------------------------------------------
# Primitivas vectoriales Cairo (idénticas a las de Quickshell)
# ------------------------------------------------------------------------------


class HudBracketOverlay(Gtk.DrawingArea):
    def __init__(self, accent: tuple[float, float, float] = C_CYAN) -> None:
        super().__init__()
        self.accent = accent
        self.set_can_target(False)
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_draw_func(self._draw)

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 20 or h < 20:
            return
        s = 7.0
        b = 0.5
        cr.set_source_rgba(*rgba(self.accent, 0.42))
        cr.set_line_width(1.0)
        cr.set_line_cap(cairo.LINE_CAP_SQUARE)

        # Top-left ┌
        cr.move_to(b, s)
        cr.line_to(b, b)
        cr.line_to(s, b)
        # Top-right ┐
        cr.move_to(w - s, b)
        cr.line_to(w - b, b)
        cr.line_to(w - b, s)
        # Bottom-left └
        cr.move_to(b, h - s)
        cr.line_to(b, h - b)
        cr.line_to(s, h - b)
        # Bottom-right ┘
        cr.move_to(w - s, h - b)
        cr.line_to(w - b, h - b)
        cr.line_to(w - b, h - s)
        cr.stroke()


def wrap_hud_card(child: Gtk.Widget, accent: tuple[float, float, float] = C_CYAN) -> Gtk.Overlay:
    card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    card.add_css_class("hud-card")
    card.append(child)

    overlay = Gtk.Overlay()
    overlay.set_child(card)
    overlay.add_overlay(HudBracketOverlay(accent))
    return overlay


class ArcGaugeBox(Gtk.Overlay):
    """Medidor radial abierto 240° con 13 ticks radiales + hairline interior."""

    def __init__(
        self,
        label: str,
        base_color: tuple[float, float, float] = C_CYAN,
        secondary_color: tuple[float, float, float, float] = rgba(C_CYAN, 0.32),
        warn_threshold: float = 0.80,
        crit_threshold: float = 0.92,
        size: int = 98,
    ) -> None:
        super().__init__()
        self.base_color = base_color
        self.secondary_color = secondary_color
        self.warn_threshold = warn_threshold
        self.crit_threshold = crit_threshold
        self.primary_ratio = 0.0
        self.secondary_ratio = 0.0

        self.set_size_request(size, size)
        self.set_halign(Gtk.Align.CENTER)
        self.set_valign(Gtk.Align.CENTER)

        self.da = Gtk.DrawingArea()
        self.da.set_size_request(size, size)
        self.da.set_draw_func(self._draw)
        self.set_child(self.da)

        center_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        center_box.set_halign(Gtk.Align.CENTER)
        center_box.set_valign(Gtk.Align.CENTER)
        center_box.set_margin_top(4)

        self.lbl_center = Gtk.Label(label="0G")
        self.lbl_center.add_css_class("hud-donut-val")
        self.lbl_sub = Gtk.Label(label="")
        self.lbl_sub.add_css_class("hud-donut-sub")
        self.lbl_title = Gtk.Label(label=label)
        self.lbl_title.add_css_class("hud-donut-lbl")

        center_box.append(self.lbl_center)
        center_box.append(self.lbl_sub)
        center_box.append(self.lbl_title)
        self.add_overlay(center_box)

    def update_values(self, primary: float, secondary: float, center_text: str, sub_text: str) -> None:
        self.primary_ratio = max(0.0, min(1.0, primary))
        self.secondary_ratio = max(0.0, min(1.0 - self.primary_ratio, secondary))
        self.lbl_center.set_text(center_text)
        self.lbl_sub.set_text(sub_text)
        self.lbl_sub.set_visible(bool(sub_text))
        set_label_state(self.lbl_center, "text-crimson" if self.primary_ratio >= self.crit_threshold else None)
        self.da.queue_draw()

    def _active_color(self) -> tuple[float, float, float]:
        if self.primary_ratio >= self.crit_threshold:
            return C_CRIMSON
        if self.primary_ratio >= self.warn_threshold:
            return C_AMBER
        return self.base_color

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 20 or h < 20:
            return
        cx = w / 2.0
        cy = h / 2.0
        outer_r = max(20.0, min(w, h) / 2.0 - 7.0)
        start_deg = 150.0
        sweep_max = 240.0
        stroke_w = 5.0
        active_col = self._active_color()

        def deg2rad(d: float) -> float:
            return d * math.pi / 180.0

        # Pista de fondo
        cr.set_line_width(stroke_w)
        cr.set_line_cap(cairo.LINE_CAP_BUTT)
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
        cr.arc(cx, cy, outer_r, deg2rad(start_deg), deg2rad(start_deg + sweep_max))
        cr.stroke()

        # Anillo hairline interior táctico
        cr.set_line_width(1.0)
        cr.set_source_rgba(*rgba(active_col, 0.22))
        cr.arc(cx, cy, max(12.0, outer_r - 8.0), deg2rad(start_deg), deg2rad(start_deg + sweep_max))
        cr.stroke()

        # Segmento secundario (caché / zRAM)
        if self.secondary_ratio > 0.005:
            a1 = start_deg + sweep_max * self.primary_ratio
            a2 = a1 + sweep_max * self.secondary_ratio
            cr.set_line_width(stroke_w)
            cr.set_source_rgba(*self.secondary_color)
            cr.arc(cx, cy, outer_r, deg2rad(a1), deg2rad(a2))
            cr.stroke()

        # Segmento primario
        if self.primary_ratio > 0.004:
            sweep = max(3.0, sweep_max * self.primary_ratio)
            cr.set_line_width(stroke_w)
            cr.set_source_rgba(*rgba(active_col, 1.0))
            cr.arc(cx, cy, outer_r, deg2rad(start_deg), deg2rad(start_deg + sweep))
            cr.stroke()

        # 13 ticks radiales exteriores
        r_tick = outer_r + 4.5
        for idx in range(13):
            deg = start_deg + (sweep_max / 12.0) * idx
            rad = deg2rad(deg)
            lit = (idx / 12.0) <= self.primary_ratio + 0.01
            lit_sec = (not lit) and (self.secondary_ratio > 0.005) and (
                (idx / 12.0) <= (self.primary_ratio + self.secondary_ratio + 0.01)
            )
            tick_len = 4.0 if (idx % 3 == 0) else 2.0
            r_in = r_tick - tick_len / 2.0
            r_out = r_tick + tick_len / 2.0
            if lit:
                cr.set_source_rgba(*rgba(active_col, 0.88))
            elif lit_sec:
                cr.set_source_rgba(self.secondary_color[0], self.secondary_color[1], self.secondary_color[2], 0.80)
            else:
                cr.set_source_rgba(*rgba(C_OUTLINE, 0.65))
            cr.set_line_width(1.5)
            cr.move_to(cx + math.cos(rad) * r_in, cy + math.sin(rad) * r_in)
            cr.line_to(cx + math.cos(rad) * r_out, cy + math.sin(rad) * r_out)
            cr.stroke()


class WaveGraphArea(Gtk.DrawingArea):
    """Osciloscopio de área ~60s (30 muestras)."""

    def __init__(
        self,
        line_color: tuple[float, float, float] = C_CYAN,
        warn_threshold: float = 75.0,
        crit_threshold: float = 90.0,
        height: int = 56,
    ) -> None:
        super().__init__()
        self.line_color = line_color
        self.warn_threshold = warn_threshold
        self.crit_threshold = crit_threshold
        self.values: list[float] = []
        self.set_hexpand(True)
        self.set_size_request(-1, height)
        self.set_draw_func(self._draw)

    def update_values(self, vals: list[float]) -> None:
        self.values = list(vals)
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 4 or h <= 4:
            return
        pad_top = 6.0
        pad_bot = 4.0
        usable_h = max(1.0, h - pad_top - pad_bot)

        # Micro-retícula horizontal 25/50/75%
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
        cr.set_line_width(1.0)
        for g in range(1, 4):
            gy = round(pad_top + usable_h * (g / 4.0)) + 0.5
            cr.move_to(0, gy)
            cr.line_to(w, gy)
            cr.stroke()

        # Guías verticales
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.28))
        for gx_idx in range(1, 4):
            gx = round(w * (gx_idx / 4.0)) + 0.5
            cr.move_to(gx, pad_top)
            cr.line_to(gx, h - pad_bot)
            cr.stroke()

        slots = 30
        raw = self.values
        offset = max(0, slots - len(raw))
        pts: list[tuple[float, float, float]] = []
        for i in range(slots):
            v = max(0.0, min(100.0, float(raw[i - offset]))) if i >= offset else 0.0
            x = (i / (slots - 1)) * (w - 4.0) + 2.0
            y = pad_top + usable_h * (1.0 - v / 100.0)
            pts.append((x, y, v))

        latest = pts[-1][2] if pts else 0.0
        col = C_CRIMSON if latest >= self.crit_threshold else (C_AMBER if latest >= self.warn_threshold else self.line_color)

        # Relleno degradado bajo la curva
        grad = cairo.LinearGradient(0, pad_top, 0, h - pad_bot)
        grad.add_color_stop_rgba(0.0, *rgba(col, 0.28))
        grad.add_color_stop_rgba(1.0, *rgba(col, 0.02))
        cr.set_source(grad)
        cr.move_to(pts[0][0], h - pad_bot)
        for x, y, _ in pts:
            cr.line_to(x, y)
        cr.line_to(pts[-1][0], h - pad_bot)
        cr.close_path()
        cr.fill()

        # Trazo principal
        cr.set_source_rgba(*rgba(col, 1.0))
        cr.set_line_width(1.6)
        cr.set_line_join(cairo.LINE_JOIN_ROUND)
        cr.move_to(pts[0][0], pts[0][1])
        for x, y, _ in pts[1:]:
            cr.line_to(x, y)
        cr.stroke()

        # Nivel actual + beacon
        lx, ly, _ = pts[-1]
        cr.set_source_rgba(*rgba(col, 0.28))
        cr.set_line_width(1.0)
        cr.move_to(0, round(ly) + 0.5)
        cr.line_to(max(0.0, lx - 4.0), round(ly) + 0.5)
        cr.stroke()

        cr.set_source_rgba(*rgba(col, 0.28))
        cr.arc(lx, ly, 4.5, 0, math.pi * 2)
        cr.fill()

        cr.set_source_rgba(*rgba(col, 1.0))
        cr.arc(lx, ly, 2.2, 0, math.pi * 2)
        cr.fill()


class MirrorSparklineArea(Gtk.DrawingArea):
    """Doble sparkline espejo (RX/TX o Lectura/Escritura)."""

    def __init__(
        self,
        top_color: tuple[float, float, float] = C_CYAN,
        bottom_color: tuple[float, float, float] = C_AMBER,
        min_scale: float = 10.0,
        height: int = 40,
    ) -> None:
        super().__init__()
        self.top_color = top_color
        self.bottom_color = bottom_color
        self.min_scale = min_scale
        self.top_values: list[float] = []
        self.bottom_values: list[float] = []
        self.set_hexpand(True)
        self.set_size_request(-1, height)
        self.set_draw_func(self._draw)

    def update_values(self, top_vals: list[float], bottom_vals: list[float]) -> None:
        self.top_values = list(top_vals)
        self.bottom_values = list(bottom_vals)
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 4 or h <= 6:
            return
        slots = 30
        mid_y = round(h / 2.0) + 0.5
        half_h = max(4.0, (h / 2.0) - 3.0)

        peak = self.min_scale
        for v in self.top_values:
            peak = max(peak, float(v or 0.0))
        for v in self.bottom_values:
            peak = max(peak, float(v or 0.0))

        # Eje central
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
        cr.set_line_width(1.0)
        cr.move_to(0, mid_y)
        cr.line_to(w, mid_y)
        cr.stroke()

        # Guías verticales
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.25))
        for g in range(1, 4):
            gx = round(w * (g / 4.0)) + 0.5
            cr.move_to(gx, 2.0)
            cr.line_to(gx, h - 2.0)
            cr.stroke()

        def draw_half(arr: list[float], direction: int, col: tuple[float, float, float]) -> None:
            offset = max(0, slots - len(arr))
            pts: list[tuple[float, float]] = []
            for i in range(slots):
                val = max(0.0, float(arr[i - offset] or 0.0)) if i >= offset else 0.0
                ratio = min(1.0, val / peak)
                x = (i / (slots - 1)) * (w - 2.0) + 1.0
                y = mid_y + direction * (ratio * half_h)
                pts.append((x, y))

            grad = cairo.LinearGradient(0, mid_y, 0, mid_y + direction * half_h)
            grad.add_color_stop_rgba(0.0, *rgba(col, 0.06))
            grad.add_color_stop_rgba(1.0, *rgba(col, 0.34))
            cr.set_source(grad)
            cr.move_to(pts[0][0], mid_y)
            for x, y in pts:
                cr.line_to(x, y)
            cr.line_to(pts[-1][0], mid_y)
            cr.close_path()
            cr.fill()

            cr.set_source_rgba(*rgba(col, 1.0))
            cr.set_line_width(1.4)
            cr.set_line_join(cairo.LINE_JOIN_ROUND)
            cr.move_to(pts[0][0], pts[0][1])
            for x, y in pts[1:]:
                cr.line_to(x, y)
            cr.stroke()

        draw_half(self.top_values, -1, self.top_color)
        draw_half(self.bottom_values, 1, self.bottom_color)


class PsiEqualizerArea(Gtk.DrawingArea):
    """Ecualizador vertical de 3 barras PSI (CPU / MEM / IO)."""

    def __init__(self) -> None:
        super().__init__()
        self.cpu_psi = 0.0
        self.mem_psi = 0.0
        self.io_psi = 0.0
        self.set_size_request(46, 50)
        self.set_valign(Gtk.Align.CENTER)
        self.set_draw_func(self._draw)

    def update_values(self, c: float, m: float, i: float) -> None:
        self.cpu_psi = c
        self.mem_psi = m
        self.io_psi = i
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        bar_w = 10.0
        gap = 7.0
        bar_h = max(14.0, h - 15.0)
        items = [("C", self.cpu_psi), ("M", self.mem_psi), ("I", self.io_psi)]

        cr.select_font_face("JetBrains Mono", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(10.0)

        for idx, (key, val) in enumerate(items):
            x = idx * (bar_w + gap)
            # Track
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.30))
            cr.rectangle(x, 0, bar_w, bar_h)
            cr.fill()

            ratio = 0.14 if val <= 0.05 else max(0.16, min(1.0, math.sqrt(val / 40.0)))
            fill_h = max(2.0, round(bar_h * ratio))
            if val >= 20.0:
                col = rgba(C_CRIMSON, 1.0)
            elif val >= 5.0:
                col = rgba(C_AMBER, 1.0)
            elif val >= 1.0:
                col = rgba(C_CYAN, 0.72)
            else:
                col = rgba(C_OUTLINE, 0.60)
            cr.set_source_rgba(*col)
            cr.rectangle(x, bar_h - fill_h, bar_w, fill_h)
            cr.fill()

            # Label
            if val >= 20.0:
                tcol = rgba(C_CRIMSON, 1.0)
            elif val >= 5.0:
                tcol = rgba(C_AMBER, 1.0)
            else:
                tcol = rgba(C_FG_SUBTLE, 1.0)
            cr.set_source_rgba(*tcol)
            ext = cr.text_extents(key)
            cr.move_to(x + (bar_w - ext.width) / 2.0 - ext.x_bearing, h - 2.0)
            cr.show_text(key)


class ThermalMeterBox(Gtk.Box):
    """Número tabular grande + micro-barra termómetro."""

    def __init__(self, label: str, warm: float = 65.0, hot: float = 82.0, max_range: float = 95.0) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.warm = warm
        self.hot = hot
        self.min_range = 25.0
        self.max_range = max_range
        self.value = -1.0
        self.alert_flag = False
        self.set_hexpand(True)

        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        self.lbl_name = Gtk.Label(label=label, xalign=0.0)
        self.lbl_name.add_css_class("hud-therm-lbl")
        self.lbl_sub = Gtk.Label(label="", xalign=1.0)
        self.lbl_sub.add_css_class("hud-therm-sub")
        self.lbl_sub.set_hexpand(True)
        self.lbl_sub.set_visible(False)
        hdr.append(self.lbl_name)
        hdr.append(self.lbl_sub)

        self.lbl_val = Gtk.Label(label="--", xalign=0.0)
        self.lbl_val.add_css_class("hud-therm-val")

        self.bar_da = Gtk.DrawingArea()
        self.bar_da.set_hexpand(True)
        self.bar_da.set_size_request(-1, 4)
        self.bar_da.set_draw_func(self._draw_bar)

        self.append(hdr)
        self.append(self.lbl_val)
        self.append(self.bar_da)

    def update_value(self, value: float, sub_text: str = "", alert_flag: bool = False) -> None:
        self.value = value
        self.alert_flag = alert_flag
        avail = value >= 0
        self.lbl_val.set_text(f"{round(value)}°C" if avail else "--")
        self.lbl_sub.set_text(sub_text)
        self.lbl_sub.set_visible(bool(sub_text))
        hot_now = avail and (value > self.hot or alert_flag)
        set_label_state(self.lbl_val, "text-crimson" if hot_now else None)
        set_label_state(self.lbl_name, "text-crimson" if alert_flag else None)
        self.bar_da.queue_draw()

    def _draw_bar(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 2:
            return
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.45))
        cr.rectangle(0, 0, w, h)
        cr.fill()

        if self.value < 0:
            return
        ratio = max(0.06, min(1.0, (self.value - self.min_range) / max(1.0, self.max_range - self.min_range)))
        if self.value > self.hot or self.alert_flag:
            col = C_CRIMSON
        elif self.value >= self.warm:
            col = C_AMBER
        else:
            col = C_EMERALD
        cr.set_source_rgba(*rgba(col, 1.0))
        cr.rectangle(0, 0, round(w * ratio), h)
        cr.fill()


class StorageBarBox(Gtk.Box):
    """Barra fina horizontal con marcas de umbral 80% y 90%."""

    def __init__(self, label: str = "Raíz /") -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        self.percent = 0
        self.set_hexpand(True)

        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.lbl_title = Gtk.Label(label=label, xalign=0.0)
        self.lbl_title.add_css_class("hud-sub")
        self.lbl_stats = Gtk.Label(label="0G / 0G (0%)", xalign=1.0)
        self.lbl_stats.add_css_class("hud-sub")
        self.lbl_stats.set_hexpand(True)
        hdr.append(self.lbl_title)
        hdr.append(self.lbl_stats)

        self.bar_da = Gtk.DrawingArea()
        self.bar_da.set_hexpand(True)
        self.bar_da.set_size_request(-1, 9)
        self.bar_da.set_draw_func(self._draw_bar)

        self.append(hdr)
        self.append(self.bar_da)

    def update_value(self, used: str, total: str, percent: int) -> None:
        self.percent = max(0, min(100, int(percent or 0)))
        self.lbl_stats.set_text(f"{used} / {total} ({self.percent}%)")
        if self.percent >= 90:
            set_label_state(self.lbl_stats, "text-crimson")
        elif self.percent >= 80:
            set_label_state(self.lbl_stats, "text-amber")
        else:
            set_label_state(self.lbl_stats, None)
        self.bar_da.queue_draw()

    def _draw_bar(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 4:
            return
        track_y = 1.0
        track_h = max(4.0, h - 2.0)

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.48))
        cr.rectangle(0, track_y, w, track_h)
        cr.fill()

        col = C_CRIMSON if self.percent >= 90 else (C_AMBER if self.percent >= 80 else C_CYAN)
        cr.set_source_rgba(*rgba(col, 1.0))
        cr.rectangle(0, track_y, max(6.0, round(w * (self.percent / 100.0))), track_h)
        cr.fill()

        # Marcadores 80% y 90%
        cr.set_source_rgba(*rgba(C_AMBER, 0.75))
        cr.rectangle(round(w * 0.80), 0, 1.0, h)
        cr.fill()

        cr.set_source_rgba(*rgba(C_CRIMSON, 0.85))
        cr.rectangle(round(w * 0.90), 0, 1.0, h)
        cr.fill()


# ------------------------------------------------------------------------------
# Panel GTK4 de 6 tarjetas independientes
# ------------------------------------------------------------------------------


class TelemetryCardsPanel(Gtk.Box):
    def __init__(self) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.set_valign(Gtk.Align.START)

        # 1. TARJETA GPU & VRAM
        gpu_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        gpu_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.gpu_title = Gtk.Label(label="󰢮  GPU", xalign=0.0)
        self.gpu_title.add_css_class("hud-hdr")
        self.gpu_title.add_css_class("hdr-primary")
        self.gpu_name_lbl = Gtk.Label(label="", xalign=0.0)
        self.gpu_name_lbl.add_css_class("hud-subtle")
        self.gpu_name_lbl.set_hexpand(True)
        self.gpu_name_lbl.set_ellipsize(3)  # PANGO_ELLIPSIZE_END
        self.gpu_temp_lbl = Gtk.Label(label="--", xalign=1.0)
        self.gpu_temp_lbl.add_css_class("hud-badge")
        gpu_hdr.append(self.gpu_title)
        gpu_hdr.append(self.gpu_name_lbl)
        gpu_hdr.append(self.gpu_temp_lbl)

        gpu_body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=16)
        self.gpu_donut = ArcGaugeBox("VRAM", base_color=C_CYAN, warn_threshold=0.80, crit_threshold=0.92, size=98)
        gpu_right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        gpu_right.set_hexpand(True)
        gpu_right.set_valign(Gtk.Align.CENTER)
        gpu_nums = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.gpu_core_lbl = Gtk.Label(label="0%", xalign=0.0)
        self.gpu_core_lbl.add_css_class("hud-big")
        self.gpu_vram_pct_lbl = Gtk.Label(label="VRAM 0%", xalign=1.0)
        self.gpu_vram_pct_lbl.add_css_class("hud-badge")
        self.gpu_vram_pct_lbl.set_hexpand(True)
        gpu_nums.append(self.gpu_core_lbl)
        gpu_nums.append(self.gpu_vram_pct_lbl)
        self.gpu_wave = WaveGraphArea(line_color=C_CYAN, warn_threshold=80.0, crit_threshold=92.0, height=56)
        gpu_right.append(gpu_nums)
        gpu_right.append(self.gpu_wave)
        gpu_body.append(self.gpu_donut)
        gpu_body.append(gpu_right)

        gpu_inner.append(gpu_hdr)
        gpu_inner.append(gpu_body)
        self.gpu_card = wrap_hud_card(gpu_inner, C_CYAN)
        self.append(self.gpu_card)

        # 2. TARJETA MEMORIA & ZRAM
        mem_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        mem_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        mem_title = Gtk.Label(label="  MEMORIA", xalign=0.0)
        mem_title.add_css_class("hud-hdr")
        mem_title.add_css_class("hdr-secondary")
        self.mem_pct_lbl = Gtk.Label(label="0%", xalign=1.0)
        self.mem_pct_lbl.add_css_class("hud-badge")
        self.mem_pct_lbl.set_hexpand(True)
        mem_hdr.append(mem_title)
        mem_hdr.append(self.mem_pct_lbl)

        mem_body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=16)
        self.mem_donut = ArcGaugeBox(
            "RAM",
            base_color=C_EMERALD,
            secondary_color=rgba(C_CYAN, 0.32),
            warn_threshold=0.78,
            crit_threshold=0.90,
            size=98,
        )
        mem_right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        mem_right.set_hexpand(True)
        mem_right.set_valign(Gtk.Align.CENTER)
        self.mem_used_lbl = Gtk.Label(label="0.0 / 0.0 GiB", xalign=0.0)
        self.mem_used_lbl.add_css_class("hud-med")
        self.mem_used_lbl.set_ellipsize(3)
        self.mem_cache_lbl = Gtk.Label(label="Caché 0.0G · Disp 0.0G", xalign=0.0)
        self.mem_cache_lbl.add_css_class("hud-sub")
        self.mem_cache_lbl.set_ellipsize(3)
        self.mem_swap_lbl = Gtk.Label(label="Sin swap", xalign=0.0)
        self.mem_swap_lbl.add_css_class("hud-subtle")
        self.mem_swap_lbl.set_ellipsize(3)
        self.mem_io_lbl = Gtk.Label(label="", xalign=0.0)
        self.mem_io_lbl.add_css_class("hud-badge")
        set_label_state(self.mem_io_lbl, "text-amber")
        self.mem_io_lbl.set_visible(False)

        mem_right.append(self.mem_used_lbl)
        mem_right.append(self.mem_cache_lbl)
        mem_right.append(self.mem_swap_lbl)
        mem_right.append(self.mem_io_lbl)
        mem_body.append(self.mem_donut)
        mem_body.append(mem_right)

        mem_inner.append(mem_hdr)
        mem_inner.append(mem_body)
        self.mem_card = wrap_hud_card(mem_inner, C_EMERALD)
        self.append(self.mem_card)

        # 3. TARJETA CPU
        cpu_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        cpu_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        cpu_title = Gtk.Label(label="  CPU", xalign=0.0)
        cpu_title.add_css_class("hud-hdr")
        cpu_title.add_css_class("hdr-primary")
        cpu_hdr.append(cpu_title)
        self.cpu_freq_lbl = Gtk.Label(label="", xalign=1.0)
        self.cpu_freq_lbl.add_css_class("hud-subtle")
        self.cpu_freq_lbl.set_hexpand(True)
        self.cpu_temp_lbl = Gtk.Label(label="--", xalign=1.0)
        self.cpu_temp_lbl.add_css_class("hud-badge")
        cpu_hdr.append(self.cpu_freq_lbl)
        cpu_hdr.append(self.cpu_temp_lbl)

        cpu_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.cpu_pct_lbl = Gtk.Label(label="0%", xalign=0.0)
        self.cpu_pct_lbl.add_css_class("hud-big")
        self.cpu_model_lbl = Gtk.Label(label="", xalign=0.0)
        self.cpu_model_lbl.add_css_class("hud-model")
        self.cpu_model_lbl.set_hexpand(True)
        self.cpu_model_lbl.set_ellipsize(3)
        self.cpu_load_lbl = Gtk.Label(label="carga 0.00", xalign=1.0)
        self.cpu_load_lbl.add_css_class("hud-subtle")
        cpu_row.append(self.cpu_pct_lbl)
        cpu_row.append(self.cpu_model_lbl)
        cpu_row.append(self.cpu_load_lbl)

        self.cpu_wave = WaveGraphArea(line_color=C_CYAN, warn_threshold=75.0, crit_threshold=90.0, height=56)
        cpu_inner.append(cpu_hdr)
        cpu_inner.append(cpu_row)
        cpu_inner.append(self.cpu_wave)
        self.cpu_card = wrap_hud_card(cpu_inner, C_CYAN)
        self.append(self.cpu_card)

        # 4. TARJETA CONTENCIÓN (PSI) & TÉRMICA
        psi_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        psi_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        psi_title = Gtk.Label(label="󰓅  PSI & TÉRMICA", xalign=0.0)
        psi_title.add_css_class("hud-hdr")
        psi_title.add_css_class("hdr-amber")
        self.psi_summary_lbl = Gtk.Label(label="C:0.0 M:0.0 I:0.0", xalign=1.0)
        self.psi_summary_lbl.add_css_class("hud-badge")
        self.psi_summary_lbl.set_hexpand(True)
        psi_hdr.append(psi_title)
        psi_hdr.append(self.psi_summary_lbl)

        psi_body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=16)
        self.psi_eq = PsiEqualizerArea()
        sep = Gtk.Box()
        sep.set_size_request(1, 44)
        sep.set_valign(Gtk.Align.CENTER)
        sep.add_css_class("hud-vsep")

        self.therm_cpu = ThermalMeterBox("CPU", warm=65.0, hot=82.0, max_range=95.0)
        self.therm_gpu = ThermalMeterBox("GPU", warm=65.0, hot=82.0, max_range=95.0)
        self.therm_nvme = ThermalMeterBox("NVME", warm=55.0, hot=70.0, max_range=80.0)

        psi_body.append(self.psi_eq)
        psi_body.append(sep)
        psi_body.append(self.therm_cpu)
        psi_body.append(self.therm_gpu)
        psi_body.append(self.therm_nvme)

        psi_inner.append(psi_hdr)
        psi_inner.append(psi_body)
        self.psi_card = wrap_hud_card(psi_inner, C_AMBER)
        self.append(self.psi_card)

        # 5. TARJETA NVME & DISCO
        disk_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        disk_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        disk_title = Gtk.Label(label="󰋊  NVME & DISCO", xalign=0.0)
        disk_title.add_css_class("hud-hdr")
        disk_title.add_css_class("hdr-amber")
        self.disk_rw_lbl = Gtk.Label(label="R 0.0 MB/s · W 0.0 MB/s", xalign=1.0)
        self.disk_rw_lbl.add_css_class("hud-sub")
        self.disk_rw_lbl.set_hexpand(True)
        disk_hdr.append(disk_title)
        disk_hdr.append(self.disk_rw_lbl)

        self.disk_mirror = MirrorSparklineArea(top_color=C_EMERALD, bottom_color=C_AMBER, min_scale=8.0, height=40)
        self.disk_bar = StorageBarBox("Raíz /")

        disk_inner.append(disk_hdr)
        disk_inner.append(self.disk_mirror)
        disk_inner.append(self.disk_bar)
        self.disk_card = wrap_hud_card(disk_inner, C_AMBER)
        self.append(self.disk_card)

        # 6. TARJETA RED & SERVICIOS
        net_inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        net_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.net_title = Gtk.Label(label="󰛳  RED & SERVICIOS", xalign=0.0)
        self.net_title.add_css_class("hud-hdr")
        self.net_title.add_css_class("hdr-primary")
        self.net_title.set_hexpand(True)
        self.net_title.set_ellipsize(3)
        self.net_rate_lbl = Gtk.Label(label="↓0.0 K/s · ↑0.0 K/s", xalign=1.0)
        self.net_rate_lbl.add_css_class("hud-sub")
        net_hdr.append(self.net_title)
        net_hdr.append(self.net_rate_lbl)

        self.net_mirror = MirrorSparklineArea(top_color=C_CYAN, bottom_color=C_AMBER, min_scale=64.0, height=38)

        self.services_flow = Gtk.FlowBox()
        self.services_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.services_flow.set_column_spacing(8)
        self.services_flow.set_row_spacing(8)
        self.services_flow.set_homogeneous(False)
        self.services_flow.set_max_children_per_line(6)
        self.services_flow.set_min_children_per_line(1)

        net_inner.append(net_hdr)
        net_inner.append(self.net_mirror)
        net_inner.append(self.services_flow)
        self.net_card = wrap_hud_card(net_inner, C_CYAN)
        self.append(self.net_card)

        # Modelo CPU una sola vez
        self._cpu_model = self._read_cpu_model()
        self.cpu_model_lbl.set_text(self._cpu_model)

    @staticmethod
    def _read_cpu_model() -> str:
        try:
            with open("/proc/cpuinfo", "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("model name"):
                        raw = line.split(":", 1)[1].strip()
                        for trash in ("(R)", "(TM)", "CPU", "Processor"):
                            raw = raw.replace(trash, "")
                        return " ".join(raw.split())
        except OSError:
            pass
        return "Procesador"

    def _rebuild_services(self, services: list[dict[str, Any]]) -> None:
        while True:
            child = self.services_flow.get_first_child()
            if child is None:
                break
            self.services_flow.remove(child)

        self.services_flow.set_visible(bool(services))
        for svc in services:
            if not isinstance(svc, dict):
                continue
            status = str(svc.get("status") or "idle")
            label = str(svc.get("label") or "")
            detail = str(svc.get("detail") or "")

            pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            pill.add_css_class("hud-pill")
            if status == "ok":
                pill.add_css_class("ok")
            elif status == "down":
                pill.add_css_class("down")

            dot = Gtk.DrawingArea()
            dot.set_size_request(7, 7)
            dot.set_valign(Gtk.Align.CENTER)
            dot.set_draw_func(self._draw_dot, status)

            lbl = Gtk.Label(label=label)
            lbl.add_css_class("hud-pill-lbl")
            pill.append(dot)
            pill.append(lbl)

            if detail and status in ("ok", "down"):
                det = Gtk.Label(label=detail)
                det.add_css_class("hud-pill-det")
                pill.append(det)

            self.services_flow.append(pill)

    @staticmethod
    def _draw_dot(_area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int, status: str) -> None:
        r = min(w, h) / 2.0
        if status == "down":
            cr.set_source_rgba(*rgba(C_CRIMSON, 1.0))
        elif status == "ok":
            cr.set_source_rgba(*rgba(C_EMERALD, 0.92))
        else:
            cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.45))
        cr.arc(w / 2.0, h / 2.0, r, 0, math.pi * 2)
        cr.fill()

    def update_state(self, data: dict[str, Any], hist: dict[str, collections.deque]) -> None:
        has_gpu = bool(data.get("gpuAvailable"))
        self.gpu_card.set_visible(has_gpu)

        if has_gpu:
            g_name = str(data.get("gpuName") or "")
            g_temp = int(data.get("gpuTempC") if data.get("gpuTempC") is not None else -1)
            g_watt = float(data.get("gpuPowerW") if data.get("gpuPowerW") is not None else -1.0)
            g_core = int(data.get("gpuCorePct") or 0)
            g_vram_pct = int(data.get("gpuVramPct") or 0)
            vram_used = float(data.get("gpuVramUsedMiB") or 0.0)
            vram_tot = float(data.get("gpuVramTotalMiB") or 0.0)

            self.gpu_name_lbl.set_text(g_name)
            t_txt = f"{g_temp}°C" if g_temp >= 0 else "--"
            if g_watt >= 0:
                t_txt += f" · {round(g_watt)}W"
            self.gpu_temp_lbl.set_text(t_txt)
            set_label_state(self.gpu_temp_lbl, "text-crimson" if g_temp >= 82 else None)

            self.gpu_core_lbl.set_text(f"{g_core}%")
            set_label_state(self.gpu_core_lbl, "text-crimson" if g_core >= 90 else None)

            self.gpu_vram_pct_lbl.set_text(f"VRAM {g_vram_pct}%")
            if g_vram_pct >= 92:
                set_label_state(self.gpu_vram_pct_lbl, "text-crimson")
            elif g_vram_pct >= 80:
                set_label_state(self.gpu_vram_pct_lbl, "text-amber")
            else:
                set_label_state(self.gpu_vram_pct_lbl, "text-primary")

            ratio = (vram_used / vram_tot) if vram_tot > 0 else 0.0
            self.gpu_donut.update_values(
                ratio,
                0.0,
                f"{fmt_gib_from_mib(vram_used)}G",
                f"/ {fmt_gib_from_mib(vram_tot)}G",
            )
            self.gpu_wave.update_values(list(hist["gpu"]))

        # Memoria
        m_tot = float(data.get("memTotalGiB") or 0.0)
        m_used = float(data.get("memUsedGiB") or 0.0)
        m_avail = float(data.get("memAvailableGiB") or 0.0)
        m_cache = float(data.get("memCacheGiB") or 0.0)
        s_tot = float(data.get("swapTotalGiB") or 0.0)
        s_used = float(data.get("swapUsedGiB") or 0.0)
        s_in = float(data.get("swapInKBs") or 0.0)
        s_out = float(data.get("swapOutKBs") or 0.0)
        m_pct = round((m_used * 100.0) / m_tot) if m_tot > 0 else 0

        self.mem_pct_lbl.set_text(f"{m_pct}%")
        set_label_state(self.mem_pct_lbl, "text-crimson" if m_pct >= 90 else None)
        self.mem_used_lbl.set_text(f"{m_used:.1f} / {m_tot:.1f} GiB")
        set_label_state(self.mem_used_lbl, "text-crimson" if m_pct >= 90 else None)
        self.mem_cache_lbl.set_text(f"Caché {m_cache:.1f}G · Disp {m_avail:.1f}G")
        if s_tot > 0:
            self.mem_swap_lbl.set_text(f"Swap {s_used:.1f} / {s_tot:.1f} GiB")
        else:
            self.mem_swap_lbl.set_text("Sin swap")
        set_label_state(self.mem_swap_lbl, "text-amber" if (s_in > 10 or s_out > 10) else None)
        if s_in > 0 or s_out > 0:
            self.mem_io_lbl.set_text(f"Paginación ↓{round(s_in)} ↑{round(s_out)} K/s")
            self.mem_io_lbl.set_visible(True)
        else:
            self.mem_io_lbl.set_visible(False)

        self.mem_donut.update_values(
            (m_used / m_tot) if m_tot > 0 else 0.0,
            (m_cache / m_tot) if m_tot > 0 else 0.0,
            f"{m_avail:.1f}G",
            "LIBRE",
        )

        # CPU
        c_pct = int(data.get("cpuUsage") or 0)
        c_freq = float(data.get("cpuFreqGhz") or 0.0)
        c_temp = int(data.get("cpuTempC") if data.get("cpuTempC") is not None else -1)
        c_throt = bool(data.get("cpuThrottling"))
        c_load = str(data.get("loadAvg") or "0.00")

        self.cpu_freq_lbl.set_text(f"{c_freq:.2f} GHz" if c_freq > 0 else "")
        self.cpu_freq_lbl.set_visible(c_freq > 0)
        set_label_state(self.cpu_freq_lbl, "text-crimson" if c_throt else None)

        self.cpu_temp_lbl.set_text(f"{c_temp}°C" if c_temp >= 0 else "")
        self.cpu_temp_lbl.set_visible(c_temp >= 0)
        set_label_state(self.cpu_temp_lbl, "text-crimson" if (c_temp >= 82 or c_throt) else None)

        self.cpu_pct_lbl.set_text(f"{c_pct}%")
        set_label_state(self.cpu_pct_lbl, "text-crimson" if c_pct >= 85 else None)
        self.cpu_load_lbl.set_text(f"carga {c_load}")
        self.cpu_wave.update_values(list(hist["cpu"]))

        # PSI & Térmica
        p_c = float(data.get("psiCpuAvg10") or 0.0)
        p_m = float(data.get("psiMemAvg10") or 0.0)
        p_i = float(data.get("psiIoAvg10") or 0.0)
        max_psi = max(p_c, p_m, p_i)
        self.psi_summary_lbl.set_text(f"C:{p_c:.1f} M:{p_m:.1f} I:{p_i:.1f}")
        if max_psi >= 20.0:
            set_label_state(self.psi_summary_lbl, "text-crimson")
        elif max_psi >= 5.0:
            set_label_state(self.psi_summary_lbl, "text-amber")
        else:
            set_label_state(self.psi_summary_lbl, None)
        self.psi_eq.update_values(p_c, p_m, p_i)

        self.therm_cpu.update_value(c_temp, "THROT" if c_throt else "", c_throt)
        self.therm_gpu.set_visible(has_gpu)
        if has_gpu:
            g_t = int(data.get("gpuTempC") if data.get("gpuTempC") is not None else -1)
            g_w = float(data.get("gpuPowerW") if data.get("gpuPowerW") is not None else -1.0)
            self.therm_gpu.update_value(g_t, f"{round(g_w)}W" if g_w >= 0 else "")
        nvme_t = int(data.get("nvmeTempC") if data.get("nvmeTempC") is not None else -1)
        self.therm_nvme.set_visible(nvme_t >= 0)
        if nvme_t >= 0:
            self.therm_nvme.update_value(nvme_t)

        # NVMe & Disco
        d_r = float(data.get("diskReadMBs") or 0.0)
        d_w = float(data.get("diskWriteMBs") or 0.0)
        self.disk_rw_lbl.set_text(f"R {fmt_disk_mb(d_r)} · W {fmt_disk_mb(d_w)}")
        self.disk_mirror.update_values(list(hist["disk_r"]), list(hist["disk_w"]))
        self.disk_bar.update_value(
            str(data.get("diskUsed") or "0G"),
            str(data.get("diskTotal") or "0G"),
            int(data.get("diskPercent") or 0),
        )

        # Red & Servicios
        n_lbl = str(data.get("netLabel") or "").strip()
        self.net_title.set_text(f"󰛳  RED · {n_lbl.upper()}" if n_lbl else "󰛳  RED & SERVICIOS")
        n_rx = float(data.get("netRxKBs") or 0.0)
        n_tx = float(data.get("netTxKBs") or 0.0)
        self.net_rate_lbl.set_text(f"↓{fmt_rate_kb(n_rx)} · ↑{fmt_rate_kb(n_tx)}")
        self.net_mirror.update_values(list(hist["net_rx"]), list(hist["net_tx"]))

        svcs = data.get("services") or []
        self._rebuild_services(svcs if isinstance(svcs, list) else [])


# ------------------------------------------------------------------------------
# Controlador principal GTK4 + Multi-monitor Hyprland
# ------------------------------------------------------------------------------


class DesktopWidgetsApp(Gtk.Application):
    def __init__(self, preview: bool = False, interval: float = 2.0) -> None:
        super().__init__(application_id="dev.dotfiles.hypr.DesktopWidgets")
        self.preview = preview
        self.interval = interval
        self.cfg = load_widgets_config()
        self.alerts = AlertWatcher()
        self.alerts.enabled = bool(self.cfg.get("alertsEnabled", True))

        self.windows: list[tuple[Gtk.Window, TelemetryCardsPanel]] = []
        self.latest_data: dict[str, Any] = {}
        self.hist: dict[str, collections.deque] = {
            "cpu": collections.deque(maxlen=30),
            "gpu": collections.deque(maxlen=30),
            "disk_r": collections.deque(maxlen=30),
            "disk_w": collections.deque(maxlen=30),
            "net_rx": collections.deque(maxlen=30),
            "net_tx": collections.deque(maxlen=30),
        }
        self._collector_proc: subprocess.Popen[str] | None = None
        self._stop_flag = False
        self._monitors_model: Any = None

    def do_activate(self) -> None:
        self.hold()

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS_STYLES.encode("utf-8"))
        dpy = Gdk.Display.get_default()
        if dpy is not None:
            Gtk.StyleContext.add_provider_for_display(
                dpy, provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
            )

        self._rebuild_windows()

        if dpy is not None and not self.preview:
            self._monitors_model = dpy.get_monitors()
            self._monitors_model.connect("items-changed", self._on_monitors_changed)

        sig_add = GLibUnix.signal_add if GLibUnix is not None else GLib.unix_signal_add
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, self._on_sigusr1)
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR2, self._on_sigusr2)
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, self._on_sigterm)
        sig_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, self._on_sigterm)

        self._start_collector()

    def _on_monitors_changed(self, *_args: Any) -> None:
        GLib.timeout_add(250, self._delayed_rebuild)

    def _delayed_rebuild(self) -> bool:
        self._rebuild_windows()
        return False

    def _on_sigusr1(self) -> bool:
        self.cfg = load_widgets_config()
        self.alerts.enabled = bool(self.cfg.get("alertsEnabled", True))
        self._rebuild_windows()
        return True

    def _on_sigusr2(self) -> bool:
        self.alerts.trigger_test()
        return True

    def _on_sigterm(self) -> bool:
        self._stop_flag = True
        if self._collector_proc and self._collector_proc.poll() is None:
            self._collector_proc.terminate()
        for win, _ in self.windows:
            win.close()
        self.quit()
        return False

    @staticmethod
    def _hypr_primary_connector() -> str:
        try:
            out = subprocess.check_output(
                ["hyprctl", "monitors", "-j"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
            mons = json.loads(out)
            if isinstance(mons, list) and mons:
                for m in mons:
                    if int(m.get("x") or 0) == 0 and int(m.get("y") or 0) == 0:
                        return str(m.get("name") or "")
                return str(mons[0].get("name") or "")
        except Exception:
            pass
        return ""

    def _resolve_target_monitors(self) -> list[Gdk.Monitor]:
        dpy = Gdk.Display.get_default()
        if dpy is None:
            return []
        model = dpy.get_monitors()
        mons = [model.get_item(i) for i in range(model.get_n_items())]
        mons = [m for m in mons if m is not None]
        if not mons:
            return []

        pref = str(self.cfg.get("desktopWidgetsMonitor") or "secondary").strip()
        if pref == "all":
            return mons
        if len(mons) == 1:
            return [mons[0]]

        primary_conn = self._hypr_primary_connector()
        primary_mon = None
        for m in mons:
            if primary_conn and m.get_connector() == primary_conn:
                primary_mon = m
                break
        if primary_mon is None:
            for m in mons:
                g = m.get_geometry()
                if g.x == 0 and g.y == 0:
                    primary_mon = m
                    break
        if primary_mon is None:
            primary_mon = mons[0]

        if pref == "primary":
            return [primary_mon]
        if pref == "secondary":
            for m in mons:
                if m is not primary_mon:
                    return [m]
            return [primary_mon]
        for m in mons:
            if m.get_connector() == pref:
                return [m]
        for m in mons:
            if m is not primary_mon:
                return [m]
        return [primary_mon]

    def _clear_windows(self) -> None:
        for win, _ in self.windows:
            try:
                win.close()
            except Exception:
                pass
        self.windows.clear()

    def _rebuild_windows(self) -> None:
        self._clear_windows()
        if not bool(self.cfg.get("showDesktopWidgets", True)) and not self.preview:
            return

        pos = str(self.cfg.get("desktopWidgetsPosition") or "right").strip().lower()
        is_left = pos == "left"

        if self.preview:
            win = Gtk.Window(application=self)
            win.set_title("INIT // TELEMETRY WIDGETS (Preview)")
            win.add_css_class("desktop-widgets-win")
            win.set_default_size(410, 980)
            panel = TelemetryCardsPanel()
            panel.set_size_request(396, -1)
            scroll = Gtk.ScrolledWindow()
            scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
            scroll.set_child(panel)
            win.set_child(scroll)
            win.present()
            self.windows.append((win, panel))
            if self.latest_data:
                panel.update_state(self.latest_data, self.hist)
            return

        if not HAS_LAYER_SHELL or not Gtk4LayerShell.is_supported():
            sys.stderr.write(
                "desktop-widgets-gtk: Gtk4LayerShell no soportado en esta sesión; omitiendo ventana.\n"
            )
            return

        for mon in self._resolve_target_monitors():
            win = Gtk.Window(application=self)
            win.add_css_class("desktop-widgets-win")
            win.set_size_request(396, -1)
            win.set_decorated(False)

            Gtk4LayerShell.init_for_window(win)
            Gtk4LayerShell.set_namespace(win, "hypr-desktop-widgets")
            Gtk4LayerShell.set_layer(win, Gtk4LayerShell.Layer.BOTTOM)
            Gtk4LayerShell.set_keyboard_mode(win, Gtk4LayerShell.KeyboardMode.NONE)
            Gtk4LayerShell.set_exclusive_zone(win, -1)
            Gtk4LayerShell.set_monitor(win, mon)

            Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.TOP, True)
            Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.BOTTOM, True)
            Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.LEFT, is_left)
            Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.RIGHT, not is_left)

            Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.TOP, 60)
            Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.BOTTOM, 14)
            Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.LEFT, 18 if is_left else 0)
            Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.RIGHT, 0 if is_left else 18)

            panel = TelemetryCardsPanel()
            panel.set_size_request(396, -1)
            win.set_child(panel)

            def _apply_clickthrough(w_ref: Gtk.Window, *_a: Any) -> None:
                surf = w_ref.get_surface()
                if surf is not None:
                    surf.set_input_region(cairo.Region())
                    if not getattr(surf, "_ct_hooked", False):
                        surf._ct_hooked = True
                        surf.connect("layout", lambda sf, *_args: sf.set_input_region(cairo.Region()))

            win.connect("realize", _apply_clickthrough)
            win.connect("map", _apply_clickthrough)
            win.present()
            _apply_clickthrough(win)

            self.windows.append((win, panel))
            if self.latest_data:
                panel.update_state(self.latest_data, self.hist)

    def _start_collector(self) -> None:
        t = threading.Thread(target=self._collector_loop, daemon=True)
        t.start()

    def _collector_loop(self) -> None:
        cmd = [
            sys.executable,
            COLLECTOR_PATH,
            "--interval",
            str(self.interval),
            "--shm-path",
            SHM_TELEMETRY_PATH,
        ]
        while not self._stop_flag:
            try:
                proc = subprocess.Popen(
                    cmd,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    bufsize=1,
                )
                self._collector_proc = proc
                assert proc.stdout is not None
                for raw in proc.stdout:
                    if self._stop_flag:
                        break
                    raw = raw.strip()
                    if not raw:
                        continue
                    try:
                        data = json.loads(raw)
                    except json.JSONDecodeError:
                        continue
                    if isinstance(data, dict):
                        GLib.idle_add(self._on_sample, data)
                proc.wait()
            except Exception:
                pass
            if not self._stop_flag:
                time.sleep(2.0)

    def _on_sample(self, data: dict[str, Any]) -> bool:
        self.latest_data = data
        self.hist["cpu"].append(float(data.get("cpuUsage") or 0.0))
        self.hist["gpu"].append(float(data.get("gpuCorePct") or 0.0))
        self.hist["disk_r"].append(float(data.get("diskReadMBs") or 0.0))
        self.hist["disk_w"].append(float(data.get("diskWriteMBs") or 0.0))
        self.hist["net_rx"].append(float(data.get("netRxKBs") or 0.0))
        self.hist["net_tx"].append(float(data.get("netTxKBs") or 0.0))

        for _, panel in self.windows:
            panel.update_state(data, self.hist)

        self.alerts.process(data)
        return False


def run_headless_alerts(interval: float) -> int:
    """Modo sin GUI (si falta gir1.2-gtk4layershell-1.0 o se pasa --alerts-only)."""
    alerts = AlertWatcher()
    cfg = load_widgets_config()
    alerts.enabled = bool(cfg.get("alertsEnabled", True))

    stop = False

    def _sig_term(_s: int, _f: Any) -> None:
        nonlocal stop
        stop = True

    def _sig_usr1(_s: int, _f: Any) -> None:
        new_cfg = load_widgets_config()
        alerts.enabled = bool(new_cfg.get("alertsEnabled", True))

    def _sig_usr2(_s: int, _f: Any) -> None:
        alerts.trigger_test()

    signal.signal(signal.SIGTERM, _sig_term)
    signal.signal(signal.SIGINT, _sig_term)
    signal.signal(signal.SIGUSR1, _sig_usr1)
    signal.signal(signal.SIGUSR2, _sig_usr2)

    cmd = [
        sys.executable,
        COLLECTOR_PATH,
        "--interval",
        str(interval),
        "--shm-path",
        SHM_TELEMETRY_PATH,
    ]
    while not stop:
        try:
            proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
            assert proc.stdout is not None
            for raw in proc.stdout:
                if stop:
                    proc.terminate()
                    break
                raw = raw.strip()
                if not raw:
                    continue
                try:
                    data = json.loads(raw)
                    if isinstance(data, dict):
                        alerts.process(data)
                except json.JSONDecodeError:
                    continue
            proc.wait()
        except Exception:
            pass
        if not stop:
            time.sleep(2.0)
    return 0


def acquire_single_instance(preview: bool) -> Any:
    if preview:
        return None
    os.makedirs(RUNTIME_DIR, exist_ok=True)
    lock_fd = open(LOCK_FILE, "w", encoding="utf-8")
    try:
        fcntl.flock(lock_fd.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)
    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(f"{os.getpid()}\n")
    return lock_fd


def main() -> int:
    parser = argparse.ArgumentParser(description="Widgets de escritorio GTK4 para Waybar / init-hud")
    parser.add_argument("--preview", action="store_true", help="Abre una ventana normal para vista previa sin layer-shell")
    parser.add_argument("--alerts-only", action="store_true", help="Ejecuta solo caché /dev/shm + alertas SwayNC")
    parser.add_argument("--interval", type=float, default=2.0, help="Intervalo en segundos (default: 2.0)")
    args = parser.parse_args()

    lock_fd = acquire_single_instance(args.preview)
    try:
        if args.alerts_only or (not args.preview and not HAS_LAYER_SHELL):
            if not args.alerts_only and not HAS_LAYER_SHELL:
                sys.stderr.write(
                    "desktop-widgets-gtk: falta 'gir1.2-gtk4layershell-1.0'; "
                    "ejecutando caché /dev/shm + alertas SwayNC sin overlay.\n"
                )
            return run_headless_alerts(args.interval)

        app = DesktopWidgetsApp(preview=args.preview, interval=args.interval)
        return app.run(None)
    finally:
        if lock_fd is not None:
            try:
                os.unlink(PID_FILE)
            except OSError:
                pass
            lock_fd.close()


if __name__ == "__main__":
    raise SystemExit(main())
