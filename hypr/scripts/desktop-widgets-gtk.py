#!/usr/bin/env python3
"""
Tarjetas flotantes opcionales de telemetría FUI (GTK4 + Cairo + gtk4-layer-shell)
y motor de alertas por histéresis para el stack Waybar + Rofi + Fuzzel + SwayNC.

Aislado por completo del entorno de escritorio:
  - Consume hypr/scripts/telemetry-collector.py vía stdout NDJSON
  - Mantiene snapshot en tmpfs (/dev/shm/hypr-telemetry-$UID.json) para que
    Waybar lea VRAM, mini-PSI y servicios con coste casi nulo
  - Dibuja una grilla bento FUI compacta arriba a la derecha (o tira lateral si
    desktopWidgetsLayout="strip") en capa WlrLayer.BOTTOM click-through del
    monitor secundario (fallback al único)
  - Dispara alertas críticas con histéresis vía notify-send hacia SwayNC

Uso:
  desktop-widgets-gtk.py [--preview] [--edit-layout] [--alerts-only] [--interval 2.0]
"""

from __future__ import annotations

import argparse
import collections
import copy
import ctypes
import fcntl
import json
import math
import os
import shutil
import signal
import string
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

ACTIVE_THEME_LINK_PATHS = (
    os.path.join(os.path.dirname(SCRIPT_DIR), "themes", "active"),
    os.path.join(CONFIG_HOME, "hypr", "themes", "active"),
)
WIDGET_OPACITY_MIN = 0.60
WIDGET_OPACITY_MAX = 1.00
WIDGET_OPACITY_DEFAULT = 0.80

def _hex_rgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)


THEME_PALETTES: dict[tuple[str, str], dict[str, Any]] = {
    ("hud", "dark"): {
        "family": "hud",
        "polarity": "dark",
        "is_light": False,
        "header_inverted": False,
        "shadow_rgb": None,
        "header_bg_rgb": None,
        "card_rgb": (7 / 255.0, 16 / 255.0, 23 / 255.0),
        "bg_card": (13 / 255.0, 30 / 255.0, 42 / 255.0, 0.90),
        "editor_bg": (5 / 255.0, 11 / 255.0, 17 / 255.0),
        "monitor_bg": (9 / 255.0, 19 / 255.0, 28 / 255.0),
        "editor_card_rgb": (13 / 255.0, 30 / 255.0, 42 / 255.0),
        "cyan": (45 / 255.0, 226 / 255.0, 230 / 255.0),
        "emerald": (44 / 255.0, 234 / 255.0, 163 / 255.0),
        "amber": (255 / 255.0, 158 / 255.0, 44 / 255.0),
        "crimson": (255 / 255.0, 42 / 255.0, 75 / 255.0),
        "outline": (27 / 255.0, 66 / 255.0, 84 / 255.0),
        "fg": (216 / 255.0, 243 / 255.0, 248 / 255.0),
        "fg_muted": (152 / 255.0, 190 / 255.0, 201 / 255.0),
        "fg_subtle": (92 / 255.0, 130 / 255.0, 145 / 255.0),
        "css": {
            "hdr_font": '"JetBrains Mono", "Inter", monospace',
            "model_font": '"Inter", "JetBrains Mono", sans-serif',
            "card_pad": "0px",
            "hdr_pad": "6px 16px 5px 12px",
            "body_pad": "8px 12px 8px 12px",
            "tag_radius": "2px",
            "pill_radius": "2px",
            "panel_radius": "3px",
            "ctrl_radius": "2px",
            "switch_radius": "12px",
            "switch_slider_radius": "10px",
            "primary": "#2de2e6",
            "secondary": "#2ceaa3",
            "amber": "#ff9e2c",
            "crimson": "#ff2a4b",
            "fg": "#d8f3f8",
            "fg_muted": "#98bec9",
            "fg_subtle": "#5c8291",
            "tag_border": "rgba(45, 226, 230, 0.34)",
            "tag_bg": "rgba(45, 226, 230, 0.10)",
            "tag_fg": "#d8f3f8",
            "tag_amber_border": "rgba(255, 158, 44, 0.45)",
            "tag_amber_bg": "rgba(255, 158, 44, 0.14)",
            "tag_amber_fg": "#ff9e2c",
            "tag_emerald_border": "rgba(44, 234, 163, 0.42)",
            "tag_emerald_bg": "rgba(44, 234, 163, 0.12)",
            "tag_emerald_fg": "#2ceaa3",
            "tag_crimson_border": "rgba(255, 42, 75, 0.65)",
            "tag_crimson_bg": "rgba(255, 42, 75, 0.20)",
            "tag_crimson_fg": "#ffd6dc",
            "pill_border": "rgba(27, 66, 84, 0.70)",
            "pill_bg": "rgba(10, 22, 32, 0.88)",
            "pill_ok_border": "rgba(44, 234, 163, 0.36)",
            "pill_ok_bg": "rgba(19, 41, 57, 0.92)",
            "pill_warn_border": "rgba(255, 158, 44, 0.45)",
            "pill_warn_bg": "rgba(42, 26, 10, 0.85)",
            "pill_warn_fg": "#ff9e2c",
            "pill_down_border": "#ff2a4b",
            "pill_down_bg": "#3b0a16",
            "pill_down_fg": "#ffd6dc",
            "vsep": "rgba(45, 226, 230, 0.20)",
            "hsep": "rgba(45, 226, 230, 0.14)",
            "ed_bg": "#071017",
            "ed_bar_bg": "#0a1620",
            "ed_border": "#1b4254",
            "ed_panel_bg": "rgba(13, 30, 42, 0.92)",
            "ed_btn_bg": "#0d1e2a",
            "ed_btn_hover_bg": "#142c3d",
            "ed_btn_hover_border": "#2de2e6",
            "ed_primary_bg": "rgba(45, 226, 230, 0.18)",
            "ed_primary_fg": "#d8f3f8",
            "ed_primary_border": "#2de2e6",
            "ed_primary_hover_bg": "rgba(45, 226, 230, 0.30)",
            "ed_emerald_bg": "rgba(44, 234, 163, 0.14)",
            "ed_emerald_fg": "#2ceaa3",
            "ed_emerald_border": "rgba(44, 234, 163, 0.55)",
            "ed_emerald_hover_bg": "rgba(44, 234, 163, 0.25)",
            "ed_warn_bg": "rgba(255, 158, 44, 0.12)",
            "ed_warn_fg": "#ff9e2c",
            "ed_warn_border": "rgba(255, 158, 44, 0.45)",
            "ed_chip_on_bg": "rgba(45, 226, 230, 0.14)",
            "ed_chip_on_fg": "#d8f3f8",
            "ed_chip_on_border": "rgba(45, 226, 230, 0.50)",
            "ed_chip_off_bg": "#0a1620",
            "ed_chip_off_fg": "#5c8291",
            "ed_chip_off_border": "#1b4254",
            "ed_input_bg": "#0a1620",
            "ed_switch_on_bg": "rgba(45, 226, 230, 0.30)",
            "ed_switch_on_border": "#2de2e6",
            "ed_switch_knob": "#98bec9",
            "ed_switch_on_knob": "#2de2e6",
            "ed_scale_hl": "#2de2e6",
            "ed_scale_slider_bg": "#d8f3f8",
            "ed_scale_slider_border": "#2de2e6",
            "extra_css": "",
            "extra_editor_css": "",
        },
    },
    ("hud", "light"): {
        "family": "hud",
        "polarity": "light",
        "is_light": True,
        "header_inverted": False,
        "shadow_rgb": None,
        "header_bg_rgb": None,
        "card_rgb": (243 / 255.0, 247 / 255.0, 249 / 255.0),
        "bg_card": (243 / 255.0, 247 / 255.0, 249 / 255.0, 0.92),
        "editor_bg": (221 / 255.0, 230 / 255.0, 236 / 255.0),
        "monitor_bg": (232 / 255.0, 239 / 255.0, 243 / 255.0),
        "editor_card_rgb": (243 / 255.0, 247 / 255.0, 249 / 255.0),
        "cyan": (0 / 255.0, 118 / 255.0, 138 / 255.0),
        "emerald": (11 / 255.0, 128 / 255.0, 87 / 255.0),
        "amber": (184 / 255.0, 86 / 255.0, 0 / 255.0),
        "crimson": (204 / 255.0, 25 / 255.0, 59 / 255.0),
        "outline": (141 / 255.0, 178 / 255.0, 191 / 255.0),
        "fg": (15 / 255.0, 33 / 255.0, 43 / 255.0),
        "fg_muted": (53 / 255.0, 83 / 255.0, 98 / 255.0),
        "fg_subtle": (79 / 255.0, 111 / 255.0, 126 / 255.0),
        "css": {
            "hdr_font": '"JetBrains Mono", "Inter", monospace',
            "model_font": '"Inter", "JetBrains Mono", sans-serif',
            "card_pad": "0px",
            "hdr_pad": "6px 16px 5px 12px",
            "body_pad": "8px 12px 8px 12px",
            "tag_radius": "2px",
            "pill_radius": "2px",
            "panel_radius": "3px",
            "ctrl_radius": "2px",
            "switch_radius": "12px",
            "switch_slider_radius": "10px",
            "primary": "#00768a",
            "secondary": "#0b8057",
            "amber": "#b85600",
            "crimson": "#cc193b",
            "fg": "#0f212b",
            "fg_muted": "#355362",
            "fg_subtle": "#4f6f7e",
            "tag_border": "rgba(0, 118, 138, 0.36)",
            "tag_bg": "rgba(0, 118, 138, 0.10)",
            "tag_fg": "#0f212b",
            "tag_amber_border": "rgba(184, 86, 0, 0.45)",
            "tag_amber_bg": "rgba(184, 86, 0, 0.12)",
            "tag_amber_fg": "#8c4100",
            "tag_emerald_border": "rgba(11, 128, 87, 0.42)",
            "tag_emerald_bg": "rgba(11, 128, 87, 0.12)",
            "tag_emerald_fg": "#0b8057",
            "tag_crimson_border": "rgba(204, 25, 59, 0.65)",
            "tag_crimson_bg": "rgba(204, 25, 59, 0.14)",
            "tag_crimson_fg": "#9c0f2b",
            "pill_border": "rgba(141, 178, 191, 0.72)",
            "pill_bg": "rgba(221, 230, 236, 0.90)",
            "pill_ok_border": "rgba(11, 128, 87, 0.40)",
            "pill_ok_bg": "rgba(235, 247, 242, 0.94)",
            "pill_warn_border": "rgba(184, 86, 0, 0.45)",
            "pill_warn_bg": "rgba(250, 238, 224, 0.94)",
            "pill_warn_fg": "#964600",
            "pill_down_border": "#cc193b",
            "pill_down_bg": "#fae0e5",
            "pill_down_fg": "#9c0f2b",
            "vsep": "rgba(0, 118, 138, 0.22)",
            "hsep": "rgba(0, 118, 138, 0.16)",
            "ed_bg": "#e8eff3",
            "ed_bar_bg": "#dde6ec",
            "ed_border": "#8db2bf",
            "ed_panel_bg": "rgba(243, 247, 249, 0.96)",
            "ed_btn_bg": "#dde6ec",
            "ed_btn_hover_bg": "#d2e3ea",
            "ed_btn_hover_border": "#00768a",
            "ed_primary_bg": "#005f70",
            "ed_primary_fg": "#ffffff",
            "ed_primary_border": "#005f70",
            "ed_primary_hover_bg": "#00768a",
            "ed_emerald_bg": "rgba(11, 128, 87, 0.12)",
            "ed_emerald_fg": "#0b8057",
            "ed_emerald_border": "rgba(11, 128, 87, 0.55)",
            "ed_emerald_hover_bg": "rgba(11, 128, 87, 0.22)",
            "ed_warn_bg": "rgba(184, 86, 0, 0.10)",
            "ed_warn_fg": "#964600",
            "ed_warn_border": "rgba(184, 86, 0, 0.45)",
            "ed_chip_on_bg": "rgba(0, 118, 138, 0.14)",
            "ed_chip_on_fg": "#0f212b",
            "ed_chip_on_border": "rgba(0, 118, 138, 0.55)",
            "ed_chip_off_bg": "#dde6ec",
            "ed_chip_off_fg": "#4f6f7e",
            "ed_chip_off_border": "#b5cdd6",
            "ed_input_bg": "#f3f7f9",
            "ed_switch_on_bg": "rgba(0, 118, 138, 0.28)",
            "ed_switch_on_border": "#00768a",
            "ed_switch_knob": "#4f6f7e",
            "ed_switch_on_knob": "#00768a",
            "ed_scale_hl": "#00768a",
            "ed_scale_slider_bg": "#005f70",
            "ed_scale_slider_border": "#005f70",
            "extra_css": "",
            "extra_editor_css": "",
        },
    },
    ("notch", "dark"): {
        "family": "notch",
        "polarity": "dark",
        "is_light": False,
        "header_inverted": False,
        "shadow_rgb": None,
        "header_bg_rgb": None,
        "card_rgb": _hex_rgb("#0d1317"),
        "bg_card": (*_hex_rgb("#182228"), 0.92),
        "editor_bg": _hex_rgb("#0a0f13"),
        "monitor_bg": _hex_rgb("#0d1317"),
        "editor_card_rgb": _hex_rgb("#182228"),
        "cyan": _hex_rgb("#22d3ee"),
        "emerald": _hex_rgb("#7dd3c8"),
        "amber": _hex_rgb("#f5a97f"),
        "crimson": _hex_rgb("#f38ba8"),
        "outline": _hex_rgb("#3f535c"),
        "fg": _hex_rgb("#f0f6f8"),
        "fg_muted": _hex_rgb("#c6d6dc"),
        "fg_subtle": _hex_rgb("#91a8b0"),
        "css": {
            "hdr_font": '"Inter", "JetBrains Mono", sans-serif',
            "model_font": '"Inter", "JetBrains Mono", sans-serif',
            "card_pad": "0px",
            "hdr_pad": "7px 14px 6px 14px",
            "body_pad": "8px 14px 10px 14px",
            "tag_radius": "999px",
            "pill_radius": "10px",
            "panel_radius": "12px",
            "ctrl_radius": "8px",
            "switch_radius": "999px",
            "switch_slider_radius": "999px",
            "primary": "#22d3ee",
            "secondary": "#7dd3c8",
            "amber": "#f5a97f",
            "crimson": "#f38ba8",
            "fg": "#f0f6f8",
            "fg_muted": "#c6d6dc",
            "fg_subtle": "#91a8b0",
            "tag_border": "rgba(34, 211, 238, 0.34)",
            "tag_bg": "rgba(34, 211, 238, 0.12)",
            "tag_fg": "#f0f6f8",
            "tag_amber_border": "rgba(245, 169, 127, 0.45)",
            "tag_amber_bg": "rgba(245, 169, 127, 0.14)",
            "tag_amber_fg": "#f5a97f",
            "tag_emerald_border": "rgba(125, 211, 200, 0.42)",
            "tag_emerald_bg": "rgba(125, 211, 200, 0.12)",
            "tag_emerald_fg": "#7dd3c8",
            "tag_crimson_border": "rgba(243, 139, 168, 0.55)",
            "tag_crimson_bg": "rgba(243, 139, 168, 0.18)",
            "tag_crimson_fg": "#ffd6e1",
            "pill_border": "rgba(63, 83, 92, 0.65)",
            "pill_bg": "rgba(24, 34, 40, 0.88)",
            "pill_ok_border": "rgba(125, 211, 200, 0.38)",
            "pill_ok_bg": "rgba(15, 66, 78, 0.80)",
            "pill_warn_border": "rgba(245, 169, 127, 0.45)",
            "pill_warn_bg": "rgba(56, 36, 26, 0.85)",
            "pill_warn_fg": "#f5a97f",
            "pill_down_border": "#f38ba8",
            "pill_down_bg": "rgba(95, 29, 49, 0.85)",
            "pill_down_fg": "#ffd6e1",
            "vsep": "rgba(63, 83, 92, 0.45)",
            "hsep": "rgba(63, 83, 92, 0.32)",
            "ed_bg": "#0d1317",
            "ed_bar_bg": "#121a1f",
            "ed_border": "#3f535c",
            "ed_panel_bg": "rgba(24, 34, 40, 0.94)",
            "ed_btn_bg": "#182228",
            "ed_btn_hover_bg": "#212f37",
            "ed_btn_hover_border": "#22d3ee",
            "ed_primary_bg": "rgba(34, 211, 238, 0.18)",
            "ed_primary_fg": "#f0f6f8",
            "ed_primary_border": "#22d3ee",
            "ed_primary_hover_bg": "rgba(34, 211, 238, 0.28)",
            "ed_emerald_bg": "rgba(125, 211, 200, 0.14)",
            "ed_emerald_fg": "#7dd3c8",
            "ed_emerald_border": "rgba(125, 211, 200, 0.50)",
            "ed_emerald_hover_bg": "rgba(125, 211, 200, 0.24)",
            "ed_warn_bg": "rgba(245, 169, 127, 0.14)",
            "ed_warn_fg": "#f5a97f",
            "ed_warn_border": "rgba(245, 169, 127, 0.45)",
            "ed_chip_on_bg": "#0f424e",
            "ed_chip_on_fg": "#f0f6f8",
            "ed_chip_on_border": "rgba(34, 211, 238, 0.55)",
            "ed_chip_off_bg": "#121a1f",
            "ed_chip_off_fg": "#91a8b0",
            "ed_chip_off_border": "#27363d",
            "ed_input_bg": "#121a1f",
            "ed_switch_on_bg": "rgba(34, 211, 238, 0.30)",
            "ed_switch_on_border": "#22d3ee",
            "ed_switch_knob": "#91a8b0",
            "ed_switch_on_knob": "#22d3ee",
            "ed_scale_hl": "#22d3ee",
            "ed_scale_slider_bg": "#f0f6f8",
            "ed_scale_slider_border": "#22d3ee",
            "extra_css": "",
            "extra_editor_css": "",
        },
    },
    ("notch", "light"): {
        "family": "notch",
        "polarity": "light",
        "is_light": True,
        "header_inverted": False,
        "shadow_rgb": None,
        "header_bg_rgb": None,
        "card_rgb": _hex_rgb("#e9edf1"),
        "bg_card": (1.0, 1.0, 1.0, 0.94),
        "editor_bg": _hex_rgb("#dfe5eb"),
        "monitor_bg": _hex_rgb("#e9edf1"),
        "editor_card_rgb": (1.0, 1.0, 1.0),
        "cyan": _hex_rgb("#006c7f"),
        "emerald": _hex_rgb("#0f7b5b"),
        "amber": _hex_rgb("#b85600"),
        "crimson": _hex_rgb("#c4324f"),
        "outline": _hex_rgb("#9eb5bf"),
        "fg": _hex_rgb("#171f26"),
        "fg_muted": _hex_rgb("#3c4a56"),
        "fg_subtle": _hex_rgb("#60707e"),
        "css": {
            "hdr_font": '"Inter", "JetBrains Mono", sans-serif',
            "model_font": '"Inter", "JetBrains Mono", sans-serif',
            "card_pad": "0px",
            "hdr_pad": "7px 14px 6px 14px",
            "body_pad": "8px 14px 10px 14px",
            "tag_radius": "999px",
            "pill_radius": "10px",
            "panel_radius": "12px",
            "ctrl_radius": "8px",
            "switch_radius": "999px",
            "switch_slider_radius": "999px",
            "primary": "#006c7f",
            "secondary": "#0f7b5b",
            "amber": "#b85600",
            "crimson": "#c4324f",
            "fg": "#171f26",
            "fg_muted": "#3c4a56",
            "fg_subtle": "#60707e",
            "tag_border": "rgba(0, 108, 127, 0.28)",
            "tag_bg": "#c9ecf3",
            "tag_fg": "#004e5d",
            "tag_amber_border": "rgba(184, 86, 0, 0.36)",
            "tag_amber_bg": "rgba(184, 86, 0, 0.12)",
            "tag_amber_fg": "#8c4100",
            "tag_emerald_border": "rgba(15, 123, 91, 0.36)",
            "tag_emerald_bg": "rgba(15, 123, 91, 0.12)",
            "tag_emerald_fg": "#0b5e45",
            "tag_crimson_border": "rgba(196, 50, 79, 0.50)",
            "tag_crimson_bg": "rgba(196, 50, 79, 0.12)",
            "tag_crimson_fg": "#942138",
            "pill_border": "rgba(158, 181, 191, 0.72)",
            "pill_bg": "rgba(255, 255, 255, 0.90)",
            "pill_ok_border": "rgba(15, 123, 91, 0.38)",
            "pill_ok_bg": "rgba(229, 245, 239, 0.94)",
            "pill_warn_border": "rgba(184, 86, 0, 0.42)",
            "pill_warn_bg": "rgba(250, 238, 224, 0.94)",
            "pill_warn_fg": "#8c4100",
            "pill_down_border": "#c4324f",
            "pill_down_bg": "#f9e0e6",
            "pill_down_fg": "#942138",
            "vsep": "rgba(0, 108, 127, 0.18)",
            "hsep": "rgba(0, 108, 127, 0.14)",
            "ed_bg": "#e9edf1",
            "ed_bar_bg": "#dfe5eb",
            "ed_border": "#9eb5bf",
            "ed_panel_bg": "rgba(255, 255, 255, 0.96)",
            "ed_btn_bg": "#ffffff",
            "ed_btn_hover_bg": "#dfe5eb",
            "ed_btn_hover_border": "#006c7f",
            "ed_primary_bg": "#006c7f",
            "ed_primary_fg": "#ffffff",
            "ed_primary_border": "#006c7f",
            "ed_primary_hover_bg": "#005868",
            "ed_emerald_bg": "rgba(15, 123, 91, 0.12)",
            "ed_emerald_fg": "#0f7b5b",
            "ed_emerald_border": "rgba(15, 123, 91, 0.45)",
            "ed_emerald_hover_bg": "rgba(15, 123, 91, 0.22)",
            "ed_warn_bg": "rgba(184, 86, 0, 0.10)",
            "ed_warn_fg": "#8c4100",
            "ed_warn_border": "rgba(184, 86, 0, 0.42)",
            "ed_chip_on_bg": "#c9ecf3",
            "ed_chip_on_fg": "#004e5d",
            "ed_chip_on_border": "rgba(0, 108, 127, 0.48)",
            "ed_chip_off_bg": "#dfe5eb",
            "ed_chip_off_fg": "#60707e",
            "ed_chip_off_border": "#b5c4cd",
            "ed_input_bg": "#ffffff",
            "ed_switch_on_bg": "rgba(0, 108, 127, 0.28)",
            "ed_switch_on_border": "#006c7f",
            "ed_switch_knob": "#60707e",
            "ed_switch_on_knob": "#006c7f",
            "ed_scale_hl": "#006c7f",
            "ed_scale_slider_bg": "#006c7f",
            "ed_scale_slider_border": "#006c7f",
            "extra_css": "",
            "extra_editor_css": "",
        },
    },
    ("retro", "dark"): {
        "family": "retro",
        "polarity": "dark",
        "is_light": False,
        "header_inverted": True,
        "shadow_rgb": _hex_rgb("#404736"),
        "header_bg_rgb": _hex_rgb("#c5ccb2"),
        "card_rgb": _hex_rgb("#181c15"),
        "bg_card": (*_hex_rgb("#22281d"), 0.96),
        "editor_bg": _hex_rgb("#151912"),
        "monitor_bg": _hex_rgb("#181c15"),
        "editor_card_rgb": _hex_rgb("#22281d"),
        "cyan": _hex_rgb("#c5ccb2"),
        "emerald": _hex_rgb("#9ca786"),
        "amber": _hex_rgb("#c3a568"),
        "crimson": _hex_rgb("#c97463"),
        "outline": _hex_rgb("#8c9479"),
        "fg": _hex_rgb("#cfd5bc"),
        "fg_muted": _hex_rgb("#a6ae92"),
        "fg_subtle": _hex_rgb("#80886d"),
        "css": {
            "hdr_font": '"JetBrains Mono", monospace',
            "model_font": '"JetBrains Mono", monospace',
            "card_pad": "0px 3px 3px 0px",
            "hdr_pad": "5px 10px 5px 10px",
            "body_pad": "8px 10px 8px 10px",
            "tag_radius": "0px",
            "pill_radius": "0px",
            "panel_radius": "0px",
            "ctrl_radius": "0px",
            "switch_radius": "0px",
            "switch_slider_radius": "0px",
            "primary": "#c5ccb2",
            "secondary": "#9ca786",
            "amber": "#c3a568",
            "crimson": "#c97463",
            "fg": "#cfd5bc",
            "fg_muted": "#a6ae92",
            "fg_subtle": "#80886d",
            "tag_border": "#151912",
            "tag_bg": "#181c15",
            "tag_fg": "#cfd5bc",
            "tag_amber_border": "#151912",
            "tag_amber_bg": "#22281d",
            "tag_amber_fg": "#c3a568",
            "tag_emerald_border": "#151912",
            "tag_emerald_bg": "#22281d",
            "tag_emerald_fg": "#c5ccb2",
            "tag_crimson_border": "#151912",
            "tag_crimson_bg": "#c97463",
            "tag_crimson_fg": "#151912",
            "pill_border": "#8c9479",
            "pill_bg": "#22281d",
            "pill_ok_border": "#c5ccb2",
            "pill_ok_bg": "#2b3225",
            "pill_warn_border": "#c3a568",
            "pill_warn_bg": "#22281d",
            "pill_warn_fg": "#c3a568",
            "pill_down_border": "#c97463",
            "pill_down_bg": "#c97463",
            "pill_down_fg": "#151912",
            "vsep": "rgba(140, 148, 121, 0.35)",
            "hsep": "rgba(140, 148, 121, 0.28)",
            "ed_bg": "#181c15",
            "ed_bar_bg": "#22281d",
            "ed_border": "#8c9479",
            "ed_panel_bg": "#22281d",
            "ed_btn_bg": "#181c15",
            "ed_btn_hover_bg": "#c5ccb2",
            "ed_btn_hover_border": "#c5ccb2",
            "ed_primary_bg": "#c5ccb2",
            "ed_primary_fg": "#151912",
            "ed_primary_border": "#c5ccb2",
            "ed_primary_hover_bg": "#cfd5bc",
            "ed_emerald_bg": "#22281d",
            "ed_emerald_fg": "#c5ccb2",
            "ed_emerald_border": "#8c9479",
            "ed_emerald_hover_bg": "#2b3225",
            "ed_warn_bg": "#22281d",
            "ed_warn_fg": "#c3a568",
            "ed_warn_border": "#c3a568",
            "ed_chip_on_bg": "#c5ccb2",
            "ed_chip_on_fg": "#151912",
            "ed_chip_on_border": "#c5ccb2",
            "ed_chip_off_bg": "#181c15",
            "ed_chip_off_fg": "#80886d",
            "ed_chip_off_border": "#8c9479",
            "ed_input_bg": "#181c15",
            "ed_switch_on_bg": "#c5ccb2",
            "ed_switch_on_border": "#c5ccb2",
            "ed_switch_knob": "#80886d",
            "ed_switch_on_knob": "#151912",
            "ed_scale_hl": "#c5ccb2",
            "ed_scale_slider_bg": "#c5ccb2",
            "ed_scale_slider_border": "#151912",
            "extra_css": """
.hud-card-hdr .hud-hdr,
.hud-card-hdr .hdr-primary,
.hud-card-hdr .hdr-secondary,
.hud-card-hdr .hdr-amber,
.hud-card-hdr .hdr-crimson,
.hud-card-hdr .hud-subtle {
    color: #151912;
}
.hud-card-hdr .hud-tag-pill {
    border-color: #151912;
    background-color: #181c15;
    color: #cfd5bc;
}
.hud-card-hdr .hud-tag-pill.pill-amber {
    border-color: #151912;
    background-color: #22281d;
    color: #c3a568;
}
.hud-card-hdr .hud-tag-pill.pill-emerald {
    border-color: #151912;
    background-color: #22281d;
    color: #c5ccb2;
}
.hud-card-hdr .hud-tag-pill.pill-crimson {
    border-color: #151912;
    background-color: #c97463;
    color: #151912;
}
""",
            "extra_editor_css": """
.fui-ed-btn:hover {
    color: #151912;
}
""",
        },
    },
    ("retro", "light"): {
        "family": "retro",
        "polarity": "light",
        "is_light": True,
        "header_inverted": True,
        "shadow_rgb": _hex_rgb("#23291e"),
        "header_bg_rgb": _hex_rgb("#23291e"),
        "card_rgb": _hex_rgb("#b4bfa2"),
        "bg_card": (*_hex_rgb("#c2ccb2"), 0.96),
        "editor_bg": _hex_rgb("#aab598"),
        "monitor_bg": _hex_rgb("#b4bfa2"),
        "editor_card_rgb": _hex_rgb("#c2ccb2"),
        "cyan": _hex_rgb("#23291e"),
        "emerald": _hex_rgb("#303829"),
        "amber": _hex_rgb("#5b512c"),
        "crimson": _hex_rgb("#7b3328"),
        "outline": _hex_rgb("#23291e"),
        "fg": _hex_rgb("#1b2017"),
        "fg_muted": _hex_rgb("#303829"),
        "fg_subtle": _hex_rgb("#414b37"),
        "css": {
            "hdr_font": '"JetBrains Mono", monospace',
            "model_font": '"JetBrains Mono", monospace',
            "card_pad": "0px 3px 3px 0px",
            "hdr_pad": "5px 10px 5px 10px",
            "body_pad": "8px 10px 8px 10px",
            "tag_radius": "0px",
            "pill_radius": "0px",
            "panel_radius": "0px",
            "ctrl_radius": "0px",
            "switch_radius": "0px",
            "switch_slider_radius": "0px",
            "primary": "#23291e",
            "secondary": "#303829",
            "amber": "#5b512c",
            "crimson": "#7b3328",
            "fg": "#1b2017",
            "fg_muted": "#303829",
            "fg_subtle": "#414b37",
            "tag_border": "#c8d2b8",
            "tag_bg": "#b4bfa2",
            "tag_fg": "#1b2017",
            "tag_amber_border": "#c8d2b8",
            "tag_amber_bg": "#c2ccb2",
            "tag_amber_fg": "#5b512c",
            "tag_emerald_border": "#c8d2b8",
            "tag_emerald_bg": "#c2ccb2",
            "tag_emerald_fg": "#1b2017",
            "tag_crimson_border": "#e2e8d5",
            "tag_crimson_bg": "#7b3328",
            "tag_crimson_fg": "#e2e8d5",
            "pill_border": "#23291e",
            "pill_bg": "#c2ccb2",
            "pill_ok_border": "#23291e",
            "pill_ok_bg": "#c8d2b8",
            "pill_warn_border": "#5b512c",
            "pill_warn_bg": "#aab598",
            "pill_warn_fg": "#5b512c",
            "pill_down_border": "#7b3328",
            "pill_down_bg": "#7b3328",
            "pill_down_fg": "#e2e8d5",
            "vsep": "rgba(35, 41, 30, 0.30)",
            "hsep": "rgba(35, 41, 30, 0.25)",
            "ed_bg": "#b4bfa2",
            "ed_bar_bg": "#aab598",
            "ed_border": "#23291e",
            "ed_panel_bg": "#c2ccb2",
            "ed_btn_bg": "#b4bfa2",
            "ed_btn_hover_bg": "#23291e",
            "ed_btn_hover_border": "#23291e",
            "ed_primary_bg": "#23291e",
            "ed_primary_fg": "#c8d2b8",
            "ed_primary_border": "#23291e",
            "ed_primary_hover_bg": "#303829",
            "ed_emerald_bg": "#c2ccb2",
            "ed_emerald_fg": "#1b2017",
            "ed_emerald_border": "#23291e",
            "ed_emerald_hover_bg": "#c8d2b8",
            "ed_warn_bg": "#aab598",
            "ed_warn_fg": "#5b512c",
            "ed_warn_border": "#5b512c",
            "ed_chip_on_bg": "#23291e",
            "ed_chip_on_fg": "#c8d2b8",
            "ed_chip_on_border": "#23291e",
            "ed_chip_off_bg": "#b4bfa2",
            "ed_chip_off_fg": "#414b37",
            "ed_chip_off_border": "#23291e",
            "ed_input_bg": "#c2ccb2",
            "ed_switch_on_bg": "#23291e",
            "ed_switch_on_border": "#23291e",
            "ed_switch_knob": "#414b37",
            "ed_switch_on_knob": "#c8d2b8",
            "ed_scale_hl": "#23291e",
            "ed_scale_slider_bg": "#23291e",
            "ed_scale_slider_border": "#c8d2b8",
            "extra_css": """
.hud-card-hdr .hud-hdr,
.hud-card-hdr .hdr-primary,
.hud-card-hdr .hdr-secondary,
.hud-card-hdr .hdr-amber,
.hud-card-hdr .hdr-crimson,
.hud-card-hdr .hud-subtle {
    color: #c8d2b8;
}
.hud-card-hdr .hud-tag-pill {
    border-color: #c8d2b8;
    background-color: #b4bfa2;
    color: #1b2017;
}
.hud-card-hdr .hud-tag-pill.pill-amber {
    border-color: #c8d2b8;
    background-color: #c2ccb2;
    color: #5b512c;
}
.hud-card-hdr .hud-tag-pill.pill-emerald {
    border-color: #c8d2b8;
    background-color: #c2ccb2;
    color: #1b2017;
}
.hud-card-hdr .hud-tag-pill.pill-crimson {
    border-color: #e2e8d5;
    background-color: #7b3328;
    color: #e2e8d5;
}
""",
            "extra_editor_css": """
.fui-ed-btn:hover {
    color: #c8d2b8;
}
""",
        },
    },
}

