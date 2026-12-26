import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: sys

    // Telemetría compartida entre todos los monitores (una sola sonda residente).
    property bool telemetryReady: false

    // CPU & Planificación
    property int cpuUsage: 0
    property real cpuFreqGhz: 0.0
    property real cpuMaxFreqGhz: 0.0
    property int cpuTempC: -1
    property int cpuThrottleCount: 0
    property bool cpuThrottling: false
    property string loadAvg: "0.00"
    property string uptimeText: "0m"
    property real psiCpuAvg10: 0.0
    property real psiCpuAvg60: 0.0

    // Memoria RAM, caché, zRAM / Swap y PSI
    property real memUsedGiB: 0.0
    property real memTotalGiB: 0.0
    property real memAvailableGiB: 0.0
    property real memCacheGiB: 0.0
    property real swapUsedGiB: 0.0
    property real swapTotalGiB: 0.0
    property real zramOrigMiB: 0.0
    property real zramComprMiB: 0.0
    property real zramUsedMiB: 0.0
    property real zramLimitMiB: 0.0
    property real swapInKBs: 0.0
    property real swapOutKBs: 0.0
    property real psiMemAvg10: 0.0
    property real psiMemFullAvg10: 0.0

    // GPU (VRAM, cómputo, térmica y energía; autodetectado)
    property bool gpuAvailable: false
    property string gpuVendor: ""
    property string gpuName: ""
    property real gpuVramUsedMiB: 0.0
    property real gpuVramTotalMiB: 0.0
    property int gpuVramPct: 0
    property int gpuCorePct: 0
    property int gpuTempC: -1
    property real gpuPowerW: -1.0
    property real gpuPowerLimitW: -1.0

    // Almacenamiento e I/O
    property string diskUsed: "0G"
    property string diskTotal: "0G"
    property int diskPercent: 0
    property real diskReadMBs: 0.0
    property real diskWriteMBs: 0.0
    property int diskBusyPct: 0
    property int nvmeTempC: -1
    property real psiIoAvg10: 0.0
    property real psiIoFullAvg10: 0.0

    // Red y túneles
    property bool netReady: false
    property string netKind: "disconnected"
    property string netLabel: ""
    property string vpnName: ""
    property real netRxKBs: 0.0
    property real netTxKBs: 0.0
    property int sshTunnelCount: 0

    // Servicios críticos / estado
    property var services: []
    property bool hasDownCriticalService: false

    // Historiales circulares (30 muestras ≈ 60 s a 2 s/tick)
    property var cpuHistory: []
    property var memHistory: []
    property var gpuHistory: []
    property var gpuVramHistory: []
    property var diskReadHistory: []
    property var diskWriteHistory: []
    property var netRxHistory: []
    property var netTxHistory: []

    property bool hasBacklight: false
    property int brightnessPercent: 0

    property bool aiActive: false
    property string aiDetail: ""
    property bool nightlightActive: false
    property bool recordingActive: false

    property string hostName: ""
    property string osLabel: "Debian GNU/Linux"
    property string kernelVersion: ""
    property string cpuModel: ""
    readonly property string userName: Quickshell.env("USER") || "usuario"

    // Clima (sonda periódica vía hypr/scripts/weather.sh)
    property bool weatherReady: false
    property bool weatherLoading: false
    property bool weatherStale: false
    property int weatherTempC: 0
    property int weatherFeelsLikeC: 0
    property int weatherMinC: 0
    property int weatherMaxC: 0
    property int weatherHumidity: 0
    property int weatherWindKmh: 0
    property int weatherPrecipProb: -1
    property int weatherPressureHpa: -1
    property int weatherUvIndex: -1
    property string weatherSunrise: ""
    property string weatherSunset: ""
    property var weatherHourly: []
    property string weatherCondition: ""
    property string weatherGlyph: "󰖐"
    property bool weatherIsDay: true
    property string weatherCity: ""
    property string weatherError: ""
    property string _weatherConfigSig: ""
    readonly property string weatherScriptPath: (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/weather.sh"
    readonly property string telemetryScriptPath: (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/telemetry-collector.py"

    // Overrides locales opcionales (~/.config/quickshell/local.json)
    property int barHeight: 42
    property bool showTelemetry: true
    property bool showMedia: true
    property string barStyle: "bar" // "bar" | "notch" | "auto"
    property string aiBackend: "opencode" // "opencode" | "agy"
    property string aiAgyModel: "hydrogen"
    property bool showDesktopWidgets: false
    property string desktopWidgetsPosition: "right" // "right" | "left"
    property string desktopWidgetsMonitor: "secondary" // "secondary" | "primary" | "all" | <nombre>
    property bool alertsEnabled: true

    readonly property string localConfigPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/local.json"

    FileView {
        id: localConfigFile
        path: sys.localConfigPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: sys.parseLocalConfig()
        onFileChanged: reload()
    }

    Process {
        id: hostProbe
        command: [
            "sh", "-c",
            "h=$(hostname -s 2>/dev/null || true); " +
            "os=$(awk -F= '/^PRETTY_NAME=/{gsub(/\"/,\"\",$2); print $2; exit}' /etc/os-release 2>/dev/null || true); " +
            "kr=$(uname -r 2>/dev/null | cut -d- -f1 || true); " +
            "cpu=$(awk -F': ' '/^model name/{print $2; exit}' /proc/cpuinfo 2>/dev/null | sed -E 's/\\((R|TM)\\)//g; s/[[:space:]]+/ /g; s/ CPU @.*//' || true); " +
            "printf 'HOST|%s\\nOS|%s\\nKERNEL|%s\\nCPUMODEL|%s\\n' \"$h\" \"$os\" \"$kr\" \"$cpu\""
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p[0] === "HOST" && p.length >= 2)
                        sys.hostName = p[1] || "";
                    else if (p[0] === "OS" && p.length >= 2 && p[1])
                        sys.osLabel = p[1];
                    else if (p[0] === "KERNEL" && p.length >= 2)
                        sys.kernelVersion = p[1] || "";
                    else if (p[0] === "CPUMODEL" && p.length >= 2)
                        sys.cpuModel = p[1] || "";
                }
            }
        }
    }

    function parseLocalConfig() {
        const raw = String(localConfigFile.text() || "").trim();
        if (!raw)
            return;
        try {
            const cfg = JSON.parse(raw);
            if (typeof cfg.barHeight === "number" && cfg.barHeight >= 28 && cfg.barHeight <= 56)
                sys.barHeight = Math.round(cfg.barHeight);
            if (typeof cfg.fontScale === "number" && Number.isFinite(cfg.fontScale))
                Theme.setFontScale(cfg.fontScale);
            if (typeof cfg.showTelemetry === "boolean")
                sys.showTelemetry = cfg.showTelemetry;
            if (typeof cfg.showMedia === "boolean")
                sys.showMedia = cfg.showMedia;
            if (cfg.barStyle === "notch" || cfg.barStyle === "islands")
                sys.barStyle = "notch";
            else if (cfg.barStyle === "bar" || cfg.barStyle === "auto")
                sys.barStyle = cfg.barStyle;
            if (cfg.aiBackend === "opencode" || cfg.aiBackend === "agy")
                sys.aiBackend = cfg.aiBackend;
            if (typeof cfg.aiAgyModel === "string" && cfg.aiAgyModel.trim().length > 0)
                sys.aiAgyModel = cfg.aiAgyModel.trim();
            if (typeof cfg.showDesktopWidgets === "boolean")
                sys.showDesktopWidgets = cfg.showDesktopWidgets;
            if (cfg.desktopWidgetsPosition === "left" || cfg.desktopWidgetsPosition === "right")
                sys.desktopWidgetsPosition = cfg.desktopWidgetsPosition;
            if (typeof cfg.desktopWidgetsMonitor === "string" && cfg.desktopWidgetsMonitor.trim().length > 0)
                sys.desktopWidgetsMonitor = cfg.desktopWidgetsMonitor.trim();
            if (typeof cfg.alertsEnabled === "boolean")
                sys.alertsEnabled = cfg.alertsEnabled;
            const weatherSig = JSON.stringify([cfg.weatherLocation || "", cfg.weatherLat, cfg.weatherLon, cfg.weatherCity || ""]);
            if (sys._weatherConfigSig === "") {
                sys._weatherConfigSig = weatherSig;
            } else if (sys._weatherConfigSig !== weatherSig) {
                sys._weatherConfigSig = weatherSig;
                sys.refreshWeather(true);
            }
        } catch (e) {
            // Ignorar JSON inválido en override local
        }
        syncSmartGaps(sys.barStyle);
    }

    function syncSmartGaps(mode) {
        const home = Quickshell.env("HOME") || "";
        if (!home)
            return;
        Quickshell.execDetached([home + "/.config/hypr/scripts/smart-gaps-sync.sh", String(mode || "bar")]);
    }

    function updateLocalConfigKey(key, value) {
        Quickshell.execDetached([
            "python3", "-c",
            "import json, os, sys; p, k, v = sys.argv[1], sys.argv[2], json.loads(sys.argv[3]); os.makedirs(os.path.dirname(p), exist_ok=True)\ntry:\n with open(p, encoding='utf-8') as f: d = json.load(f)\n if not isinstance(d, dict): d = {}\nexcept Exception: d = {}\nd[k] = v\ntmp = p + '.tmp'\nwith open(tmp, 'w', encoding='utf-8') as f: json.dump(d, f, indent=2); f.write('\\n')\nos.replace(tmp, p)\n",
            sys.localConfigPath,
            key,
            JSON.stringify(value)
        ]);
    }

    function setFontScale(scale) {
        const v = Number(scale);
        if (!Number.isFinite(v))
            return;
        const clamped = Math.max(0.75, Math.min(1.35, Math.round(v * 100) / 100));
        Theme.setFontScale(clamped);
        updateLocalConfigKey("fontScale", clamped);
    }

    function setBarStyle(mode) {
        const key = String(mode || "").trim().toLowerCase();
        let norm = "bar";
        if (key === "notch" || key === "islands")
            norm = "notch";
        else if (key === "auto")
            norm = "auto";
        sys.barStyle = norm;
        updateLocalConfigKey("barStyle", norm);
        syncSmartGaps(norm);
    }

    function setAiBackend(backend) {
        const key = String(backend || "").trim().toLowerCase();
        const norm = (key === "agy" || key === "antigravity") ? "agy" : "opencode";
        sys.aiBackend = norm;
        updateLocalConfigKey("aiBackend", norm);
    }

    function setAiAgyModel(modelKey) {
        const norm = String(modelKey || "").trim() || "hydrogen";
        sys.aiAgyModel = norm;
        updateLocalConfigKey("aiAgyModel", norm);
    }

    function setShowDesktopWidgets(enabled) {
        const v = Boolean(enabled);
        sys.showDesktopWidgets = v;
        updateLocalConfigKey("showDesktopWidgets", v);
    }

    function toggleDesktopWidgets() {
        setShowDesktopWidgets(!sys.showDesktopWidgets);
    }

    function setDesktopWidgetsPosition(pos) {
        const norm = (String(pos || "").trim().toLowerCase() === "left") ? "left" : "right";
        sys.desktopWidgetsPosition = norm;
        updateLocalConfigKey("desktopWidgetsPosition", norm);
    }

    function pushHistory(arr, value, maxLen) {
        const cap = maxLen || 30;
        const next = (arr || []).slice(-(cap - 1));
        next.push(Math.max(0, Math.min(100, Math.round(value))));
        return next;
    }

    function pushRawHistory(arr, value, maxLen) {
        const cap = maxLen || 30;
        const next = (arr || []).slice(-(cap - 1));
        const num = Number(value);
        next.push(isNaN(num) || num < 0 ? 0 : num);
        return next;
    }

    function formatUptime(sec) {
        const s = Math.max(0, Math.floor(sec));
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        if (d > 0)
            return d + "d " + h + "h";
        if (h > 0)
            return h + "h " + m + "m";
        return Math.max(1, m) + "m";
    }

    function applyTelemetryLine(line, recordHistory) {
        const raw = String(line || "").trim();
        if (!raw)
            return;
        let d = null;
        try {
            d = JSON.parse(raw);
        } catch (e) {
            return;
        }
        if (!d || typeof d !== "object")
            return;

        const pushHist = recordHistory !== false;

        // CPU
        sys.cpuUsage = Math.max(0, Math.min(100, Math.round(Number(d.cpuUsage) || 0)));
        sys.cpuFreqGhz = Number(d.cpuFreqGhz) || 0.0;
        sys.cpuMaxFreqGhz = Number(d.cpuMaxFreqGhz) || 0.0;
        sys.cpuTempC = (d.cpuTempC !== undefined && d.cpuTempC !== null) ? Math.round(Number(d.cpuTempC)) : -1;
        sys.cpuThrottleCount = Math.max(0, Math.round(Number(d.cpuThrottleCount) || 0));
        sys.cpuThrottling = Boolean(d.cpuThrottling);
        sys.loadAvg = String(d.loadAvg || "0.00");
        sys.uptimeText = formatUptime(Number(d.uptimeSec) || 0);
        sys.psiCpuAvg10 = Number(d.psiCpuAvg10) || 0.0;
        sys.psiCpuAvg60 = Number(d.psiCpuAvg60) || 0.0;

        // Memoria & Swap/zRAM
        sys.memTotalGiB = Number(d.memTotalGiB) || 0.0;
        sys.memAvailableGiB = Number(d.memAvailableGiB) || 0.0;
        sys.memUsedGiB = Number(d.memUsedGiB) || 0.0;
        sys.memCacheGiB = Number(d.memCacheGiB) || 0.0;
        sys.swapTotalGiB = Number(d.swapTotalGiB) || 0.0;
        sys.swapUsedGiB = Number(d.swapUsedGiB) || 0.0;
        sys.zramOrigMiB = Number(d.zramOrigMiB) || 0.0;
        sys.zramComprMiB = Number(d.zramComprMiB) || 0.0;
        sys.zramUsedMiB = Number(d.zramUsedMiB) || 0.0;
        sys.zramLimitMiB = Number(d.zramLimitMiB) || 0.0;
        sys.swapInKBs = Number(d.swapInKBs) || 0.0;
        sys.swapOutKBs = Number(d.swapOutKBs) || 0.0;
        sys.psiMemAvg10 = Number(d.psiMemAvg10) || 0.0;
        sys.psiMemFullAvg10 = Number(d.psiMemFullAvg10) || 0.0;

        // GPU
        sys.gpuAvailable = Boolean(d.gpuAvailable);
        sys.gpuVendor = String(d.gpuVendor || "");
        sys.gpuName = String(d.gpuName || "");
        sys.gpuVramUsedMiB = Number(d.gpuVramUsedMiB) || 0.0;
        sys.gpuVramTotalMiB = Number(d.gpuVramTotalMiB) || 0.0;
        sys.gpuVramPct = Math.max(0, Math.min(100, Math.round(Number(d.gpuVramPct) || 0)));
        sys.gpuCorePct = Math.max(0, Math.min(100, Math.round(Number(d.gpuCorePct) || 0)));
        sys.gpuTempC = (d.gpuTempC !== undefined && d.gpuTempC !== null) ? Math.round(Number(d.gpuTempC)) : -1;
        sys.gpuPowerW = (d.gpuPowerW !== undefined && d.gpuPowerW !== null) ? Number(d.gpuPowerW) : -1.0;
        sys.gpuPowerLimitW = (d.gpuPowerLimitW !== undefined && d.gpuPowerLimitW !== null) ? Number(d.gpuPowerLimitW) : -1.0;

        // Disco & I/O
        sys.diskPercent = Math.max(0, Math.min(100, Math.round(Number(d.diskPercent) || 0)));
        sys.diskUsed = String(d.diskUsed || "0G");
        sys.diskTotal = String(d.diskTotal || "0G");
        sys.diskReadMBs = Number(d.diskReadMBs) || 0.0;
        sys.diskWriteMBs = Number(d.diskWriteMBs) || 0.0;
        sys.diskBusyPct = Math.max(0, Math.min(100, Math.round(Number(d.diskBusyPct) || 0)));
        sys.nvmeTempC = (d.nvmeTempC !== undefined && d.nvmeTempC !== null) ? Math.round(Number(d.nvmeTempC)) : -1;
        sys.psiIoAvg10 = Number(d.psiIoAvg10) || 0.0;
        sys.psiIoFullAvg10 = Number(d.psiIoFullAvg10) || 0.0;

        // Red
        sys.netReady = Boolean(d.netReady);
        sys.netKind = String(d.netKind || "disconnected");
        sys.netLabel = String(d.netLabel || "");
        sys.vpnName = String(d.vpnName || "");
        sys.netRxKBs = Number(d.netRxKBs) || 0.0;
        sys.netTxKBs = Number(d.netTxKBs) || 0.0;
        sys.sshTunnelCount = Math.max(0, Math.round(Number(d.sshTunnelCount) || 0));

        // Flags y servicios
        sys.hasBacklight = Boolean(d.hasBacklight);
        sys.brightnessPercent = Math.max(0, Math.min(100, Math.round(Number(d.brightnessPercent) || 0)));
        sys.nightlightActive = Boolean(d.nightlightActive);
        sys.recordingActive = Boolean(d.recordingActive);
        sys.aiActive = Boolean(d.aiActive);
        sys.aiDetail = String(d.aiDetail || "");

        if (Array.isArray(d.services)) {
            sys.services = d.services;
            let anyDown = false;
            for (let i = 0; i < d.services.length; i++) {
                const sv = d.services[i];
                if (sv && sv.critical && sv.status === "down") {
                    anyDown = true;
                    break;
                }
            }
            sys.hasDownCriticalService = anyDown;
        }

        if (pushHist) {
            sys.cpuHistory = pushHistory(sys.cpuHistory, sys.cpuUsage, 30);
            const memPct = sys.memTotalGiB > 0 ? (sys.memUsedGiB * 100.0 / sys.memTotalGiB) : 0;
            sys.memHistory = pushHistory(sys.memHistory, memPct, 30);
            sys.gpuHistory = pushHistory(sys.gpuHistory, sys.gpuCorePct, 30);
            sys.gpuVramHistory = pushHistory(sys.gpuVramHistory, sys.gpuVramPct, 30);
            sys.diskReadHistory = pushRawHistory(sys.diskReadHistory, sys.diskReadMBs, 30);
            sys.diskWriteHistory = pushRawHistory(sys.diskWriteHistory, sys.diskWriteMBs, 30);
            sys.netRxHistory = pushRawHistory(sys.netRxHistory, sys.netRxKBs, 30);
            sys.netTxHistory = pushRawHistory(sys.netTxHistory, sys.netTxKBs, 30);
        }

        if (sys.netReady && sys.netKind !== "disconnected" && !sys.weatherReady && !sys.weatherLoading)
            sys.refreshWeather(false);

        sys.telemetryReady = true;
    }

    // Sonda residente unificada (lee /proc y /sys en memoria cada 2 s)
    Process {
        id: telemetryStream
        command: ["python3", "-u", sys.telemetryScriptPath, "--interval", "2.0"]
        running: true
        stdout: SplitParser {
            onRead: data => sys.applyTelemetryLine(data, true)
        }
        onExited: (exitCode, exitStatus) => {
            if (!telemetryRestartTimer.running)
                telemetryRestartTimer.restart();
        }
    }

    Timer {
        id: telemetryRestartTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!telemetryStream.running)
                telemetryStream.running = true;
        }
    }

    // Sonda puntual bajo demanda (refreshAll / refreshSlow)
    Process {
        id: onceProbe
        command: ["python3", sys.telemetryScriptPath, "--once"]
        stdout: StdioCollector {
            onStreamFinished: sys.applyTelemetryLine(text, false)
        }
    }

    // Sonda de clima (cada 15 min o bajo demanda; usa caché local con TTL)
    Process {
        id: weatherProbe
        onRunningChanged: {
            if (!running)
                sys.weatherLoading = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || "").trim());
                    if (data && data.ok) {
                        sys.weatherReady = true;
                        sys.weatherStale = Boolean(data.stale);
                        sys.weatherTempC = Number(data.tempC) || 0;
                        sys.weatherFeelsLikeC = Number(data.feelsLikeC) || 0;
                        sys.weatherMinC = Number(data.minC) || 0;
                        sys.weatherMaxC = Number(data.maxC) || 0;
                        sys.weatherHumidity = Number(data.humidity) || 0;
                        sys.weatherWindKmh = Number(data.windKmh) || 0;
                        sys.weatherPrecipProb = (data.precipProb !== undefined && data.precipProb !== null) ? Number(data.precipProb) : -1;
                        sys.weatherPressureHpa = (data.pressureHpa !== undefined && data.pressureHpa !== null) ? Number(data.pressureHpa) : -1;
                        sys.weatherUvIndex = (data.uvIndex !== undefined && data.uvIndex !== null) ? Number(data.uvIndex) : -1;
                        sys.weatherSunrise = String(data.sunrise || "");
                        sys.weatherSunset = String(data.sunset || "");
                        sys.weatherHourly = Array.isArray(data.hourly) ? data.hourly : [];
                        sys.weatherCondition = String(data.condition || "");
                        sys.weatherGlyph = String(data.glyph || "󰖐");
                        sys.weatherIsDay = data.isDay !== false;
                        sys.weatherCity = String(data.city || "");
                        sys.weatherError = "";
                    } else if (!sys.weatherReady) {
                        sys.weatherError = String((data && data.error) || "Sin conexión");
                    }
                } catch (e) {
                    if (!sys.weatherReady)
                        sys.weatherError = "Sin conexión";
                }
                sys.weatherLoading = false;
            }
        }
    }

    Timer {
        id: weatherTimer
        interval: 900000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: sys.refreshWeather(false)
    }

    function refreshWeather(force) {
        if (weatherProbe.running)
            return;
        sys.weatherLoading = true;
        weatherProbe.command = force
            ? ["bash", sys.weatherScriptPath, "--force"]
            : ["bash", sys.weatherScriptPath];
        weatherProbe.running = true;
    }

    function refreshAll() {
        if (!onceProbe.running)
            onceProbe.running = true;
        if (!sys.weatherReady && !sys.weatherLoading)
            sys.refreshWeather(false);
    }

    function refreshSlow() {
        if (!onceProbe.running)
            onceProbe.running = true;
    }
}
