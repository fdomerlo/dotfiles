#!/usr/bin/env bash
# ==============================================================================
# hypr/scripts/weather.sh - Sonda de clima ligera para Waybar / Hyprland.
#
# Consulta Open-Meteo (con geocoding/geo-IP automático y fallback a wttr.in),
# cachea resultados localmente en ${XDG_CACHE_HOME:-$HOME/.cache}/hypr/
# y soporta overrides opcionales en ~/.config/hypr/weather.json (o
# ~/.config/quickshell/local.json):
#   - weatherLat / weatherLon (+ weatherCity opcional)
#   - weatherLocation (nombre de ciudad)
#
# Uso:
#   weather.sh [--force]
# ==============================================================================
set -euo pipefail

FORCE=0
if [ "${1:-}" = "--force" ]; then
    FORCE=1
fi

exec python3 - "$FORCE" <<'PY'
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

FORCE = len(sys.argv) > 1 and sys.argv[1] == "1"
CACHE_TTL = 900       # 15 minutos
STALE_TTL = 21600     # 6 horas de fallback sin red
GEO_TTL = 21600       # 6 horas para geo-IP
TIMEOUT = 6
USER_AGENT = "dotfiles-hypr-weather/1.0"

XDG_CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
XDG_CACHE = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
CONFIG_PATHS = (
    XDG_CONFIG / "hypr" / "weather.json",
    XDG_CONFIG / "quickshell" / "local.json",
)
CACHE_DIR = XDG_CACHE / "hypr"
WEATHER_CACHE = CACHE_DIR / "weather.json"
GEO_CACHE = CACHE_DIR / "weather-geo.json"

WMO_MAP = {
    0: ("Despejado", "󰖙", "󰖔"),
    1: ("Mayormente despejado", "󰖙", "󰖔"),
    2: ("Parcialmente nublado", "󰖕", "󰼱"),
    3: ("Nublado", "󰖐", "󰖐"),
    45: ("Niebla", "󰖑", "󰖑"),
    48: ("Niebla", "󰖑", "󰖑"),
    51: ("Llovizna", "󰖗", "󰖗"),
    53: ("Llovizna", "󰖗", "󰖗"),
    55: ("Llovizna", "󰖗", "󰖗"),
    56: ("Llovizna helada", "󰖗", "󰖗"),
    57: ("Llovizna helada", "󰖗", "󰖗"),
    61: ("Lluvia ligera", "󰖗", "󰖗"),
    63: ("Lluvia", "󰖗", "󰖗"),
    65: ("Lluvia intensa", "󰖖", "󰖖"),
    66: ("Lluvia helada", "󰖖", "󰖖"),
    67: ("Lluvia helada", "󰖖", "󰖖"),
    71: ("Nieve", "󰖘", "󰖘"),
    73: ("Nieve", "󰖘", "󰖘"),
    75: ("Nieve", "󰖘", "󰖘"),
    77: ("Nieve", "󰖘", "󰖘"),
    80: ("Chaparrones", "󰖖", "󰖖"),
    81: ("Chaparrones", "󰖖", "󰖖"),
    82: ("Chaparrones", "󰖖", "󰖖"),
    85: ("Nevadas", "󰖘", "󰖘"),
    86: ("Nevadas", "󰖘", "󰖘"),
    95: ("Tormenta", "󰖓", "󰖓"),
    96: ("Tormenta con granizo", "󰙾", "󰙾"),
    99: ("Tormenta con granizo", "󰙾", "󰙾"),
}

WTTR_WMO_MAP = {
    113: 0,
    116: 2,
    119: 3,
    122: 3,
    143: 45,
    176: 61,
    179: 71,
    182: 66,
    185: 56,
    200: 95,
    227: 73,
    230: 75,
    248: 45,
    260: 48,
    263: 51,
    266: 51,
    281: 56,
    284: 57,
    293: 61,
    296: 61,
    299: 63,
    302: 63,
    305: 65,
    308: 65,
    311: 66,
    314: 67,
    317: 66,
    320: 71,
    323: 71,
    326: 71,
    329: 73,
    332: 73,
    335: 75,
    338: 75,
    350: 77,
    353: 80,
    356: 81,
    359: 82,
    362: 66,
    365: 67,
    368: 85,
    371: 86,
    374: 96,
    377: 96,
    386: 95,
    389: 95,
    392: 95,
    395: 95,
}