DARK_PALETTE: dict[str, Any] = THEME_PALETTES[("hud", "dark")]
LIGHT_PALETTE: dict[str, Any] = THEME_PALETTES[("hud", "light")]
PALETTE: dict[str, Any] = dict(DARK_PALETTE)

# Paleta activa (se actualiza dinámicamente vía apply_active_palette)
C_BG_CARD = DARK_PALETTE["bg_card"]
C_CYAN = DARK_PALETTE["cyan"]
C_EMERALD = DARK_PALETTE["emerald"]
C_AMBER = DARK_PALETTE["amber"]
C_CRIMSON = DARK_PALETTE["crimson"]
C_OUTLINE = DARK_PALETTE["outline"]
C_FG = DARK_PALETTE["fg"]
C_FG_MUTED = DARK_PALETTE["fg_muted"]
C_FG_SUBTLE = DARK_PALETTE["fg_subtle"]


def detect_active_theme() -> tuple[str, str]:
    for link_path in ACTIVE_THEME_LINK_PATHS:
        env_path = os.path.join(link_path, "theme.env")
        fam = ""
        pol = ""
        try:
            with open(env_path, "r", encoding="utf-8") as f:
                for raw in f:
                    line = raw.strip()
                    if line.startswith("FAMILY="):
                        fam = line.split("=", 1)[1].strip().strip('"').strip("'").lower()
                    elif line.startswith("POLARITY="):
                        val = line.split("=", 1)[1].strip().strip('"').strip("'").lower()
                        if val in ("light", "dark"):
                            pol = val
        except OSError:
            pass
        if not fam or not pol:
            try:
                if os.path.lexists(link_path):
                    target = os.path.basename(os.path.realpath(link_path)).lower()
                    if not fam:
                        if target.startswith("retro"):
                            fam = "retro"
                        elif target.startswith("notch"):
                            fam = "notch"
                        elif target.startswith(("hud", "init")):
                            fam = "hud"
                    if not pol:
                        pol = "light" if "light" in target else "dark"
            except OSError:
                pass
        if fam or pol:
            if fam == "init":
                fam = "hud"
            if fam not in ("hud", "notch", "retro"):
                fam = "hud"
            if pol not in ("light", "dark"):
                pol = "dark"
            return (fam, pol)
    return ("hud", "dark")


def detect_theme_polarity() -> str:
    return detect_active_theme()[1]


def clamp_widget_opacity(val: Any) -> float:
    try:
        op = float(val)
    except (TypeError, ValueError):
        return WIDGET_OPACITY_DEFAULT
    if not math.isfinite(op):
        return WIDGET_OPACITY_DEFAULT
    return round(max(WIDGET_OPACITY_MIN, min(WIDGET_OPACITY_MAX, op)), 2)

def rgba(rgb: tuple[float, float, float], alpha: float = 1.0) -> tuple[float, float, float, float]:
    return (rgb[0], rgb[1], rgb[2], alpha)


WIDGET_CSS_TEMPLATE = string.Template("""
window.desktop-widgets-win,
window.desktop-widgets-win.background,
window.desktop-widgets-win > box,
window.desktop-widgets-win > overlay {
    background: none;
    background-color: transparent;
    border: none;
    box-shadow: none;
}

.hud-card {
    background: none;
    background-color: transparent;
    border: none;
    box-shadow: none;
    padding: $card_pad;
}

.hud-card-hdr {
    padding: $hdr_pad;
    background-color: transparent;
    border: none;
}

.hud-card-body {
    padding: $body_pad;
}

/* Visor de altura fija: recorta el contenido en vez de estirar la fila Bento. */
.hud-card-viewport {
    background: none;
    background-color: transparent;
    border: none;
    box-shadow: none;
    padding: 0px;
}
.hud-card-viewport viewport {
    background: none;
    background-color: transparent;
}
.hud-card-viewport scrollbar {
    min-width: 0px;
    min-height: 0px;
    opacity: 0;
}

.hud-hdr {
    font-family: $hdr_font;
    font-size: 11px;
    font-weight: 700;
    letter-spacing: 0.7px;
}
.hdr-primary { color: $primary; }
.hdr-secondary { color: $secondary; }
.hdr-amber { color: $amber; }
.hdr-crimson { color: $crimson; }

.hud-tag-pill {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    padding: 1px 7px;
    border-radius: $tag_radius;
    border: 1px solid $tag_border;
    background-color: $tag_bg;
    color: $tag_fg;
}
.hud-tag-pill.pill-amber {
    border-color: $tag_amber_border;
    background-color: $tag_amber_bg;
    color: $tag_amber_fg;
}
.hud-tag-pill.pill-emerald {
    border-color: $tag_emerald_border;
    background-color: $tag_emerald_bg;
    color: $tag_emerald_fg;
}
.hud-tag-pill.pill-crimson {
    border-color: $tag_crimson_border;
    background-color: $tag_crimson_bg;
    color: $tag_crimson_fg;
}

.hud-badge {
    font-family: "JetBrains Mono", monospace;
    font-size: 11px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}

.hud-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 10.5px;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}

.hud-subtle {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-variant-numeric: tabular-nums;
    color: $fg_subtle;
}

.hud-model {
    font-family: $model_font;
    font-size: 10.5px;
    color: $fg_muted;
}

.hud-big {
    font-family: "JetBrains Mono", monospace;
    font-size: 23px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg;
}

.hud-med {
    font-family: "JetBrains Mono", monospace;
    font-size: 17px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg;
}

.hud-ruler-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-weight: 700;
    letter-spacing: 0.6px;
    color: $fg_muted;
}

.hud-ruler-val {
    font-family: "JetBrains Mono", monospace;
    font-size: 10.5px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg;
}

.hud-donut-val {
    font-family: "JetBrains Mono", monospace;
    font-size: 13.5px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg;
}

.hud-donut-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 9px;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}

.hud-donut-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 8.5px;
    font-weight: 600;
    letter-spacing: 1px;
    color: $fg_subtle;
}

.hud-therm-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-weight: 700;
    letter-spacing: 0.6px;
    color: $fg_subtle;
}

.hud-therm-sub {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-weight: 500;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}

.hud-therm-val {
    font-family: "JetBrains Mono", monospace;
    font-size: 17px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg;
}

.hud-proc-name {
    font-family: "JetBrains Mono", monospace;
    font-size: 10.5px;
    font-weight: 600;
    color: $fg;
}

.hud-proc-cpu {
    font-family: "JetBrains Mono", monospace;
    font-size: 10.5px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}

.hud-proc-mem {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-variant-numeric: tabular-nums;
    color: $fg_subtle;
}

.hud-pill {
    border-radius: $pill_radius;
    padding: 3px 7px;
    border: 1px solid $pill_border;
    background-color: $pill_bg;
}
.hud-pill.ok {
    border-color: $pill_ok_border;
    background-color: $pill_ok_bg;
}
.hud-pill.warn {
    border-color: $pill_warn_border;
    background-color: $pill_warn_bg;
}
.hud-pill.down {
    border-color: $pill_down_border;
    background-color: $pill_down_bg;
}
.hud-pill-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 10px;
    font-weight: 600;
    letter-spacing: 0.4px;
    color: $fg_subtle;
}
.hud-pill.ok .hud-pill-lbl { color: $fg; }
.hud-pill.warn .hud-pill-lbl { color: $pill_warn_fg; }
.hud-pill.down .hud-pill-lbl { color: $pill_down_fg; font-weight: 700; }

.hud-pill-det {
    font-family: "JetBrains Mono", monospace;
    font-size: 9.5px;
    font-variant-numeric: tabular-nums;
    color: $fg_muted;
}
.hud-pill.warn .hud-pill-det { color: $pill_warn_fg; }
.hud-pill.down .hud-pill-det { color: $pill_down_fg; }

.text-ok { color: $secondary; }
.text-primary { color: $primary; }
.text-amber { color: $amber; }
.text-crimson { color: $crimson; }
.hud-vsep { background-color: $vsep; }
.hud-hsep { background-color: $hsep; }
flowboxchild { padding: 0; margin: 0; background: transparent; }
$extra_css
""")

EDITOR_CSS_TEMPLATE = string.Template("""
window.fui-editor-win {
    background-color: $ed_bg;
    color: $fg;
}
.fui-ed-topbar {
    background-color: $ed_bar_bg;
    border-bottom: 1px solid $ed_border;
    padding: 10px 14px;
}
.fui-ed-footer {
    background-color: $ed_bar_bg;
    border-top: 1px solid $ed_border;
    padding: 10px 14px;
}
.fui-ed-panel {
    background-color: $ed_panel_bg;
    border: 1px solid $ed_border;
    border-radius: $panel_radius;
    padding: 10px 12px;
}
.fui-ed-title {
    font-family: $hdr_font;
    font-size: 16px;
    font-weight: 700;
    letter-spacing: 0.9px;
    color: $primary;
}
.fui-ed-sec {
    font-family: $hdr_font;
    font-size: 12.5px;
    font-weight: 700;
    letter-spacing: 0.8px;
    color: $primary;
}
.fui-ed-lbl {
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    color: $fg_muted;
}
.fui-ed-hint {
    font-family: "JetBrains Mono", monospace;
    font-size: 12px;
    color: $fg_subtle;
}
.fui-ed-status {
    font-family: "JetBrains Mono", monospace;
    font-size: 12.5px;
    font-weight: 600;
    color: $fg_muted;
}
.fui-ed-status.ok { color: $secondary; }
.fui-ed-status.warn { color: $amber; }
.fui-ed-btn {
    background-image: none;
    background-color: $ed_btn_bg;
    color: $fg;
    border: 1px solid $ed_border;
    border-radius: $ctrl_radius;
    padding: 5px 10px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 600;
}
.fui-ed-btn:hover {
    background-color: $ed_btn_hover_bg;
    border-color: $ed_btn_hover_border;
}
.fui-ed-btn-primary {
    background-image: none;
    background-color: $ed_primary_bg;
    color: $ed_primary_fg;
    border: 1px solid $ed_primary_border;
    border-radius: $ctrl_radius;
    padding: 6px 14px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 700;
}
.fui-ed-btn-primary:hover {
    background-color: $ed_primary_hover_bg;
}
.fui-ed-btn-emerald {
    background-image: none;
    background-color: $ed_emerald_bg;
    color: $ed_emerald_fg;
    border: 1px solid $ed_emerald_border;
    border-radius: $ctrl_radius;
    padding: 6px 12px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 700;
}
.fui-ed-btn-emerald:hover {
    background-color: $ed_emerald_hover_bg;
}
.fui-ed-btn-warn {
    background-image: none;
    background-color: $ed_warn_bg;
    color: $ed_warn_fg;
    border: 1px solid $ed_warn_border;
    border-radius: $ctrl_radius;
    padding: 5px 10px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 600;
}
.fui-ed-chip-on {
    background-image: none;
    background-color: $ed_chip_on_bg;
    color: $ed_chip_on_fg;
    border: 1px solid $ed_chip_on_border;
    border-radius: $ctrl_radius;
    padding: 3px 8px;
    font-family: "JetBrains Mono", monospace;
    font-size: 12px;
    font-weight: 700;
}
.fui-ed-chip-off {
    background-image: none;
    background-color: $ed_chip_off_bg;
    color: $ed_chip_off_fg;
    border: 1px solid $ed_chip_off_border;
    border-radius: $ctrl_radius;
    padding: 3px 8px;
    font-family: "JetBrains Mono", monospace;
    font-size: 12px;
}
window.fui-editor-win spinbutton,
window.fui-editor-win dropdown > button {
    background-image: none;
    background-color: $ed_input_bg;
    color: $fg;
    border: 1px solid $ed_border;
    border-radius: $ctrl_radius;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
}
window.fui-editor-win switch {
    background-color: $ed_input_bg;
    border: 1px solid $ed_border;
    border-radius: $switch_radius;
}
window.fui-editor-win switch:checked {
    background-color: $ed_switch_on_bg;
    border-color: $ed_switch_on_border;
}
window.fui-editor-win switch slider {
    background-color: $ed_switch_knob;
    border-radius: $switch_slider_radius;
}
window.fui-editor-win switch:checked slider {
    background-color: $ed_switch_on_knob;
}
window.fui-editor-win scale trough {
    background-color: $ed_input_bg;
    border: 1px solid $ed_border;
    border-radius: $ctrl_radius;
    min-height: 6px;
}
window.fui-editor-win scale highlight {
    background-color: $ed_scale_hl;
    border-radius: $ctrl_radius;
}
window.fui-editor-win scale slider {
    background-color: $ed_scale_slider_bg;
    border: 1px solid $ed_scale_slider_border;
    border-radius: $ctrl_radius;
    min-width: 12px;
    min-height: 16px;
}
$extra_editor_css
""")


def _resolve_palette(palette: dict[str, Any] | bool | None) -> dict[str, Any]:
    if isinstance(palette, dict) and "css" in palette:
        return palette
    if isinstance(palette, bool):
        return THEME_PALETTES[("hud", "light" if palette else "dark")]
    return PALETTE


def build_widget_css(palette: dict[str, Any] | bool | None = None) -> str:
    pal = _resolve_palette(palette)
    return WIDGET_CSS_TEMPLATE.substitute(pal["css"])


def build_editor_css(palette: dict[str, Any] | bool | None = None) -> str:
    pal = _resolve_palette(palette)
    return EDITOR_CSS_TEMPLATE.substitute(pal["css"])


