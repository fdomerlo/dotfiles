#!/usr/bin/env python3
"""
Recolector unificado y residente de telemetría para Quickshell (~/.dotfiles).

Lee directamente /proc y /sys en memoria (sin lanzar subprocesos por tick para
CPU, RAM, PSI, vmstat, I/O de disco, red o sensores hwmon) y emite una línea
NDJSON por intervalo hacia stdout para ser consumida por SystemState.qml vía
SplitParser y por desktop-widgets-gtk.py.

Uso:
  telemetry-collector.py [--interval 2.0] [--once]
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import resource
import shutil
import signal
import socket
import subprocess
import sys
import time
from typing import Any

PAGE_SIZE_KB = resource.getpagesize() / 1024.0
try:
    CLK_TCK = float(os.sysconf("SC_CLK_TCK"))
except (OSError, ValueError):
    CLK_TCK = 100.0
VIRTUAL_NET_PREFIXES = (
    "lo",
    "veth",
    "docker",
    "podman",
    "br-",
    "virbr",
    "cni-",
    "flannel",
    "tap",
    "tun",
    "wg",
    "tailscale",
)
IGNORED_DISK_PREFIXES = ("loop", "ram", "zram", "dm-", "md", "sr", "fd")

_running = True


def _handle_sig(_signum: int, _frame: Any) -> None:
    global _running
    _running = False


signal.signal(signal.SIGTERM, _handle_sig)
signal.signal(signal.SIGINT, _handle_sig)


def read_text(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read()
    except OSError:
        return ""


def read_int(path: str, default: int = -1) -> int:
    raw = read_text(path).strip()
    if not raw:
        return default
    try:
        return int(raw)
    except ValueError:
        return default


def parse_psi(path: str) -> tuple[float, float, float, float]:
    """Retorna (some_avg10, some_avg60, some_avg300, full_avg10)."""
    raw = read_text(path)
    some_10 = some_60 = some_300 = full_10 = 0.0
    for line in raw.splitlines():
        parts = line.split()
        if not parts:
            continue
        kind = parts[0]
        vals: dict[str, float] = {}
        for tok in parts[1:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                try:
                    vals[k] = float(v)
                except ValueError:
                    pass
        if kind == "some":
            some_10 = vals.get("avg10", 0.0)
            some_60 = vals.get("avg60", 0.0)
            some_300 = vals.get("avg300", 0.0)
        elif kind == "full":
            full_10 = vals.get("avg10", 0.0)
    return some_10, some_60, some_300, full_10


def _parse_cpu_line(parts: list[str]) -> tuple[int, int]:
    nums: list[int] = []
    for p in parts[1:]:
        try:
            nums.append(int(p))
        except ValueError:
            nums.append(0)
    idle = (nums[3] if len(nums) > 3 else 0) + (nums[4] if len(nums) > 4 else 0)
    total = sum(nums)
    return total, idle


def read_cpu_stat() -> tuple[int, int]:
    lines = read_text("/proc/stat").splitlines() if os.path.exists("/proc/stat") else []
    if not lines:
        return 0, 0
    parts = lines[0].split()
    if len(parts) < 5 or parts[0] != "cpu":
        return 0, 0
    return _parse_cpu_line(parts)


def read_cpu_stats() -> tuple[tuple[int, int], list[tuple[int, int]]]:
    """Lee total agregado + lista por hilo lógico (cpu0..cpuN) en un único read."""
    raw = read_text("/proc/stat")
    agg = (0, 0)
    cores: list[tuple[int, int]] = []
    for line in raw.splitlines():
        if not line.startswith("cpu"):
            break
        parts = line.split()
        if len(parts) < 5:
            continue
        tag = parts[0]
        if tag == "cpu":
            agg = _parse_cpu_line(parts)
        elif tag[3:].isdigit():
            cores.append(_parse_cpu_line(parts))
    return agg, cores


def discover_hwmon() -> dict[str, list[str]]:
    by_name: dict[str, list[str]] = {}
    for hdir in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        name = read_text(os.path.join(hdir, "name")).strip().lower()
        if name:
            by_name.setdefault(name, []).append(hdir)
    return by_name


def read_cpu_temp(hwmons: dict[str, list[str]]) -> int:
    for name in ("k10temp", "coretemp", "zenpower", "cpu_thermal", "acpitz"):
        for hdir in hwmons.get(name, []):
            val = read_int(os.path.join(hdir, "temp1_input"), -1)
            if val > 0:
                return int(round(val / 1000.0))
    for zdir in sorted(glob.glob("/sys/class/thermal/thermal_zone*")):
        ztype = read_text(os.path.join(zdir, "type")).strip().lower()
        if ztype == "x86_pkg_temp" or ztype.startswith("cpu") or ztype == "acpitz":
            val = read_int(os.path.join(zdir, "temp"), -1)
            if val > 0:
                return int(round(val / 1000.0))
    return -1


def read_nvme_temp(hwmons: dict[str, list[str]]) -> int:
    temps: list[int] = []
    for hdir in hwmons.get("nvme", []):
        val = read_int(os.path.join(hdir, "temp1_input"), -1)
        if val > 0:
            temps.append(int(round(val / 1000.0)))
    return max(temps) if temps else -1


def read_cpu_freq_and_throttle() -> tuple[float, float, int]:
    cur_vals: list[int] = []
    max_vals: list[int] = []
    policies = sorted(glob.glob("/sys/devices/system/cpu/cpufreq/policy*"))
    if not policies:
        policies = sorted(glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq"))
    for pdir in policies:
        cur = read_int(os.path.join(pdir, "scaling_cur_freq"), -1)
        if cur <= 0:
            cur = read_int(os.path.join(pdir, "cpuinfo_cur_freq"), -1)
        mx = read_int(os.path.join(pdir, "cpuinfo_max_freq"), -1)
        if mx <= 0:
            mx = read_int(os.path.join(pdir, "scaling_max_freq"), -1)
        if cur > 0:
            cur_vals.append(cur)
        if mx > 0:
            max_vals.append(mx)
    cur_ghz = round((sum(cur_vals) / len(cur_vals)) / 1_000_000.0, 2) if cur_vals else 0.0
    max_ghz = round((max(max_vals)) / 1_000_000.0, 2) if max_vals else 0.0

    throttle_sum = 0
    seen_pkg: set[str] = set()
    for tpath in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/thermal_throttle/package_throttle_count"):
        cdir = os.path.dirname(os.path.dirname(tpath))
        pkg_id = read_text(os.path.join(cdir, "topology/physical_package_id")).strip() or cdir
        if pkg_id in seen_pkg:
            continue
        seen_pkg.add(pkg_id)
        cnt = read_int(tpath, 0)
        if cnt > 0:
            throttle_sum += cnt
    return cur_ghz, max_ghz, throttle_sum


def read_memory_info() -> dict[str, float]:
    kv: dict[str, int] = {}
    for line in read_text("/proc/meminfo").splitlines():
        if ":" not in line:
            continue
        k, rest = line.split(":", 1)
        toks = rest.strip().split()
        if toks:
            try:
                kv[k] = int(toks[0])
            except ValueError:
                pass
    total_kb = kv.get("MemTotal", 0)
    avail_kb = kv.get("MemAvailable", 0)
    used_kb = max(0, total_kb - avail_kb)
    buffers_kb = kv.get("Buffers", 0)
    cached_kb = kv.get("Cached", 0)
    sreclaim_kb = kv.get("SReclaimable", 0)
    shmem_kb = kv.get("Shmem", 0)
    reclaim_kb = max(0, buffers_kb + cached_kb + sreclaim_kb - shmem_kb)
    cache_seg_kb = min(avail_kb, reclaim_kb)

    swap_total_kb = kv.get("SwapTotal", 0)
    swap_free_kb = kv.get("SwapFree", 0)
    swap_used_kb = max(0, swap_total_kb - swap_free_kb)

    zram_orig_mib = zram_compr_mib = zram_used_mib = zram_limit_mib = 0.0
    mm_stat = read_text("/sys/block/zram0/mm_stat").strip()
    if mm_stat:
        parts = mm_stat.split()
        if len(parts) >= 3:
            try:
                zram_orig_mib = int(parts[0]) / (1024 * 1024)
                zram_compr_mib = int(parts[1]) / (1024 * 1024)
                zram_used_mib = int(parts[2]) / (1024 * 1024)
            except ValueError:
                pass
        limit_b = read_int("/sys/block/zram0/disksize", 0)
        if limit_b > 0:
            zram_limit_mib = limit_b / (1024 * 1024)

    gib = 1024.0 * 1024.0
    return {
        "memTotalGiB": round(total_kb / gib, 2),
        "memAvailableGiB": round(avail_kb / gib, 2),
        "memUsedGiB": round(used_kb / gib, 2),
        "memCacheGiB": round(cache_seg_kb / gib, 2),
        "swapTotalGiB": round(swap_total_kb / gib, 2),
        "swapUsedGiB": round(swap_used_kb / gib, 2),
        "zramOrigMiB": round(zram_orig_mib, 1),
        "zramComprMiB": round(zram_compr_mib, 1),
        "zramUsedMiB": round(zram_used_mib, 1),
        "zramLimitMiB": round(zram_limit_mib, 0),
    }


def read_vmstat_swap() -> tuple[int, int]:
    pswpin = pswpout = 0
    for line in read_text("/proc/vmstat").splitlines():
        if line.startswith("pswpin "):
            try:
                pswpin = int(line.split()[1])
            except (IndexError, ValueError):
                pass
        elif line.startswith("pswpout "):
            try:
                pswpout = int(line.split()[1])
            except (IndexError, ValueError):
                pass
    return pswpin, pswpout


def list_physical_block_devs() -> set[str]:
    devs: set[str] = set()
    for bdir in glob.glob("/sys/block/*"):
        name = os.path.basename(bdir)
        if name.startswith(IGNORED_DISK_PREFIXES):
            continue
        if os.path.exists(os.path.join(bdir, "device")):
            devs.add(name)
    return devs


def read_disk_counters(phys_devs: set[str]) -> tuple[int, int, int]:
    r_sectors = w_sectors = io_ticks_ms = 0
    for line in read_text("/proc/diskstats").splitlines():
        parts = line.split()
        if len(parts) < 14:
            continue
        name = parts[2]
        if name not in phys_devs:
            continue
        try:
            r_sectors += int(parts[5])
            w_sectors += int(parts[9])
            io_ticks_ms += int(parts[12])
        except ValueError:
            pass
    return r_sectors, w_sectors, io_ticks_ms


def read_net_counters() -> tuple[int, int]:
    rx_bytes = tx_bytes = 0
    for line in read_text("/proc/net/dev").splitlines()[2:]:
        if ":" not in line:
            continue
        iface, rest = line.split(":", 1)
        iface = iface.strip()
        if not iface or iface.startswith(VIRTUAL_NET_PREFIXES):
            continue
        parts = rest.split()
        if len(parts) < 10:
            continue
        try:
            rx_bytes += int(parts[0])
            tx_bytes += int(parts[8])
        except ValueError:
            pass
    return rx_bytes, tx_bytes


def discover_gpu() -> dict[str, Any]:
    for cdir in sorted(glob.glob("/sys/class/drm/card[0-9]*")):
        dev = os.path.join(cdir, "device")
        if not os.path.isdir(dev):
            continue
        vendor = read_text(os.path.join(dev, "vendor")).strip().lower()
        if vendor == "0x1002" and os.path.exists(os.path.join(dev, "mem_info_vram_total")):
            hwmon_dirs = sorted(glob.glob(os.path.join(dev, "hwmon/hwmon*")))
            return {
                "vendor": "amd",
                "dev": dev,
                "hwmon": hwmon_dirs[0] if hwmon_dirs else "",
            }
        if vendor == "0x10de" and shutil.which("nvidia-smi"):
            return {"vendor": "nvidia"}
    if shutil.which("nvidia-smi"):
        return {"vendor": "nvidia"}
    return {"vendor": ""}


def parse_float_or_neg(raw: str) -> float:
    s = raw.strip()
    if not s or "N/A" in s or "Not Supported" in s:
        return -1.0
    try:
        return float(s)
    except ValueError:
        return -1.0


def read_gpu_metrics(gpu_info: dict[str, Any]) -> dict[str, Any]:
    empty = {
        "gpuAvailable": False,
        "gpuVendor": "",
        "gpuName": "",
        "gpuVramUsedMiB": 0.0,
        "gpuVramTotalMiB": 0.0,
        "gpuVramPct": 0,
        "gpuCorePct": 0,
        "gpuTempC": -1,
        "gpuPowerW": -1.0,
        "gpuPowerLimitW": -1.0,
    }
    vendor = gpu_info.get("vendor", "")
    if vendor == "amd":
        dev = gpu_info["dev"]
        used_b = read_int(os.path.join(dev, "mem_info_vram_used"), 0)
        total_b = read_int(os.path.join(dev, "mem_info_vram_total"), 0)
        busy = read_int(os.path.join(dev, "gpu_busy_percent"), 0)
        hw = gpu_info.get("hwmon", "")
        temp_c = -1
        power_w = -1.0
        power_lim_w = -1.0
        if hw:
            t_raw = read_int(os.path.join(hw, "temp1_input"), -1)
            if t_raw > 0:
                temp_c = int(round(t_raw / 1000.0))
            p_raw = read_int(os.path.join(hw, "power1_average"), -1)
            if p_raw < 0:
                p_raw = read_int(os.path.join(hw, "power1_input"), -1)
            if p_raw >= 0:
                power_w = round(p_raw / 1_000_000.0, 1)
            pl_raw = read_int(os.path.join(hw, "power1_cap"), -1)
            if pl_raw > 0:
                power_lim_w = round(pl_raw / 1_000_000.0, 1)
        used_mib = round(used_b / (1024 * 1024), 1)
        total_mib = round(total_b / (1024 * 1024), 1)
        vram_pct = int(round((used_mib * 100.0) / total_mib)) if total_mib > 0 else 0
        return {
            "gpuAvailable": total_mib > 0,
            "gpuVendor": "amd",
            "gpuName": "AMD Radeon",
            "gpuVramUsedMiB": used_mib,
            "gpuVramTotalMiB": total_mib,
            "gpuVramPct": max(0, min(100, vram_pct)),
            "gpuCorePct": max(0, min(100, busy)),
            "gpuTempC": temp_c,
            "gpuPowerW": power_w,
            "gpuPowerLimitW": power_lim_w,
        }
    if vendor == "nvidia":
        try:
            out = subprocess.check_output(
                [
                    "nvidia-smi",
                    "--query-gpu=name,memory.used,memory.total,utilization.gpu,temperature.gpu,power.draw,power.limit",
                    "--format=csv,noheader,nounits",
                ],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
            first = out.strip().splitlines()[0] if out.strip() else ""
            parts = [p.strip() for p in first.split(",")]
            if len(parts) >= 7:
                name = parts[0].replace("NVIDIA GeForce ", "").replace("NVIDIA ", "")
                used_mib = max(0.0, parse_float_or_neg(parts[1]))
                total_mib = max(0.0, parse_float_or_neg(parts[2]))
                core = int(round(max(0.0, parse_float_or_neg(parts[3]))))
                temp_f = parse_float_or_neg(parts[4])
                temp_c = int(round(temp_f)) if temp_f >= 0 else -1
                pwr_w = parse_float_or_neg(parts[5])
                lim_w = parse_float_or_neg(parts[6])
                vram_pct = int(round((used_mib * 100.0) / total_mib)) if total_mib > 0 else 0
                return {
                    "gpuAvailable": total_mib > 0,
                    "gpuVendor": "nvidia",
                    "gpuName": name or "NVIDIA GPU",
                    "gpuVramUsedMiB": round(used_mib, 1),
                    "gpuVramTotalMiB": round(total_mib, 1),
                    "gpuVramPct": max(0, min(100, vram_pct)),
                    "gpuCorePct": max(0, min(100, core)),
                    "gpuTempC": temp_c,
                    "gpuPowerW": round(pwr_w, 1) if pwr_w >= 0 else -1.0,
                    "gpuPowerLimitW": round(lim_w, 1) if lim_w >= 0 else -1.0,
                }
        except Exception:
            return empty
    return empty


def scan_procs(
    uid: int,
    prev_ticks: dict[str, int] | None = None,
    dt: float = 1.0,
    num_cores: int = 1,
) -> dict[str, Any]:
    nightlight = False
    recording = False
    opencode_pid: str | None = None
    ssh_tunnels = 0
    conmon_count = 0
    proc_names: set[str] = set()
    cmdlines_user: list[str] = []
    cur_ticks: dict[str, int] = {}
    top_candidates: list[tuple[float, float, int, str]] = []
    self_pid = str(os.getpid())
    max_cpu_pct = 100.0 * max(1, num_cores)

    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        pdir = f"/proc/{pid}"
        try:
            st = os.stat(pdir)
        except OSError:
            continue

        raw_stat = read_text(f"{pdir}/stat")
        if not raw_stat:
            continue
        lp = raw_stat.find("(")
        rp = raw_stat.rfind(")")
        if lp < 0 or rp <= lp:
            continue
        comm = raw_stat[lp + 1 : rp].strip()
        if comm:
            proc_names.add(comm)

        fields = raw_stat[rp + 2 :].split()
        if len(fields) > 21 and pid != self_pid:
            try:
                ticks = int(fields[11]) + int(fields[12])
                rss_pages = int(fields[21])
                cur_ticks[pid] = ticks
                if rss_pages > 0 and comm:
                    rss_mib = round((rss_pages * PAGE_SIZE_KB) / 1024.0, 1)
                    cpu_pct = 0.0
                    if prev_ticks is not None and pid in prev_ticks and dt > 0.05:
                        delta = max(0, ticks - prev_ticks[pid])
                        cpu_pct = min(max_cpu_pct, ((delta / CLK_TCK) / dt) * 100.0)
                    top_candidates.append((round(cpu_pct, 1), rss_mib, int(pid), comm))
            except ValueError:
                pass

        if st.st_uid != uid:
            continue
        if comm == "hyprsunset":
            nightlight = True
        elif comm == "wf-recorder":
            recording = True
        elif comm == "conmon":
            conmon_count += 1
        elif comm in ("opencode", "ssh", "node") or comm:
            raw_cmd = ""
            if comm in ("opencode", "ssh") or opencode_pid is None:
                try:
                    with open(f"{pdir}/cmdline", "rb") as f:
                        raw_cmd = f.read().replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip()
                except OSError:
                    raw_cmd = ""
            if raw_cmd:
                cmdlines_user.append(raw_cmd)
                if opencode_pid is None and ("opencode serve --service" in raw_cmd):
                    opencode_pid = pid
                if comm == "ssh" and any(fl in raw_cmd.split() for fl in ("-L", "-R", "-D", "-W", "-N")):
                    ssh_tunnels += 1

    top_candidates.sort(key=lambda item: (item[0], item[1]), reverse=True)
    top_procs = [
        {"pid": pid_i, "name": name, "cpuPct": cpu_p, "rssMiB": rss_m}
        for cpu_p, rss_m, pid_i, name in top_candidates[:5]
    ]

    ai_detail = ""
    if opencode_pid is not None:
        for line in read_text(f"/proc/{opencode_pid}/status").splitlines():
            if line.startswith("VmRSS:"):
                toks = line.split()
                if len(toks) >= 2:
                    try:
                        rss_kb = int(toks[1])
                        ai_detail = f"{(rss_kb + 512) // 1024} MiB"
                    except ValueError:
                        pass
                break

    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{uid}"
    nl_flag = os.path.isfile(os.path.join(runtime, "hypr-nightlight.state"))
    return {
        "nightlightActive": bool(nightlight and nl_flag),
        "recordingActive": recording,
        "aiActive": opencode_pid is not None,
        "aiDetail": ai_detail,
        "sshTunnelCount": ssh_tunnels,
        "conmonCount": conmon_count,
        "procNames": proc_names,
        "cmdlinesUser": cmdlines_user,
        "procTicks": cur_ticks,
        "topProcs": top_procs,
    }


def is_laptop_station() -> bool:
    if glob.glob("/sys/class/power_supply/BAT*"):
        return True
    chassis = read_text("/sys/class/dmi/id/chassis_type")
    return chassis in {"8", "9", "10", "11", "14", "30", "31", "32"}


def read_backlight() -> tuple[bool, int]:
    if not is_laptop_station():
        return False, 0
    for bdir in sorted(glob.glob("/sys/class/backlight/*")):
        cur = read_int(os.path.join(bdir, "brightness"), -1)
        mx = read_int(os.path.join(bdir, "max_brightness"), -1)
        if cur >= 0 and mx > 0:
            return True, max(0, min(100, int(round(cur * 100.0 / mx))))
    return False, 0


def format_size_gb(bytes_val: float) -> str:
    gib = bytes_val / (1024 ** 3)
    if gib >= 100:
        return f"{int(round(gib))}G"
    return f"{gib:.1f}G"


def read_root_disk() -> tuple[int, str, str]:
    try:
        st = os.statvfs("/")
        total = st.f_blocks * st.f_frsize
        avail = st.f_bavail * st.f_frsize
        used_root = (st.f_blocks - st.f_bfree) * st.f_frsize
        non_root_total = used_root + avail
        pct = int(round((used_root * 100.0) / non_root_total)) if non_root_total > 0 else 0
        return max(0, min(100, pct)), format_size_gb(used_root), format_size_gb(total)
    except OSError:
        return 0, "0G", "0G"


def read_nmcli_network() -> tuple[bool, str, str, str]:
    if not shutil.which("nmcli"):
        return False, "disconnected", "", ""
    kind = "disconnected"
    label = ""
    vpn = ""
    try:
        out = subprocess.check_output(
            ["nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=1.5,
        )
        for line in out.splitlines():
            parts = line.split(":")
            if len(parts) < 3:
                continue
            name, ctype, dev = parts[0], parts[1], parts[2]
            if not ctype:
                continue
            if ctype in ("vpn", "wireguard"):
                if not vpn:
                    vpn = name
            elif ctype == "802-3-ethernet":
                kind = "ethernet"
                label = dev or name
            elif ctype == "802-11-wireless" and kind != "ethernet":
                kind = "wifi"
                label = name
    except Exception:
        return False, "disconnected", "", ""
    return True, kind, label, vpn


def has_active_vpn_iface() -> str:
    for ndir in sorted(glob.glob("/sys/class/net/*")):
        iface = os.path.basename(ndir)
        if iface.startswith(("tun", "wg", "tailscale")):
            oper = read_text(os.path.join(ndir, "operstate")).strip().lower()
            if oper in ("up", "unknown"):
                return iface
    return ""


def check_systemd_active(unit: str, user: bool = False) -> bool:
    cmd = ["systemctl"]
    if user:
        cmd.append("--user")
    cmd.extend(["is-active", "--quiet", unit])
    try:
        return subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.0).returncode == 0
    except Exception:
        return False


def check_tcp(host: str, port: int) -> bool:
    try:
        with socket.create_connection((host, port), timeout=0.35):
            return True
    except OSError:
        return False


def load_local_widget_services(cfg_paths: list[str], cache: dict[str, Any]) -> list[dict[str, Any]]:
    mtimes: list[float] = []
    for path in cfg_paths:
        try:
            mtimes.append(os.path.getmtime(path))
        except OSError:
            mtimes.append(-1.0)
    if mtimes == cache.get("mtimes"):
        return cache.get("services", [])
    cache["mtimes"] = mtimes
    merged: list[dict[str, Any]] = []
    seen: set[str] = set()
    for path in cfg_paths:
        try:
            with open(path, "r", encoding="utf-8") as f:
                data = json.load(f)
            raw = data.get("widgetServices", [])
            if not isinstance(raw, list):
                continue
            for item in raw:
                if not isinstance(item, dict):
                    continue
                sid = str(item.get("id") or item.get("label") or "").strip().lower()
                if sid and sid in seen:
                    continue
                if sid:
                    seen.add(sid)
                merged.append(item)
        except Exception:
            continue
    cache["services"] = merged
    return merged


def write_shm_snapshot(shm_path: str, line: str) -> None:
    if not shm_path:
        return
    tmp_path = f"{shm_path}.tmp.{os.getpid()}"
    try:
        with open(tmp_path, "w", encoding="utf-8") as f:
            f.write(line)
        os.replace(tmp_path, shm_path)
    except OSError:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def eval_services(
    uid: int,
    proc_info: dict[str, Any],
    vpn_name: str,
    extra_specs: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    services: list[dict[str, Any]] = []
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{uid}"

    # 1. PODMAN (rootless socket + conmon containers)
    podman_sock = os.path.join(runtime, "podman/podman.sock")
    podman_up = os.path.exists(podman_sock) and check_systemd_active("podman.socket", user=True)
    containers = proc_info["conmonCount"]
    services.append(
        {
            "id": "podman",
            "label": "PODMAN",
            "status": "ok" if podman_up else "down",
            "detail": f"{containers} cont." if (podman_up and containers > 0) else ("socket" if podman_up else "off"),
            "critical": True,
        }
    )

    # 2. VPN / Túneles
    vpn_iface = has_active_vpn_iface()
    ssh_tunnels = proc_info["sshTunnelCount"]
    vpn_up = bool(vpn_name or vpn_iface or ssh_tunnels > 0)
    vpn_det = vpn_name or vpn_iface or (f"{ssh_tunnels} ssh" if ssh_tunnels > 0 else "off")
    services.append(
        {
            "id": "vpn",
            "label": "VPN",
            "status": "ok" if vpn_up else "idle",
            "detail": vpn_det,
            "critical": False,
        }
    )

    # 3. Agente IA (OpenCode serve)
    ai_up = bool(proc_info["aiActive"])
    services.append(
        {
            "id": "ai",
            "label": "AI",
            "status": "ok" if ai_up else "idle",
            "detail": proc_info["aiDetail"] or ("activo" if ai_up else "on-demand"),
            "critical": False,
        }
    )

    # 4. Extras definidos por estación en ~/.config/quickshell/local.json -> widgetServices
    for spec in extra_specs:
        sid = str(spec.get("id") or spec.get("label") or "svc").lower()
        label = str(spec.get("label") or sid).upper()[:12]
        kind = str(spec.get("kind") or "systemd").lower()
        target = str(spec.get("target") or "").strip()
        critical = bool(spec.get("critical", True))
        if not target:
            continue
        ok = False
        if kind == "systemd":
            ok = check_systemd_active(target, user=False)
        elif kind == "systemd-user":
            ok = check_systemd_active(target, user=True)
        elif kind == "process":
            ok = (target in proc_info["procNames"]) or any(target in c for c in proc_info["cmdlinesUser"])
        elif kind == "unix":
            ok = os.path.exists(os.path.expandvars(target))
        elif kind == "tcp":
            host, _, port_s = target.rpartition(":")
            try:
                ok = check_tcp(host or "127.0.0.1", int(port_s))
            except ValueError:
                ok = False
        services.append(
            {
                "id": sid,
                "label": label,
                "status": "ok" if ok else ("down" if critical else "idle"),
                "detail": "ok" if ok else "off",
                "critical": critical,
            }
        )

    return services


def main() -> int:
    parser = argparse.ArgumentParser(description="Recolector NDJSON unificado de telemetría")
    parser.add_argument("--interval", type=float, default=2.0, help="Intervalo en segundos (default: 2.0)")
    parser.add_argument("--once", action="store_true", help="Emite una sola muestra y sale")
    parser.add_argument("--shm-path", default="", help="Ruta opcional en tmpfs (/dev/shm) para snapshot atómico")
    args = parser.parse_args()

    interval = max(0.5, min(10.0, args.interval))
    uid = os.getuid()
    cfg_home = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    local_cfg_paths = [
        os.path.join(cfg_home, "hypr", "widgets.json"),
        os.path.join(cfg_home, "quickshell", "local.json"),
    ]
    local_cfg_cache: dict[str, Any] = {}

    hwmons = discover_hwmon()
    phys_devs = list_physical_block_devs()
    gpu_info = discover_gpu()

    (prev_cpu_total, prev_cpu_idle), prev_core_stats = read_cpu_stats()
    prev_pswpin, prev_pswpout = read_vmstat_swap()
    prev_r_sec, prev_w_sec, prev_io_ticks = read_disk_counters(phys_devs)
    prev_rx, prev_tx = read_net_counters()
    prev_throttle = read_cpu_freq_and_throttle()[2]
    prev_proc_ticks = scan_procs(uid)["procTicks"]
    prev_ts = time.monotonic()

    if args.once:
        time.sleep(0.25)

    tick = 0
    slow_cache: dict[str, Any] = {
        "netReady": False,
        "netKind": "disconnected",
        "netLabel": "",
        "vpnName": "",
        "diskPercent": 0,
        "diskUsed": "0G",
        "diskTotal": "0G",
        "services": [],
    }

    while _running:
        now = time.monotonic()
        dt = max(0.1, now - prev_ts)

        # CPU (agregado + por hilo lógico)
        (cpu_total, cpu_idle), core_stats = read_cpu_stats()
        dt_cpu = max(1, cpu_total - prev_cpu_total)
        di_cpu = max(0, cpu_idle - prev_cpu_idle)
        cpu_pct = max(0, min(100, int(round(((dt_cpu - di_cpu) * 100.0) / dt_cpu))))
        prev_cpu_total, prev_cpu_idle = cpu_total, cpu_idle

        cpu_cores: list[int] = []
        for idx, (ct, ci) in enumerate(core_stats):
            if idx < len(prev_core_stats):
                pt, pi = prev_core_stats[idx]
                dt_c = max(1, ct - pt)
                di_c = max(0, ci - pi)
                cpu_cores.append(max(0, min(100, int(round(((dt_c - di_c) * 100.0) / dt_c)))))
            else:
                cpu_cores.append(0)
        prev_core_stats = core_stats

        cpu_freq, cpu_max_freq, throttle_cnt = read_cpu_freq_and_throttle()
        cpu_throttling = throttle_cnt > prev_throttle
        prev_throttle = throttle_cnt
        cpu_temp = read_cpu_temp(hwmons)

        load_raw = read_text("/proc/loadavg").split()
        load_avg = load_raw[0] if len(load_raw) > 0 else "0.00"
        load_avg5 = load_raw[1] if len(load_raw) > 1 else "0.00"
        load_avg15 = load_raw[2] if len(load_raw) > 2 else "0.00"
        proc_running = 0
        proc_total = 0
        if len(load_raw) > 3 and "/" in load_raw[3]:
            r_s, _, t_s = load_raw[3].partition("/")
            try:
                proc_running = int(r_s)
                proc_total = int(t_s)
            except ValueError:
                pass

        uptime_raw = read_text("/proc/uptime").split()
        uptime_sec = int(float(uptime_raw[0])) if uptime_raw else 0
        psi_cpu_10, psi_cpu_60, _, _ = parse_psi("/proc/pressure/cpu")

        # Memoria + vmstat + PSI mem
        mem_info = read_memory_info()
        pswpin, pswpout = read_vmstat_swap()
        swap_in_kbs = round(max(0, pswpin - prev_pswpin) * PAGE_SIZE_KB / dt, 1)
        swap_out_kbs = round(max(0, pswpout - prev_pswpout) * PAGE_SIZE_KB / dt, 1)
        prev_pswpin, prev_pswpout = pswpin, pswpout
        psi_mem_10, _, _, psi_mem_full_10 = parse_psi("/proc/pressure/memory")

        # Disco / NVMe + PSI IO
        r_sec, w_sec, io_ticks = read_disk_counters(phys_devs)
        disk_read_mbs = round((max(0, r_sec - prev_r_sec) * 512.0) / (1024 * 1024 * dt), 2)
        disk_write_mbs = round((max(0, w_sec - prev_w_sec) * 512.0) / (1024 * 1024 * dt), 2)
        disk_busy_pct = max(0, min(100, int(round((max(0, io_ticks - prev_io_ticks) / (dt * 1000.0)) * 100.0))))
        prev_r_sec, prev_w_sec, prev_io_ticks = r_sec, w_sec, io_ticks
        nvme_temp = read_nvme_temp(hwmons)
        psi_io_10, _, _, psi_io_full_10 = parse_psi("/proc/pressure/io")

        # Red RX/TX
        rx_b, tx_b = read_net_counters()
        net_rx_kbs = round(max(0, rx_b - prev_rx) / (1024.0 * dt), 1)
        net_tx_kbs = round(max(0, tx_b - prev_tx) / (1024.0 * dt), 1)
        prev_rx, prev_tx = rx_b, tx_b

        # GPU
        gpu_metrics = read_gpu_metrics(gpu_info)

        # Flags ligeros y procesos (top cargas + sesión)
        proc_info = scan_procs(uid, prev_ticks=prev_proc_ticks, dt=dt, num_cores=max(1, len(cpu_cores)))
        prev_proc_ticks = proc_info["procTicks"]
        has_bl, br_pct = read_backlight()

        # Sonda lenta cada 2 ticks (~4 s) o en el primer tick
        if tick % 2 == 0:
            net_ready, net_kind, net_label, vpn_name = read_nmcli_network()
            disk_pct, disk_used, disk_total = read_root_disk()
            extra_svcs = load_local_widget_services(local_cfg_paths, local_cfg_cache)
            services = eval_services(uid, proc_info, vpn_name, extra_svcs)
            slow_cache = {
                "netReady": net_ready,
                "netKind": net_kind,
                "netLabel": net_label,
                "vpnName": vpn_name,
                "diskPercent": disk_pct,
                "diskUsed": disk_used,
                "diskTotal": disk_total,
                "services": services,
            }

        payload: dict[str, Any] = {
            "ts": round(time.time(), 2),
            "cpuUsage": cpu_pct,
            "cpuCores": cpu_cores,
            "cpuThreads": len(cpu_cores),
            "cpuFreqGhz": cpu_freq,
            "cpuMaxFreqGhz": cpu_max_freq,
            "cpuTempC": cpu_temp,
            "cpuThrottleCount": throttle_cnt,
            "cpuThrottling": cpu_throttling,
            "loadAvg": load_avg,
            "loadAvg5": load_avg5,
            "loadAvg15": load_avg15,
            "procRunning": proc_running,
            "procTotal": proc_total,
            "topProcs": proc_info["topProcs"],
            "uptimeSec": uptime_sec,
            "psiCpuAvg10": round(psi_cpu_10, 2),
            "psiCpuAvg60": round(psi_cpu_60, 2),
            **mem_info,
            "swapInKBs": swap_in_kbs,
            "swapOutKBs": swap_out_kbs,
            "psiMemAvg10": round(psi_mem_10, 2),
            "psiMemFullAvg10": round(psi_mem_full_10, 2),
            "diskReadMBs": disk_read_mbs,
            "diskWriteMBs": disk_write_mbs,
            "diskBusyPct": disk_busy_pct,
            "nvmeTempC": nvme_temp,
            "psiIoAvg10": round(psi_io_10, 2),
            "psiIoFullAvg10": round(psi_io_full_10, 2),
            "netRxKBs": net_rx_kbs,
            "netTxKBs": net_tx_kbs,
            **gpu_metrics,
            "hasBacklight": has_bl,
            "brightnessPercent": br_pct,
            "nightlightActive": proc_info["nightlightActive"],
            "recordingActive": proc_info["recordingActive"],
            "aiActive": proc_info["aiActive"],
            "aiDetail": proc_info["aiDetail"],
            "sshTunnelCount": proc_info["sshTunnelCount"],
            **slow_cache,
        }

        line = json.dumps(payload, separators=(",", ":")) + "\n"
        write_shm_snapshot(args.shm_path, line)

        try:
            sys.stdout.write(line)
            sys.stdout.flush()
        except BrokenPipeError:
            break

        if args.once:
            break

        prev_ts = now
        tick += 1
        # Espera fraccionada para responder rápido a SIGTERM
        end_at = now + interval
        while _running:
            rem = end_at - time.monotonic()
            if rem <= 0:
                break
            time.sleep(min(0.25, rem))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