def map_wmo(code, is_day):
    entry = WMO_MAP.get(code)
    if entry is None:
        return "Variable", "󰖐"
    cond, day_glyph, night_glyph = entry
    return cond, (day_glyph if is_day else night_glyph)


def read_json(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def write_json_atomic(path, payload):
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(path.name + ".tmp")
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, path)
    except Exception:
        pass


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        return json.loads(resp.read().decode("utf-8"))


def load_config():
    cfg = {}
    for path in CONFIG_PATHS:
        data = read_json(path)
        if data:
            cfg = data
            break

    lat = cfg.get("weatherLat")
    lon = cfg.get("weatherLon")
    city = str(cfg.get("weatherCity") or "").strip()
    loc = str(cfg.get("weatherLocation") or "").strip()

    if isinstance(lat, (int, float)) and isinstance(lon, (int, float)):
        key = f"coords:{float(lat):.4f},{float(lon):.4f}:{city}"
        return {"mode": "coords", "lat": float(lat), "lon": float(lon), "city": city or "Local", "key": key}
    if loc:
        return {"mode": "location", "location": loc, "key": f"loc:{loc}"}
    return {"mode": "auto", "key": "auto"}


def resolve_geo(cfg, now):
    if cfg["mode"] == "coords":
        return cfg["lat"], cfg["lon"], cfg["city"]

    cached = read_json(GEO_CACHE)
    if (
        not FORCE
        and cached
        and cached.get("configKey") == cfg["key"]
        and (now - float(cached.get("updatedAt") or 0)) < GEO_TTL
        and isinstance(cached.get("lat"), (int, float))
        and isinstance(cached.get("lon"), (int, float))
    ):
        return float(cached["lat"]), float(cached["lon"]), str(cached.get("city") or "Local")

    lat = lon = None
    city = ""

    if cfg["mode"] == "location":
        q = urllib.parse.quote(cfg["location"])
        data = fetch_json(
            f"https://geocoding-api.open-meteo.com/v1/search?name={q}&count=1&language=es&format=json"
        )
        results = data.get("results") if isinstance(data, dict) else None
        if results and isinstance(results, list):
            first = results[0]
            lat = float(first["latitude"])
            lon = float(first["longitude"])
            city = str(first.get("name") or cfg["location"]).strip()
    else:
        try:
            data = fetch_json("https://ipwho.is/?fields=success,city,latitude,longitude")
            if isinstance(data, dict) and data.get("success") is not False:
                lat = float(data["latitude"])
                lon = float(data["longitude"])
                city = str(data.get("city") or "").strip()
        except Exception:
            lat = lon = None

        if lat is None or lon is None:
            data = fetch_json("https://get.geojs.io/v1/ip/geo.json")
            if isinstance(data, dict):
                lat = float(data["latitude"])
                lon = float(data["longitude"])
                city = str(data.get("city") or "").strip()

    if lat is None or lon is None:
        raise RuntimeError("No se pudo resolver la ubicación")

    city = city or "Local"
    write_json_atomic(
        GEO_CACHE,
        {"configKey": cfg["key"], "lat": lat, "lon": lon, "city": city, "updatedAt": now},
    )
    return lat, lon, city


def _hhmm_from_iso(val):
    s = str(val or "").strip()
    if "T" in s:
        s = s.split("T", 1)[1]
    return s[:5] if len(s) >= 5 and s[2] == ":" else ""


def _hhmm_from_ampm(val):
    s = str(val or "").strip().upper()
    try:
        parts = s.split()
        hh, mm = [int(x) for x in parts[0].split(":")[:2]]
        if len(parts) > 1:
            if parts[1] == "PM" and hh != 12:
                hh += 12
            elif parts[1] == "AM" and hh == 12:
                hh = 0
        return f"{hh:02d}:{mm:02d}"
    except Exception:
        return ""