BENTO_COLS = 40
BENTO_MAX_ROWS = 12
BENTO_EMPTY_ROW_H = 148.0
BENTO_MAX_WIDTH_MIN = 720
BENTO_MAX_WIDTH_MAX = 7680
CARD_ORDER: tuple[str, ...] = ("cpu", "mem", "psi", "disk", "net", "gpu", "proc")
CARD_META: dict[str, dict[str, Any]] = {
    "cpu": {"hdr": "SYS // CPU_CORE", "name": "CPU + Hilos", "accent": C_CYAN, "accent_key": "cyan", "est_h": 175},
    "mem": {"hdr": "MEM // ZRAM_POOL", "name": "RAM + zRAM", "accent": C_EMERALD, "accent_key": "emerald", "est_h": 165},
    "psi": {"hdr": "PSI // THERMAL_ARRAY", "name": "PSI + Térmica", "accent": C_AMBER, "accent_key": "amber", "est_h": 155},
    "disk": {"hdr": "IO // NVME_BUS", "name": "NVMe + Disco", "accent": C_AMBER, "accent_key": "amber", "est_h": 125},
    "net": {"hdr": "NET // DAEMON_LINK", "name": "Red + Servicios", "accent": C_CYAN, "accent_key": "cyan", "est_h": 135},
    "gpu": {"hdr": "GFX // VRAM_BUS", "name": "GPU + VRAM", "accent": C_CYAN, "accent_key": "cyan", "est_h": 195},
    "proc": {"hdr": "PROC // TOP_LOAD", "name": "Top Procesos", "accent": C_CYAN, "accent_key": "cyan", "est_h": 165},
}

# Posición libre del bloque Bento dentro del monitor (márgenes en píxeles).
WIDGET_MARGIN_X_DEFAULT = 14
WIDGET_MARGIN_Y_DEFAULT = 60
WIDGET_MARGIN_Y_MIN = 48  # reserva superior de la barra (Waybar)


def widget_margin_y_min() -> int:
    return 12 if PALETTE.get("family") == "retro" else WIDGET_MARGIN_Y_MIN


def widget_margin_y_bottom() -> int:
    return 48 if PALETTE.get("family") == "retro" else 8


def card_nominal_height(cid: str, spec: dict[str, Any]) -> int:
    """Altura fija de una tarjeta Bento (px).

    Con ``minHeight`` el usuario fija la altura exacta; sin él se usa la altura
    nominal del diseño. Fijar la altura evita que el contenido (texto que
    envuelve al angostar la tarjeta) reflote el bento y desplace al resto.
    """
    try:
        mh = int(spec.get("minHeight") or 0)
    except (TypeError, ValueError):
        mh = 0
    if mh > 0:
        return max(70, min(600, mh))
    return max(70, int(CARD_META[cid]["est_h"]))


def bento_row_heights(
    cards: dict[str, dict[str, Any]],
    gap: float,
) -> list[float]:
    """Altura nominal (px) de cada fila del bento, sin depender del contenido."""
    max_row = 0
    for cid in CARD_ORDER:
        sp = cards[cid]
        if sp.get("visible", True):
            max_row = max(max_row, int(sp["row"]) + int(sp["rowSpan"]) - 1)
    num_rows = min(BENTO_MAX_ROWS, max(1, max_row + 1))
    row_h = [0.0] * num_rows
    for cid in CARD_ORDER:
        sp = cards[cid]
        if not sp.get("visible", True):
            continue
        r = int(sp["row"])
        rs = int(sp["rowSpan"])
        desired = float(card_nominal_height(cid, sp))
        if rs == 1 and 0 <= r < num_rows:
            row_h[r] = max(row_h[r], desired)
        elif rs > 1:
            per_r = max(40.0, (desired - gap * (rs - 1)) / rs)
            for rr in range(r, min(num_rows, r + rs)):
                row_h[rr] = max(row_h[rr], per_r)
    for idx in range(num_rows):
        if row_h[idx] <= 0.0:
            row_h[idx] = BENTO_EMPTY_ROW_H
    return row_h


def apply_active_palette(
    polarity: str | None = None,
    family: str | None = None,
) -> tuple[str, str]:
    global C_BG_CARD, C_CYAN, C_EMERALD, C_AMBER, C_CRIMSON, C_OUTLINE, C_FG, C_FG_MUTED, C_FG_SUBTLE
    det_fam, det_pol = detect_active_theme()
    fam = family.lower() if isinstance(family, str) and family.lower() in ("hud", "notch", "retro") else det_fam
    if isinstance(family, str) and family.lower() == "init":
        fam = "hud"
    pol = polarity.lower() if isinstance(polarity, str) and polarity.lower() in ("light", "dark") else det_pol
    src = THEME_PALETTES.get((fam, pol), THEME_PALETTES[("hud", pol)])
    PALETTE.clear()
    PALETTE.update(src)
    C_BG_CARD = PALETTE["bg_card"]
    C_CYAN = PALETTE["cyan"]
    C_EMERALD = PALETTE["emerald"]
    C_AMBER = PALETTE["amber"]
    C_CRIMSON = PALETTE["crimson"]
    C_OUTLINE = PALETTE["outline"]
    C_FG = PALETTE["fg"]
    C_FG_MUTED = PALETTE["fg_muted"]
    C_FG_SUBTLE = PALETTE["fg_subtle"]
    for meta in CARD_META.values():
        meta["accent"] = PALETTE[meta["accent_key"]]
    return (fam, pol)


apply_active_palette()

BENTO_PRESETS: list[tuple[str, str, dict[str, dict[str, Any]]]] = [
    (
        "asym_5r",
        "Asimétrico 5F (Actual)",
        {
            "cpu": {"col": 29, "row": 0, "colSpan": 11, "rowSpan": 1, "minHeight": 0, "visible": True},
            "mem": {"col": 31, "row": 2, "colSpan": 9, "rowSpan": 1, "minHeight": 0, "visible": True},
            "psi": {"col": 28, "row": 1, "colSpan": 12, "rowSpan": 1, "minHeight": 0, "visible": True},
            "disk": {"col": 19, "row": 2, "colSpan": 10, "rowSpan": 1, "minHeight": 0, "visible": False},
            "net": {"col": 31, "row": 5, "colSpan": 9, "rowSpan": 1, "minHeight": 140, "visible": False},
            "gpu": {"col": 32, "row": 3, "colSpan": 8, "rowSpan": 1, "minHeight": 0, "visible": True},
            "proc": {"col": 33, "row": 4, "colSpan": 7, "rowSpan": 1, "minHeight": 0, "visible": True},
        },
    ),
    (
        "cascade_4r",
        "Cascada 4F (1·3·2·1)",
        {
            "cpu": {"col": 13, "row": 0, "colSpan": 27, "rowSpan": 1, "minHeight": 0, "visible": True},
            "mem": {"col": 0, "row": 1, "colSpan": 13, "rowSpan": 1, "minHeight": 0, "visible": True},
            "psi": {"col": 13, "row": 1, "colSpan": 15, "rowSpan": 1, "minHeight": 0, "visible": True},
            "proc": {"col": 28, "row": 1, "colSpan": 12, "rowSpan": 1, "minHeight": 0, "visible": True},
            "disk": {"col": 10, "row": 2, "colSpan": 15, "rowSpan": 1, "minHeight": 0, "visible": True},
            "net": {"col": 25, "row": 2, "colSpan": 15, "rowSpan": 1, "minHeight": 0, "visible": True},
            "gpu": {"col": 22, "row": 3, "colSpan": 18, "rowSpan": 1, "minHeight": 0, "visible": True},
        },
    ),
    (
        "stepped_3r",
        "Escalonado 3F",
        {
            "cpu": {"col": 0, "row": 0, "colSpan": 23, "rowSpan": 1, "minHeight": 0, "visible": True},
            "gpu": {"col": 23, "row": 0, "colSpan": 17, "rowSpan": 1, "minHeight": 0, "visible": True},
            "mem": {"col": 7, "row": 1, "colSpan": 11, "rowSpan": 1, "minHeight": 0, "visible": True},
            "psi": {"col": 18, "row": 1, "colSpan": 12, "rowSpan": 1, "minHeight": 0, "visible": True},
            "proc": {"col": 30, "row": 1, "colSpan": 10, "rowSpan": 1, "minHeight": 0, "visible": True},
            "disk": {"col": 15, "row": 2, "colSpan": 13, "rowSpan": 1, "minHeight": 0, "visible": True},
            "net": {"col": 28, "row": 2, "colSpan": 12, "rowSpan": 1, "minHeight": 0, "visible": True},
        },
    ),
    (
        "compact_rect",
        "Bloque Rectangular",
        {
            "cpu": {"col": 0, "row": 0, "colSpan": 23, "rowSpan": 1, "minHeight": 0, "visible": True},
            "gpu": {"col": 23, "row": 0, "colSpan": 17, "rowSpan": 1, "minHeight": 0, "visible": True},
            "mem": {"col": 0, "row": 1, "colSpan": 13, "rowSpan": 1, "minHeight": 0, "visible": True},
            "psi": {"col": 13, "row": 1, "colSpan": 15, "rowSpan": 1, "minHeight": 0, "visible": True},
            "proc": {"col": 28, "row": 1, "colSpan": 12, "rowSpan": 1, "minHeight": 0, "visible": True},
            "disk": {"col": 0, "row": 2, "colSpan": 20, "rowSpan": 1, "minHeight": 0, "visible": True},
            "net": {"col": 20, "row": 2, "colSpan": 20, "rowSpan": 1, "minHeight": 0, "visible": True},
        },
    ),
]


def mirror_bento_cards(cards: dict[str, dict[str, Any]]) -> dict[str, dict[str, Any]]:
    out: dict[str, dict[str, Any]] = {}
    for cid, spec in cards.items():
        c = dict(spec)
        cspan = max(4, min(BENTO_COLS, int(c.get("colSpan", 8))))
        col = max(0, min(BENTO_COLS - cspan, int(c.get("col", 0))))
        c["col"] = BENTO_COLS - col - cspan
        c["colSpan"] = cspan
        out[cid] = c
    return out


def default_bento_cards(align_left: bool = False, preset: str = "asym_5r") -> dict[str, dict[str, Any]]:
    base = BENTO_PRESETS[0][2]
    for pid, _label, pcards in BENTO_PRESETS:
        if pid == preset:
            base = pcards
            break
    cloned = copy.deepcopy(base)
    return mirror_bento_cards(cloned) if align_left else cloned


def sanitize_bento_cards(
    raw_cards: Any, align_left: bool = False, source_cols: int = BENTO_COLS
) -> dict[str, dict[str, Any]]:
    defaults = default_bento_cards(align_left=align_left)
    if not isinstance(raw_cards, dict):
        return defaults
    src_cols = max(8, int(source_cols or BENTO_COLS))
    scale_ratio = float(BENTO_COLS) / float(src_cols)
    out: dict[str, dict[str, Any]] = {}
    for cid in CARD_ORDER:
        d = defaults[cid]
        item = raw_cards.get(cid)
        if not isinstance(item, dict):
            out[cid] = d
            continue
        try:
            raw_col = int(item.get("col", d["col"]))
            raw_cspan = int(item.get("colSpan", d["colSpan"]))
            if src_cols != BENTO_COLS:
                col_s = round(raw_col * scale_ratio)
                end_s = round((raw_col + raw_cspan) * scale_ratio)
                cspan = max(4, min(BENTO_COLS, end_s - col_s))
                col = max(0, min(BENTO_COLS - cspan, col_s))
            else:
                cspan = max(4, min(BENTO_COLS, raw_cspan))
                col = max(0, min(BENTO_COLS - cspan, raw_col))
        except (TypeError, ValueError):
            cspan = d["colSpan"]
            col = max(0, min(BENTO_COLS - cspan, d["col"]))
        try:
            row = max(0, min(BENTO_MAX_ROWS - 1, int(item.get("row", d["row"]))))
        except (TypeError, ValueError):
            row = d["row"]
        try:
            rspan = max(1, min(6, int(item.get("rowSpan", d["rowSpan"]))))
        except (TypeError, ValueError):
            rspan = d["rowSpan"]
        try:
            min_h = int(item.get("minHeight", d["minHeight"]) or 0)
            min_h = 0 if min_h <= 0 else max(70, min(600, min_h))
        except (TypeError, ValueError):
            min_h = 0
        vis = bool(item.get("visible", d["visible"]))
        out[cid] = {
            "col": col,
            "row": row,
            "colSpan": cspan,
            "rowSpan": rspan,
            "minHeight": min_h,
            "visible": vis,
        }
    return out


def load_widgets_config() -> dict[str, Any]:
    cfg: dict[str, Any] = {
        "showDesktopWidgets": False,
        "desktopWidgetsMonitor": "secondary",
        "desktopWidgetsPosition": "right",
        "desktopWidgetsLayout": "bento",
        "alertsEnabled": True,
        "bentoFullWidth": True,
        "bentoCols": BENTO_COLS,
        "bentoMaxWidth": 1152,
        "bentoGap": 8,
        "widgetOpacity": WIDGET_OPACITY_DEFAULT,
        "desktopWidgetsMarginX": WIDGET_MARGIN_X_DEFAULT,
        "desktopWidgetsMarginY": WIDGET_MARGIN_Y_DEFAULT,
    }
    raw: dict[str, Any] = {}
    try:
        with open(WIDGETS_CFG_PATH, "r", encoding="utf-8") as f:
            loaded = json.load(f)
        if isinstance(loaded, dict):
            raw = loaded
            for k in cfg:
                if k in loaded:
                    cfg[k] = loaded[k]
    except Exception:
        pass
    if "bentoFullWidth" in raw:
        cfg["bentoFullWidth"] = bool(raw["bentoFullWidth"])
    elif "bentoCards" in raw or "bentoMaxWidth" in raw:
        cfg["bentoFullWidth"] = False
    else:
        cfg["bentoFullWidth"] = True
    try:
        src_cols = int(raw.get("bentoCols") or (24 if isinstance(raw.get("bentoCards"), dict) else BENTO_COLS))
    except (TypeError, ValueError):
        src_cols = 24 if isinstance(raw.get("bentoCards"), dict) else BENTO_COLS
    cfg["bentoCols"] = BENTO_COLS
    try:
        cfg["bentoMaxWidth"] = max(BENTO_MAX_WIDTH_MIN, min(BENTO_MAX_WIDTH_MAX, int(cfg.get("bentoMaxWidth") or 1152)))
    except (TypeError, ValueError):
        cfg["bentoMaxWidth"] = 1152
    try:
        cfg["bentoGap"] = max(4, min(24, int(cfg.get("bentoGap") or 8)))
    except (TypeError, ValueError):
        cfg["bentoGap"] = 8
    for key, default in (
        ("desktopWidgetsMarginX", WIDGET_MARGIN_X_DEFAULT),
        ("desktopWidgetsMarginY", WIDGET_MARGIN_Y_DEFAULT),
    ):
        try:
            val = max(0, min(10000, int(cfg.get(key, default))))
        except (TypeError, ValueError):
            val = default
        if key == "desktopWidgetsMarginY":
            val = max(widget_margin_y_min(), val)
        cfg[key] = val
    cfg["widgetOpacity"] = clamp_widget_opacity(cfg.get("widgetOpacity"))

    align_left = str(cfg.get("desktopWidgetsPosition") or "right").strip().lower() == "left"
    cfg["hasCustomBentoCards"] = isinstance(raw.get("bentoCards"), dict)
    cfg["bentoCards"] = sanitize_bento_cards(raw.get("bentoCards"), align_left=align_left, source_cols=src_cols)
    return cfg


def save_widgets_config(updates: dict[str, Any]) -> dict[str, Any]:
    data: dict[str, Any] = {}
    try:
        with open(WIDGETS_CFG_PATH, "r", encoding="utf-8") as f:
            loaded = json.load(f)
        if isinstance(loaded, dict):
            data.update(loaded)
    except Exception:
        pass

    align_left = str(updates.get("desktopWidgetsPosition") or data.get("desktopWidgetsPosition") or "right").strip().lower() == "left"
    for k in ("showDesktopWidgets", "desktopWidgetsMonitor", "desktopWidgetsPosition", "desktopWidgetsLayout", "alertsEnabled"):
        if k in updates:
            data[k] = updates[k]
    if "bentoFullWidth" in updates:
        data["bentoFullWidth"] = bool(updates["bentoFullWidth"])
    data["bentoCols"] = BENTO_COLS
    if "bentoMaxWidth" in updates:
        data["bentoMaxWidth"] = max(BENTO_MAX_WIDTH_MIN, min(BENTO_MAX_WIDTH_MAX, int(updates["bentoMaxWidth"])))
    if "bentoGap" in updates:
        data["bentoGap"] = max(4, min(24, int(updates["bentoGap"])))
    for key, default in (
        ("desktopWidgetsMarginX", WIDGET_MARGIN_X_DEFAULT),
        ("desktopWidgetsMarginY", WIDGET_MARGIN_Y_DEFAULT),
    ):
        if key in updates:
            val = max(0, min(10000, int(updates[key])))
        else:
            try:
                val = max(0, min(10000, int(data.get(key, default))))
            except (TypeError, ValueError):
                val = default
        if key == "desktopWidgetsMarginY":
            val = max(widget_margin_y_min(), val)
        data[key] = val
    if "widgetOpacity" in updates:
        data["widgetOpacity"] = clamp_widget_opacity(updates["widgetOpacity"])
    if "bentoCards" in updates:
        data["bentoCards"] = sanitize_bento_cards(updates["bentoCards"], align_left=align_left)

    os.makedirs(os.path.dirname(WIDGETS_CFG_PATH), exist_ok=True)
    tmp = f"{WIDGETS_CFG_PATH}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp, WIDGETS_CFG_PATH)
    return load_widgets_config()


