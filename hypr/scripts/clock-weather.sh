#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/clock-weather.sh - Reloj unificado con temperatura y tooltip de clima.
#
# Emite JSON para el módulo `custom/clock` de Waybar:
#   - Barra   : fecha compacta estilo main ("jue 03 dic · 16:25") + clima ("󰖙 24°C")
#   - Tooltip : fecha completa en español + resumen meteorológico actual
#
# La lectura en barra usa la caché local de weather.sh sin bloquear por red y
# dispara una actualización en segundo plano cuando caduca (TTL 15 min, con
# cooldown de 60 s ante falta de red).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
WEATHER_SH="$SCRIPT_DIR/weather.sh"

exec python3 - "$WEATHER_SH" "${1:-}" <<'PY'
import datetime
import json
import os
import shlex
import subprocess
import sys
import time
from pathlib import Path

WEATHER_SH = sys.argv[1]
HUD_MODE = "--hud" in sys.argv[2:]
CACHE_TTL = 900
STALE_TTL = 21600
RETRY_COOLDOWN = 60

XDG_CACHE = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
WEATHER_CACHE = XDG_CACHE / "hypr" / "weather.json"
REFRESH_STAMP = RUNTIME_DIR / "hypr-weather-refresh.stamp"

DAYS_SHORT = ("lun", "mar", "mié", "jue", "vie", "sáb", "dom")
DAYS_FULL = ("Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo")
MONTHS_SHORT = ("ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic")
MONTHS_FULL = (
    "enero", "febrero", "marzo", "abril", "mayo", "junio",
    "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
)


def read_weather_cache():
    try:
        with open(WEATHER_CACHE, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def trigger_async_refresh(now):
    if not os.path.isfile(WEATHER_SH):
        return False

    try:
        if REFRESH_STAMP.exists():
            last_try = float(REFRESH_STAMP.read_text(encoding="utf-8").strip() or "0")
            if (now - last_try) < RETRY_COOLDOWN:
                return False
    except Exception:
        pass

    try:
        REFRESH_STAMP.write_text(f"{int(now)}\n", encoding="utf-8")
    except Exception:
        pass

    cmd = f"{shlex.quote(WEATHER_SH)} >/dev/null 2>&1; pkill -RTMIN+10 waybar 2>/dev/null || true"
    try:
        subprocess.Popen(
            ["sh", "-c", cmd],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return True
    except Exception:
        return False


def main():
    now_ts = time.time()
    dt = datetime.datetime.now()

    wd_idx = dt.weekday()
    mon_idx = dt.month - 1

    if HUD_MODE:
        hud_date = f"{dt.day:02d} {MONTHS_SHORT[mon_idx].upper()}"
        hud_time = f"{dt.hour:02d}:{dt.minute:02d}"
        bar_date = (
            f"<span foreground='#98bec9'>{hud_date}</span>"
            f" <span foreground='#5c8291'>//</span> "
            f"<span foreground='#d8f3f8' weight='bold'>{hud_time}</span>"
        )
    else:
        bar_date = f"{DAYS_SHORT[wd_idx]} {dt.day:02d} {MONTHS_SHORT[mon_idx]} · {dt.hour:02d}:{dt.minute:02d}"
    full_date = f"{DAYS_FULL[wd_idx]}, {dt.day:02d} de {MONTHS_FULL[mon_idx]} de {dt.year} · {dt.hour:02d}:{dt.minute:02d}"

    cached = read_weather_cache()
    has_ok = bool(cached and cached.get("ok") is True and "tempC" in cached)
    age = (now_ts - float(cached.get("updatedAt") or 0)) if has_ok else CACHE_TTL + 1

    triggered = False
    if not has_ok or age >= CACHE_TTL:
        triggered = trigger_async_refresh(now_ts)

    if has_ok and age < STALE_TTL:
        temp_c = cached.get("tempC")
        feels = cached.get("feelsLikeC", temp_c)
        tmin = cached.get("minC", temp_c)
        tmax = cached.get("maxC", temp_c)
        humidity = cached.get("humidity", 0)
        wind = cached.get("windKmh", 0)
        cond = cached.get("condition", "Variable")
        glyph = cached.get("glyph", "󰖐")
        city = cached.get("city", "Local")
        is_stale = age >= CACHE_TTL
        stale_suffix = " · caché" if is_stale else ""

        if HUD_MODE:
            text = f"{bar_date}  <span foreground='#2de2e6'>{glyph} {temp_c}°C</span>"
        else:
            text = f"{bar_date}  {glyph} {temp_c}°C"
        tooltip_lines = [
            full_date,
            "",
            f"{glyph} {temp_c}°C · {cond} ({city}{stale_suffix})",
            f"Sensación: {feels}°C · Mín {tmin}°C / Máx {tmax}°C",
            f"Humedad: {humidity}% · Viento: {wind} km/h",
            "Click izq.: Calendario · Click der.: Actualizar clima",
        ]
        cls = "stale" if is_stale else "ok"
    else:
        text = bar_date
        status_line = "Clima: consultando..." if triggered else "Clima: sin conexión"
        tooltip_lines = [
            full_date,
            "",
            status_line,
            "Click izq.: Calendario · Click der.: Reintentar clima",
        ]
        cls = "offline"

    print(
        json.dumps(
            {
                "text": text,
                "tooltip": "\n".join(tooltip_lines),
                "class": cls,
            },
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()
PY