def fetch_open_meteo(lat, lon, city, now):
    url = (
        f"https://api.open-meteo.com/v1/forecast?latitude={lat:.4f}&longitude={lon:.4f}"
        "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m,pressure_msl"
        "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
        "&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_probability_max"
        "&timezone=auto&forecast_days=2"
    )
    data = fetch_json(url)
    cur = data["current"]
    daily = data.get("daily") or {}
    hourly_raw = data.get("hourly") or {}
    tmax = daily.get("temperature_2m_max") or [cur["temperature_2m"]]
    tmin = daily.get("temperature_2m_min") or [cur["temperature_2m"]]
    sunrise_list = daily.get("sunrise") or []
    sunset_list = daily.get("sunset") or []
    uv_list = daily.get("uv_index_max") or []
    precip_day_list = daily.get("precipitation_probability_max") or []

    is_day = bool(int(cur.get("is_day", 1)))
    code = int(cur.get("weather_code", -1))
    cond, glyph = map_wmo(code, is_day)

    pressure_val = cur.get("pressure_msl")
    pressure_hpa = round(float(pressure_val)) if pressure_val is not None else -1
    uv_index = round(float(uv_list[0])) if uv_list and uv_list[0] is not None else -1
    precip_prob = round(float(precip_day_list[0])) if precip_day_list and precip_day_list[0] is not None else -1

    h_times = hourly_raw.get("time") or []
    h_temps = hourly_raw.get("temperature_2m") or []
    h_codes = hourly_raw.get("weather_code") or []
    h_precips = hourly_raw.get("precipitation_probability") or []
    h_is_day = hourly_raw.get("is_day") or []
    cur_time = str(cur.get("time") or "")
    start_idx = 0
    for idx, ts in enumerate(h_times):
        if str(ts) > cur_time:
            start_idx = idx
            break
    hourly = []
    for offset in (0, 2, 4, 6, 8):
        idx = start_idx + offset
        if idx >= len(h_times) or idx >= len(h_temps):
            break
        hc = int(h_codes[idx]) if idx < len(h_codes) and h_codes[idx] is not None else -1
        hd = bool(int(h_is_day[idx])) if idx < len(h_is_day) and h_is_day[idx] is not None else True
        _, hglyph = map_wmo(hc, hd)
        hp = round(float(h_precips[idx])) if idx < len(h_precips) and h_precips[idx] is not None else 0
        hourly.append({
            "time": _hhmm_from_iso(h_times[idx]),
            "tempC": round(float(h_temps[idx])),
            "glyph": hglyph,
            "precipProb": max(0, min(100, hp)),
        })

    return {
        "ok": True,
        "stale": False,
        "tempC": round(float(cur["temperature_2m"])),
        "feelsLikeC": round(float(cur.get("apparent_temperature", cur["temperature_2m"]))),
        "minC": round(float(tmin[0])),
        "maxC": round(float(tmax[0])),
        "humidity": round(float(cur.get("relative_humidity_2m", 0))),
        "windKmh": round(float(cur.get("wind_speed_10m", 0))),
        "precipProb": precip_prob,
        "pressureHpa": pressure_hpa,
        "uvIndex": uv_index,
        "sunrise": _hhmm_from_iso(sunrise_list[0]) if sunrise_list else "",
        "sunset": _hhmm_from_iso(sunset_list[0]) if sunset_list else "",
        "hourly": hourly,
        "condition": cond,
        "glyph": glyph,
        "isDay": is_day,
        "city": city,
        "updatedAt": int(now),
    }