def signal_running_daemon_or_start(start_if_missing: bool = False) -> tuple[bool, str]:
    pid = 0
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            pid = int((f.read() or "").strip() or 0)
    except Exception:
        pid = 0
    if pid > 0:
        try:
            os.kill(pid, signal.SIGUSR1)
            return True, f"Aplicado en vivo (PID {pid})"
        except ProcessLookupError:
            pass
        except PermissionError:
            return False, "Sin permiso para señalar al daemon"
    if start_if_missing:
        try:
            subprocess.Popen(
                [sys.executable, os.path.realpath(__file__)],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return True, "Guardado y daemon iniciado"
        except OSError as exc:
            return False, f"Guardado (error al iniciar daemon: {exc})"
    return False, "Guardado en widgets.json (daemon inactivo)"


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


def fmt_rss_short(mib: float) -> str:
    v = float(mib or 0.0)
    if v >= 1024.0:
        return f"{v / 1024.0:.1f}G"
    return f"{round(v)}M"


def fmt_uptime(sec: int) -> str:
    s = max(0, int(sec or 0))
    days, rem = divmod(s, 86400)
    hrs, rem = divmod(rem, 3600)
    mins = rem // 60
    if days > 0:
        return f"UP {days}d {hrs:02d}h"
    return f"UP {hrs:02d}:{mins:02d}"


def set_label_state(lbl: Gtk.Label, state_cls: str | None) -> None:
    for cls in ("text-ok", "text-primary", "text-amber", "text-crimson"):
        lbl.remove_css_class(cls)
    if state_cls:
        lbl.add_css_class(state_cls)


def set_pill_tone(lbl: Gtk.Label, tone: str | None) -> None:
    for cls in ("pill-amber", "pill-emerald", "pill-crimson"):
        lbl.remove_css_class(cls)
    if tone:
        lbl.add_css_class(tone)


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
# Primitivas vectoriales Cairo FUI
# ------------------------------------------------------------------------------


def _trace_chamfer_path(
    cr: cairo.Context,
    w: float,
    h: float,
    inset: float = 0.5,
    chamfer_tr: float = 11.0,
    chamfer_bl: float = 11.0,
) -> None:
    """Traza polígono HUD con chaflán de 45° en superior-derecha e inferior-izquierda."""
    x0 = inset
    y0 = inset
    x1 = w - inset
    y1 = h - inset
    ctr = min(chamfer_tr, max(0.0, (x1 - x0) * 0.25), max(0.0, (y1 - y0) * 0.35))
    cbl = min(chamfer_bl, max(0.0, (x1 - x0) * 0.25), max(0.0, (y1 - y0) * 0.35))

    cr.new_path()
    cr.move_to(x0, y0)
    cr.line_to(x1 - ctr, y0)
    cr.line_to(x1, y0 + ctr)
    cr.line_to(x1, y1)
    cr.line_to(x0 + cbl, y1)
    cr.line_to(x0, y1 - cbl)
    cr.close_path()


def _trace_rounded_rect_path(
    cr: cairo.Context,
    x: float,
    y: float,
    w: float,
    h: float,
    radius: float,
) -> None:
    """Traza un rectángulo con esquinas redondeadas (Material 3 / Notch)."""
    r = max(0.0, min(radius, w * 0.5, h * 0.5))
    cr.new_path()
    cr.arc(x + w - r, y + r, r, -math.pi * 0.5, 0.0)
    cr.arc(x + w - r, y + h - r, r, 0.0, math.pi * 0.5)
    cr.arc(x + r, y + h - r, r, math.pi * 0.5, math.pi)
    cr.arc(x + r, y + r, r, math.pi, math.pi * 1.5)
    cr.close_path()


class BentoCrosshairBackdrop(Gtk.DrawingArea):
    """Cruces de registro (+) FUI alineadas a las tarjetas visibles del bento."""

    def __init__(self, gap: int = 8) -> None:
        super().__init__()
        self.gap = float(gap)
        self.grid: Gtk.Widget | None = None
        self.cards: list[Gtk.Widget] = []
        self.set_can_target(False)
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_draw_func(self._draw)

    def bind_layout(self, grid: Gtk.Widget, cards: list[Gtk.Widget]) -> None:
        self.grid = grid
        self.cards = list(cards)
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if PALETTE.get("family", "hud") != "hud":
            return
        if w < 120 or h < 80 or self.grid is None:
            return
        hg = self.gap * 0.5
        raw_pts: list[tuple[float, float]] = []

        for card in self.cards:
            if not card.get_visible():
                continue
            ok, rect = card.compute_bounds(self.grid)
            if not ok or rect.size.width <= 4 or rect.size.height <= 4:
                continue
            x0 = max(0.5, min(float(w) - 0.5, round(float(rect.origin.x) - hg) + 0.5))
            x1 = max(0.5, min(float(w) - 0.5, round(float(rect.origin.x + rect.size.width) + hg) + 0.5))
            y0 = max(0.5, min(float(h) - 0.5, round(float(rect.origin.y) - hg) + 0.5))
            y1 = max(0.5, min(float(h) - 0.5, round(float(rect.origin.y + rect.size.height) + hg) + 0.5))
            raw_pts.extend([(x0, y0), (x1, y0), (x0, y1), (x1, y1)])

        if not raw_pts:
            return

        pts: list[tuple[float, float]] = []
        for px, py in raw_pts:
            if not any(abs(px - qx) < 6.0 and abs(py - qy) < 6.0 for qx, qy in pts):
                pts.append((px, py))

        cr.set_source_rgba(*rgba(C_CYAN, 0.36))
        cr.set_line_width(1.2)
        arm = 5.5
        for px, py in pts:
            cr.move_to(px - arm, py)
            cr.line_to(px + arm, py)
            cr.move_to(px, py - arm)
            cr.line_to(px, py + arm)
        cr.stroke()


class HudChamferBackdrop(Gtk.DrawingArea):
    """Cristal HUD translúcido en chaflán con franja de cabecera y micro-retícula."""

    def __init__(
        self,
        accent: tuple[float, float, float] | None = None,
        header_widget: Gtk.Widget | None = None,
        opacity: float = WIDGET_OPACITY_DEFAULT,
    ) -> None:
        super().__init__()
        self.accent = accent if accent is not None else C_CYAN
        self.header_widget = header_widget
        self.opacity = clamp_widget_opacity(opacity)
        self.set_can_target(False)
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_draw_func(self._draw)

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 24 or h < 24:
            return

        family = PALETTE.get("family", "hud")
        hh = float(self.header_widget.get_height() if self.header_widget is not None else 0)
        if hh <= 0.0:
            hh = 28.0

        if family == "notch":
            cr.save()
            _trace_rounded_rect_path(cr, 0.5, 0.5, float(w) - 1.0, float(h) - 1.0, 16.0)
            cr.clip()

            cr.set_source_rgba(*PALETTE["card_rgb"], self.opacity)
            cr.paint()

            cr.set_source_rgba(*rgba(self.accent, 0.06 if PALETTE["is_light"] else 0.05))
            cr.rectangle(0.0, 0.0, float(w), hh)
            cr.fill()

            cr.set_source_rgba(*rgba(C_OUTLINE, 0.40))
            cr.set_line_width(1.0)
            hy = round(hh) - 0.5
            cr.move_to(0.0, hy)
            cr.line_to(float(w), hy)
            cr.stroke()

            cr.restore()
            return

        if family == "retro":
            s = 3.0
            cw = float(w) - s
            ch = float(h) - s
            if cw < 16.0 or ch < 16.0:
                return

            shadow_rgb = PALETTE.get("shadow_rgb") or PALETTE["outline"]
            cr.set_source_rgba(*shadow_rgb, 1.0)
            cr.rectangle(cw, s, s, ch)
            cr.rectangle(s, ch, cw - s, s)
            cr.fill()

            cr.save()
            cr.rectangle(0.0, 0.0, cw, ch)
            cr.clip()

            cr.set_source_rgba(*PALETTE["card_rgb"], self.opacity)
            cr.paint()

            hdr_bg = PALETTE.get("header_bg_rgb") or self.accent
            cr.set_source_rgba(*hdr_bg, 1.0)
            cr.rectangle(0.0, 0.0, cw, hh)
            cr.fill()

            cr.set_source_rgba(*PALETTE["outline"], 1.0)
            cr.set_line_width(1.0)
            hy = round(hh) - 0.5
            cr.move_to(0.0, hy)
            cr.line_to(cw, hy)
            cr.stroke()

            cr.restore()
            return

        cr.save()
        _trace_chamfer_path(cr, float(w), float(h), inset=0.5)
        cr.clip()

        cr.set_source_rgba(*PALETTE["card_rgb"], self.opacity)
        cr.paint()

        cr.set_source_rgba(*rgba(self.accent, 0.065))
        cr.rectangle(0.0, 0.0, float(w), hh)
        cr.fill()

        cr.set_source_rgba(*rgba(self.accent, 0.22))
        cr.set_line_width(1.0)
        hy = round(hh) - 0.5
        cr.move_to(0.0, hy)
        cr.line_to(float(w), hy)
        cr.stroke()

        glass_grad = cairo.LinearGradient(0.0, 0.0, float(w), float(h))
        if PALETTE["is_light"]:
            glass_grad.add_color_stop_rgba(0.0, *rgba(self.accent, 0.055))
            glass_grad.add_color_stop_rgba(0.45, *rgba(self.accent, 0.015))
            glass_grad.add_color_stop_rgba(1.0, 0.0, 118 / 255.0, 138 / 255.0, 0.04)
        else:
            glass_grad.add_color_stop_rgba(0.0, *rgba(self.accent, 0.045))
            glass_grad.add_color_stop_rgba(0.45, *rgba(self.accent, 0.01))
            glass_grad.add_color_stop_rgba(1.0, 0.0, 0.0, 0.0, 0.06)
        cr.set_source(glass_grad)
        cr.paint()

        step = 18.0
        cr.set_source_rgba(*rgba(self.accent, 0.030))
        cr.set_line_width(1.0)
        x = step + 0.5
        while x < w:
            cr.move_to(x, 0.0)
            cr.line_to(x, float(h))
            x += step
        y = step + 0.5
        while y < h:
            cr.move_to(0.0, y)
            cr.line_to(float(w), y)
            y += step
        cr.stroke()

        cr.set_source_rgba(*rgba(self.accent, 0.08))
        cx = round(w * 0.5) + 0.5
        cy = round(h * 0.5) + 0.5
        cr.move_to(cx - 4.0, cy)
        cr.line_to(cx + 4.0, cy)
        cr.move_to(cx, cy - 4.0)
        cr.line_to(cx, cy + 4.0)
        cr.stroke()

        cr.restore()


class HudBracketOverlay(Gtk.DrawingArea):
    """Marco HUD con borde en chaflán 45° y corchetes técnicos en esquinas."""

    def __init__(self, accent: tuple[float, float, float] | None = None) -> None:
        super().__init__()
        self.accent = accent if accent is not None else C_CYAN
        self.set_can_target(False)
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_draw_func(self._draw)

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 24 or h < 24:
            return
        family = PALETTE.get("family", "hud")
        if family == "notch":
            _trace_rounded_rect_path(cr, 0.5, 0.5, float(w) - 1.0, float(h) - 1.0, 16.0)
            if PALETTE["is_light"]:
                cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
            else:
                cr.set_source_rgba(*rgba(self.accent, 0.30))
            cr.set_line_width(1.0)
            cr.stroke()
            return
        if family == "retro":
            if w < 20 or h < 20:
                return
            cr.rectangle(0.5, 0.5, float(w) - 4.0, float(h) - 4.0)
            cr.set_source_rgba(*PALETTE["outline"], 1.0)
            cr.set_line_width(1.0)
            cr.stroke()
            return
        b = 0.5
        ctr = 11.0
        cbl = 11.0

        _trace_chamfer_path(cr, float(w), float(h), inset=b, chamfer_tr=ctr, chamfer_bl=cbl)
        cr.set_source_rgba(*rgba(self.accent, 0.28))
        cr.set_line_width(1.0)
        cr.stroke()

        s = 7.0
        cr.set_source_rgba(*rgba(self.accent, 0.70))
        cr.set_line_width(1.4)
        cr.set_line_cap(cairo.LINE_CAP_SQUARE)

        cr.move_to(b, s)
        cr.line_to(b, b)
        cr.line_to(s + 9.0, b)

        cr.move_to(w - b - ctr - 5.0, b)
        cr.line_to(w - b - ctr, b)
        cr.line_to(w - b, b + ctr)
        cr.line_to(w - b, b + ctr + 5.0)

        cr.move_to(b, h - b - cbl - 5.0)
        cr.line_to(b, h - b - cbl)
        cr.line_to(b + cbl, h - b)
        cr.line_to(b + cbl + 5.0, h - b)

        cr.move_to(w - s - 5.0, h - b)
        cr.line_to(w - b, h - b)
        cr.line_to(w - b, h - s)
        cr.stroke()


def make_fui_header(
    title_text: str,
    title_cls: str = "hdr-primary",
    accent_cls: str = "",
    subtitle_lbl: Gtk.Label | None = None,
    pill_lbl: Gtk.Label | None = None,
) -> tuple[Gtk.Box, Gtk.Label]:
    """Cabecera FUI de módulo con franja tintada y píldora de estado a la derecha."""
    hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    hdr.add_css_class("hud-card-hdr")
    if accent_cls:
        hdr.add_css_class(accent_cls)

    title_lbl = Gtk.Label(label=title_text, xalign=0.0)
    title_lbl.add_css_class("hud-hdr")
    title_lbl.add_css_class(title_cls)
    hdr.append(title_lbl)

    if subtitle_lbl is not None:
        subtitle_lbl.add_css_class("hud-subtle")
        subtitle_lbl.set_hexpand(True)
        subtitle_lbl.set_xalign(0.0)
        subtitle_lbl.set_ellipsize(3)
        hdr.append(subtitle_lbl)
    else:
        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        hdr.append(spacer)

    if pill_lbl is not None:
        pill_lbl.add_css_class("hud-tag-pill")
        pill_lbl.set_xalign(1.0)
        pill_lbl.set_valign(Gtk.Align.CENTER)
        hdr.append(pill_lbl)

    return hdr, title_lbl


def wrap_hud_card(
    header: Gtk.Widget,
    body: Gtk.Widget,
    accent: tuple[float, float, float] | None = None,
    opacity: float = WIDGET_OPACITY_DEFAULT,
) -> Gtk.Overlay:
    resolved_accent = accent if accent is not None else C_CYAN
    body_wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    body_wrap.add_css_class("hud-card-body")
    body_wrap.set_vexpand(True)
    body_wrap.append(body)

    card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
    card.add_css_class("hud-card")
    card.set_hexpand(True)
    card.set_vexpand(True)
    card.append(header)
    card.append(body_wrap)

    overlay = Gtk.Overlay()
    overlay.set_hexpand(True)
    overlay.set_vexpand(True)
    overlay.set_child(HudChamferBackdrop(resolved_accent, header_widget=header, opacity=opacity))
    overlay.add_overlay(card)
    overlay.set_measure_overlay(card, True)
    overlay.add_overlay(HudBracketOverlay(resolved_accent))
    return overlay


class RulerBarBox(Gtk.Box):
    """Barra horizontal graduada FUI con marcas de regla y aguja de posición."""

    def __init__(
        self,
        label: str,
        color: tuple[float, float, float] | None = None,
        warn_threshold: float = 0.80,
        crit_threshold: float = 0.92,
    ) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.base_color = color if color is not None else C_CYAN
        self.warn_threshold = warn_threshold
        self.crit_threshold = crit_threshold
        self.ratio = 0.0
        self.set_hexpand(True)

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.lbl_name = Gtk.Label(label=label, xalign=0.0)
        self.lbl_name.add_css_class("hud-ruler-lbl")
        self.lbl_name.set_hexpand(True)
        self.lbl_val = Gtk.Label(label="0%", xalign=1.0)
        self.lbl_val.add_css_class("hud-ruler-val")
        top.append(self.lbl_name)
        top.append(self.lbl_val)

        self.da = Gtk.DrawingArea()
        self.da.set_hexpand(True)
        self.da.set_size_request(-1, 11)
        self.da.set_draw_func(self._draw)

        self.append(top)
        self.append(self.da)

    def update_value(self, ratio: float, text: str) -> None:
        self.ratio = max(0.0, min(1.0, ratio))
        self.lbl_val.set_text(text)
        if self.ratio >= self.crit_threshold:
            set_label_state(self.lbl_val, "text-crimson")
        elif self.ratio >= self.warn_threshold:
            set_label_state(self.lbl_val, "text-amber")
        else:
            set_label_state(self.lbl_val, None)
        self.da.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 10 or h < 6:
            return
        bar_y = 2.0
        bar_h = 3.5

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.45))
        cr.rectangle(0.0, bar_y, float(w), bar_h)
        cr.fill()

        col = (
            C_CRIMSON
            if self.ratio >= self.crit_threshold
            else (C_AMBER if self.ratio >= self.warn_threshold else self.base_color)
        )

        fill_w = max(2.0, round((w - 2.0) * self.ratio)) if self.ratio > 0.005 else 0.0
        if fill_w > 0.0:
            cr.set_source_rgba(*rgba(col, 0.92))
            cr.rectangle(0.0, bar_y, fill_w, bar_h)
            cr.fill()

        cr.set_line_width(1.0)
        for i in range(11):
            tx = min(float(w) - 0.5, max(0.5, round((w - 1.0) * (i / 10.0)) + 0.5))
            major = (i % 5 == 0)
            tick_top = bar_y + bar_h + 1.0
            tick_len = 4.0 if major else 2.5
            cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.55 if major else 0.28))
            cr.move_to(tx, tick_top)
            cr.line_to(tx, min(float(h), tick_top + tick_len))
            cr.stroke()

        if fill_w > 0.0:
            nx = min(float(w) - 1.0, max(1.0, round(fill_w) + 0.5))
            cr.set_source_rgba(*rgba(col, 1.0))
            cr.set_line_width(2.0)
            cr.move_to(nx, 0.0)
            cr.line_to(nx, bar_y + bar_h + 2.5)
            cr.stroke()


class CoreMatrixArea(Gtk.DrawingArea):
    """Matriz FUI de actividad por hilo lógico CPU (adaptativa a N núcleos)."""

    def __init__(self, height: int = 52) -> None:
        super().__init__()
        self.cores: list[int] = []
        self.set_hexpand(True)
        self.set_vexpand(False)
        self.set_size_request(-1, height)
        self.set_draw_func(self._draw)

    def update_values(self, cores: list[int]) -> None:
        self.cores = [max(0, min(100, int(v))) for v in cores]
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 16 or h < 14:
            return
        n = len(self.cores) if self.cores else 8
        pad_top = 3.0
        pad_bot = 5.0
        usable_h = max(8.0, h - pad_top - pad_bot)

        # Guías 50% y base
        mid_y = round(pad_top + usable_h * 0.5) + 0.5
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.32))
        cr.set_line_width(1.0)
        cr.move_to(0.0, mid_y)
        cr.line_to(float(w), mid_y)
        cr.stroke()

        base_y = round(h - pad_bot) + 0.5
        cr.set_source_rgba(*rgba(C_CYAN, 0.30))
        cr.move_to(0.0, base_y)
        cr.line_to(float(w), base_y)
        cr.stroke()

        step_x = float(w) / n
        bar_w = max(2.0, min(22.0, math.floor(step_x * 0.68)))

        for i in range(n):
            bx = round(i * step_x + (step_x - bar_w) * 0.5)
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.18))
            cr.rectangle(bx, pad_top, bar_w, usable_h)
            cr.fill()

            val = self.cores[i] if i < len(self.cores) else 0
            ratio = val / 100.0
            col = C_CRIMSON if val >= 85 else (C_AMBER if val >= 60 else C_CYAN)
            bh = max(2.0, round(usable_h * ratio)) if val > 0 else 1.5
            by = (h - pad_bot) - bh
            cr.set_source_rgba(*rgba(col, 0.86 if val > 0 else 0.30))
            cr.rectangle(bx, by, bar_w, bh)
            cr.fill()

            if val >= 2:
                cr.set_source_rgba(*rgba(C_FG, 0.90))
                cr.rectangle(bx, by, bar_w, 1.5)
                cr.fill()

            # Ticks cada 4 hilos en la línea base
            if i % 4 == 0:
                tx = round(bx + bar_w * 0.5) + 0.5
                cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.45))
                cr.set_line_width(1.0)
                cr.move_to(tx, base_y + 1.0)
                cr.line_to(tx, float(h))
                cr.stroke()


class BarHistogramArea(Gtk.DrawingArea):
    """Histograma FUI de barras verticales (canal primario arriba, secundario tenue)."""

    def __init__(
        self,
        primary_color: tuple[float, float, float] | None = None,
        secondary_color: tuple[float, float, float] | None = None,
        min_scale: float = 64.0,
        height: int = 50,
    ) -> None:
        super().__init__()
        self.primary_color = primary_color if primary_color is not None else C_CYAN
        self.secondary_color = secondary_color if secondary_color is not None else C_AMBER
        self.min_scale = min_scale
        self.primary_values: list[float] = []
        self.secondary_values: list[float] = []
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_size_request(-1, height)
        self.set_draw_func(self._draw)

    def update_values(self, primary: list[float], secondary: list[float]) -> None:
        self.primary_values = list(primary)
        self.secondary_values = list(secondary)
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 12 or h <= 14:
            return
        slots = 30
        pad_top = 4.0
        pad_bot = 4.0
        usable_h = max(8.0, h - pad_top - pad_bot)

        peak = self.min_scale
        for v in self.primary_values:
            peak = max(peak, float(v or 0.0))
        for v in self.secondary_values:
            peak = max(peak, float(v or 0.0))

        cr.set_line_width(1.0)
        for g in range(1, 4):
            gy = round(pad_top + usable_h * (g / 4.0)) + 0.5
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.30))
            cr.move_to(0.0, gy)
            cr.line_to(float(w), gy)
            cr.stroke()
        base_y = round(h - pad_bot) + 0.5
        cr.set_source_rgba(*rgba(self.primary_color, 0.35))
        cr.move_to(0.0, base_y)
        cr.line_to(float(w), base_y)
        cr.stroke()

        step_x = float(w) / slots
        bar_w = max(3.0, math.floor(step_x * 0.56))

        off_p = max(0, slots - len(self.primary_values))
        off_s = max(0, slots - len(self.secondary_values))

        for i in range(slots):
            bx = round(i * step_x + (step_x - bar_w) * 0.5)
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.16))
            cr.rectangle(bx, pad_top, bar_w, usable_h)
            cr.fill()

            vp = max(0.0, float(self.primary_values[i - off_p] or 0.0)) if i >= off_p else 0.0
            vs = max(0.0, float(self.secondary_values[i - off_s] or 0.0)) if i >= off_s else 0.0

            rp = min(1.0, vp / peak)
            rs = min(1.0, vs / peak)

            if rp > 0.004:
                bh = max(3.0, round(usable_h * rp))
                by = (h - pad_bot) - bh
                cr.set_source_rgba(*rgba(self.primary_color, 0.85))
                cr.rectangle(bx, by, bar_w, bh)
                cr.fill()
                cr.set_source_rgba(*rgba(C_FG, 0.92))
                cr.rectangle(bx, by, bar_w, 1.5)
                cr.fill()

            if rs > 0.004:
                sh = max(2.0, round(usable_h * rs))
                sy = (h - pad_bot) - sh
                sub_w = max(2.0, bar_w * 0.45)
                cr.set_source_rgba(*rgba(self.secondary_color, 0.85))
                cr.rectangle(bx + (bar_w - sub_w), sy, sub_w, sh)
                cr.fill()


class ArcGaugeBox(Gtk.Overlay):
    """Medidor radial abierto 240° con 13 ticks radiales + hairline interior."""

    def __init__(
        self,
        label: str,
        base_color: tuple[float, float, float] | None = None,
        secondary_color: tuple[float, float, float, float] | None = None,
        warn_threshold: float = 0.80,
        crit_threshold: float = 0.92,
        size: int = 92,
    ) -> None:
        super().__init__()
        self.base_color = base_color if base_color is not None else C_CYAN
        self.secondary_color = secondary_color if secondary_color is not None else rgba(C_CYAN, 0.32)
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
        # Geometría proporcional al tamaño pedido: un gauge más grande conserva
        # el grosor visual relativo (trazo, ticks y radios escalan con el radio).
        gauge_k = max(0.90, min(1.30, min(w, h) / 100.0))
        outer_r = max(18.0, min(w, h) / 2.0 - 7.5 * gauge_k)
        start_deg = 150.0
        sweep_max = 240.0
        stroke_w = 5.0 * gauge_k
        active_col = self._active_color()

        def deg2rad(d: float) -> float:
            return d * math.pi / 180.0

        cr.set_line_width(stroke_w)
        cr.set_line_cap(cairo.LINE_CAP_BUTT)
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
        cr.arc(cx, cy, outer_r, deg2rad(start_deg), deg2rad(start_deg + sweep_max))
        cr.stroke()

        cr.set_line_width(1.0)
        cr.set_source_rgba(*rgba(active_col, 0.25))
        cr.arc(cx, cy, max(10.0, outer_r - 8.0 * gauge_k), deg2rad(start_deg), deg2rad(start_deg + sweep_max))
        cr.stroke()

        if self.secondary_ratio > 0.005:
            a1 = start_deg + sweep_max * self.primary_ratio
            a2 = a1 + sweep_max * self.secondary_ratio
            cr.set_line_width(stroke_w)
            cr.set_source_rgba(*self.secondary_color)
            cr.arc(cx, cy, outer_r, deg2rad(a1), deg2rad(a2))
            cr.stroke()

        if self.primary_ratio > 0.004:
            sweep = max(3.0, sweep_max * self.primary_ratio)
            cr.set_line_width(stroke_w)
            cr.set_source_rgba(*rgba(active_col, 1.0))
            cr.arc(cx, cy, outer_r, deg2rad(start_deg), deg2rad(start_deg + sweep))
            cr.stroke()

        r_tick = outer_r + 4.5 * gauge_k
        for idx in range(13):
            deg = start_deg + (sweep_max / 12.0) * idx
            rad = deg2rad(deg)
            lit = (idx / 12.0) <= self.primary_ratio + 0.01
            lit_sec = (not lit) and (self.secondary_ratio > 0.005) and (
                (idx / 12.0) <= (self.primary_ratio + self.secondary_ratio + 0.01)
            )
            tick_len = (4.0 if (idx % 3 == 0) else 2.0) * gauge_k
            r_in = r_tick - tick_len / 2.0
            r_out = r_tick + tick_len / 2.0
            if lit:
                cr.set_source_rgba(*rgba(active_col, 0.90))
            elif lit_sec:
                cr.set_source_rgba(self.secondary_color[0], self.secondary_color[1], self.secondary_color[2], 0.80)
            else:
                cr.set_source_rgba(*rgba(C_OUTLINE, 0.65))
            cr.set_line_width(1.4 * gauge_k)
            cr.move_to(cx + math.cos(rad) * r_in, cy + math.sin(rad) * r_in)
            cr.line_to(cx + math.cos(rad) * r_out, cy + math.sin(rad) * r_out)
            cr.stroke()


class WaveGraphArea(Gtk.DrawingArea):
    """Osciloscopio de área ~60s (30 muestras)."""

    def __init__(
        self,
        line_color: tuple[float, float, float] | None = None,
        warn_threshold: float = 75.0,
        crit_threshold: float = 90.0,
        height: int = 48,
    ) -> None:
        super().__init__()
        self.line_color = line_color if line_color is not None else C_CYAN
        self.warn_threshold = warn_threshold
        self.crit_threshold = crit_threshold
        self.values: list[float] = []
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_size_request(-1, height)
        self.set_draw_func(self._draw)

    def update_values(self, vals: list[float]) -> None:
        self.values = list(vals)
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w <= 4 or h <= 4:
            return
        pad_top = 4.0
        pad_bot = 3.0
        usable_h = max(1.0, h - pad_top - pad_bot)

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.50))
        cr.set_line_width(1.0)
        for g in range(1, 4):
            gy = round(pad_top + usable_h * (g / 4.0)) + 0.5
            cr.move_to(0, gy)
            cr.line_to(w, gy)
            cr.stroke()

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.25))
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

        cr.set_source_rgba(*rgba(col, 1.0))
        cr.set_line_width(1.5)
        cr.set_line_join(cairo.LINE_JOIN_ROUND)
        cr.move_to(pts[0][0], pts[0][1])
        for x, y, _ in pts[1:]:
            cr.line_to(x, y)
        cr.stroke()

        lx, ly, _ = pts[-1]
        cr.set_source_rgba(*rgba(col, 0.28))
        cr.set_line_width(1.0)
        cr.move_to(0, round(ly) + 0.5)
        cr.line_to(max(0.0, lx - 4.0), round(ly) + 0.5)
        cr.stroke()

        cr.set_source_rgba(*rgba(col, 0.28))
        cr.arc(lx, ly, 4.0, 0, math.pi * 2)
        cr.fill()

        cr.set_source_rgba(*rgba(col, 1.0))
        cr.arc(lx, ly, 2.0, 0, math.pi * 2)
        cr.fill()


class MirrorSparklineArea(Gtk.DrawingArea):
    """Doble sparkline espejo (RX/TX o Lectura/Escritura)."""

    def __init__(
        self,
        top_color: tuple[float, float, float] | None = None,
        bottom_color: tuple[float, float, float] | None = None,
        min_scale: float = 10.0,
        height: int = 44,
    ) -> None:
        super().__init__()
        self.top_color = top_color if top_color is not None else C_CYAN
        self.bottom_color = bottom_color if bottom_color is not None else C_AMBER
        self.min_scale = min_scale
        self.top_values: list[float] = []
        self.bottom_values: list[float] = []
        self.set_hexpand(True)
        self.set_vexpand(True)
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
        half_h = max(4.0, (h / 2.0) - 2.5)

        peak = self.min_scale
        for v in self.top_values:
            peak = max(peak, float(v or 0.0))
        for v in self.bottom_values:
            peak = max(peak, float(v or 0.0))

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.55))
        cr.set_line_width(1.0)
        cr.move_to(0, mid_y)
        cr.line_to(w, mid_y)
        cr.stroke()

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

    def __init__(self, height: int = 68) -> None:
        super().__init__()
        self.cpu_psi = 0.0
        self.mem_psi = 0.0
        self.io_psi = 0.0
        self.set_size_request(112, height)
        self.set_valign(Gtk.Align.CENTER)
        self.set_draw_func(self._draw)

    def update_values(self, c: float, m: float, i: float) -> None:
        self.cpu_psi = c
        self.mem_psi = m
        self.io_psi = i
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        # Barras ensanchadas: reparten el ancho disponible del área (3 columnas
        # + 4 márgenes) manteniendo el mismo alto y la tipografía C/M/I.
        bar_w = max(8.0, min(24.0, w * 0.16))
        gap = max(6.0, (w - 3.0 * bar_w) / 4.0)
        bar_h = max(14.0, h - 13)
        items = [("C", self.cpu_psi), ("M", self.mem_psi), ("I", self.io_psi)]

        cr.select_font_face("JetBrains Mono", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(8.5)

        for idx, (key, val) in enumerate(items):
            x = gap + idx * (bar_w + gap)
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.32))
            cr.rectangle(x, 0, bar_w, bar_h)
            cr.fill()

            ratio = 0.14 if val <= 0.05 else max(0.16, min(1.0, math.sqrt(val / 40.0)))
            fill_h = max(2.0, round(bar_h * ratio))
            if val >= 20.0:
                col = rgba(C_CRIMSON, 1.0)
            elif val >= 5.0:
                col = rgba(C_AMBER, 1.0)
            elif val >= 1.0:
                col = rgba(C_CYAN, 0.78)
            else:
                col = rgba(C_OUTLINE, 0.65)
            cr.set_source_rgba(*col)
            cr.rectangle(x, bar_h - fill_h, bar_w, fill_h)
            cr.fill()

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
    """Número tabular grande + micro-barra termómetro con ticks."""

    def __init__(self, label: str, warm: float = 65.0, hot: float = 82.0, max_range: float = 95.0) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        self.warm = warm
        self.hot = hot
        self.min_range = 25.0
        self.max_range = max_range
        self.value = -1.0
        self.alert_flag = False
        self.set_hexpand(True)
        self.set_valign(Gtk.Align.CENTER)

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
        self.bar_da.set_size_request(-1, 7)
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
        cr.rectangle(0, 0, w, 3.5)
        cr.fill()

        if self.value >= 0:
            ratio = max(0.06, min(1.0, (self.value - self.min_range) / max(1.0, self.max_range - self.min_range)))
            if self.value > self.hot or self.alert_flag:
                col = C_CRIMSON
            elif self.value >= self.warm:
                col = C_AMBER
            else:
                col = C_EMERALD
            cr.set_source_rgba(*rgba(col, 1.0))
            cr.rectangle(0, 0, round(w * ratio), 3.5)
            cr.fill()

        cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.38))
        cr.set_line_width(1.0)
        for idx in range(5):
            tx = min(float(w) - 0.5, max(0.5, round((w - 1.0) * (idx / 4.0)) + 0.5))
            cr.move_to(tx, 4.5)
            cr.line_to(tx, float(h))
        cr.stroke()


class StorageBarBox(Gtk.Box):
    """Barra fina horizontal con marcas de umbral 80% y 90%."""

    def __init__(self, label: str = "Raíz /") -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.percent = 0
        self.set_hexpand(True)

        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.lbl_title = Gtk.Label(label=label, xalign=0.0)
        self.lbl_title.add_css_class("hud-ruler-lbl")
        self.lbl_stats = Gtk.Label(label="0G / 0G (0%)", xalign=1.0)
        self.lbl_stats.add_css_class("hud-ruler-val")
        self.lbl_stats.set_hexpand(True)
        hdr.append(self.lbl_title)
        hdr.append(self.lbl_stats)

        self.bar_da = Gtk.DrawingArea()
        self.bar_da.set_hexpand(True)
        self.bar_da.set_size_request(-1, 11)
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
        track_y = 2.0
        track_h = 4.5

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.48))
        cr.rectangle(0, track_y, w, track_h)
        cr.fill()

        col = C_CRIMSON if self.percent >= 90 else (C_AMBER if self.percent >= 80 else C_CYAN)
        cr.set_source_rgba(*rgba(col, 1.0))
        cr.rectangle(0, track_y, max(6.0, round(w * (self.percent / 100.0))), track_h)
        cr.fill()

        cr.set_source_rgba(*rgba(C_AMBER, 0.75))
        cr.rectangle(round(w * 0.80), 0, 1.0, h - 1.5)
        cr.fill()

        cr.set_source_rgba(*rgba(C_CRIMSON, 0.85))
        cr.rectangle(round(w * 0.90), 0, 1.0, h - 1.5)
        cr.fill()


class ProcLoadRow(Gtk.Box):
    """Fila compacta FUI para procesos top (micro-barra CPU + nombre + %CPU + RSS)."""

    def __init__(self) -> None:
        super().__init__(orientation=Gtk.Orientation.HORIZONTAL, spacing=7)
        self.ratio = 0.0
        self.cpu_pct = 0.0

        self.bar_da = Gtk.DrawingArea()
        self.bar_da.set_size_request(34, 8)
        self.bar_da.set_valign(Gtk.Align.CENTER)
        self.bar_da.set_draw_func(self._draw_bar)

        self.lbl_name = Gtk.Label(label="--", xalign=0.0)
        self.lbl_name.add_css_class("hud-proc-name")
        self.lbl_name.set_hexpand(True)
        self.lbl_name.set_ellipsize(3)
        self.lbl_name.set_max_width_chars(16)

        self.lbl_cpu = Gtk.Label(label="0.0%", xalign=1.0)
        self.lbl_cpu.add_css_class("hud-proc-cpu")
        self.lbl_cpu.set_width_chars(6)

        self.lbl_mem = Gtk.Label(label="0M", xalign=1.0)
        self.lbl_mem.add_css_class("hud-proc-mem")
        self.lbl_mem.set_width_chars(5)

        self.append(self.bar_da)
        self.append(self.lbl_name)
        self.append(self.lbl_cpu)
        self.append(self.lbl_mem)

    def update_proc(self, proc: dict[str, Any] | None) -> None:
        if not proc:
            self.set_visible(False)
            return
        self.set_visible(True)
        name = str(proc.get("name") or "--")
        cpu_p = float(proc.get("cpuPct") or 0.0)
        rss_m = float(proc.get("rssMiB") or 0.0)
        self.cpu_pct = cpu_p
        self.ratio = max(0.0, min(1.0, cpu_p / 100.0))

        self.lbl_name.set_text(name)
        self.lbl_cpu.set_text(f"{cpu_p:.1f}%" if cpu_p < 100.0 else f"{round(cpu_p)}%")
        if cpu_p >= 85.0:
            set_label_state(self.lbl_cpu, "text-crimson")
        elif cpu_p >= 35.0:
            set_label_state(self.lbl_cpu, "text-amber")
        elif cpu_p >= 5.0:
            set_label_state(self.lbl_cpu, "text-primary")
        else:
            set_label_state(self.lbl_cpu, None)
        self.lbl_mem.set_text(fmt_rss_short(rss_m))
        self.bar_da.queue_draw()

    def _draw_bar(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 6:
            return
        y = round((h - 4.0) * 0.5)
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.45))
        cr.rectangle(0.0, y, float(w), 4.0)
        cr.fill()
        if self.cpu_pct > 0.05:
            col = C_CRIMSON if self.cpu_pct >= 85.0 else (C_AMBER if self.cpu_pct >= 35.0 else C_CYAN)
            fw = max(2.0, round(w * self.ratio))
            cr.set_source_rgba(*rgba(col, 0.92))
            cr.rectangle(0.0, y, fw, 4.0)
            cr.fill()


# ------------------------------------------------------------------------------
# Panel GTK4 de 7 módulos en Grilla Bento FUI compacta (o tira lateral de 6)
# ------------------------------------------------------------------------------