def fetch_wttr(cfg, now):
    loc = ""
    fallback_city = "Local"
    if cfg["mode"] == "location":
        loc = urllib.parse.quote(cfg["location"])
        fallback_city = cfg["location"]
    elif cfg["mode"] == "coords":
        loc = f"{cfg['lat']:.4f},{cfg['lon']:.4f}"
        fallback_city = cfg["city"]

    data = fetch_json(f"https://wttr.in/{loc}?format=j1&lang=es")
    cur = data["current_condition"][0]
    day = (data.get("weather") or [{}])[0]
    area = (data.get("nearest_area") or [{}])[0]
    area_names = area.get("areaName") or [{}]
    city = str(area_names[0].get("value") or fallback_city).strip()
    if cfg["mode"] == "coords" and cfg["city"] != "Local":
        city = cfg["city"]

    wttr_code = int(cur.get("weatherCode", -1))
    wmo_code = WTTR_WMO_MAP.get(wttr_code, -1)
    cond, glyph = map_wmo(wmo_code, True)
    lang_es = cur.get("lang_es") or []
    if lang_es and isinstance(lang_es, list) and lang_es[0].get("value"):
        cond = str(lang_es[0]["value"]).strip()

    temp_c = round(float(cur["temp_C"]))
    astro = (day.get("astronomy") or [{}])[0]
    sunrise = _hhmm_from_ampm(astro.get("sunrise"))
    sunset = _hhmm_from_ampm(astro.get("sunset"))
    pressure_raw = cur.get("pressure")
    pressure_hpa = round(float(pressure_raw)) if pressure_raw is not None else -1
    uv_raw = cur.get("uvIndex")
    uv_index = round(float(uv_raw)) if uv_raw is not None else -1

    hourly = []
    max_rain = -1
    cur_hour = time.localtime(now).tm_hour
    for d_idx, d_obj in enumerate((data.get("weather") or [])[:2]):
        for slot in (d_obj.get("hourly") or []):
            try:
                slot_hour = int(slot.get("time", "0")) // 100
            except Exception:
                continue
            rain = int(slot.get("chanceofrain", 0) or 0)
            if d_idx == 0 and rain > max_rain:
                max_rain = rain
            if d_idx == 0 and slot_hour <= cur_hour:
                continue
            if len(hourly) < 5:
                sc = WTTR_WMO_MAP.get(int(slot.get("weatherCode", -1)), -1)
                _, sg = map_wmo(sc, 6 <= slot_hour < 20)
                hourly.append({
                    "time": f"{slot_hour:02d}:00",
                    "tempC": round(float(slot.get("tempC", temp_c))),
                    "glyph": sg,
                    "precipProb": max(0, min(100, rain)),
                })

    return {
        "ok": True,
        "stale": False,
        "tempC": temp_c,
        "feelsLikeC": round(float(cur.get("FeelsLikeC", temp_c))),
        "minC": round(float(day.get("mintempC", temp_c))),
        "maxC": round(float(day.get("maxtempC", temp_c))),
        "humidity": round(float(cur.get("humidity", 0))),
        "windKmh": round(float(cur.get("windspeedKmph", 0))),
        "precipProb": max_rain,
        "pressureHpa": pressure_hpa,
        "uvIndex": uv_index,
        "sunrise": sunrise,
        "sunset": sunset,
        "hourly": hourly,
        "condition": cond,
        "glyph": glyph,
        "isDay": True,
        "city": city,
        "updatedAt": int(now),
    }


def main():
    now = time.time()
    cfg = load_config()
    cached = read_json(WEATHER_CACHE)

    if (
        not FORCE
        and cached
        and cached.get("ok") is True
        and cached.get("configKey") == cfg["key"]
        and (now - float(cached.get("updatedAt") or 0)) < CACHE_TTL
    ):
        out = dict(cached)
        out.pop("configKey", None)
        out["stale"] = False
        print(json.dumps(out, ensure_ascii=False))
        return

    payload = None
    try:
        lat, lon, city = resolve_geo(cfg, now)
        payload = fetch_open_meteo(lat, lon, city, now)
    except Exception:
        try:
            payload = fetch_wttr(cfg, now)
        except Exception:
            payload = None

    if payload is not None:
        to_cache = dict(payload)
        to_cache["configKey"] = cfg["key"]
        write_json_atomic(WEATHER_CACHE, to_cache)
        print(json.dumps(payload, ensure_ascii=False))
        return

    if (
        cached
        and cached.get("ok") is True
        and cached.get("configKey") == cfg["key"]
        and (now - float(cached.get("updatedAt") or 0)) < STALE_TTL
    ):
        out = dict(cached)
        out.pop("configKey", None)
        out["stale"] = True
        print(json.dumps(out, ensure_ascii=False))
        return

    print(json.dumps({"ok": False, "error": "Sin conexión"}, ensure_ascii=False))


if __name__ == "__main__":
    main()
PY