class TelemetryCardsPanel(Gtk.Overlay):
    def __init__(
        self,
        layout_mode: str = "bento",
        align_left: bool = False,
        cfg: dict[str, Any] | None = None,
        panel_width: int | None = None,
    ) -> None:
        super().__init__()
        self.layout_mode = "strip" if layout_mode == "strip" else "bento"
        self.align_left = align_left
        self.cfg = cfg if cfg is not None else load_widgets_config()
        self.panel_width = int(panel_width or 0)
        self.cards_cfg: dict[str, dict[str, Any]] = sanitize_bento_cards(
            self.cfg.get("bentoCards"), align_left=align_left
        )
        self.bento_gap = int(self.cfg.get("bentoGap") or 8)
        self.widget_opacity = clamp_widget_opacity(self.cfg.get("widgetOpacity"))
        self.set_hexpand(True)
        self.set_vexpand(self.layout_mode == "strip")

        self.crosshair_bg: BentoCrosshairBackdrop | None = None
        self.grid: Gtk.Widget | None = None

        # ------------------------------------------------------------------
        # 1. MÓDULO CPU (SYS // CPU_CORE) + Matriz de Hilos
        # ------------------------------------------------------------------
        self.cpu_model_lbl = Gtk.Label(label="", xalign=0.0)
        self.cpu_pill_lbl = Gtk.Label(label="--", xalign=1.0)
        cpu_hdr, _ = make_fui_header(
            "◈ SYS // CPU_CORE",
            title_cls="hdr-primary",
            subtitle_lbl=self.cpu_model_lbl,
            pill_lbl=self.cpu_pill_lbl,
        )

        self.cpu_pct_lbl = Gtk.Label(label="0%", xalign=0.0)
        self.cpu_pct_lbl.add_css_class("hud-big")
        self.cpu_load_lbl = Gtk.Label(label="carga 0.00", xalign=0.0)
        self.cpu_load_lbl.add_css_class("hud-sub")
        self.cpu_uptime_lbl = Gtk.Label(label="UP 00:00", xalign=1.0)
        self.cpu_uptime_lbl.add_css_class("hud-subtle")
        self.cpu_uptime_lbl.set_hexpand(True)

        self.cpu_ruler_load = RulerBarBox("CORE LOAD", color=C_CYAN, warn_threshold=0.75, crit_threshold=0.90)
        self.cpu_ruler_clk = RulerBarBox("CLOCK RATIO", color=C_EMERALD, warn_threshold=0.95, crit_threshold=1.01)
        self.cpu_cores_lbl = Gtk.Label(label="THREADS --", xalign=0.0)
        self.cpu_cores_lbl.add_css_class("hud-subtle")
        self.cpu_peak_lbl = Gtk.Label(label="PEAK --", xalign=1.0)
        self.cpu_peak_lbl.add_css_class("hud-subtle")
        self.cpu_peak_lbl.set_hexpand(True)
        self.cpu_core_matrix = CoreMatrixArea(height=42)
        self.cpu_wave = WaveGraphArea(
            line_color=C_CYAN,
            warn_threshold=75.0,
            crit_threshold=90.0,
            height=40 if self.layout_mode == "bento" else 56,
        )

        if self.layout_mode == "bento":
            cpu_body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
            cpu_left = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            cpu_left.set_size_request(185, -1)
            cpu_left.set_valign(Gtk.Align.CENTER)

            cpu_top_nums = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            cpu_top_nums.append(self.cpu_pct_lbl)
            cpu_meta_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            cpu_meta_col.set_valign(Gtk.Align.CENTER)
            cpu_meta_col.set_hexpand(True)
            cpu_meta_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            cpu_meta_row.append(self.cpu_load_lbl)
            cpu_meta_row.append(self.cpu_uptime_lbl)
            cpu_meta_col.append(cpu_meta_row)
            cpu_top_nums.append(cpu_meta_col)

            cpu_left.append(cpu_top_nums)
            cpu_left.append(self.cpu_ruler_load)
            cpu_left.append(self.cpu_ruler_clk)

            cpu_vsep = Gtk.Box()
            cpu_vsep.set_size_request(1, -1)
            cpu_vsep.add_css_class("hud-vsep")

            cpu_right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
            cpu_right.set_hexpand(True)
            cores_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            cores_hdr.append(self.cpu_cores_lbl)
            cores_hdr.append(self.cpu_peak_lbl)
            cpu_right.append(cores_hdr)
            cpu_right.append(self.cpu_core_matrix)
            cpu_right.append(self.cpu_wave)

            cpu_body.append(cpu_left)
            cpu_body.append(cpu_vsep)
            cpu_body.append(cpu_right)
        else:
            cpu_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
            cpu_top_nums = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            cpu_top_nums.append(self.cpu_pct_lbl)
            cpu_top_nums.append(self.cpu_load_lbl)
            cpu_top_nums.append(self.cpu_uptime_lbl)
            cpu_body.append(cpu_top_nums)
            cpu_body.append(self.cpu_ruler_load)
            cpu_body.append(self.cpu_wave)

        self.cpu_card = wrap_hud_card(cpu_hdr, cpu_body, C_CYAN, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 2. MÓDULO GPU (GFX // VRAM_BUS)
        # ------------------------------------------------------------------
        self.gpu_name_lbl = Gtk.Label(label="", xalign=0.0)
        self.gpu_temp_lbl = Gtk.Label(label="--", xalign=1.0)
        gpu_hdr, _ = make_fui_header(
            "◈ GFX // VRAM_BUS",
            title_cls="hdr-primary",
            subtitle_lbl=self.gpu_name_lbl,
            pill_lbl=self.gpu_temp_lbl,
        )

        self.gpu_donut = ArcGaugeBox("VRAM", base_color=C_CYAN, warn_threshold=0.80, crit_threshold=0.92, size=110)
        self.gpu_core_lbl = Gtk.Label(label="0%", xalign=0.0)
        self.gpu_core_lbl.add_css_class("hud-big")
        self.gpu_vram_pct_lbl = Gtk.Label(label="VRAM 0%", xalign=1.0)
        self.gpu_vram_pct_lbl.add_css_class("hud-badge")
        self.gpu_vram_pct_lbl.set_hexpand(True)
        self.gpu_ruler_core = RulerBarBox("CORE COMPUTE", color=C_CYAN, warn_threshold=0.80, crit_threshold=0.92)
        self.gpu_ruler_vram = RulerBarBox("VRAM POOL", color=C_AMBER, warn_threshold=0.80, crit_threshold=0.92)
        self.gpu_wave = WaveGraphArea(line_color=C_CYAN, warn_threshold=80.0, crit_threshold=92.0, height=30)

        gpu_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        gpu_top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        gpu_right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        gpu_right.set_hexpand(True)
        gpu_right.set_valign(Gtk.Align.CENTER)
        gpu_nums = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        gpu_nums.append(self.gpu_core_lbl)
        gpu_nums.append(self.gpu_vram_pct_lbl)
        gpu_right.append(gpu_nums)
        gpu_right.append(self.gpu_ruler_core)
        gpu_right.append(self.gpu_ruler_vram)
        gpu_top.append(self.gpu_donut)
        gpu_top.append(gpu_right)
        gpu_body.append(gpu_top)
        gpu_body.append(self.gpu_wave)
        self.gpu_card = wrap_hud_card(gpu_hdr, gpu_body, C_CYAN, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 3. MÓDULO MEMORIA (MEM // ZRAM_POOL)
        # ------------------------------------------------------------------
        self.mem_pct_lbl = Gtk.Label(label="0%", xalign=1.0)
        mem_hdr, _ = make_fui_header(
            "◈ MEM // ZRAM_POOL",
            title_cls="hdr-secondary",
            accent_cls="hdr-accent-emerald",
            pill_lbl=self.mem_pct_lbl,
        )

        self.mem_donut = ArcGaugeBox(
            "RAM",
            base_color=C_EMERALD,
            secondary_color=rgba(C_CYAN, 0.32),
            warn_threshold=0.78,
            crit_threshold=0.90,
            size=116,
        )
        self.mem_used_lbl = Gtk.Label(label="0.0 / 0.0 GiB", xalign=0.0)
        self.mem_used_lbl.add_css_class("hud-med")
        self.mem_used_lbl.set_ellipsize(3)
        self.mem_ruler_active = RulerBarBox("ACTIVE RAM", color=C_EMERALD, warn_threshold=0.78, crit_threshold=0.90)
        self.mem_ruler_swap = RulerBarBox("ZRAM SWAP", color=C_CYAN, warn_threshold=0.70, crit_threshold=0.90)
        self.mem_cache_lbl = Gtk.Label(label="Caché 0.0G · Disp 0.0G", xalign=0.0)
        self.mem_cache_lbl.add_css_class("hud-sub")
        self.mem_cache_lbl.set_ellipsize(3)
        self.mem_io_lbl = Gtk.Label(label="", xalign=0.0)
        self.mem_io_lbl.add_css_class("hud-badge")
        set_label_state(self.mem_io_lbl, "text-amber")
        self.mem_io_lbl.set_visible(False)

        mem_body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        mem_right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        mem_right.set_hexpand(True)
        mem_right.set_valign(Gtk.Align.CENTER)
        mem_right.append(self.mem_used_lbl)
        mem_right.append(self.mem_ruler_active)
        mem_right.append(self.mem_ruler_swap)
        mem_right.append(self.mem_cache_lbl)
        mem_right.append(self.mem_io_lbl)
        mem_body.append(self.mem_donut)
        mem_body.append(mem_right)
        self.mem_card = wrap_hud_card(mem_hdr, mem_body, C_EMERALD, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 4. MÓDULO PSI & TÉRMICA + FLAGS DE SESIÓN
        # ------------------------------------------------------------------
        self.psi_summary_lbl = Gtk.Label(label="C:0.0 M:0.0 I:0.0", xalign=1.0)
        psi_hdr, _ = make_fui_header(
            "◈ PSI // THERMAL_ARRAY",
            title_cls="hdr-amber",
            accent_cls="hdr-accent-amber",
            pill_lbl=self.psi_summary_lbl,
        )

        self.psi_eq = PsiEqualizerArea(height=62 if self.layout_mode == "bento" else 54)
        psi_sep = Gtk.Box()
        psi_sep.set_size_request(1, -1)
        psi_sep.set_margin_top(2)
        psi_sep.set_margin_bottom(2)
        psi_sep.add_css_class("hud-vsep")

        self.therm_cpu = ThermalMeterBox("CPU", warm=65.0, hot=82.0, max_range=95.0)
        self.therm_gpu = ThermalMeterBox("GPU", warm=65.0, hot=82.0, max_range=95.0)
        self.therm_nvme = ThermalMeterBox("NVME", warm=55.0, hot=70.0, max_range=80.0)

        psi_top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        psi_top.append(self.psi_eq)
        psi_top.append(psi_sep)
        psi_top.append(self.therm_cpu)
        psi_top.append(self.therm_gpu)
        psi_top.append(self.therm_nvme)

        self.session_flags_flow = Gtk.FlowBox()
        self.session_flags_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.session_flags_flow.set_column_spacing(6)
        self.session_flags_flow.set_row_spacing(5)
        self.session_flags_flow.set_homogeneous(True)
        self.session_flags_flow.set_max_children_per_line(4)
        self.session_flags_flow.set_min_children_per_line(2)

        if self.layout_mode == "bento":
            psi_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
            psi_hsep = Gtk.Box()
            psi_hsep.set_size_request(-1, 1)
            psi_hsep.add_css_class("hud-hsep")
            psi_body.append(psi_top)
            psi_body.append(psi_hsep)
            psi_body.append(self.session_flags_flow)
        else:
            psi_body = psi_top

        self.psi_card = wrap_hud_card(psi_hdr, psi_body, C_AMBER, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 5. MÓDULO TOP PROCESOS (PROC // TOP_LOAD) - Bento
        # ------------------------------------------------------------------
        self.proc_tasks_lbl = Gtk.Label(label="0/0 TASKS", xalign=1.0)
        proc_hdr, _ = make_fui_header(
            "◈ PROC // TOP_LOAD",
            title_cls="hdr-primary",
            pill_lbl=self.proc_tasks_lbl,
        )

        self._proc_rows: list[ProcLoadRow] = [ProcLoadRow() for _ in range(5)]
        proc_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        proc_list.set_vexpand(True)
        for row in self._proc_rows:
            proc_list.append(row)

        proc_footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.proc_load_lbl = Gtk.Label(label="LOAD 0.00 · 0.00 · 0.00", xalign=0.0)
        self.proc_load_lbl.add_css_class("hud-subtle")
        self.proc_load_lbl.set_hexpand(True)
        proc_hint = Gtk.Label(label="CPU / RSS", xalign=1.0)
        proc_hint.add_css_class("hud-subtle")
        proc_footer.append(self.proc_load_lbl)
        proc_footer.append(proc_hint)

        proc_hsep = Gtk.Box()
        proc_hsep.set_size_request(-1, 1)
        proc_hsep.add_css_class("hud-hsep")

        proc_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        proc_body.append(proc_list)
        proc_body.append(proc_hsep)
        proc_body.append(proc_footer)
        self.proc_card = wrap_hud_card(proc_hdr, proc_body, C_CYAN, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 6. MÓDULO NVME & DISCO (IO // NVME_BUS)
        # ------------------------------------------------------------------
        self.disk_rw_lbl = Gtk.Label(label="R 0.0 · W 0.0 MB/s", xalign=1.0)
        disk_hdr, _ = make_fui_header(
            "◈ IO // NVME_BUS",
            title_cls="hdr-amber",
            accent_cls="hdr-accent-amber",
            pill_lbl=self.disk_rw_lbl,
        )

        self.disk_mirror = MirrorSparklineArea(
            top_color=C_EMERALD,
            bottom_color=C_AMBER,
            min_scale=8.0,
            height=42 if self.layout_mode == "bento" else 40,
        )
        self.disk_bar = StorageBarBox("RAÍZ /")
        self.disk_busy_ruler = RulerBarBox("I/O BUSY", color=C_AMBER, warn_threshold=0.70, crit_threshold=0.90)

        disk_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        disk_body.append(self.disk_mirror)
        if self.layout_mode == "bento":
            disk_meters = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
            disk_meters.append(self.disk_bar)
            disk_meters.append(self.disk_busy_ruler)
            disk_body.append(disk_meters)
        else:
            disk_body.append(self.disk_bar)
        self.disk_card = wrap_hud_card(disk_hdr, disk_body, C_AMBER, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # 7. MÓDULO RED & SERVICIOS (NET // DAEMON_LINK)
        # ------------------------------------------------------------------
        self.net_iface_lbl = Gtk.Label(label="", xalign=0.0)
        self.net_rate_lbl = Gtk.Label(label="↓0.0 K/s · ↑0.0 K/s", xalign=1.0)
        net_hdr, self.net_title = make_fui_header(
            "◈ NET // DAEMON_LINK",
            title_cls="hdr-primary",
            subtitle_lbl=self.net_iface_lbl,
            pill_lbl=self.net_rate_lbl,
        )

        self.net_hist = BarHistogramArea(
            primary_color=C_CYAN,
            secondary_color=C_AMBER,
            min_scale=64.0,
            height=44 if self.layout_mode == "bento" else 42,
        )

        self.services_flow = Gtk.FlowBox()
        self.services_flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.services_flow.set_column_spacing(6)
        self.services_flow.set_row_spacing(6)
        self.services_flow.set_homogeneous(False)
        self.services_flow.set_max_children_per_line(6)
        self.services_flow.set_min_children_per_line(1)

        net_body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        net_body.append(self.net_hist)
        net_body.append(self.services_flow)
        self.net_card = wrap_hud_card(net_hdr, net_body, C_CYAN, opacity=self.widget_opacity)

        # ------------------------------------------------------------------
        # Ensamblado Bento configurable (40 cols) o Tira vertical
        # ------------------------------------------------------------------
        self.card_widgets: dict[str, Gtk.Widget] = {
            "cpu": self.cpu_card,
            "mem": self.mem_card,
            "psi": self.psi_card,
            "disk": self.disk_card,
            "net": self.net_card,
            "gpu": self.gpu_card,
            "proc": self.proc_card,
        }
        if self.layout_mode == "bento":
            self.crosshair_bg = BentoCrosshairBackdrop(gap=self.bento_gap)
            self.set_child(self.crosshair_bg)

            # Posicionamiento absoluto en píxeles: replica exactamente la
            # retícula de columnas del editor. Gtk.Grid colapsa las columnas
            # vacías aunque sean homogéneas, y con tarjetas en col>0 el bloque
            # se recortaba/estiraba como si empezara en la columna 0.
            fixed = Gtk.Fixed()
            fixed.set_hexpand(False)
            fixed.set_vexpand(False)

            gap_px = float(self.bento_gap)
            target_w = self.panel_width
            if target_w <= 0:
                if bool(self.cfg.get("bentoFullWidth", True)):
                    target_w = 1920
                else:
                    target_w = max(BENTO_MAX_WIDTH_MIN, min(BENTO_MAX_WIDTH_MAX, int(self.cfg.get("bentoMaxWidth") or 1152)))
            col_w_px = (float(target_w) - (BENTO_COLS - 1) * gap_px) / float(BENTO_COLS)
            col_step_px = col_w_px + gap_px
            row_h_real = bento_row_heights(self.cards_cfg, gap_px)
            row_tops: list[float] = []
            acc_y = 0.0
            for rh in row_h_real:
                row_tops.append(acc_y)
                acc_y += rh + gap_px
            block_h = max(0.0, acc_y - gap_px) if row_h_real else 0.0
            fixed.set_size_request(int(round(target_w)), int(round(block_h)))

            attached_cards: list[Gtk.Widget] = []
            for cid in CARD_ORDER:
                card = self.card_widgets[cid]
                spec = self.cards_cfg[cid]
                vis = bool(spec.get("visible", True))
                target_h = card_nominal_height(cid, spec)
                cspan = int(spec["colSpan"])
                card_w = max(24, int(round(cspan * col_w_px + max(0, cspan - 1) * gap_px)))
                cx = int(round(int(spec["col"]) * col_step_px))
                row_idx = int(spec["row"])
                cy = int(round(row_tops[row_idx])) if 0 <= row_idx < len(row_tops) else 0

                # Altura fija + visor recortado: al achicar una tarjeta no
                # reflota el contenido ni arrastra a las demás de su fila.
                card.set_size_request(-1, target_h)
                card.set_visible(vis)
                viewport = Gtk.ScrolledWindow()
                viewport.add_css_class("hud-card-viewport")
                viewport.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
                viewport.set_propagate_natural_width(False)
                viewport.set_propagate_natural_height(True)
                viewport.set_max_content_width(card_w)
                viewport.set_max_content_height(target_h)
                viewport.set_min_content_width(0)
                viewport.set_min_content_height(0)
                viewport.set_size_request(card_w, target_h)
                viewport.set_overlay_scrolling(True)
                viewport.set_has_frame(False)
                viewport.set_hexpand(False)
                viewport.set_vexpand(False)
                viewport.set_valign(Gtk.Align.START)
                viewport.set_halign(Gtk.Align.FILL)
                viewport.set_child(card)
                viewport.set_visible(vis)
                fixed.put(viewport, cx, cy)
                attached_cards.append(viewport)

            self.grid = fixed
            self.crosshair_bg.bind_layout(fixed, attached_cards)
            self.add_overlay(fixed)
            self.set_measure_overlay(fixed, True)
        else:
            strip = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
            strip.set_valign(Gtk.Align.START)
            strip.append(self.gpu_card)
            strip.append(self.mem_card)
            strip.append(self.cpu_card)
            strip.append(self.psi_card)
            strip.append(self.disk_card)
            strip.append(self.net_card)
            self.set_child(strip)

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

    @staticmethod
    def _make_dot_pill(label: str, detail: str, status: str) -> Gtk.Box:
        pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        pill.add_css_class("hud-pill")
        if status in ("ok", "warn", "down"):
            pill.add_css_class(status)

        dot = Gtk.DrawingArea()
        dot.set_size_request(6, 6)
        dot.set_valign(Gtk.Align.CENTER)
        dot.set_draw_func(TelemetryCardsPanel._draw_dot, status)

        lbl = Gtk.Label(label=label, xalign=0.0)
        lbl.add_css_class("hud-pill-lbl")
        lbl.set_hexpand(True)
        pill.append(dot)
        pill.append(lbl)

        if detail:
            det = Gtk.Label(label=detail, xalign=1.0)
            det.add_css_class("hud-pill-det")
            pill.append(det)
        return pill

    def _rebuild_session_flags(self, data: dict[str, Any]) -> None:
        if self.layout_mode != "bento":
            return
        while True:
            child = self.session_flags_flow.get_first_child()
            if child is None:
                break
            self.session_flags_flow.remove(child)

        nl = bool(data.get("nightlightActive"))
        rec = bool(data.get("recordingActive"))
        ai_on = bool(data.get("aiActive"))
        ai_det = str(data.get("aiDetail") or "").strip()
        ssh_n = int(data.get("sshTunnelCount") or 0)

        flags = [
            ("NOCTURNA", "4000K" if nl else "OFF", "warn" if nl else "idle"),
            ("GRABACIÓN", "REC" if rec else "IDLE", "down" if rec else "idle"),
            ("AGENTE IA", (ai_det[:7] or "ON") if ai_on else "OFF", "ok" if ai_on else "idle"),
            ("TÚNEL SSH", str(ssh_n) if ssh_n > 0 else "0", "ok" if ssh_n > 0 else "idle"),
        ]
        for label, detail, status in flags:
            self.session_flags_flow.append(self._make_dot_pill(label, detail, status))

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
            show_det = detail if (detail and status in ("ok", "down")) else ""
            self.services_flow.append(self._make_dot_pill(label, show_det, status))

    @staticmethod
    def _draw_dot(_area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int, status: str) -> None:
        r = min(w, h) / 2.0
        if status == "down":
            cr.set_source_rgba(*rgba(C_CRIMSON, 1.0))
        elif status == "warn":
            cr.set_source_rgba(*rgba(C_AMBER, 0.95))
        elif status == "ok":
            cr.set_source_rgba(*rgba(C_EMERALD, 0.92))
        else:
            cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.45))
        cr.arc(w / 2.0, h / 2.0, r, 0, math.pi * 2)
        cr.fill()

    def update_state(self, data: dict[str, Any], hist: dict[str, collections.deque]) -> None:
        has_gpu = bool(data.get("gpuAvailable"))
        gpu_cfg_vis = bool(self.cards_cfg.get("gpu", {}).get("visible", True)) if self.layout_mode == "bento" else True
        self.gpu_card.set_visible(has_gpu and gpu_cfg_vis)

        if self.layout_mode == "bento" and self.grid is not None:
            if self.crosshair_bg is not None:
                self.crosshair_bg.queue_draw()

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
            set_pill_tone(
                self.gpu_temp_lbl,
                "pill-crimson" if g_temp >= 82 else ("pill-amber" if g_temp >= 70 else None),
            )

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
            self.gpu_ruler_core.update_value(g_core / 100.0, f"{g_core}%")
            self.gpu_ruler_vram.update_value(ratio, f"{fmt_gib_from_mib(vram_used)} / {fmt_gib_from_mib(vram_tot)}G")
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

        self.mem_pct_lbl.set_text(f"{m_pct}% USED")
        set_pill_tone(
            self.mem_pct_lbl,
            "pill-crimson" if m_pct >= 90 else ("pill-amber" if m_pct >= 78 else "pill-emerald"),
        )
        self.mem_used_lbl.set_text(f"{m_used:.1f} / {m_tot:.1f} GiB")
        set_label_state(self.mem_used_lbl, "text-crimson" if m_pct >= 90 else None)

        self.mem_ruler_active.update_value((m_used / m_tot) if m_tot > 0 else 0.0, f"{m_pct}%")
        if s_tot > 0:
            self.mem_ruler_swap.update_value(s_used / s_tot, f"{s_used:.1f} / {s_tot:.1f}G")
        else:
            self.mem_ruler_swap.update_value(0.0, "OFF")

        self.mem_cache_lbl.set_text(f"Caché {m_cache:.1f}G · Disp {m_avail:.1f}G")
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
        c_cores = [int(v) for v in (data.get("cpuCores") or [])] if isinstance(data.get("cpuCores"), list) else []
        c_threads = int(data.get("cpuThreads") or len(c_cores) or 0)
        c_freq = float(data.get("cpuFreqGhz") or 0.0)
        c_max_freq = float(data.get("cpuMaxFreqGhz") or 0.0)
        c_temp = int(data.get("cpuTempC") if data.get("cpuTempC") is not None else -1)
        c_throt = bool(data.get("cpuThrottling"))
        c_load = str(data.get("loadAvg") or "0.00")
        c_up = int(data.get("uptimeSec") or 0)

        pill_parts = []
        if c_freq > 0:
            pill_parts.append(f"{c_freq:.2f} GHz")
        if c_temp >= 0:
            pill_parts.append(f"{c_temp}°C")
        if c_throt:
            pill_parts.append("THROT")
        self.cpu_pill_lbl.set_text(" · ".join(pill_parts) if pill_parts else "ONLINE")
        set_pill_tone(
            self.cpu_pill_lbl,
            "pill-crimson" if (c_throt or c_temp >= 82) else ("pill-amber" if c_temp >= 70 else None),
        )

        self.cpu_pct_lbl.set_text(f"{c_pct}%")
        set_label_state(self.cpu_pct_lbl, "text-crimson" if c_pct >= 85 else None)
        self.cpu_load_lbl.set_text(f"carga {c_load}")
        self.cpu_uptime_lbl.set_text(fmt_uptime(c_up))

        self.cpu_ruler_load.update_value(c_pct / 100.0, f"{c_pct}%")
        clk_ratio = (c_freq / c_max_freq) if (c_freq > 0 and c_max_freq > 0) else 0.0
        self.cpu_ruler_clk.update_value(clk_ratio, f"{c_freq:.2f} GHz" if c_freq > 0 else "--")
        if c_cores:
            peak_val = max(c_cores)
            peak_idx = c_cores.index(peak_val)
            self.cpu_cores_lbl.set_text(f"THREADS ({c_threads})")
            self.cpu_peak_lbl.set_text(f"PEAK C{peak_idx} {peak_val}%")
            self.cpu_core_matrix.update_values(c_cores)
        else:
            self.cpu_cores_lbl.set_text("THREADS --")
            self.cpu_peak_lbl.set_text("PEAK --")
        self.cpu_wave.update_values(list(hist["cpu"]))

        # PSI & Térmica
        p_c = float(data.get("psiCpuAvg10") or 0.0)
        p_m = float(data.get("psiMemAvg10") or 0.0)
        p_i = float(data.get("psiIoAvg10") or 0.0)
        max_psi = max(p_c, p_m, p_i)
        self.psi_summary_lbl.set_text(f"C:{p_c:.1f} M:{p_m:.1f} I:{p_i:.1f}")
        set_pill_tone(
            self.psi_summary_lbl,
            "pill-crimson" if max_psi >= 20.0 else "pill-amber",
        )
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
        self._rebuild_session_flags(data)

        # Top Procesos
        p_run = int(data.get("procRunning") or 0)
        p_tot = int(data.get("procTotal") or 0)
        self.proc_tasks_lbl.set_text(f"{p_run}/{p_tot} TASKS" if p_tot > 0 else "TOP 5")
        l1 = str(data.get("loadAvg") or "0.00")
        l5 = str(data.get("loadAvg5") or "0.00")
        l15 = str(data.get("loadAvg15") or "0.00")
        self.proc_load_lbl.set_text(f"LOAD {l1} · {l5} · {l15}")
        raw_procs = data.get("topProcs") or []
        if not isinstance(raw_procs, list):
            raw_procs = []
        for idx, row_widget in enumerate(self._proc_rows):
            item = raw_procs[idx] if idx < len(raw_procs) and isinstance(raw_procs[idx], dict) else None
            row_widget.update_proc(item)

        # NVMe & Disco
        d_r = float(data.get("diskReadMBs") or 0.0)
        d_w = float(data.get("diskWriteMBs") or 0.0)
        d_busy = int(data.get("diskBusyPct") or 0)
        self.disk_rw_lbl.set_text(f"R {fmt_disk_mb(d_r)} · W {fmt_disk_mb(d_w)}")
        set_pill_tone(self.disk_rw_lbl, "pill-amber")
        self.disk_mirror.update_values(list(hist["disk_r"]), list(hist["disk_w"]))
        self.disk_bar.update_value(
            str(data.get("diskUsed") or "0G"),
            str(data.get("diskTotal") or "0G"),
            int(data.get("diskPercent") or 0),
        )
        self.disk_busy_ruler.update_value(d_busy / 100.0, f"{d_busy}%")

        # Red & Servicios
        n_lbl = str(data.get("netLabel") or "").strip()
        vpn = str(data.get("vpnName") or "").strip()
        iface_parts = [p for p in (n_lbl.upper() if n_lbl else "", f"VPN:{vpn}" if vpn else "") if p]
        self.net_iface_lbl.set_text(" · ".join(iface_parts))
        n_rx = float(data.get("netRxKBs") or 0.0)
        n_tx = float(data.get("netTxKBs") or 0.0)
        self.net_rate_lbl.set_text(f"↓{fmt_rate_kb(n_rx)} · ↑{fmt_rate_kb(n_tx)}")
        self.net_hist.update_values(list(hist["net_rx"]), list(hist["net_tx"]))

        svcs = data.get("services") or []
        self._rebuild_services(svcs if isinstance(svcs, list) else [])


# ------------------------------------------------------------------------------
# Controlador principal GTK4 + Multi-monitor Hyprland
# ------------------------------------------------------------------------------


class DesktopWidgetsApp(Gtk.Application):
    def __init__(self, preview: bool = False, interval: float = 2.0) -> None:
        super().__init__(application_id="dev.dotfiles.hypr.DesktopWidgets")
        apply_active_palette()
        self.preview = preview
        self.interval = interval
        self.cfg = load_widgets_config()
        self._css_provider: Gtk.CssProvider | None = None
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

        self._css_provider = Gtk.CssProvider()
        self._apply_css()
        dpy = Gdk.Display.get_default()
        if dpy is not None:
            Gtk.StyleContext.add_provider_for_display(
                dpy, self._css_provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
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

    def _apply_css(self) -> None:
        if self._css_provider is None:
            return
        css = build_widget_css(PALETTE)
        if hasattr(self._css_provider, "load_from_string"):
            self._css_provider.load_from_string(css)
        else:
            self._css_provider.load_from_data(css.encode("utf-8"))

    def _on_sigusr1(self) -> bool:
        apply_active_palette()
        self.cfg = load_widgets_config()
        self._apply_css()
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

    @staticmethod
    def _monitor_dims(mon: Gdk.Monitor | None) -> tuple[int, int]:
        mon_w, mon_h = 1920, 1080
        if mon is not None:
            geom = mon.get_geometry()
            if geom.width > 0:
                mon_w = int(geom.width)
            if geom.height > 0:
                mon_h = int(geom.height)
        return mon_w, mon_h

    def _bento_width_for_monitor(self, mon: Gdk.Monitor | None) -> int:
        mon_w, _mon_h = self._monitor_dims(mon)
        if bool(self.cfg.get("bentoFullWidth", True)):
            return max(320, mon_w)
        req_w = int(self.cfg.get("bentoMaxWidth") or 1152)
        req_w = max(BENTO_MAX_WIDTH_MIN, min(BENTO_MAX_WIDTH_MAX, req_w))
        return min(req_w, max(320, mon_w))

    def _rebuild_windows(self) -> None:
        self._clear_windows()
        if not bool(self.cfg.get("showDesktopWidgets", False)) and not self.preview:
            return

        layout_mode = str(self.cfg.get("desktopWidgetsLayout") or "bento").strip().lower()
        if layout_mode not in ("bento", "strip"):
            layout_mode = "bento"
        pos = str(self.cfg.get("desktopWidgetsPosition") or "right").strip().lower()
        is_left = pos == "left"

        if self.preview:
            win = Gtk.Window(application=self)
            win.set_title("INIT // TELEMETRY WIDGETS (Preview)")
            win.add_css_class("desktop-widgets-win")
            if layout_mode == "bento":
                target_w = self._bento_width_for_monitor(None)
                win.set_default_size(target_w, -1)
                panel = TelemetryCardsPanel(
                    layout_mode="bento", align_left=is_left, cfg=self.cfg, panel_width=target_w
                )
                panel.set_size_request(target_w, -1)
                panel.set_valign(Gtk.Align.CENTER)
                panel.set_margin_top(12)
                panel.set_margin_bottom(12)
                panel.set_margin_start(12)
                panel.set_margin_end(12)
                win.set_child(panel)
            else:
                win.set_default_size(410, 920)
                panel = TelemetryCardsPanel(layout_mode="strip", cfg=self.cfg)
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
            win.set_decorated(False)

            Gtk4LayerShell.init_for_window(win)
            Gtk4LayerShell.set_namespace(win, "hypr-desktop-widgets")
            Gtk4LayerShell.set_layer(win, Gtk4LayerShell.Layer.BOTTOM)
            Gtk4LayerShell.set_keyboard_mode(win, Gtk4LayerShell.KeyboardMode.NONE)
            Gtk4LayerShell.set_exclusive_zone(win, -1)
            Gtk4LayerShell.set_monitor(win, mon)

            if layout_mode == "bento":
                mon_w, mon_h = self._monitor_dims(mon)
                target_w = self._bento_width_for_monitor(mon)
                y_min = widget_margin_y_min()
                y_bot = widget_margin_y_bottom()
                margin_x = max(0, int(self.cfg.get("desktopWidgetsMarginX") or 0))
                margin_y = max(y_min, int(self.cfg.get("desktopWidgetsMarginY") or WIDGET_MARGIN_Y_DEFAULT))
                margin_x = min(margin_x, max(0, mon_w - target_w))
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.TOP, True)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.BOTTOM, False)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.LEFT, is_left)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.RIGHT, not is_left)
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.TOP, margin_y)
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.LEFT, margin_x if is_left else 0)
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.RIGHT, 0 if is_left else margin_x)
                panel = TelemetryCardsPanel(
                    layout_mode="bento", align_left=is_left, cfg=self.cfg, panel_width=target_w
                )
                panel.set_size_request(target_w, -1)
                panel.set_valign(Gtk.Align.START)
                panel.set_halign(Gtk.Align.START if is_left else Gtk.Align.END)
                _min_h, panel_nat_h, _mb, _nb = panel.measure(Gtk.Orientation.VERTICAL, target_w)
                if panel_nat_h > 0:
                    margin_y = max(
                        y_min,
                        min(margin_y, max(y_min, mon_h - int(panel_nat_h) - y_bot)),
                    )
                    Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.TOP, margin_y)
                win.set_default_size(target_w, -1)
            else:
                mon_w, mon_h = self._monitor_dims(mon)
                y_min = widget_margin_y_min()
                margin_x = max(0, int(self.cfg.get("desktopWidgetsMarginX") or 0))
                margin_y = max(y_min, int(self.cfg.get("desktopWidgetsMarginY") or WIDGET_MARGIN_Y_DEFAULT))
                win.set_size_request(396, -1)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.TOP, True)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.BOTTOM, True)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.LEFT, is_left)
                Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.RIGHT, not is_left)
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.TOP, min(margin_y, max(0, mon_h - 120)))
                Gtk4LayerShell.set_margin(
                    win,
                    Gtk4LayerShell.Edge.BOTTOM,
                    48 if PALETTE.get("family") == "retro" else 14,
                )
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.LEFT, margin_x if is_left else 0)
                Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.RIGHT, 0 if is_left else margin_x)
                panel = TelemetryCardsPanel(layout_mode="strip", cfg=self.cfg)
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



# ------------------------------------------------------------------------------
# Editor visual interactivo de distribución Bento FUI (--edit-layout)
# ------------------------------------------------------------------------------


def _detect_monitors_meta() -> list[dict[str, Any]]:
    try:
        out = subprocess.check_output(
            ["hyprctl", "monitors", "-j"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=1.5,
        )
        mons = json.loads(out)
        if isinstance(mons, list) and mons:
            res: list[dict[str, Any]] = []
            for m in mons:
                w = int(m.get("width") or 1920)
                h = int(m.get("height") or 1080)
                sc = float(m.get("scale") or 1.0) or 1.0
                res.append(
                    {
                        "name": str(m.get("name") or "MONITOR"),
                        "w": max(800, int(round(w / sc))),
                        "h": max(600, int(round(h / sc))),
                        "x": int(m.get("x") or 0),
                        "y": int(m.get("y") or 0),
                    }
                )
            return res
    except Exception:
        pass
    return [{"name": "DP-1", "w": 1920, "h": 1080, "x": 0, "y": 0}]


def _card_overlaps(cards: dict[str, dict[str, Any]]) -> set[str]:
    bad: set[str] = set()
    vis = [cid for cid in CARD_ORDER if cards[cid].get("visible", True)]
    for i in range(len(vis)):
        a = vis[i]
        sa = cards[a]
        ax0, ay0 = int(sa["col"]), int(sa["row"])
        ax1, ay1 = ax0 + int(sa["colSpan"]), ay0 + int(sa["rowSpan"])
        for j in range(i + 1, len(vis)):
            b = vis[j]
            sb = cards[b]
            bx0, by0 = int(sb["col"]), int(sb["row"])
            bx1, by1 = bx0 + int(sb["colSpan"]), by0 + int(sb["rowSpan"])
            if ax0 < bx1 and ax1 > bx0 and ay0 < by1 and ay1 > by0:
                bad.add(a)
                bad.add(b)
    return bad


class BentoCanvasArea(Gtk.DrawingArea):
    """Lienzo interactivo FUI para mover y redimensionar tarjetas con el mouse."""

    def __init__(self, on_change_cb: Any, on_select_cb: Any) -> None:
        super().__init__()
        self.on_change_cb = on_change_cb
        self.on_select_cb = on_select_cb
        self.cfg: dict[str, Any] = load_widgets_config()
        self.selected_id: str = "cpu"
        self.hover_id: str | None = None
        self.hover_mode: str = ""
        self.mon_w: int = 1920
        self.mon_h: int = 1080
        self.mon_name: str = "MONITOR"

        self._card_rects: dict[str, tuple[float, float, float, float]] = {}
        self._geom_cache: dict[str, Any] = {}
        self._drag: dict[str, Any] | None = None

        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_size_request(620, 430)
        self.set_draw_func(self._draw)

        motion = Gtk.EventControllerMotion()
        motion.connect("motion", self._on_motion)
        motion.connect("leave", self._on_leave)
        self.add_controller(motion)

        drag = Gtk.GestureDrag()
        drag.set_button(1)
        drag.connect("drag-begin", self._on_drag_begin)
        drag.connect("drag-update", self._on_drag_update)
        drag.connect("drag-end", self._on_drag_end)
        self.add_controller(drag)

    def set_state(self, cfg: dict[str, Any], selected_id: str, mon_w: int, mon_h: int, mon_name: str) -> None:
        self.cfg = cfg
        self.selected_id = selected_id
        self.mon_w = max(800, mon_w)
        self.mon_h = max(600, mon_h)
        self.mon_name = mon_name
        self.queue_draw()

    def _compute_geometry(self, w: int, h: int) -> dict[str, Any]:
        cards = self.cfg["bentoCards"]
        full_w = bool(self.cfg.get("bentoFullWidth", True))
        max_w = (
            max(320, self.mon_w)
            if full_w
            else min(int(self.cfg.get("bentoMaxWidth") or 1152), max(320, self.mon_w))
        )
        gap_px = float(self.cfg.get("bentoGap") or 8)
        align_left = str(self.cfg.get("desktopWidgetsPosition") or "right").strip().lower() == "left"

        margin_x = 0 if full_w else max(0, int(self.cfg.get("desktopWidgetsMarginX") or 0))
        margin_y = max(0, int(self.cfg.get("desktopWidgetsMarginY") or 0))
        margin_x = min(margin_x, max(0, self.mon_w - max_w))

        # Altura real por fila: la tarjeta conserva su altura nominal (o su
        # minHeight exacto) y no crece por el texto al angostarse.
        row_h_real = bento_row_heights(cards, gap_px)
        total_bento_h = sum(row_h_real) + gap_px * max(0, len(row_h_real) - 1)
        y_min = float(widget_margin_y_min())
        y_bot = float(widget_margin_y_bottom())
        margin_y = max(
            y_min,
            min(float(margin_y), max(y_min, self.mon_h - total_bento_h - y_bot)),
        )
        # Extender la retícula visual del editor hasta el borde inferior útil del monitor.
        grid_row_h_real = list(row_h_real)
        avail_screen_h = max(0.0, float(self.mon_h) - float(margin_y) - y_bot)
        while len(grid_row_h_real) < BENTO_MAX_ROWS:
            cur_grid_h = sum(grid_row_h_real) + gap_px * max(0, len(grid_row_h_real) - 1)
            if cur_grid_h + gap_px + BENTO_EMPTY_ROW_H <= avail_screen_h:
                grid_row_h_real.append(BENTO_EMPTY_ROW_H)
            else:
                break
        total_grid_h = sum(grid_row_h_real) + gap_px * max(0, len(grid_row_h_real) - 1)
        virt_h = max(float(self.mon_h), total_bento_h + margin_y + 24.0)

        pad = 16.0
        avail_w = max(200.0, float(w) - 2.0 * pad)
        avail_h = max(160.0, float(h) - 2.0 * pad)
        scale = min(avail_w / float(self.mon_w), avail_h / virt_h)

        sw = float(self.mon_w) * scale
        sh = float(self.mon_h) * scale
        sx = (float(w) - sw) * 0.5
        sy = max(pad, (float(h) - virt_h * scale) * 0.5)

        bw = float(max_w) * scale
        gap_sc = gap_px * scale
        col_w_sc = (bw - (BENTO_COLS - 1) * gap_sc) / float(BENTO_COLS)
        col_step = col_w_sc + gap_sc
        bx = sx + (float(margin_x) * scale if align_left else (sw - (margin_x + float(max_w)) * scale))
        by = sy + float(margin_y) * scale

        row_tops: list[float] = []
        row_heights_sc: list[float] = []
        cur_y = by
        for rh in grid_row_h_real:
            row_tops.append(cur_y)
            rh_sc = rh * scale
            row_heights_sc.append(rh_sc)
            cur_y += rh_sc + gap_sc

        rects: dict[str, tuple[float, float, float, float]] = {}
        for cid in CARD_ORDER:
            sp = cards[cid]
            if not sp.get("visible", True):
                continue
            c = int(sp["col"])
            r = int(sp["row"])
            cs = int(sp["colSpan"])
            rs = int(sp["rowSpan"])
            if r >= len(row_tops):
                continue
            cx = bx + c * col_step
            cw = cs * col_w_sc + max(0, cs - 1) * gap_sc
            cy = row_tops[r]
            ch = float(card_nominal_height(cid, sp)) * scale
            rects[cid] = (cx, cy, cw, ch)

        return {
            "scale": scale,
            "sx": sx,
            "sy": sy,
            "sw": sw,
            "sh": sh,
            "bx": bx,
            "by": by,
            "bw": bw,
            "bh": total_grid_h * scale,
            "bh_cards": total_bento_h * scale,
            "gap_sc": gap_sc,
            "col_w_sc": col_w_sc,
            "col_step": col_step,
            "row_tops": row_tops,
            "row_heights_sc": row_heights_sc,
            "rects": rects,
            "max_w": max_w,
            "margin_x": margin_x,
            "margin_y": margin_y,
        }

    def _hit_test(self, px: float, py: float) -> tuple[str | None, str]:
        order = [self.selected_id] + [c for c in reversed(CARD_ORDER) if c != self.selected_id]
        tol_out = 3.5
        tol_in = 8.5
        for cid in order:
            rect = self._card_rects.get(cid)
            if rect is None:
                continue
            x, y, cw, ch = rect
            if px < x - tol_out or px > x + cw + tol_out or py < y - tol_out or py > y + ch + tol_out:
                continue
            near_l = (x - tol_out) <= px <= (x + tol_in)
            near_r = (x + cw - tol_in) <= px <= (x + cw + tol_out)
            near_t = (y - tol_out) <= py <= (y + tol_in)
            near_b = (y + ch - tol_in) <= py <= (y + ch + tol_out)
            if near_t and near_l:
                return cid, "tl"
            if near_t and near_r:
                return cid, "tr"
            if near_b and near_l:
                return cid, "bl"
            if near_b and near_r:
                return cid, "br"
            if near_l:
                return cid, "l"
            if near_r:
                return cid, "r"
            if near_t:
                return cid, "t"
            if near_b:
                return cid, "b"
            if x <= px <= x + cw and y <= py <= y + ch:
                return cid, "move"
        # Fondo del monitor (o hueco entre tarjetas): mover todo el bloque Bento.
        g = self._geom_cache
        if g:
            sx, sy, sw, sh = g["sx"], g["sy"], g["sw"], g["sh"]
            if sx <= px <= sx + sw and sy <= py <= sy + sh:
                return "__block__", "block"
        return None, ""

    def _cursor_for_mode(self, mode: str, dragging: bool = False) -> str:
        if mode in ("move", "block"):
            return "grabbing" if dragging else "grab"
        if mode in ("l", "r"):
            return "ew-resize"
        if mode in ("t", "b"):
            return "ns-resize"
        if mode in ("tl", "br"):
            return "nwse-resize"
        if mode in ("tr", "bl"):
            return "nesw-resize"
        return "default"

    def _on_motion(self, _ctrl: Gtk.EventControllerMotion, x: float, y: float) -> None:
        if self._drag is not None:
            return
        cid, mode = self._hit_test(x, y)
        if cid != self.hover_id or mode != self.hover_mode:
            self.hover_id = cid
            self.hover_mode = mode
            self.set_cursor(Gdk.Cursor.new_from_name(self._cursor_for_mode(mode), None))
            self.queue_draw()

    def _on_leave(self, _ctrl: Gtk.EventControllerMotion) -> None:
        if self._drag is not None:
            return
        self.hover_id = None
        self.hover_mode = ""
        self.set_cursor(None)
        self.queue_draw()

    def _on_drag_begin(self, _gesture: Gtk.GestureDrag, start_x: float, start_y: float) -> None:
        cid, mode = self._hit_test(start_x, start_y)
        if cid is None or not mode:
            self._drag = None
            return
        g = self._geom_cache
        if cid == "__block__":
            scale = float(g.get("scale") or 0.5)
            self._drag = {
                "cid": cid,
                "mode": mode,
                "start_margin_x": int(self.cfg.get("desktopWidgetsMarginX") or 0),
                "start_margin_y": int(self.cfg.get("desktopWidgetsMarginY") or 0),
                "scale": scale,
                "align_left": str(self.cfg.get("desktopWidgetsPosition") or "right").lower() == "left",
                "max_w": int(g.get("max_w") or 0),
                "block_h": float(g.get("bh_cards") or g.get("bh") or 0) / max(0.1, scale),
                "mon_w": self.mon_w,
                "mon_h": self.mon_h,
            }
            self.set_cursor(Gdk.Cursor.new_from_name(self._cursor_for_mode(mode, dragging=True), None))
            self.queue_draw()
            return
        self.selected_id = cid
        self.on_select_cb(cid)
        rect = self._card_rects[cid]
        self._drag = {
            "cid": cid,
            "mode": mode,
            "start_spec": dict(self.cfg["bentoCards"][cid]),
            "start_rect": rect,
            "col_step": float(g.get("col_step") or 10.0),
            "scale": float(g.get("scale") or 0.5),
            "row_tops": list(g.get("row_tops") or []),
            "row_heights": list(g.get("row_heights_sc") or []),
            "gap_sc": float(g.get("gap_sc") or 4.0),
        }
        self.set_cursor(Gdk.Cursor.new_from_name(self._cursor_for_mode(mode, dragging=True), None))
        self.queue_draw()

    def _on_drag_update(self, _gesture: Gtk.GestureDrag, dx: float, dy: float) -> None:
        if not self._drag:
            return
        cid = self._drag["cid"]
        mode = self._drag["mode"]

        if mode == "block":
            scale = max(0.1, self._drag["scale"])
            base_x = int(self._drag["start_margin_x"])
            base_y = int(self._drag["start_margin_y"])
            new_x = base_x + ((dx / scale) if self._drag["align_left"] else (-dx / scale))
            new_y = base_y + (dy / scale)
            max_x = max(0, int(self._drag["mon_w"]) - int(self._drag["max_w"]))
            y_min = widget_margin_y_min()
            y_bot = widget_margin_y_bottom()
            max_y = max(y_min, int(self._drag["mon_h"]) - int(round(self._drag["block_h"])) - y_bot)
            self.cfg["desktopWidgetsMarginX"] = int(round(max(0.0, min(float(max_x), new_x))))
            self.cfg["desktopWidgetsMarginY"] = int(
                round(max(float(y_min), min(float(max_y), new_y)))
            )
            self.on_change_cb()
            self.queue_draw()
            return

        st = self._drag["start_spec"]
        sp = self.cfg["bentoCards"][cid]
        col_step = max(4.0, self._drag["col_step"])
        scale = max(0.1, self._drag["scale"])
        s_col = int(st["col"])
        s_row = int(st["row"])
        s_cspan = int(st["colSpan"])
        s_rspan = int(st["rowSpan"])
        start_rect = self._drag["start_rect"]

        d_col = int(round(dx / col_step))

        if mode == "move":
            sp["col"] = max(0, min(BENTO_COLS - s_cspan, s_col + d_col))
            row_tops = self._drag["row_tops"]
            row_hs = self._drag["row_heights"]
            gap_sc = self._drag["gap_sc"]
            target_y = start_rect[1] + dy
            if row_tops:
                extra_step = (BENTO_EMPTY_ROW_H * scale) + gap_sc
                best_row = s_row
                best_dist = 1e9
                for r_idx in range(BENTO_MAX_ROWS - s_rspan + 1):
                    if r_idx < len(row_tops):
                        ry = row_tops[r_idx]
                    else:
                        last_bottom = row_tops[-1] + row_hs[-1] + gap_sc
                        ry = last_bottom + (r_idx - len(row_tops)) * extra_step
                    dist = abs(target_y - ry)
                    if dist < best_dist:
                        best_dist = dist
                        best_row = r_idx
                sp["row"] = max(0, min(BENTO_MAX_ROWS - s_rspan, best_row))
        else:
            if "r" in mode:
                sp["colSpan"] = max(4, min(BENTO_COLS - s_col, s_cspan + d_col))
            if "l" in mode:
                right_edge = s_col + s_cspan
                new_col = max(0, min(right_edge - 4, s_col + d_col))
                sp["col"] = new_col
                sp["colSpan"] = right_edge - new_col
            if "b" in mode or "t" in mode:
                start_h_real = start_rect[3] / scale
                delta_h_real = (dy / scale) if ("b" in mode) else (-dy / scale)
                new_h = max(80.0, min(520.0, start_h_real + delta_h_real))
                sp["minHeight"] = int(round(new_h / 5.0) * 5)

        self.on_change_cb()
        self.queue_draw()

    def _on_drag_end(self, _gesture: Gtk.GestureDrag, _dx: float, _dy: float) -> None:
        self._drag = None
        self.set_cursor(Gdk.Cursor.new_from_name(self._cursor_for_mode(self.hover_mode), None))
        self.queue_draw()

    def _draw(self, _area: Gtk.DrawingArea, cr: cairo.Context, w: int, h: int) -> None:
        if w < 100 or h < 100:
            return
        g = self._compute_geometry(w, h)
        self._geom_cache = g
        self._card_rects = g["rects"]
        scale = g["scale"]
        sx, sy, sw, sh = g["sx"], g["sy"], g["sw"], g["sh"]
        bx, by, bw, bh = g["bx"], g["by"], g["bw"], g["bh"]
        col_w_sc, gap_sc, col_step = g["col_w_sc"], g["gap_sc"], g["col_step"]

        # Fondo del editor + marco del monitor virtual
        base_op = clamp_widget_opacity(self.cfg.get("widgetOpacity"))
        cr.set_source_rgba(*PALETTE["editor_bg"], 1.0)
        cr.paint()

        cr.set_source_rgba(*PALETTE["monitor_bg"], 1.0)
        cr.rectangle(sx, sy, sw, sh)
        cr.fill()

        # Patrón sutil de fondo en el monitor virtual para previsualizar la opacidad
        cr.save()
        cr.rectangle(sx, sy, sw, sh)
        cr.clip()
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.20 if PALETTE["is_light"] else 0.18))
        cr.set_line_width(1.0)
        pat_step = 20.0
        px_grid = sx + pat_step
        while px_grid < sx + sw:
            cr.move_to(px_grid, sy)
            cr.line_to(px_grid, sy + sh)
            px_grid += pat_step
        py_grid = sy + pat_step
        while py_grid < sy + sh:
            cr.move_to(sx, py_grid)
            cr.line_to(sx + sw, py_grid)
            py_grid += pat_step
        cr.stroke()
        cr.restore()

        cr.set_source_rgba(*rgba(C_OUTLINE, 0.85))
        cr.set_line_width(1.2)
        cr.rectangle(sx + 0.5, sy + 0.5, sw - 1.0, sh - 1.0)
        cr.stroke()

        # Etiqueta de monitor abajo a la izquierda
        cr.select_font_face("JetBrains Mono", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(10.0)
        cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.88))
        cr.move_to(sx + 10.0, sy + sh - 8.0)
        cr.show_text(
            f"{self.mon_name} · {self.mon_w}×{self.mon_h}  //  BENTO {g['max_w']}px · GAP {self.cfg.get('bentoGap', 8)}px"
            f" · MX {g.get('margin_x', 0)} · MY {g.get('margin_y', 0)} · OPAC {round(base_op * 100)}%"
        )

        # Marco del bloque Bento: referencia para arrastrarlo por el monitor.
        cr.set_source_rgba(*rgba(C_AMBER, 0.34))
        cr.set_line_width(1.0)
        cr.rectangle(bx - 0.5, by - 0.5, bw + 1.0, max(1.0, bh) + 1.0)
        cr.stroke()

        # Franja superior simulada de Waybar
        wb_y = sy + 6.0 * scale
        wb_h = max(12.0, 38.0 * scale)
        cr.set_source_rgba(*rgba(C_OUTLINE, 0.25))
        cr.rectangle(sx + 14.0 * scale, wb_y, sw - 28.0 * scale, wb_h)
        cr.fill()
        cr.set_source_rgba(*rgba(C_CYAN, 0.24))
        cr.set_line_width(1.0)
        cr.rectangle(sx + 14.0 * scale, wb_y, sw - 28.0 * scale, wb_h)
        cr.stroke()
        cr.set_font_size(8.5)
        cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.85))
        cr.move_to(sx + 20.0 * scale, wb_y + wb_h * 0.65)
        cr.show_text("WAYBAR // TOP_RESERVE")

        # Retícula del contenedor Bento
        cr.set_source_rgba(*rgba(C_CYAN, 0.06))
        cr.rectangle(bx, by, bw, max(60.0, bh))
        cr.fill()

        cr.set_line_width(1.0)
        for c in range(BENTO_COLS):
            cx = bx + c * col_step
            cr.set_source_rgba(*rgba(C_CYAN, 0.12 if c % 4 == 0 else 0.04))
            cr.rectangle(cx, by, col_w_sc, max(60.0, bh))
            cr.fill()
            if c % (4 if BENTO_COLS > 24 else 2) == 0:
                cr.set_font_size(8.0)
                cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.72))
                cr.move_to(cx + 2.0, by - 4.0)
                cr.show_text(str(c))

        for r_idx, ry in enumerate(g["row_tops"]):
            rh_sc = g["row_heights_sc"][r_idx]
            cr.set_source_rgba(*rgba(C_OUTLINE, 0.35))
            cr.move_to(bx, round(ry) + 0.5)
            cr.line_to(bx + bw, round(ry) + 0.5)
            cr.stroke()
            cr.set_font_size(8.0)
            cr.set_source_rgba(*rgba(C_FG_SUBTLE, 0.75))
            cr.move_to(bx - 16.0 if bx - sx > 20 else bx + 2.0, ry + 11.0)
            cr.show_text(f"F{r_idx}")
            _ = rh_sc

        overlaps = _card_overlaps(self.cfg["bentoCards"])
        cards = self.cfg["bentoCards"]
        draw_order = [c for c in CARD_ORDER if c != self.selected_id] + [self.selected_id]

        for cid in draw_order:
            rect = g["rects"].get(cid)
            if rect is None:
                continue
            x, y, cw, ch = rect
            sp = cards[cid]
            meta = CARD_META[cid]
            accent = PALETTE[meta["accent_key"]]
            is_sel = cid == self.selected_id
            is_hov = cid == self.hover_id
            is_ov = cid in overlaps

            # Cuerpo en chaflán
            cr.save()
            cr.translate(x, y)
            _trace_chamfer_path(cr, cw, ch, inset=0.5, chamfer_tr=9.0, chamfer_bl=9.0)
            cr.clip()

            card_alpha = min(1.0, base_op + (0.06 if is_sel else 0.0))
            cr.set_source_rgba(*PALETTE["editor_card_rgb"], card_alpha)
            cr.paint()
            cr.set_source_rgba(*rgba(accent, 0.16 if is_sel else 0.08))
            cr.rectangle(0.0, 0.0, cw, min(22.0, ch * 0.42))
            cr.fill()
            cr.restore()

            # Borde
            cr.save()
            cr.translate(x, y)
            _trace_chamfer_path(cr, cw, ch, inset=0.5, chamfer_tr=9.0, chamfer_bl=9.0)
            if is_ov:
                cr.set_source_rgba(*rgba(C_CRIMSON, 0.95))
                cr.set_line_width(2.0 if is_sel else 1.5)
            elif is_sel:
                cr.set_source_rgba(*rgba(C_CYAN, 1.0))
                cr.set_line_width(2.0)
            elif is_hov:
                cr.set_source_rgba(*rgba(accent, 0.78))
                cr.set_line_width(1.4)
            else:
                cr.set_source_rgba(*rgba(accent, 0.42))
                cr.set_line_width(1.0)
            cr.stroke()
            cr.restore()

            # Textos de la tarjeta
            cr.save()
            cr.rectangle(x + 6.0, y + 3.0, max(10.0, cw - 12.0), max(10.0, ch - 6.0))
            cr.clip()
            cr.select_font_face("JetBrains Mono", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
            cr.set_font_size(10.0)
            cr.set_source_rgba(*rgba(C_CRIMSON if is_ov else accent, 0.96))
            cr.move_to(x + 8.0, y + 14.5)
            cr.show_text(f"◈ {meta['hdr']}")

            approx_w = round((cw / scale))
            approx_h = round((ch / scale))
            min_h = int(sp.get("minHeight") or 0)
            h_txt = f"{min_h}px" if min_h > 0 else f"Auto(~{approx_h}px)"
            cr.select_font_face("JetBrains Mono", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
            cr.set_font_size(9.5)
            cr.set_source_rgba(*rgba(C_FG, 0.92 if is_sel else 0.78))
            cr.move_to(x + 8.0, y + min(ch - 14.0, 32.0))
            cr.show_text(f"C{sp['col']} · F{sp['row']}  |  {sp['colSpan']}×{sp['rowSpan']}")
            if ch >= 44.0:
                cr.set_source_rgba(*rgba(C_FG_MUTED, 0.85))
                cr.move_to(x + 8.0, y + min(ch - 6.0, 46.0))
                cr.show_text(f"{approx_w}px × {h_txt}" + ("  [SOLAPADA]" if is_ov else ""))
            cr.restore()

            # Handles de redimensionamiento en la tarjeta seleccionada o hovered
            if is_sel or is_hov:
                h_col = C_CYAN if is_sel else accent
                cr.set_source_rgba(*rgba(h_col, 0.95))
                pts = [
                    (x, y),
                    (x + cw, y),
                    (x, y + ch),
                    (x + cw, y + ch),
                    (x + cw * 0.5, y),
                    (x + cw * 0.5, y + ch),
                    (x, y + ch * 0.5),
                    (x + cw, y + ch * 0.5),
                ]
                hs = 3.5 if is_sel else 2.5
                for hx, hy in pts:
                    cr.rectangle(hx - hs, hy - hs, hs * 2.0, hs * 2.0)
                    cr.fill()


class BentoLayoutEditorWindow(Gtk.ApplicationWindow):
    def __init__(self, app: Gtk.Application) -> None:
        super().__init__(application=app, title="INIT // BENTO_LAYOUT_EDITOR")
        self.add_css_class("fui-editor-win")
        self.set_default_size(1180, 785)

        self.cfg = load_widgets_config()
        self.selected_id = "cpu"
        self.monitors_meta = _detect_monitors_meta()
        self._syncing_ui = False
        self.card_chips: dict[str, Gtk.Button] = {}

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.set_child(root)

        # ------------------------------------------------------------------
        # Barra superior: título + presets + espejar
        # ------------------------------------------------------------------
        topbar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        topbar.add_css_class("fui-ed-topbar")
        title_lbl = Gtk.Label(label="◈ INIT // BENTO_LAYOUT_EDITOR", xalign=0.0)
        title_lbl.add_css_class("fui-ed-title")
        title_lbl.set_hexpand(True)
        topbar.append(title_lbl)

        preset_lbl = Gtk.Label(label="Plantilla:")
        preset_lbl.add_css_class("fui-ed-lbl")
        topbar.append(preset_lbl)
        for pid, pname, _ in BENTO_PRESETS:
            b = Gtk.Button(label=pname)
            b.add_css_class("fui-ed-btn")
            b.connect("clicked", self._on_apply_preset, pid)
            topbar.append(b)

        mirror_btn = Gtk.Button(label="⇄ Espejar H")
        mirror_btn.add_css_class("fui-ed-btn-warn")
        mirror_btn.connect("clicked", self._on_mirror_clicked)
        topbar.append(mirror_btn)
        root.append(topbar)

        # ------------------------------------------------------------------
        # Zona central: Canvas + Inspector lateral
        # ------------------------------------------------------------------
        mid = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        mid.set_margin_top(12)
        mid.set_margin_bottom(10)
        mid.set_margin_start(12)
        mid.set_margin_end(12)
        mid.set_vexpand(True)
        root.append(mid)

        left_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        left_col.set_hexpand(True)
        left_col.set_vexpand(True)

        canvas_frame = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        canvas_frame.add_css_class("fui-ed-panel")
        canvas_frame.set_hexpand(True)
        canvas_frame.set_vexpand(True)
        self.canvas = BentoCanvasArea(self._on_canvas_changed, self._on_canvas_selected)
        canvas_frame.append(self.canvas)
        left_col.append(canvas_frame)

        # Barra de tarjetas rápidas debajo del canvas (permite seleccionar/activar ocultas)
        chips_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        chips_bar.add_css_class("fui-ed-panel")
        chips_title = Gtk.Label(label="TARJETAS:")
        chips_title.add_css_class("fui-ed-sec")
        chips_bar.append(chips_title)
        for cid in CARD_ORDER:
            btn = Gtk.Button(label=cid.upper())
            btn.connect("clicked", self._on_chip_clicked, cid)
            self.card_chips[cid] = btn
            chips_bar.append(btn)
        hint_lbl = Gtk.Label(label="Arrastrar cuerpo = mover tarjeta · bordes = tamaño · fondo = mover bloque", xalign=1.0)
        hint_lbl.add_css_class("fui-ed-hint")
        hint_lbl.set_hexpand(True)
        chips_bar.append(hint_lbl)
        left_col.append(chips_bar)
        mid.append(left_col)

        # Inspector derecho
        insp_scroll = Gtk.ScrolledWindow()
        insp_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        insp_scroll.set_size_request(340, -1)
        insp = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        insp_scroll.set_child(insp)
        mid.append(insp_scroll)

        # Sección 1: Tarjeta seleccionada
        card_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        card_box.add_css_class("fui-ed-panel")
        card_sec_hdr = Gtk.Label(label="◈ TARJETA SELECCIONADA", xalign=0.0)
        card_sec_hdr.add_css_class("fui-ed-sec")
        card_box.append(card_sec_hdr)

        self.card_combo = Gtk.DropDown.new_from_strings([f"{cid.upper()} · {CARD_META[cid]['name']}" for cid in CARD_ORDER])
        self.card_combo.connect("notify::selected", self._on_card_combo_changed)
        card_box.append(self.card_combo)

        vis_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        vis_lbl = Gtk.Label(label="Visible en Bento", xalign=0.0)
        vis_lbl.add_css_class("fui-ed-lbl")
        vis_lbl.set_hexpand(True)
        self.sw_card_vis = Gtk.Switch()
        self.sw_card_vis.connect("notify::active", self._on_inspector_changed)
        vis_row.append(vis_lbl)
        vis_row.append(self.sw_card_vis)
        card_box.append(vis_row)

        self.spin_col = self._make_spin(0, BENTO_COLS - 4, 1)
        self.spin_row = self._make_spin(0, BENTO_MAX_ROWS - 1, 1)
        self.spin_cspan = self._make_spin(4, BENTO_COLS, 1)
        self.spin_rspan = self._make_spin(1, 6, 1)
        self.spin_minh = self._make_spin(0, 520, 10)

        card_box.append(self._labeled_row(f"Columna (0–{BENTO_COLS - 4}):", self.spin_col))
        card_box.append(self._labeled_row(f"Fila (0–{BENTO_MAX_ROWS - 1}):", self.spin_row))

        self.lbl_px_width = Gtk.Label(label="≈ -- px", xalign=1.0)
        self.lbl_px_width.add_css_class("fui-ed-hint")
        w_row = self._labeled_row("Ancho (cols):", self.spin_cspan)
        w_row.append(self.lbl_px_width)
        card_box.append(w_row)

        card_box.append(self._labeled_row("Alto (filas):", self.spin_rspan))

        h_row = self._labeled_row("Alto mín (px):", self.spin_minh)
        btn_auto_h = Gtk.Button(label="Auto")
        btn_auto_h.add_css_class("fui-ed-btn")
        btn_auto_h.connect("clicked", self._on_auto_height_clicked)
        h_row.append(btn_auto_h)
        card_box.append(h_row)

        snap_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        for lbl_s, mode_s in (("← Izq", "left"), ("↔ Centro", "center"), ("Der →", "right")):
            sb = Gtk.Button(label=lbl_s)
            sb.add_css_class("fui-ed-btn")
            sb.set_hexpand(True)
            sb.connect("clicked", self._on_snap_card_h, mode_s)
            snap_row.append(sb)
        card_box.append(snap_row)
        insp.append(card_box)

        # Sección 2: Parámetros globales del bloque Bento
        glob_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        glob_box.add_css_class("fui-ed-panel")
        glob_hdr = Gtk.Label(label="◈ BLOQUE BENTO Y MONITOR", xalign=0.0)
        glob_hdr.add_css_class("fui-ed-sec")
        glob_box.append(glob_hdr)

        self.lbl_monitor_info = Gtk.Label(label="Pantalla: --", xalign=0.0)
        self.lbl_monitor_info.add_css_class("fui-ed-hint")
        glob_box.append(self.lbl_monitor_info)

        show_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        show_lbl = Gtk.Label(label="Mostrar widgets", xalign=0.0)
        show_lbl.add_css_class("fui-ed-lbl")
        show_lbl.set_hexpand(True)
        self.sw_show_all = Gtk.Switch()
        self.sw_show_all.connect("notify::active", self._on_global_changed)
        show_row.append(show_lbl)
        show_row.append(self.sw_show_all)
        glob_box.append(show_row)

        full_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        full_lbl = Gtk.Label(label="Ancho completo (100%)", xalign=0.0)
        full_lbl.add_css_class("fui-ed-lbl")
        full_lbl.set_hexpand(True)
        self.sw_full_width = Gtk.Switch()
        self.sw_full_width.connect("notify::active", self._on_global_changed)
        full_row.append(full_lbl)
        full_row.append(self.sw_full_width)
        glob_box.append(full_row)

        self.pos_combo = Gtk.DropDown.new_from_strings(["Derecha", "Izquierda"])
        self.pos_combo.connect("notify::selected", self._on_global_changed)
        glob_box.append(self._labeled_row("Anclaje horizontal:", self.pos_combo))

        self._mon_choices = ["secondary", "primary", "all"] + [
            m["name"] for m in self.monitors_meta if m["name"] not in ("secondary", "primary", "all")
        ]
        mon_labels = ["Secundario", "Primario", "Todos"] + self._mon_choices[3:]
        self.mon_combo = Gtk.DropDown.new_from_strings(mon_labels)
        self.mon_combo.connect("notify::selected", self._on_global_changed)
        glob_box.append(self._labeled_row("Monitor:", self.mon_combo))

        self.spin_margin_x = self._make_spin(0, 4000, 2)
        self.spin_margin_y = self._make_spin(0, 4000, 2)
        glob_box.append(self._labeled_row("Margen X (px):", self.spin_margin_x))
        glob_box.append(self._labeled_row("Margen Y (px):", self.spin_margin_y))

        self.spin_maxw = self._make_spin(BENTO_MAX_WIDTH_MIN, BENTO_MAX_WIDTH_MAX, 16)
        self.spin_gap = self._make_spin(4, 24, 1)
        glob_box.append(self._labeled_row("Ancho máx (px):", self.spin_maxw))
        glob_box.append(self._labeled_row("Gap (px):", self.spin_gap))
        pos_hint = Gtk.Label(
            label="Arrastrá el fondo del monitor para mover el bloque a cualquier posición.",
            xalign=0.0,
        )
        pos_hint.add_css_class("fui-ed-hint")
        pos_hint.set_wrap(True)
        glob_box.append(pos_hint)

        op_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        op_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        op_lbl = Gtk.Label(label="Opacidad:", xalign=0.0)
        op_lbl.add_css_class("fui-ed-lbl")
        self.scale_opacity = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 60, 100, 1)
        self.scale_opacity.set_digits(0)
        self.scale_opacity.set_draw_value(False)
        self.scale_opacity.set_increments(1, 5)
        self.scale_opacity.set_hexpand(True)
        self.scale_opacity.connect("value-changed", self._on_opacity_changed)
        self.lbl_opacity_val = Gtk.Label(label=f"{round(WIDGET_OPACITY_DEFAULT * 100)}%", xalign=1.0)
        self.lbl_opacity_val.add_css_class("fui-ed-sec")
        self.lbl_opacity_val.set_width_chars(4)
        op_row.append(op_lbl)
        op_row.append(self.scale_opacity)
        op_row.append(self.lbl_opacity_val)
        op_hint = Gtk.Label(label="Mín. 60% para mantener contraste legible", xalign=0.0)
        op_hint.add_css_class("fui-ed-hint")
        op_box.append(op_row)
        op_box.append(op_hint)
        glob_box.append(op_box)
        insp.append(glob_box)

        # ------------------------------------------------------------------
        # Pie de acciones: estado + Restaurar + Aplicar en vivo + Guardar
        # ------------------------------------------------------------------
        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        footer.add_css_class("fui-ed-footer")
        self.status_lbl = Gtk.Label(label="Listo", xalign=0.0)
        self.status_lbl.add_css_class("fui-ed-status")
        self.status_lbl.set_hexpand(True)
        footer.append(self.status_lbl)

        btn_reset = Gtk.Button(label="Restaurar")
        btn_reset.add_css_class("fui-ed-btn")
        btn_reset.connect("clicked", self._on_reset_clicked)
        footer.append(btn_reset)

        btn_apply = Gtk.Button(label="Aplicar en vivo")
        btn_apply.add_css_class("fui-ed-btn-emerald")
        btn_apply.connect("clicked", self._on_apply_live)
        footer.append(btn_apply)

        btn_save = Gtk.Button(label="Guardar y Cerrar")
        btn_save.add_css_class("fui-ed-btn-primary")
        btn_save.connect("clicked", self._on_save_close)
        footer.append(btn_save)
        root.append(footer)

        self._sync_ui_from_cfg()

    def _make_spin(self, vmin: int, vmax: int, step: int) -> Gtk.SpinButton:
        sp = Gtk.SpinButton.new_with_range(vmin, vmax, step)
        sp.set_digits(0)
        sp.set_numeric(True)
        sp.connect("value-changed", self._on_spin_changed)
        return sp

    @staticmethod
    def _labeled_row(label: str, widget: Gtk.Widget) -> Gtk.Box:
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        lbl = Gtk.Label(label=label, xalign=0.0)
        lbl.add_css_class("fui-ed-lbl")
        lbl.set_hexpand(True)
        box.append(lbl)
        box.append(widget)
        return box

    def _target_monitor_dims(self) -> tuple[int, int, str]:
        pref = str(self.cfg.get("desktopWidgetsMonitor") or "secondary")
        if not self.monitors_meta:
            return 1920, 1080, "MONITOR"
        primary = next((m for m in self.monitors_meta if m["x"] == 0 and m["y"] == 0), self.monitors_meta[0])
        if pref == "primary":
            m = primary
        elif pref == "secondary":
            m = next((x for x in self.monitors_meta if x is not primary), primary)
        elif pref == "all":
            m = primary
        else:
            m = next((x for x in self.monitors_meta if x["name"] == pref), primary)
        return int(m["w"]), int(m["h"]), str(m["name"])

    def _sync_ui_from_cfg(self) -> None:
        self._syncing_ui = True
        try:
            idx = CARD_ORDER.index(self.selected_id) if self.selected_id in CARD_ORDER else 0
            self.card_combo.set_selected(idx)
            sp = self.cfg["bentoCards"][self.selected_id]
            self.sw_card_vis.set_active(bool(sp.get("visible", True)))

            cspan = int(sp["colSpan"])
            self.spin_col.set_range(0, max(0, BENTO_COLS - cspan))
            self.spin_col.set_value(int(sp["col"]))
            self.spin_row.set_value(int(sp["row"]))
            self.spin_cspan.set_value(cspan)
            self.spin_rspan.set_value(int(sp["rowSpan"]))
            self.spin_minh.set_value(int(sp.get("minHeight") or 0))

            max_w = int(self.cfg.get("bentoMaxWidth") or 1152)
            gap = int(self.cfg.get("bentoGap") or 8)
            full_w = bool(self.cfg.get("bentoFullWidth", True))

            self.sw_show_all.set_active(bool(self.cfg.get("showDesktopWidgets", False)))
            self.sw_full_width.set_active(full_w)
            pos = str(self.cfg.get("desktopWidgetsPosition") or "right").lower()
            self.pos_combo.set_selected(1 if pos == "left" else 0)
            mon_pref = str(self.cfg.get("desktopWidgetsMonitor") or "secondary")
            mon_idx = self._mon_choices.index(mon_pref) if mon_pref in self._mon_choices else 0
            self.mon_combo.set_selected(mon_idx)

            mw, mh, mname = self._target_monitor_dims()
            max_w_cap = max(BENTO_MAX_WIDTH_MIN, min(BENTO_MAX_WIDTH_MAX, mw))
            self.spin_maxw.set_range(BENTO_MAX_WIDTH_MIN, max_w_cap)
            self.spin_maxw.set_sensitive(True)
            self.spin_margin_x.set_sensitive(not full_w)
            self.pos_combo.set_sensitive(not full_w)
            if full_w:
                eff_w = max(320, mw)
                margin_x = 0
            else:
                max_w = min(max_w, max_w_cap)
                eff_w = max_w
                margin_x = min(int(self.cfg.get("desktopWidgetsMarginX") or 0), max(0, mw - max_w))

            col_w = (eff_w - (BENTO_COLS - 1) * gap) / float(BENTO_COLS)
            px_w = round(cspan * col_w + max(0, cspan - 1) * gap)
            self.lbl_px_width.set_text(f"≈ {px_w}px")

            row_h = bento_row_heights(self.cfg["bentoCards"], float(gap))
            block_h = sum(row_h) + gap * max(0, len(row_h) - 1)
            self.spin_margin_x.set_range(0, max(0, mw - eff_w))
            self.spin_margin_x.set_value(margin_x)
            y_min = widget_margin_y_min()
            y_bot = widget_margin_y_bottom()
            self.spin_margin_y.set_range(y_min, max(y_min, int(mh - block_h - y_bot)))
            self.spin_margin_y.set_value(int(self.cfg.get("desktopWidgetsMarginY") or WIDGET_MARGIN_Y_DEFAULT))
            self.spin_maxw.set_value(min(eff_w, max_w_cap))
            self.spin_gap.set_value(gap)
            self.lbl_monitor_info.set_text(f"Pantalla detectada: {mname} · {mw}×{mh} px")
            op_pct = round(clamp_widget_opacity(self.cfg.get("widgetOpacity")) * 100)
            self.scale_opacity.set_value(op_pct)
            self.lbl_opacity_val.set_text(f"{op_pct}%")

            for cid, btn in self.card_chips.items():
                vis = bool(self.cfg["bentoCards"][cid].get("visible", True))
                btn.remove_css_class("fui-ed-chip-on")
                btn.remove_css_class("fui-ed-chip-off")
                btn.add_css_class("fui-ed-chip-on" if vis else "fui-ed-chip-off")
                mark = "▸ " if cid == self.selected_id else ""
                eye = "●" if vis else "○"
                btn.set_label(f"{mark}{eye} {cid.upper()}")

            self.canvas.set_state(self.cfg, self.selected_id, mw, mh, mname)
            self._update_overlap_status()
        finally:
            self._syncing_ui = False

    def _update_overlap_status(self) -> None:
        overlaps = _card_overlaps(self.cfg["bentoCards"])
        self.status_lbl.remove_css_class("ok")
        self.status_lbl.remove_css_class("warn")
        if overlaps:
            names = ", ".join(c.upper() for c in CARD_ORDER if c in overlaps)
            self.status_lbl.set_text(f"Aviso: tarjetas solapadas ({names})")
            self.status_lbl.add_css_class("warn")
        else:
            self.status_lbl.set_text("Distribución lista (sin solapamientos)")
            self.status_lbl.add_css_class("ok")

    def _on_canvas_selected(self, cid: str) -> None:
        self.selected_id = cid
        self._sync_ui_from_cfg()

    def _on_canvas_changed(self) -> None:
        self._sync_ui_from_cfg()

    def _on_chip_clicked(self, _btn: Gtk.Button, cid: str) -> None:
        if self.selected_id == cid:
            sp = self.cfg["bentoCards"][cid]
            sp["visible"] = not bool(sp.get("visible", True))
        else:
            self.selected_id = cid
            if not bool(self.cfg["bentoCards"][cid].get("visible", True)):
                self.cfg["bentoCards"][cid]["visible"] = True
        self._sync_ui_from_cfg()

    def _on_card_combo_changed(self, combo: Gtk.DropDown, _pspec: Any) -> None:
        if self._syncing_ui:
            return
        idx = int(combo.get_selected())
        if 0 <= idx < len(CARD_ORDER):
            self.selected_id = CARD_ORDER[idx]
            self._sync_ui_from_cfg()

    def _on_spin_changed(self, spin: Gtk.SpinButton) -> None:
        if self._syncing_ui:
            return
        if spin is self.spin_maxw:
            mw, _mh, _mname = self._target_monitor_dims()
            val = int(self.spin_maxw.get_value())
            self.cfg["bentoMaxWidth"] = val
            self.cfg["bentoFullWidth"] = val >= mw
        elif spin is self.spin_gap:
            self.cfg["bentoGap"] = int(self.spin_gap.get_value())
        elif spin in (self.spin_margin_x, self.spin_margin_y):
            self.cfg["desktopWidgetsMarginX"] = int(self.spin_margin_x.get_value())
            self.cfg["desktopWidgetsMarginY"] = int(self.spin_margin_y.get_value())
        else:
            sp = self.cfg["bentoCards"][self.selected_id]
            cspan = max(4, min(BENTO_COLS, int(self.spin_cspan.get_value())))
            col = max(0, min(BENTO_COLS - cspan, int(self.spin_col.get_value())))
            row = max(0, min(BENTO_MAX_ROWS - 1, int(self.spin_row.get_value())))
            rspan = max(1, min(6, int(self.spin_rspan.get_value())))
            mh = int(self.spin_minh.get_value())
            sp["col"] = col
            sp["colSpan"] = cspan
            sp["row"] = row
            sp["rowSpan"] = rspan
            sp["minHeight"] = 0 if mh <= 0 else max(70, min(520, mh))
        self._sync_ui_from_cfg()

    def _on_inspector_changed(self, *_args: Any) -> None:
        if self._syncing_ui:
            return
        self.cfg["bentoCards"][self.selected_id]["visible"] = bool(self.sw_card_vis.get_active())
        self._sync_ui_from_cfg()

    def _on_opacity_changed(self, scale: Gtk.Scale) -> None:
        if self._syncing_ui:
            return
        op_pct = max(round(WIDGET_OPACITY_MIN * 100), min(100, int(round(scale.get_value()))))
        self.cfg["widgetOpacity"] = round(op_pct / 100.0, 2)
        self.lbl_opacity_val.set_text(f"{op_pct}%")
        self.canvas.queue_draw()

    def _on_global_changed(self, *_args: Any) -> None:
        if self._syncing_ui:
            return
        self.cfg["showDesktopWidgets"] = bool(self.sw_show_all.get_active())
        self.cfg["bentoFullWidth"] = bool(self.sw_full_width.get_active())
        self.cfg["desktopWidgetsPosition"] = "left" if int(self.pos_combo.get_selected()) == 1 else "right"
        mon_idx = int(self.mon_combo.get_selected())
        if 0 <= mon_idx < len(self._mon_choices):
            self.cfg["desktopWidgetsMonitor"] = self._mon_choices[mon_idx]
        self._sync_ui_from_cfg()

    def _on_auto_height_clicked(self, _btn: Gtk.Button) -> None:
        self.cfg["bentoCards"][self.selected_id]["minHeight"] = 0
        self._sync_ui_from_cfg()

    def _on_snap_card_h(self, _btn: Gtk.Button, align_mode: str) -> None:
        sp = self.cfg["bentoCards"][self.selected_id]
        cspan = int(sp["colSpan"])
        if align_mode == "left":
            sp["col"] = 0
        elif align_mode == "right":
            sp["col"] = max(0, BENTO_COLS - cspan)
        else:
            sp["col"] = max(0, (BENTO_COLS - cspan) // 2)
        self._sync_ui_from_cfg()

    def _on_mirror_clicked(self, _btn: Gtk.Button) -> None:
        self.cfg["bentoCards"] = mirror_bento_cards(self.cfg["bentoCards"])
        self._sync_ui_from_cfg()

    def _on_apply_preset(self, _btn: Gtk.Button, preset_id: str) -> None:
        align_left = (
            not bool(self.cfg.get("bentoFullWidth", True))
            and str(self.cfg.get("desktopWidgetsPosition") or "right").lower() == "left"
        )
        self.cfg["bentoCards"] = default_bento_cards(align_left=align_left, preset=preset_id)
        self._sync_ui_from_cfg()

    def _on_reset_clicked(self, _btn: Gtk.Button) -> None:
        self.cfg["showDesktopWidgets"] = True
        self.cfg["desktopWidgetsMonitor"] = "secondary"
        self.cfg["desktopWidgetsPosition"] = "right"
        self.cfg["desktopWidgetsLayout"] = "bento"
        self.cfg["alertsEnabled"] = True
        self.cfg["bentoFullWidth"] = True
        self.cfg["bentoCols"] = BENTO_COLS
        self.cfg["bentoMaxWidth"] = 1152
        self.cfg["bentoGap"] = 8
        self.cfg["desktopWidgetsMarginX"] = WIDGET_MARGIN_X_DEFAULT
        self.cfg["desktopWidgetsMarginY"] = WIDGET_MARGIN_Y_DEFAULT
        self.cfg["widgetOpacity"] = WIDGET_OPACITY_DEFAULT
        self.cfg["bentoCards"] = default_bento_cards(align_left=False, preset="asym_5r")
        self._sync_ui_from_cfg()

    def _persist_and_signal(self) -> str:
        saved = save_widgets_config(
            {
                "showDesktopWidgets": bool(self.cfg.get("showDesktopWidgets", False)),
                "desktopWidgetsMonitor": str(self.cfg.get("desktopWidgetsMonitor") or "secondary"),
                "desktopWidgetsPosition": str(self.cfg.get("desktopWidgetsPosition") or "right"),
                "desktopWidgetsLayout": "bento",
                "bentoFullWidth": bool(self.cfg.get("bentoFullWidth", True)),
                "bentoCols": BENTO_COLS,
                "bentoMaxWidth": int(self.cfg.get("bentoMaxWidth") or 1152),
                "bentoGap": int(self.cfg.get("bentoGap") or 8),
                "desktopWidgetsMarginX": int(self.cfg.get("desktopWidgetsMarginX") or 0),
                "desktopWidgetsMarginY": int(self.cfg.get("desktopWidgetsMarginY") or 0),
                "widgetOpacity": clamp_widget_opacity(self.cfg.get("widgetOpacity")),
                "bentoCards": self.cfg["bentoCards"],
            }
        )
        self.cfg = saved
        _ok, msg = signal_running_daemon_or_start(start_if_missing=bool(saved.get("showDesktopWidgets", False)))
        return msg

    def _on_apply_live(self, _btn: Gtk.Button) -> None:
        msg = self._persist_and_signal()
        self.status_lbl.remove_css_class("warn")
        self.status_lbl.add_css_class("ok")
        self.status_lbl.set_text(msg)

    def _on_save_close(self, _btn: Gtk.Button) -> None:
        self._persist_and_signal()
        self.close()


class BentoLayoutEditorApp(Gtk.Application):
    def __init__(self) -> None:
        super().__init__(application_id="dev.dotfiles.hypr.BentoLayoutEditor")
        self.win: BentoLayoutEditorWindow | None = None

    def do_activate(self) -> None:
        if self.win is not None:
            self.win.present()
            return
        apply_active_palette()
        provider = Gtk.CssProvider()
        css = build_widget_css(PALETTE) + "\n" + build_editor_css(PALETTE)
        if hasattr(provider, "load_from_string"):
            provider.load_from_string(css)
        else:
            provider.load_from_data(css.encode("utf-8"))
        dpy = Gdk.Display.get_default()
        if dpy is not None:
            Gtk.StyleContext.add_provider_for_display(
                dpy, provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
            )
        self.win = BentoLayoutEditorWindow(self)
        self.win.present()


def acquire_single_instance(skip_lock: bool) -> Any:
    if skip_lock:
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
    parser = argparse.ArgumentParser(description="Widgets de escritorio GTK4 FUI para Waybar / init-dark")
    parser.add_argument("--preview", action="store_true", help="Abre una ventana normal para vista previa sin layer-shell")
    parser.add_argument("--edit-layout", action="store_true", help="Abre el editor visual interactivo de tarjetas Bento")
    parser.add_argument("--alerts-only", action="store_true", help="Ejecuta solo caché /dev/shm + alertas SwayNC")
    parser.add_argument("--interval", type=float, default=2.0, help="Intervalo en segundos (default: 2.0)")
    args = parser.parse_args()

    if args.edit_layout:
        return BentoLayoutEditorApp().run(None)

    lock_fd = acquire_single_instance(args.preview)
    try:
        if args.alerts_only or (not args.preview and not HAS_LAYER_SHELL):
            if not args.alerts_only and not HAS_LAYER_SHELL:
                sys.stderr.write(
                    "desktop-widgets-gtk: falta 'gir1.2-gtk4layershell-1.0'; "
                    "ejecutando caché /dev/shm + alertas SwayNC sin overlay.\n"
                )
                try:
                    subprocess.Popen(
                        [
                            "notify-send",
                            "-a",
                            "Sistema",
                            "-u",
                            "normal",
                            "-t",
                            "9000",
                            "Widgets de escritorio desactivados",
                            "Falta gir1.2-gtk4layershell-1.0. Instalalo con "
                            "'make hyprland' y reiniciá con 'devctl refresh'.",
                        ],
                        stdin=subprocess.DEVNULL,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                except OSError:
                    pass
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
