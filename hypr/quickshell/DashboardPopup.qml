import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import Quickshell.Widgets

PanelWindow {
    id: dashWin

    required property bool panelOpen
    required property int activeTab
    required property var sysState
    required property date currentDate
    required property bool dndEnabled
    required property bool idleInhibited
    property int notifCount: 0
    property string activeTheme: "dark"
    property string searchQuery: ""
    property int barHeight: 40
    property bool notchMode: false
    property var barHitTester: null

    signal closeRequested()
    signal tabSelected(int tabIndex)
    signal toggleDndRequested()
    signal toggleIdleInhibitRequested()
    signal notifCenterRequested()
    signal networkRequested()
    signal vmsRequested()
    signal powerRequested()
    signal appActivated(var entry)
    signal actionActivated(var actionObj)
    signal overviewRequested()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    readonly property int barH: barHeight > 0 ? barHeight : (sysState ? sysState.barHeight : 40)
    readonly property int panelWidth: Math.min(860, Math.max(680, (dashWin.screen ? dashWin.screen.width : 1280) - 64))
    readonly property int cornerSize: Theme.concaveRadius
    property bool revealed: false
    property int mediaTick: 0
    property int selectedPlayerIndex: 0
    property bool draggingBrightness: false

    // Navegación por teclado del contenido (pestañas 1–4)
    property int focusIndex: -1
    property bool helpOpen: false
    property bool manualsOpen: false
    property int manualsFocusIndex: 0
    property bool keybindsOpen: false
    property var keybindEntries: []
    property string keybindsFilter: ""
    property bool fileSearchOpen: false
    property var fileEntries: []
    property string fileSearchFilter: ""
    property int fileSearchIndex: 0
    property bool fileSearchLoading: false
    property bool webappsOpen: false
    property string webappsTab: "open" // "open" | "install" | "remove"
    property var webappEntries: []
    property string webappInstallMode: "tile"
    property bool webappInstallIsolated: false
    property string webappStatusMsg: ""
    property bool webappStatusErr: false
    readonly property bool anyOverlayOpen: helpOpen || manualsOpen || keybindsOpen || fileSearchOpen || webappsOpen
    property Item focusRingItem: null
    property real focusRingX: 0
    property real focusRingY: 0
    property real focusRingW: 0
    property real focusRingH: 0

    // Navegación del calendario en Dashboard (Tab 1)
    property int displayYear: currentDate.getFullYear()
    property int displayMonth: currentDate.getMonth()
    readonly property bool isViewingCurrentMonth:
        displayYear === currentDate.getFullYear() && displayMonth === currentDate.getMonth()

    readonly property var tabMeta: [
        { id: "apps", label: "Apps", glyph: "󰀻" },
        { id: "dev", label: "Dev & IA", glyph: "󰚩" },
        { id: "media", label: "Media", glyph: "󰎆" },
        { id: "dashboard", label: "Dashboard", glyph: "󰕮" },
        { id: "system", label: "Sistema", glyph: "󰓅" }
    ]

    readonly property var monthNames: [
        "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio",
        "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"
    ]
    readonly property var weekdayShort: ["Lu", "Ma", "Mi", "Ju", "Vi", "Sá", "Do"]

    readonly property var calendarCells: {
        const y = displayYear;
        const m = displayMonth;
        const first = new Date(y, m, 1);
        const startOffset = (first.getDay() + 6) % 7;
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const prevMonthDays = new Date(y, m, 0).getDate();
        const todayY = currentDate.getFullYear();
        const todayM = currentDate.getMonth();
        const todayD = currentDate.getDate();
        const prevDate = new Date(y, m - 1, 1);
        const nextDate = new Date(y, m + 1, 1);

        const cells = [];
        for (let i = startOffset - 1; i >= 0; i--)
            cells.push({
                day: prevMonthDays - i,
                inMonth: false,
                isToday: false,
                year: prevDate.getFullYear(),
                month: prevDate.getMonth()
            });
        for (let d = 1; d <= daysInMonth; d++) {
            cells.push({
                day: d,
                inMonth: true,
                isToday: (y === todayY && m === todayM && d === todayD),
                year: y,
                month: m
            });
        }
        let nextDay = 1;
        while (cells.length % 7 !== 0 || cells.length < 42)
            cells.push({
                day: nextDay++,
                inMonth: false,
                isToday: false,
                year: nextDate.getFullYear(),
                month: nextDate.getMonth()
            });
        return cells;
    }

    // Audio (PipeWire)
    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property bool sinkReady: Boolean(defaultSink && defaultSink.audio)
    readonly property int sinkVolumePct: sinkReady
        ? Math.round(Math.max(0, Math.min(1.5, defaultSink.audio.volume || 0)) * 100)
        : 0
    readonly property bool sinkMuted: sinkReady ? Boolean(defaultSink.audio.muted) : false

    readonly property var defaultSource: Pipewire.defaultAudioSource
    readonly property bool sourceReady: Boolean(defaultSource && defaultSource.audio)
    readonly property int sourceVolumePct: sourceReady
        ? Math.round(Math.max(0, Math.min(1.5, defaultSource.audio.volume || 0)) * 100)
        : 0
    readonly property bool sourceMuted: sourceReady ? Boolean(defaultSource.audio.muted) : false

    // Bluetooth
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool hasBluetooth: Boolean(btAdapter)
    readonly property bool btEnabled: Boolean(btAdapter && btAdapter.enabled)
    readonly property var btConnectedDevice: {
        if (!btAdapter || !btAdapter.enabled || !btAdapter.devices)
            return null;
        const devs = btAdapter.devices.values;
        if (!devs)
            return null;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].connected)
                return devs[i];
        }
        return null;
    }

    // Reproductores MPRIS
    readonly property var playersList: {
        const list = Mpris.players.values;
        if (!list || list.length === 0)
            return [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i])
                out.push(list[i]);
        }
        return out;
    }

    readonly property var activePlayer: {
        if (!playersList || playersList.length === 0)
            return null;
        if (selectedPlayerIndex >= 0 && selectedPlayerIndex < playersList.length)
            return playersList[selectedPlayerIndex];
        for (let i = 0; i < playersList.length; i++) {
            if (playersList[i].isPlaying)
                return playersList[i];
        }
        return playersList[0];
    }

    // Batería (solo laptops)
    readonly property var batteryDev: UPower.displayDevice
    readonly property bool hasBattery: Boolean(batteryDev && batteryDev.isLaptopBattery && batteryDev.isPresent)
    readonly property int batteryPct: hasBattery ? Math.round((batteryDev.percentage || 0) * 100) : 0
    readonly property bool batteryCharging: hasBattery && (
        batteryDev.state === UPowerDeviceState.Charging ||
        batteryDev.state === UPowerDeviceState.PendingCharge
    )

    // Acciones IA unificadas (OpenCode como único backend)
    readonly property var aiQuickActions: [
        { cmd: "ask", glyph: "󰚩", title: "Preguntar", subtitle: "OpenCode mini", delay: false },
        { cmd: "open", glyph: "󰆍", title: "Abrir OpenCode", subtitle: "Super+Shift+I", delay: false },
        { cmd: "explain", glyph: "󰆧", title: "Explicar texto", subtitle: "Selección o clip", delay: false },
        { cmd: "error", glyph: "󰀪", title: "Explicar error", subtitle: "Desde portapapeles", delay: false }
    ]

    readonly property var aiContextActions: [
        { cmd: "window", glyph: "󰈈", title: "Ventana activa", subtitle: "Captura y análisis", delay: true },
        { cmd: "image", glyph: "󰋩", title: "Imagen clip", subtitle: "Analizar captura", delay: false },
        { cmd: "summarize", glyph: "󰊄", title: "Resumir", subtitle: "Viñetas clave", delay: false },
        { cmd: "translate", glyph: "󰗊", title: "Traducir", subtitle: "ES ↔ EN + copiar", delay: false },
        { cmd: "diff", glyph: "󰊢", title: "Revisar cambios", subtitle: "Diff del repo activo", delay: false },
        { cmd: "commit", glyph: "󰜘", title: "Mensaje commit", subtitle: "Conventional + copiar", delay: false }
    ]

    readonly property var captureActions: [
        { glyph: "󰆞", title: "Región (Swappy)", shortcut: "Print", isRec: false, delayMs: 220, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/screenshot-region.sh\""] },
        { glyph: "󰆟", title: "Región al clip", shortcut: "Ctrl+Print", isRec: false, delayMs: 220, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/screenshot-region.sh\" --raw"] },
        { glyph: "󰍹", title: "Pantalla completa", shortcut: "Shift+Print", isRec: false, delayMs: 260, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/screenshot-full.sh\""] },
        { glyph: (sysState && sysState.recordingActive) ? "󰓛" : "󰑋", title: (sysState && sysState.recordingActive) ? "Detener REC" : "Grabar monitor", shortcut: "Super+Shift+R", isRec: Boolean(sysState && sysState.recordingActive), delayMs: 180, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/screen-record.sh\""] },
        { glyph: "󰩭", title: "Grabar región", shortcut: "", isRec: false, delayMs: 220, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/screen-record.sh\" --region"] },
        { glyph: "󰈊", title: "Color (Hex)", shortcut: "Super+Shift+P", isRec: false, delayMs: 220, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/color-picker.sh\""] },
        { glyph: "󰊄", title: "OCR texto", shortcut: "Super+Ctrl+O", isRec: false, delayMs: 220, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/ocr-region.sh\""] }
    ]

    property var manualEntries: []

    Process {
        id: dashManualsProc
        command: [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/manuals.sh", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (!ln)
                        continue;
                    const tabIdx = ln.indexOf("\t");
                    const mid = tabIdx >= 0 ? ln.slice(0, tabIdx).trim() : ln;
                    const mtitle = tabIdx >= 0 ? ln.slice(tabIdx + 1).trim() : mid;
                    if (mid)
                        out.push({ id: mid, title: mtitle || mid });
                }
                dashWin.manualEntries = out;
                if (out.length === 0)
                    dashWin.manualsFocusIndex = 0;
                else if (dashWin.manualsFocusIndex >= out.length)
                    dashWin.manualsFocusIndex = out.length - 1;
            }
        }
    }

    Process {
        id: dashKeybindsProc
        command: [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/keybinds.sh", "--tsv"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (!ln)
                        continue;
                    const t = ln.indexOf("\t");
                    const combo = t >= 0 ? ln.slice(0, t).trim() : ln;
                    const action = t >= 0 ? ln.slice(t + 1).trim() : "";
                    if (combo)
                        out.push({ combo: combo, action: action });
                }
                dashWin.keybindEntries = out;
            }
        }
    }

    Process {
        id: dashFilesProc
        command: [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/file-search.sh", "--list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (ln)
                        out.push(ln);
                }
                dashWin.fileEntries = out;
                dashWin.fileSearchLoading = false;
                dashWin.fileSearchIndex = 0;
            }
        }
        onExited: dashWin.fileSearchLoading = false
    }

    Process {
        id: dashWebappsProc
        command: [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/webapp-install.sh", "list-tsv"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (!ln)
                        continue;
                    const p = ln.split("\t");
                    if (p.length >= 2 && p[0]) {
                        out.push({
                            slug: p[0],
                            name: p[1] || p[0],
                            mode: p[2] || "tile",
                            browser: p[3] || "",
                            url: p[4] || ""
                        });
                    }
                }
                dashWin.webappEntries = out;
            }
        }
    }

    Process {
        id: dashWebappActionProc
        property string kind: ""
        stdout: StdioCollector { id: waOut }
        stderr: StdioCollector { id: waErr }
        onExited: (exitCode) => {
            const msg = String(waOut.text || waErr.text || "").trim();
            if (exitCode !== 0) {
                dashWin.webappStatusErr = true;
                dashWin.webappStatusMsg = msg || "Error al ejecutar webapp-install.sh";
                return;
            }
            dashWin.webappStatusErr = false;
            dashWin.webappStatusMsg = kind === "install" ? "Web App instalada correctamente." : "Web App eliminada.";
            if (kind === "install") {
                waNameInput.text = "";
                waUrlInput.text = "";
            }
            if (!dashWebappsProc.running)
                dashWebappsProc.running = true;
        }
    }

    readonly property var filteredKeybinds: {
        const q = keybindsFilter.trim().toLowerCase();
        if (!q)
            return keybindEntries;
        const out = [];
        for (let i = 0; i < keybindEntries.length; i++) {
            const kb = keybindEntries[i];
            if ((kb.combo + " " + kb.action).toLowerCase().indexOf(q) !== -1)
                out.push(kb);
        }
        return out;
    }

    readonly property var filteredFiles: {
        const q = fileSearchFilter.trim().toLowerCase();
        const home = (Quickshell.env("HOME") || "");
        const out = [];
        const maxItems = 250;
        for (let i = 0; i < fileEntries.length; i++) {
            const p = fileEntries[i];
            const disp = (home && p.startsWith(home + "/")) ? ("~/" + p.slice(home.length + 1)) : p;
            if (!q || disp.toLowerCase().indexOf(q) !== -1 || p.toLowerCase().indexOf(q) !== -1) {
                out.push({ path: p, display: disp });
                if (out.length >= maxItems)
                    break;
            }
        }
        return out;
    }

    readonly property var devToolsActions: [
        { glyph: "󰅩", title: "Editor (Zed)", subtitle: "Super+C", actionType: "exec", delayMs: 0, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/editor.sh\""] },
        { glyph: "󰆍", title: "Scratchpad", subtitle: "Super+Shift+S", actionType: "exec", delayMs: 0, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/scratchpad.sh\""] },
        { glyph: "󰍹", title: "VMs (Quickemu)", subtitle: "~/VMs · ISO", actionType: "vms" },
        { glyph: "󰃭", title: "Tareas t3", subtitle: "Super+T", actionType: "t3" },
        { glyph: "󰓅", title: "Antigravity", subtitle: "Agente agy", actionType: "exec", delayMs: 0, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/ai.sh\" open-antigravity"] },
        { glyph: "󰡨", title: "lazydocker", subtitle: "Contenedores", actionType: "exec", delayMs: 0, cmd: ["kitty", "--class=tui-float", "--", "lazydocker"] },
        { glyph: "󰉋", title: "yazi", subtitle: "Super+Y", actionType: "exec", delayMs: 0, cmd: ["kitty", "--class=yazi", "--title=Yazi", "-e", "yazi"] },
        { glyph: "󰒍", title: "devctl doctor", subtitle: "Diagnóstico", actionType: "term-hold", delayMs: 0, termTitle: "devctl doctor", termCmd: "devctl doctor" },
        { glyph: "󰚰", title: "devctl update", subtitle: "Actualizar", actionType: "term-hold", delayMs: 0, termTitle: "devctl update", termCmd: "devctl update" },
        { glyph: "󰃢", title: "devctl clean --deep", subtitle: "Limpieza", actionType: "term-hold", delayMs: 0, termTitle: "devctl clean --deep", termCmd: "devctl clean --deep" },
        {
            glyph: "󰈙",
            title: "Ayuda & Manuales",
            subtitle: dashWin.manualEntries.length > 0
                ? (dashWin.manualEntries.length + (dashWin.manualEntries.length === 1 ? " guía · glow" : " guías · glow"))
                : "Guías · glow",
            actionType: "manuals"
        }
    ]

    readonly property var systemUtilActions: [
        { glyph: "󰅌", title: "Portapapeles", subtitle: "Super+V", actionType: "clipboard" },
        { glyph: "󰈞", title: "Buscar archivos", subtitle: "Super+Ctrl+F", actionType: "files" },
        { glyph: "󰖟", title: "Web Apps / PWAs", subtitle: "Instalar o quitar", actionType: "webapps" },
        { glyph: "󰌾", title: "Lockscreen", subtitle: "Estilo Hyprlock", actionType: "appearance" },
        { glyph: "󰌌", title: "Atajos activos", subtitle: "Super+F1", actionType: "keybinds" },
        { glyph: "󰑐", title: "Recargar Hyprland", subtitle: "Super+Esc", actionType: "exec", delayMs: 0, cmd: ["bash", "-c", "if hyprctl reload >/dev/null 2>&1; then notify-send -a Hyprland 'Hyprland' 'Configuración recargada'; else notify-send -u critical -a Hyprland 'Hyprland' 'Error al recargar configuración'; fi"] }
    ]

    function shiftMonth(delta) {
        let m = displayMonth + delta;
        let y = displayYear;
        while (m < 0) { m += 12; y -= 1; }
        while (m > 11) { m -= 12; y += 1; }
        displayYear = y;
        displayMonth = m;
    }

    function resetToToday() {
        displayYear = currentDate.getFullYear();
        displayMonth = currentDate.getMonth();
    }

    // Abre GNOME Calendar en la fecha indicada. --date usa el formato de fecha
    // corto del locale, así que se toma de `locale -k d_fmt` y se fuerza año
    // de 4 dígitos (en es_AR, por ejemplo, d_fmt es %d/%m/%y).
    function openSystemCalendar(year, month, day) {
        const pad = n => String(n).padStart(2, "0");
        const iso = year + "-" + pad(month + 1) + "-" + pad(day);
        dashWin.closeRequested();
        Quickshell.execDetached([
            "sh", "-c",
            "if ! command -v gnome-calendar >/dev/null 2>&1; then " +
            "notify-send -a Dashboard 'Calendario' 'GNOME Calendar no está instalado'; exit 0; fi; " +
            "fmt=$(locale -k d_fmt 2>/dev/null | sed -n 's/^d_fmt=\"\\(.*\\)\"$/\\1/p'); " +
            "fmt=$(printf '%s' \"${fmt:-%Y-%m-%d}\" | sed 's/%y/%Y/g'); " +
            "exec gnome-calendar --date \"$(date -d \"$1\" +\"$fmt\")\"",
            "_", iso
        ]);
    }

    function runScript(relPath, args) {
        const home = Quickshell.env("HOME") || "";
        Quickshell.execDetached([home + "/.config/hypr/scripts/" + relPath].concat(args || []));
    }

    function runAiAction(cmd, delayForWindowCapture) {
        const script = (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/ai.sh";
        dashWin.closeRequested();
        if (delayForWindowCapture)
            Quickshell.execDetached(["sh", "-c", "sleep 0.30 && exec \"$1\" \"$2\"", "_", script, cmd]);
        else
            Quickshell.execDetached([script, cmd]);
    }

    function closeAllOverlays() {
        helpOpen = false;
        manualsOpen = false;
        keybindsOpen = false;
        fileSearchOpen = false;
        webappsOpen = false;
    }

    function openManualsMenu() {
        closeAllOverlays();
        manualsFocusIndex = 0;
        manualsOpen = true;
        if (!dashManualsProc.running)
            dashManualsProc.running = true;
        dashScope.forceActiveFocus();
    }

    function openManualEntry(entry) {
        if (!entry || !entry.id)
            return;
        manualsOpen = false;
        closeRequested();
        runScript("manuals.sh", ["open", entry.id]);
    }

    function openKeybindsMenu() {
        closeAllOverlays();
        keybindsFilter = "";
        kbSearchInput.text = "";
        keybindsOpen = true;
        if (!dashKeybindsProc.running)
            dashKeybindsProc.running = true;
        kbSearchInput.forceActiveFocus();
    }

    function openFileSearchMenu() {
        closeAllOverlays();
        fileSearchFilter = "";
        fileSearchInput.text = "";
        fileSearchIndex = 0;
        fileSearchOpen = true;
        if (!dashFilesProc.running) {
            fileSearchLoading = true;
            dashFilesProc.running = true;
        }
        fileSearchInput.forceActiveFocus();
    }

    function openFileEntry(entry) {
        if (!entry || !entry.path)
            return;
        fileSearchOpen = false;
        closeRequested();
        Quickshell.execDetached(["xdg-open", entry.path]);
    }

    function openWebappsMenu() {
        closeAllOverlays();
        webappStatusMsg = "";
        webappStatusErr = false;
        webappsTab = "open";
        webappsOpen = true;
        if (!dashWebappsProc.running)
            dashWebappsProc.running = true;
        dashScope.forceActiveFocus();
    }

    function handleDashAction(act) {
        if (!act)
            return;
        if (act.actionType === "manuals") {
            openManualsMenu();
            return;
        }
        if (act.actionType === "keybinds") {
            openKeybindsMenu();
            return;
        }
        if (act.actionType === "files") {
            openFileSearchMenu();
            return;
        }
        if (act.actionType === "webapps") {
            openWebappsMenu();
            return;
        }
        actionActivated(act);
    }

    function cyclePowerProfile() {
        const cur = PowerProfiles.profile;
        if (cur === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (cur === PowerProfile.Balanced) {
            PowerProfiles.profile = PowerProfiles.hasPerformanceProfile
                ? PowerProfile.Performance
                : PowerProfile.PowerSaver;
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }

    function powerProfileLabel() {
        if (PowerProfiles.profile === PowerProfile.Performance)
            return "Rendimiento";
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return "Ahorro";
        return "Equilibrado";
    }

    function powerProfileGlyph() {
        if (PowerProfiles.profile === PowerProfile.Performance)
            return "󰓅";
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return "󰌪";
        return "󰾅";
    }

    function formatTrackTime(seconds) {
        const s = Math.max(0, Math.floor(Number(seconds) || 0));
        const m = Math.floor(s / 60);
        const rem = s % 60;
        return m + ":" + String(rem).padStart(2, "0");
    }

    function resolveTrayIcon(rawIcon) {
        const s = String(rawIcon || "");
        if (!s)
            return "";
        if (s.startsWith("image://") || s.startsWith("file://") || s.startsWith("qrc:/"))
            return s;
        if (s.startsWith("/"))
            return "file://" + s;
        return Quickshell.iconPath(s, true);
    }

    function trayItemLabel(item) {
        if (!item)
            return "App";
        const candidates = [item.tooltipTitle, item.title, item.id];
        for (let i = 0; i < candidates.length; i++) {
            const s = String(candidates[i] || "").trim();
            if (s.length > 0)
                return s;
        }
        return "App";
    }

    // ---------------------------------------------------------------------
    // Navegación por teclado del contenido (pestañas 1–4)
    // Cada descriptor apunta a un control visible y sabe cómo activarse.
    // ---------------------------------------------------------------------
    function descriptorItem(fd) {
        if (!fd)
            return null;
        if (fd.item)
            return fd.item;
        if (fd.repeater)
            return fd.repeater.itemAt(fd.index) || null;
        return null;
    }

    function focusableDescriptors() {
        const out = [];
        if (activeTab === 1) {
            out.push({ item: aiSvcBtn, id: "aiService" });
            for (let i = 0; i < aiQuickRepeater.count; i++)
                out.push({ repeater: aiQuickRepeater, index: i, id: "aiQuick", data: aiQuickActions[i] });
            for (let i = 0; i < aiContextRepeater.count; i++)
                out.push({ repeater: aiContextRepeater, index: i, id: "aiContext", data: aiContextActions[i] });
            for (let i = 0; i < devToolsRepeater.count; i++)
                out.push({ repeater: devToolsRepeater, index: i, id: "dev", data: devToolsActions[i] });
        } else if (activeTab === 2) {
            for (let i = 0; i < playerPillRepeater.count; i++)
                out.push({ repeater: playerPillRepeater, index: i, id: "player", data: i });
            out.push({ item: mPrevM, id: "mediaPrev" });
            out.push({ item: mPlayM, id: "mediaPlay" });
            out.push({ item: mNextM, id: "mediaNext" });
            out.push({ item: outMuteM, id: "outMute" });
            out.push({ item: outSliderM, id: "outVol", kind: "hslider" });
            out.push({ item: micMuteM, id: "micMute" });
            out.push({ item: micSliderHM, id: "micVol", kind: "hslider" });
            if (sysState && sysState.hasBacklight)
                out.push({ item: brSliderHM, id: "bright", kind: "hslider" });
            for (let i = 0; i < capRepeater.count; i++)
                out.push({ repeater: capRepeater, index: i, id: "capture", data: captureActions[i] });
            out.push({ item: pavuM, id: "pavu" });
        } else if (activeTab === 3) {
            out.push({ item: dashWeatherCard, id: "weather" });
            out.push({ item: qNetTile, id: "net" });
            out.push({ item: qBtTile, id: "bt" });
            out.push({ item: qDndTile, id: "dnd" });
            out.push({ item: qNlTile, id: "nightlight" });
            out.push({ item: qIdleTile, id: "idle" });
            out.push({ item: qPpTile, id: "powerprofile" });
            out.push({ item: dashNotifTile, id: "notifCenter" });
            out.push({ item: dashSvcTile, id: "sysServices" });
            out.push({ item: dashSshTile, id: "sysSsh" });
            out.push({ item: dashSessionTile, id: "dashSession" });
            out.push({ item: cPrevM, id: "calPrev" });
            if (!isViewingCurrentMonth)
                out.push({ item: todayChipM, id: "calToday" });
            out.push({ item: cNextM, id: "calNext" });
        } else if (activeTab === 4) {
            out.push({ item: openBtopM, id: "btop" });
            for (let i = 0; i < trayRepeater.count; i++)
                out.push({ repeater: trayRepeater, index: i, id: "tray", data: SystemTray.items.values[i] });
            for (let i = 0; i < sysUtilRepeater.count; i++)
                out.push({ repeater: sysUtilRepeater, index: i, id: "sysUtil", data: systemUtilActions[i] });
        }
        return out;
    }

    function visibleFocusDescriptors() {
        return focusableDescriptors().filter(fd => {
            const it = descriptorItem(fd);
            return Boolean(it && it.visible && it.width > 0 && it.height > 0);
        });
    }

    function focusItemCenter(it) {
        return it.mapToItem(dashSurface, it.width / 2, it.height / 2);
    }

    function updateFocusRing() {
        const list = visibleFocusDescriptors();
        if (focusIndex < 0 || focusIndex >= list.length) {
            focusRingItem = null;
            return;
        }
        const it = descriptorItem(list[focusIndex]);
        if (!it) {
            focusRingItem = null;
            return;
        }
        const p = it.mapToItem(dashSurface, 0, 0);
        focusRingItem = it;
        focusRingX = p.x;
        focusRingY = p.y;
        focusRingW = it.width;
        focusRingH = it.height;
    }

    function focusItemRect(it) {
        const p = it.mapToItem(dashSurface, 0, 0);
        return { x: p.x, y: p.y, w: it.width, h: it.height };
    }

    function intervalOverlap(a0, a1, b0, b1) {
        return Math.min(a1, b1) - Math.max(a0, b0);
    }

    function moveFocus(dx, dy) {
        if (activeTab === 0)
            return false;
        const list = visibleFocusDescriptors();
        if (list.length === 0)
            return false;
        if (focusIndex < 0 || focusIndex >= list.length) {
            // Sin foco previo, la dirección elige el extremo lógico.
            focusIndex = (dx < 0 || dy < 0) ? list.length - 1 : 0;
            updateFocusRing();
            return true;
        }
        const cur = list[focusIndex];
        const curItem = descriptorItem(cur);
        if (!curItem)
            return false;

        // Los sliders ajustan con las flechas de su eje; el otro eje mueve el foco.
        if (cur.kind === "vslider" && dy !== 0) {
            adjustFocus(dy * 0.05);
            return true;
        }
        if (cur.kind === "hslider" && dx !== 0) {
            adjustFocus(dx * 0.05);
            return true;
        }

        const cr = focusItemRect(curItem);
        const ccx = cr.x + cr.w / 2;
        const ccy = cr.y + cr.h / 2;
        let best = -1;
        let bestScore = Infinity;
        for (let i = 0; i < list.length; i++) {
            if (i === focusIndex)
                continue;
            const it = descriptorItem(list[i]);
            if (!it)
                continue;

            const r = focusItemRect(it);
            const vx = (r.x + r.w / 2) - ccx;
            const vy = (r.y + r.h / 2) - ccy;
            if (dx !== 0 && Math.sign(vx) !== dx)
                continue;
            if (dy !== 0 && Math.sign(vy) !== dy)
                continue;

            const primary = Math.abs(dx !== 0 ? vx : vy);
            if (primary < 2)
                continue;
            const secondary = Math.abs(dx !== 0 ? vy : vx);

            // La distancia en el eje de movimiento manda: así nunca se saltea
            // una fila/columna intermedia. La alineación (misma fila o columna)
            // y la distancia lateral solo desempatan.
            const aligned = dx !== 0
                ? intervalOverlap(cr.y, cr.y + cr.h, r.y, r.y + r.h) > Math.min(cr.h, r.h) * 0.25
                : intervalOverlap(cr.x, cr.x + cr.w, r.x, r.x + r.w) > Math.min(cr.w, r.w) * 0.25;
            const score = primary * 1e6 + (aligned ? 0 : 1e5) + secondary;

            if (score < bestScore) {
                bestScore = score;
                best = i;
            }
        }
        if (best >= 0) {
            focusIndex = best;
            updateFocusRing();
        }
        return true;
    }

    function focusEdge(toFirst) {
        if (activeTab === 0)
            return false;
        const list = visibleFocusDescriptors();
        if (list.length === 0)
            return false;
        focusIndex = toFirst ? 0 : list.length - 1;
        updateFocusRing();
        return true;
    }

    function adjustFocus(delta) {
        const list = visibleFocusDescriptors();
        if (focusIndex < 0 || focusIndex >= list.length)
            return;
        const fd = list[focusIndex];
        if (fd.id === "vol" || fd.id === "outVol") {
            if (!sinkReady)
                return;
            const next = Math.max(0.0, Math.min(1.0, (defaultSink.audio.volume || 0) + delta));
            defaultSink.audio.muted = false;
            defaultSink.audio.volume = next;
        } else if (fd.id === "mic" || fd.id === "micVol") {
            if (!sourceReady)
                return;
            const next = Math.max(0.0, Math.min(1.0, (defaultSource.audio.volume || 0) + delta));
            defaultSource.audio.muted = false;
            defaultSource.audio.volume = next;
        } else if (fd.id === "bright") {
            const base = sysState ? sysState.brightnessPercent : 50;
            const pct = Math.max(5, Math.min(100, Math.round(base + delta * 100)));
            if (sysState)
                sysState.brightnessPercent = pct;
            Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", pct + "%"]);
        }
    }

    function activateFocus() {
        const list = visibleFocusDescriptors();
        if (focusIndex < 0 || focusIndex >= list.length)
            return false;
        const fd = list[focusIndex];
        switch (fd.id) {
        case "net":
            networkRequested();
            break;
        case "bt":
            closeRequested();
            Quickshell.execDetached(["blueman-manager"]);
            break;
        case "dnd":
            toggleDndRequested();
            break;
        case "nightlight":
            runScript("nightlight-toggle.sh", []);
            if (sysState)
                sysState.refreshAll();
            break;
        case "idle":
            toggleIdleInhibitRequested();
            break;
        case "powerprofile":
            cyclePowerProfile();
            break;
        case "weather":
            if (sysState)
                sysState.refreshWeather(true);
            break;
        case "notifCenter":
            notifCenterRequested();
            break;
        case "sysServices":
        case "sysSsh":
            tabSelected(4);
            break;
        case "dashSession":
            tabSelected((sysState && sysState.recordingActive) ? 2 : 1);
            break;
        case "vol":
        case "outVol":
            if (sinkReady)
                defaultSink.audio.muted = !defaultSink.audio.muted;
            break;
        case "mic":
        case "micVol":
            if (sourceReady)
                defaultSource.audio.muted = !defaultSource.audio.muted;
            break;
        case "bright":
            break;
        case "mediaPrev":
            if (activePlayer && activePlayer.canGoPrevious)
                activePlayer.previous();
            break;
        case "mediaPlay":
            if (activePlayer && activePlayer.canTogglePlaying)
                activePlayer.togglePlaying();
            break;
        case "mediaNext":
            if (activePlayer && activePlayer.canGoNext)
                activePlayer.next();
            break;
        case "calPrev": {
            const wasCurrent = isViewingCurrentMonth;
            shiftMonth(-1);
            if (wasCurrent !== isViewingCurrentMonth)
                focusIndex = -1;
            break;
        }
        case "calToday":
            resetToToday();
            focusIndex = -1;
            break;
        case "calNext": {
            const wasCurrent = isViewingCurrentMonth;
            shiftMonth(1);
            if (wasCurrent !== isViewingCurrentMonth)
                focusIndex = -1;
            break;
        }
        case "player":
            selectedPlayerIndex = fd.data;
            break;
        case "capture":
            actionActivated(fd.data);
            break;
        case "aiService":
            runScript("ai.sh", ["service", "toggle"]);
            break;
        case "aiQuick":
        case "aiContext":
            runAiAction(fd.data.cmd, fd.data.delay);
            break;
        case "dev":
        case "sysUtil":
            handleDashAction(fd.data);
            break;
        case "btop":
            closeRequested();
            Quickshell.execDetached(["kitty", "--", "btop"]);
            break;
        case "tray": {
            if (fd.data)
                fd.data.activate();
            break;
        }
        case "pavu":
            closeRequested();
            Quickshell.execDetached(["pavucontrol"]);
            break;
        }
        return true;
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (dashWin.panelOpen)
                dashWin.revealed = true;
        }
    }

    Timer {
        id: mediaProgressTimer
        interval: 1000
        repeat: true
        running: dashWin.panelOpen && dashWin.activeTab === 2 && Boolean(dashWin.activePlayer && dashWin.activePlayer.isPlaying)
        onTriggered: dashWin.mediaTick += 1
    }

    Timer {
        id: focusTimer
        interval: 20
        repeat: false
        onTriggered: dashWin.applyCurrentFocus()
    }

    // Reubica el anillo de foco mientras se animan las transiciones de pestaña.
    Timer {
        id: focusRingTimer
        interval: 80
        repeat: true
        running: dashWin.panelOpen && dashWin.activeTab !== 0 && dashWin.focusIndex >= 0
        onTriggered: dashWin.updateFocusRing()
    }

    function applyCurrentFocus() {
        if (!panelOpen)
            return;
        if (activeTab === 0) {
            globalSearchInput.forceActiveFocus();
            globalSearchInput.cursorPosition = globalSearchInput.text.length;
        } else {
            dashScope.forceActiveFocus();
        }
    }

    Component.onCompleted: {
        resetToToday();
        dashManualsProc.running = true;
        if (panelOpen) {
            globalSearchInput.text = "";
            searchQuery = "";
            tabApps.resetSelection();
            applyCurrentFocus();
            focusTimer.restart();
            revealTimer.restart();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            resetToToday();
            globalSearchInput.text = "";
            searchQuery = "";
            tabApps.resetSelection();
            focusIndex = -1;
            closeAllOverlays();
            updateFocusRing();
            applyCurrentFocus();
            focusTimer.restart();
            revealTimer.restart();
        } else {
            revealTimer.stop();
            focusTimer.stop();
            focusIndex = -1;
            closeAllOverlays();
            focusRingItem = null;
            revealed = false;
        }
    }

    onActiveTabChanged: {
        focusIndex = -1;
        closeAllOverlays();
        updateFocusRing();
        if (panelOpen)
            focusTimer.restart();
    }

    onFocusIndexChanged: updateFocusRing()

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-dashboard"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask

    color: "transparent"

    Region {
        id: emptyMask
    }

    FocusScope {
        id: dashScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (dashWin.anyOverlayOpen) {
                dashWin.closeAllOverlays();
                dashWin.applyCurrentFocus();
                return;
            }
            dashWin.closeRequested();
        }
        Keys.onPressed: event => {
            const tabCount = dashWin.tabMeta.length;

            if (event.key === Qt.Key_F1) {
                const nextHelp = !dashWin.helpOpen;
                dashWin.closeAllOverlays();
                dashWin.helpOpen = nextHelp;
                event.accepted = true;
                return;
            }
            if (dashWin.helpOpen || dashWin.keybindsOpen || dashWin.fileSearchOpen || dashWin.webappsOpen) {
                if (dashWin.keybindsOpen || dashWin.fileSearchOpen || dashWin.webappsOpen)
                    return;
                event.accepted = true;
                return;
            }
            if (dashWin.manualsOpen) {
                const count = dashWin.manualEntries.length;
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    if (count > 0)
                        dashWin.manualsFocusIndex = (dashWin.manualsFocusIndex + 1) % count;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    if (count > 0)
                        dashWin.manualsFocusIndex = (dashWin.manualsFocusIndex - 1 + count) % count;
                } else if (event.key === Qt.Key_Home) {
                    dashWin.manualsFocusIndex = 0;
                } else if (event.key === Qt.Key_End) {
                    if (count > 0)
                        dashWin.manualsFocusIndex = count - 1;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    if (count > 0 && dashWin.manualsFocusIndex >= 0 && dashWin.manualsFocusIndex < count)
                        dashWin.openManualEntry(dashWin.manualEntries[dashWin.manualsFocusIndex]);
                }
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_1) {
                dashWin.tabSelected(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                dashWin.tabSelected(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                dashWin.tabSelected(2);
                event.accepted = true;
            } else if (event.key === Qt.Key_4) {
                dashWin.tabSelected(3);
                event.accepted = true;
            } else if (event.key === Qt.Key_5) {
                dashWin.tabSelected(4);
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                dashWin.tabSelected((dashWin.activeTab + 1) % tabCount);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab) {
                dashWin.tabSelected((dashWin.activeTab + tabCount - 1) % tabCount);
                event.accepted = true;
            } else if (
                dashWin.activeTab !== 0 &&
                (event.key === Qt.Key_Left || event.key === Qt.Key_Right ||
                 event.key === Qt.Key_Up || event.key === Qt.Key_Down) &&
                !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            ) {
                event.accepted = dashWin.moveFocus(
                    event.key === Qt.Key_Left ? -1 : (event.key === Qt.Key_Right ? 1 : 0),
                    event.key === Qt.Key_Up ? -1 : (event.key === Qt.Key_Down ? 1 : 0)
                );
            } else if (dashWin.activeTab !== 0 && (event.key === Qt.Key_Home || event.key === Qt.Key_End)) {
                event.accepted = dashWin.focusEdge(event.key === Qt.Key_Home);
            } else if (
                dashWin.activeTab !== 0 &&
                dashWin.focusIndex >= 0 &&
                (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
            ) {
                event.accepted = dashWin.activateFocus();
            } else if (event.key === Qt.Key_Slash || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_K)) {
                dashWin.tabSelected(0);
                focusTimer.restart();
                event.accepted = true;
            } else if (
                dashWin.activeTab !== 0 &&
                !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) &&
                event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32
            ) {
                globalSearchInput.text = event.text;
                dashWin.searchQuery = event.text;
                dashWin.tabSelected(0);
                focusTimer.restart();
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: dashWin.panelOpen
            onClicked: dashWin.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: dashWin.barH
            z: 50
            barH: dashWin.barH
            screen: dashWin.screen
            active: dashWin.panelOpen
            currentTarget: dashWin.activeTab === 0 ? "apps" : (dashWin.activeTab === 1 ? "ai" : (dashWin.activeTab === 2 ? "media" : (dashWin.activeTab === 4 ? "system" : "dashboard")))
            barHitTester: dashWin.barHitTester
            onMenuHovered: (scr, target) => dashWin.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => dashWin.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => dashWin.barWorkspaceClicked(wsId)
            onOutsideClicked: dashWin.closeRequested()
        }

        // Borde sutil inferior de la barra superior a ambos lados del desplegable
        Rectangle {
            visible: !dashWin.notchMode
            anchors.left: parent.left
            anchors.right: dashDock.left
            anchors.rightMargin: dashDock.height >= dashWin.cornerSize ? dashWin.cornerSize : 0
            y: dashWin.barH - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: dashWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: dashWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            visible: !dashWin.notchMode
            anchors.left: dashDock.right
            anchors.leftMargin: dashDock.height >= dashWin.cornerSize ? dashWin.cornerSize : 0
            anchors.right: parent.right
            y: dashWin.barH - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: dashWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: dashWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Popout central grande acoplado a la barra superior (o flotante a 8px en modo notch)
        Item {
            id: dashDock
            anchors.top: parent.top
            anchors.topMargin: dashWin.notchMode ? (dashWin.barH + 8) : dashWin.barH
            anchors.horizontalCenter: parent.horizontalCenter
            width: dashWin.panelWidth
            height: dashWin.revealed ? (dashBody.implicitHeight + 32) : 0
            opacity: dashWin.revealed ? 1.0 : 0.0

            Behavior on height {
                NumberAnimation {
                    duration: dashWin.revealed ? Theme.animTab : Theme.animClose
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: dashWin.revealed ? Theme.curveDecel : Theme.curveAccel
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: dashWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }

            ConcaveCorner {
                position: "top-right"
                size: dashWin.cornerSize
                color: Theme.surface
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.right: dashSurface.left
                visible: !dashWin.notchMode && dashDock.height >= dashWin.cornerSize
            }

            ConcaveCorner {
                position: "top-left"
                size: dashWin.cornerSize
                color: Theme.surface
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.left: dashSurface.right
                visible: !dashWin.notchMode && dashDock.height >= dashWin.cornerSize
            }

            Item {
                id: dashSurface
                anchors.fill: parent
                clip: true

                readonly property real cornerR: Math.max(2, Math.min(Theme.radiusLarge, height - Theme.concaveRadius))
                readonly property real halfB: Theme.popoutBorderWidth / 2.0

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: dashWin.notchMode ? parent.height : (parent.height + Theme.radiusLarge)
                    radius: Theme.radiusLarge
                    color: Theme.surface
                    border.width: dashWin.notchMode ? Theme.popoutBorderWidth : 0
                    border.color: Theme.popoutBorder
                    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    visible: !dashWin.notchMode && dashDock.height >= Theme.concaveRadius

                    ShapePath {
                        strokeWidth: Theme.popoutBorderWidth
                        strokeColor: Theme.popoutBorder
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        startX: dashSurface.halfB
                        startY: Theme.concaveRadius

                        PathLine {
                            x: dashSurface.halfB
                            y: dashSurface.height - dashSurface.cornerR
                        }
                        PathArc {
                            x: dashSurface.cornerR
                            y: dashSurface.height - dashSurface.halfB
                            radiusX: dashSurface.cornerR - dashSurface.halfB
                            radiusY: dashSurface.cornerR - dashSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: dashSurface.width - dashSurface.cornerR
                            y: dashSurface.height - dashSurface.halfB
                        }
                        PathArc {
                            x: dashSurface.width - dashSurface.halfB
                            y: dashSurface.height - dashSurface.cornerR
                            radiusX: dashSurface.cornerR - dashSurface.halfB
                            radiusY: dashSurface.cornerR - dashSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: dashSurface.width - dashSurface.halfB
                            y: Theme.concaveRadius
                        }
                    }
                }

                HudBrackets {
                    anchors.fill: parent
                    showTopCorners: dashWin.notchMode
                    bracketColor: Theme.primary
                    bracketOpacity: 0.45
                    bracketSize: 10
                    tagText: "SYS // CORE"
                }

                // Absorbe clics internos
                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: dashBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    y: dashWin.revealed ? 14 : -14
                    spacing: 16

                    Behavior on y {
                        NumberAnimation {
                            duration: dashWin.revealed ? Theme.animPop : Theme.animClose
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: dashWin.revealed ? Theme.curveExpressive : Theme.curveAccel
                        }
                    }

                    // =========================================================
                    // CABECERA CON PESTAÑAS + INDICADOR DESLIZANTE
                    // =========================================================
                    // Tabs estilo Caelestia con indicador deslizante Material 3
                    Item {
                        id: tabStrip
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44

                        readonly property int tabCount: dashWin.tabMeta.length
                        readonly property real tabW: width / Math.max(1, tabCount)
                        property int pendingHoverTab: -1
                        property int entryTab: -1
                        property real entryX: -1
                        property real entryY: -1

                        Timer {
                            id: tabHoverTimer
                            interval: 80
                            repeat: false
                            onTriggered: {
                                if (dashWin.panelOpen && !dashWin.anyOverlayOpen
                                        && tabStrip.pendingHoverTab >= 0
                                        && tabStrip.pendingHoverTab !== dashWin.activeTab) {
                                    dashWin.tabSelected(tabStrip.pendingHoverTab);
                                }
                                tabStrip.pendingHoverTab = -1;
                            }
                        }

                        Connections {
                            target: dashWin
                            function onPanelOpenChanged() {
                                if (!dashWin.panelOpen) {
                                    tabHoverTimer.stop();
                                    tabStrip.pendingHoverTab = -1;
                                    tabStrip.entryTab = -1;
                                    tabStrip.entryX = -1;
                                    tabStrip.entryY = -1;
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Theme.outlineVariant
                            opacity: 0.55
                        }

                        Rectangle {
                            x: dashWin.activeTab * tabStrip.tabW + 4
                            y: 2
                            width: Math.max(0, tabStrip.tabW - 8)
                            height: tabStrip.height - 8
                            radius: Theme.radiusSmall
                            color: Theme.surfaceContainer

                            Behavior on x {
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.curveDecel
                                }
                            }
                        }

                        Rectangle {
                            width: Theme.isHud ? Math.max(48, tabStrip.tabW - 16) : Math.min(76, Math.max(40, tabStrip.tabW * 0.48))
                            height: Theme.isHud ? 2 : 3
                            radius: Theme.isHud ? 0 : 2
                            color: Theme.isHud ? Theme.hudAmber : Theme.primary
                            anchors.bottom: parent.bottom
                            x: dashWin.activeTab * tabStrip.tabW + (tabStrip.tabW - width) / 2

                            Behavior on x {
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.curveDecel
                                }
                            }
                        }

                        Row {
                            anchors.fill: parent

                            Repeater {
                                model: dashWin.tabMeta

                                Item {
                                    id: tabBtn
                                    required property var modelData
                                    required property int index
                                    readonly property bool isCurrent: dashWin.activeTab === index

                                    width: tabStrip.tabW
                                    height: tabStrip.height

                                    Row {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -2
                                        spacing: 7

                                        Text {
                                            text: tabBtn.modelData.glyph
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(16)
                                            color: tabBtn.isCurrent ? Theme.primary : Theme.fgSubtle
                                            anchors.verticalCenter: parent.verticalCenter

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                        }

                                        Text {
                                            text: Theme.isHud
                                                ? ("0" + (tabBtn.index + 1) + " // " + tabBtn.modelData.label.toUpperCase())
                                                : tabBtn.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(Theme.isHud ? 11 : 13)
                                            font.weight: tabBtn.isCurrent ? Font.Bold : Font.Medium
                                            color: tabBtn.isCurrent ? (Theme.isHud ? Theme.primary : Theme.fg) : Theme.fgSubtle
                                            anchors.verticalCenter: parent.verticalCenter

                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                        }
                                    }

                                    MouseArea {
                                        id: tabMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: {
                                            tabStrip.entryTab = tabBtn.index;
                                            tabStrip.entryX = tabMouse.mouseX;
                                            tabStrip.entryY = tabMouse.mouseY;
                                        }
                                        onPositionChanged: mouse => {
                                            if (!dashWin.panelOpen || dashWin.anyOverlayOpen)
                                                return;
                                            if (tabStrip.entryTab === tabBtn.index && tabStrip.entryX >= 0) {
                                                if (Math.abs(mouse.x - tabStrip.entryX) + Math.abs(mouse.y - tabStrip.entryY) < 0.5)
                                                    return;
                                                tabStrip.entryTab = -1;
                                                tabStrip.entryX = -1;
                                                tabStrip.entryY = -1;
                                            }
                                            if (tabBtn.index !== dashWin.activeTab) {
                                                if (tabStrip.pendingHoverTab !== tabBtn.index || !tabHoverTimer.running) {
                                                    tabStrip.pendingHoverTab = tabBtn.index;
                                                    tabHoverTimer.restart();
                                                }
                                            } else {
                                                tabHoverTimer.stop();
                                                tabStrip.pendingHoverTab = -1;
                                            }
                                        }
                                        onExited: {
                                            if (tabStrip.pendingHoverTab === tabBtn.index) {
                                                tabHoverTimer.stop();
                                                tabStrip.pendingHoverTab = -1;
                                            }
                                            if (tabStrip.entryTab === tabBtn.index) {
                                                tabStrip.entryTab = -1;
                                                tabStrip.entryX = -1;
                                                tabStrip.entryY = -1;
                                            }
                                        }
                                        onClicked: {
                                            tabHoverTimer.stop();
                                            tabStrip.pendingHoverTab = -1;
                                            dashWin.tabSelected(tabBtn.index);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // CUERPO DE PESTAÑAS (altura y transición fluidas)
                    // =========================================================
                    Item {
                        id: tabContentHost
                        Layout.fillWidth: true
                        Layout.preferredHeight: {
                            if (dashWin.activeTab === 0) return 376;
                            if (dashWin.activeTab === 1) return tabDevAi.implicitHeight;
                            if (dashWin.activeTab === 2) return tabMedia.implicitHeight;
                            if (dashWin.activeTab === 3) return tabDashboard.implicitHeight;
                            return tabSystem.implicitHeight;
                        }
                        clip: true

                        // -----------------------------------------------------
                        // TAB 0: APPS Y BUSCADOR GLOBAL
                        // -----------------------------------------------------
                        NotchAppsTab {
                            id: tabApps
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 376
                            y: 0
                            opacity: dashWin.activeTab === 0 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: dashWin.activeTab === 0

                            searchQuery: dashWin.searchQuery
                            activeTheme: dashWin.activeTheme
                            recordingActive: Boolean(dashWin.sysState && dashWin.sysState.recordingActive)
                            nightlightActive: Boolean(dashWin.sysState && dashWin.sysState.nightlightActive)

                            onAppActivated: entry => dashWin.appActivated(entry)
                            onActionActivated: act => dashWin.handleDashAction(act)

                            Behavior on opacity {
                                enabled: dashWin.activeTab === 0
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }
                        }

                        // -----------------------------------------------------
                        // TAB 3: DASHBOARD (estilo Caelestia + Quick Controls)
                        // -----------------------------------------------------
                        RowLayout {
                            id: tabDashboard
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: 0
                            opacity: dashWin.activeTab === 3 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: dashWin.activeTab === 3
                            spacing: 12

                            Behavior on opacity {
                                enabled: dashWin.activeTab === 3
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }

                            // COLUMNA PRINCIPAL IZQUIERDA (Clima expandido + Calendario)
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 10

                                // Tarjeta Estado del Tiempo expandida (clic refresca el clima)
                                Rectangle {
                                    id: dashWeatherCard
                                    readonly property bool ready: Boolean(dashWin.sysState && dashWin.sysState.weatherReady)
                                    readonly property bool loading: Boolean(dashWin.sysState && dashWin.sysState.weatherLoading)
                                    readonly property bool stale: Boolean(dashWin.sysState && dashWin.sysState.weatherStale)
                                    readonly property var hourly: (dashWin.sysState && Array.isArray(dashWin.sysState.weatherHourly))
                                        ? dashWin.sysState.weatherHourly
                                        : []
                                    readonly property int precipProb: dashWin.sysState ? dashWin.sysState.weatherPrecipProb : -1
                                    readonly property int uvIndex: dashWin.sysState ? dashWin.sysState.weatherUvIndex : -1
                                    readonly property int pressureHpa: dashWin.sysState ? dashWin.sysState.weatherPressureHpa : -1
                                    readonly property string sunrise: dashWin.sysState ? String(dashWin.sysState.weatherSunrise || "") : ""
                                    readonly property string sunset: dashWin.sysState ? String(dashWin.sysState.weatherSunset || "") : ""
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 162
                                    radius: Theme.radiusMedium
                                    color: weatherM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        // Encabezado: ciudad + caché + sol + mín/máx o refrescar
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                text: (dashWeatherCard.ready && dashWin.sysState.weatherCity)
                                                    ? dashWin.sysState.weatherCity
                                                    : "Clima"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: Theme.fg
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: dashWeatherCard.ready && dashWeatherCard.stale
                                                text: "caché"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(10)
                                                color: Theme.fgSubtle
                                            }

                                            Text {
                                                visible: dashWeatherCard.ready && dashWeatherCard.sunrise !== "" && dashWeatherCard.sunset !== ""
                                                text: "󰖜 " + dashWeatherCard.sunrise + "  󰖛 " + dashWeatherCard.sunset
                                                font.family: Theme.monoFontFamily
                                                font.features: ({ "tnum": 1 })
                                                font.pixelSize: Theme.fs(10)
                                                color: Theme.fgSubtle
                                            }

                                            Rectangle {
                                                readonly property bool showRefresh: dashWeatherCard.loading || weatherM.containsMouse
                                                visible: showRefresh || dashWeatherCard.ready
                                                height: 20
                                                width: weatherChipTxt.implicitWidth + 12
                                                radius: Theme.radiusFull
                                                color: Theme.surfaceContainerHighest

                                                Text {
                                                    id: weatherChipTxt
                                                    anchors.centerIn: parent
                                                    text: parent.showRefresh
                                                        ? "󰑐"
                                                        : (dashWin.sysState.weatherMinC + "° / " + dashWin.sysState.weatherMaxC + "°")
                                                    font.family: parent.showRefresh ? Theme.fontFamily : Theme.monoFontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.Bold
                                                    color: Theme.fgMuted
                                                }
                                            }
                                        }

                                        // Estado con datos
                                        ColumnLayout {
                                            visible: dashWeatherCard.ready
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 8
                                            opacity: dashWeatherCard.stale ? 0.78 : 1.0

                                            // Fila principal: temperatura actual + métricas 2x2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 12

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    Text {
                                                        text: dashWin.sysState ? dashWin.sysState.weatherGlyph : "󰖐"
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(32)
                                                        color: Theme.primary
                                                    }

                                                    Text {
                                                        text: (dashWin.sysState ? dashWin.sysState.weatherTempC : 0) + "°"
                                                        font.family: Theme.monoFontFamily
                                                        font.features: ({ "tnum": 1 })
                                                        font.pixelSize: Theme.fs(30)
                                                        font.weight: Font.Bold
                                                        color: Theme.fg
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1

                                                        Text {
                                                            text: dashWin.sysState ? dashWin.sysState.weatherCondition : ""
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fs(13)
                                                            font.weight: Font.DemiBold
                                                            color: Theme.fg
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            text: "Sensación " + (dashWin.sysState ? dashWin.sysState.weatherFeelsLikeC : 0) + "°"
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fs(11)
                                                            color: Theme.fgSubtle
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }

                                                GridLayout {
                                                    columns: 2
                                                    columnSpacing: 12
                                                    rowSpacing: 3

                                                    Text {
                                                        text: "󰖎 " + (dashWin.sysState ? dashWin.sysState.weatherHumidity : 0) + "%"
                                                        font.family: Theme.monoFontFamily
                                                        font.features: ({ "tnum": 1 })
                                                        font.pixelSize: Theme.fs(11)
                                                        color: Theme.fgMuted
                                                    }

                                                    Text {
                                                        text: "󰖝 " + (dashWin.sysState ? dashWin.sysState.weatherWindKmh : 0) + " km/h"
                                                        font.family: Theme.monoFontFamily
                                                        font.features: ({ "tnum": 1 })
                                                        font.pixelSize: Theme.fs(11)
                                                        color: Theme.fgMuted
                                                    }

                                                    Text {
                                                        text: dashWeatherCard.precipProb >= 0
                                                            ? ("󰖗 " + dashWeatherCard.precipProb + "%")
                                                            : "󰖗 --"
                                                        font.family: Theme.monoFontFamily
                                                        font.features: ({ "tnum": 1 })
                                                        font.pixelSize: Theme.fs(11)
                                                        color: dashWeatherCard.precipProb >= 50 ? Theme.primary : Theme.fgSubtle
                                                    }

                                                    Text {
                                                        text: dashWeatherCard.uvIndex >= 0
                                                            ? ("󰖙 UV " + dashWeatherCard.uvIndex)
                                                            : (dashWeatherCard.pressureHpa >= 0
                                                                ? (dashWeatherCard.pressureHpa + " hPa")
                                                                : "UV --")
                                                        font.family: Theme.monoFontFamily
                                                        font.features: ({ "tnum": 1 })
                                                        font.pixelSize: Theme.fs(11)
                                                        color: dashWeatherCard.uvIndex >= 8
                                                            ? Theme.error
                                                            : (dashWeatherCard.uvIndex >= 6 ? Theme.hudAmber : Theme.fgSubtle)
                                                    }
                                                }
                                            }

                                            // Divisor sutil hacia pronóstico por horas
                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 1
                                                color: Qt.alpha(Theme.outlineVariant, 0.45)
                                            }

                                            // Tira de próximas horas
                                            RowLayout {
                                                visible: dashWeatherCard.hourly.length > 0
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                spacing: 6

                                                Repeater {
                                                    model: dashWeatherCard.hourly

                                                    Rectangle {
                                                        required property var modelData
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.minimumHeight: 42
                                                        radius: Theme.radiusSmall
                                                        color: Theme.surfaceContainerLow

                                                        Row {
                                                            anchors.centerIn: parent
                                                            spacing: 5

                                                            Text {
                                                                text: String(modelData.time || "")
                                                                font.family: Theme.monoFontFamily
                                                                font.features: ({ "tnum": 1 })
                                                                font.pixelSize: Theme.fs(10)
                                                                color: Theme.fgSubtle
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }

                                                            Text {
                                                                text: String(modelData.glyph || "󰖐")
                                                                font.family: Theme.fontFamily
                                                                font.pixelSize: Theme.fs(14)
                                                                color: Theme.primary
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }

                                                            Text {
                                                                text: String(modelData.tempC !== undefined ? modelData.tempC : 0) + "°"
                                                                font.family: Theme.monoFontFamily
                                                                font.features: ({ "tnum": 1 })
                                                                font.pixelSize: Theme.fs(12)
                                                                font.weight: Font.Bold
                                                                color: Theme.fg
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: dashWeatherCard.hourly.length === 0
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                verticalAlignment: Text.AlignVCenter
                                                horizontalAlignment: Text.AlignHCenter
                                                text: "Clic para cargar pronóstico por horas"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                color: Theme.fgSubtle
                                            }
                                        }

                                        // Estado inicial o sin conexión
                                        RowLayout {
                                            visible: !dashWeatherCard.ready
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 12

                                            Text {
                                                text: "󰖐"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(28)
                                                color: Theme.fgSubtle
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    text: dashWeatherCard.loading
                                                        ? "Consultando clima..."
                                                        : ((dashWin.sysState && dashWin.sysState.weatherError) ? dashWin.sysState.weatherError : "Sin conexión")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fgMuted
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: dashWeatherCard.loading ? "Obteniendo datos locales" : "Clic para reintentar"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: Theme.fgSubtle
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: weatherM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (dashWin.sysState)
                                                dashWin.sysState.refreshWeather(true);
                                        }
                                    }
                                }

                                // Calendario mensual interactivo (ancho completo de la columna izquierda)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 286
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        onWheel: wheel => {
                                            if (wheel.angleDelta.y > 0)
                                                dashWin.shiftMonth(-1);
                                            else if (wheel.angleDelta.y < 0)
                                                dashWin.shiftMonth(1);
                                        }
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Rectangle {
                                                width: 26
                                                height: 26
                                                radius: 13
                                                color: cPrevM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "‹"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(16)
                                                    font.weight: Font.Bold
                                                    color: Theme.fg
                                                }
                                                MouseArea {
                                                    id: cPrevM
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dashWin.shiftMonth(-1)
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                horizontalAlignment: Text.AlignHCenter
                                                text: dashWin.monthNames[dashWin.displayMonth] + " " + dashWin.displayYear
                                                elide: Text.ElideRight
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(14)
                                                font.weight: Font.Bold
                                                color: Theme.fg
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dashWin.resetToToday()
                                                }
                                            }

                                            Rectangle {
                                                visible: !dashWin.isViewingCurrentMonth
                                                Layout.preferredHeight: 22
                                                Layout.preferredWidth: todayChipTxt.implicitWidth + 14
                                                radius: Theme.radiusFull
                                                color: todayChipM.containsMouse ? Theme.primary : Theme.primaryContainer
                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                                Text {
                                                    id: todayChipTxt
                                                    anchors.centerIn: parent
                                                    text: "Hoy"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.Bold
                                                    color: todayChipM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                                }

                                                MouseArea {
                                                    id: todayChipM
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dashWin.resetToToday()
                                                }
                                            }

                                            Rectangle {
                                                width: 26
                                                height: 26
                                                radius: 13
                                                color: cNextM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "›"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(16)
                                                    font.weight: Font.Bold
                                                    color: Theme.fg
                                                }
                                                MouseArea {
                                                    id: cNextM
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dashWin.shiftMonth(1)
                                                }
                                            }
                                        }

                                        GridLayout {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            columns: 7
                                            columnSpacing: 2
                                            rowSpacing: 3

                                            Repeater {
                                                model: dashWin.weekdayShort
                                                Text {
                                                    required property string modelData
                                                    Layout.fillWidth: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: modelData
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.Bold
                                                    color: Theme.fgSubtle
                                                }
                                            }

                                            Repeater {
                                                model: dashWin.calendarCells
                                                Rectangle {
                                                    id: calCell
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 30
                                                    radius: 15
                                                    color: modelData.isToday
                                                        ? Theme.primary
                                                        : (calCellM.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                                    MouseArea {
                                                        id: calCellM
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: dashWin.openSystemCalendar(
                                                            calCell.modelData.year,
                                                            calCell.modelData.month,
                                                            calCell.modelData.day)
                                                    }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: String(modelData.day)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(13)
                                                        font.weight: modelData.isToday ? Font.Bold : Font.Medium
                                                        color: modelData.isToday
                                                            ? Theme.fgOnPrimary
                                                            : (modelData.inMonth ? Theme.fg : Theme.fgSubtle)
                                                        opacity: modelData.inMonth ? 1.0 : 0.42
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // COLUMNA DERECHA: Quick Toggles 2x3 + Identidad + Estado en vivo 2x2
                            ColumnLayout {
                                Layout.preferredWidth: 288
                                Layout.minimumWidth: 288
                                Layout.maximumWidth: 288
                                Layout.fillWidth: false
                                Layout.fillHeight: true
                                spacing: 10

                                // Grilla 2x3 de controles rápidos
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    // Red / VPN
                                    Rectangle {
                                        id: qNetTile
                                        readonly property bool active: Boolean(dashWin.sysState && dashWin.sysState.netKind !== "disconnected")
                                        readonly property bool hasVpn: Boolean(dashWin.sysState && dashWin.sysState.vpnName.length > 0)
                                        readonly property color tileFg: active
                                            ? (qNetM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer)
                                            : Theme.fg
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: active
                                            ? (qNetM.containsMouse ? Theme.primary : Theme.primaryContainer)
                                            : (qNetM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                readonly property string kind: dashWin.sysState ? dashWin.sysState.netKind : "disconnected"
                                                text: qNetTile.hasVpn ? "󰒃" : (kind === "wifi" ? "" : (kind === "ethernet" ? "󰈀" : "󰪎"))
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: qNetTile.active ? qNetTile.tileFg : Theme.fgSubtle
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: qNetTile.hasVpn ? "VPN" : "Red"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qNetTile.tileFg
                                                }
                                                Text {
                                                    text: qNetTile.hasVpn
                                                        ? dashWin.sysState.vpnName
                                                        : (dashWin.sysState && dashWin.sysState.netLabel ? dashWin.sysState.netLabel : "Sin red")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: qNetTile.active ? qNetTile.tileFg : Theme.fgSubtle
                                                    opacity: qNetTile.active ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qNetM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dashWin.networkRequested();
                                            }
                                        }
                                    }

                                    // Bluetooth
                                    Rectangle {
                                        id: qBtTile
                                        readonly property bool active: dashWin.btEnabled
                                        readonly property color tileFg: active
                                            ? (qBtM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer)
                                            : Theme.fg
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: active
                                            ? (qBtM.containsMouse ? Theme.primary : Theme.primaryContainer)
                                            : (qBtM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: dashWin.btConnectedDevice ? "󰂱" : (dashWin.btEnabled ? "󰂯" : "󰂲")
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: qBtTile.active ? qBtTile.tileFg : Theme.fgSubtle
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "Bluetooth"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qBtTile.tileFg
                                                }
                                                Text {
                                                    text: !dashWin.hasBluetooth
                                                        ? "Ausente"
                                                        : (dashWin.btConnectedDevice
                                                            ? String(dashWin.btConnectedDevice.name || dashWin.btConnectedDevice.deviceName || "Conectado")
                                                            : (dashWin.btEnabled ? "Activo" : "Apagado"))
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: qBtTile.active ? qBtTile.tileFg : Theme.fgSubtle
                                                    opacity: qBtTile.active ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qBtM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dashWin.closeRequested();
                                                Quickshell.execDetached(["blueman-manager"]);
                                            }
                                        }
                                    }

                                    // No molestar
                                    Rectangle {
                                        id: qDndTile
                                        readonly property color tileFg: dashWin.dndEnabled
                                            ? (qDndM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                            : Theme.fg
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: dashWin.dndEnabled
                                            ? (qDndM.containsMouse ? Theme.error : Theme.errorContainer)
                                            : (qDndM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: dashWin.dndEnabled ? "󰂛" : "󰂚"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: dashWin.dndEnabled ? qDndTile.tileFg : Theme.fgMuted
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "No molestar"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qDndTile.tileFg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: dashWin.dndEnabled ? "Silenciado" : "Normal"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: dashWin.dndEnabled ? qDndTile.tileFg : Theme.fgSubtle
                                                    opacity: dashWin.dndEnabled ? 0.85 : 1.0
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qDndM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.toggleDndRequested()
                                        }
                                    }

                                    // Luz nocturna
                                    Rectangle {
                                        id: qNlTile
                                        readonly property bool active: Boolean(dashWin.sysState && dashWin.sysState.nightlightActive)
                                        readonly property color tileFg: active
                                            ? (qNlM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer)
                                            : Theme.fg
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: active
                                            ? (qNlM.containsMouse ? Theme.primary : Theme.primaryContainer)
                                            : (qNlM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: qNlTile.active ? qNlTile.tileFg : Theme.fgMuted
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "Luz nocturna"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qNlTile.tileFg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: qNlTile.active ? "4000K" : "Apagada"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: qNlTile.active ? qNlTile.tileFg : Theme.fgSubtle
                                                    opacity: qNlTile.active ? 0.85 : 1.0
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qNlM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dashWin.runScript("nightlight-toggle.sh", []);
                                                if (dashWin.sysState)
                                                    dashWin.sysState.refreshAll();
                                            }
                                        }
                                    }

                                    // Reposo (IdleInhibit)
                                    Rectangle {
                                        id: qIdleTile
                                        readonly property color tileFg: dashWin.idleInhibited
                                            ? (qIdleM.containsMouse ? Theme.fgOnSecondary : Theme.fgOnSecondaryContainer)
                                            : Theme.fg
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: dashWin.idleInhibited
                                            ? (qIdleM.containsMouse ? Theme.secondary : Theme.secondaryContainer)
                                            : (qIdleM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: dashWin.idleInhibited ? "󰅶" : "󰾪"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: dashWin.idleInhibited ? qIdleTile.tileFg : Theme.fgMuted
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "Reposo"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qIdleTile.tileFg
                                                }
                                                Text {
                                                    text: dashWin.idleInhibited ? "Inhibido" : "Auto"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: dashWin.idleInhibited ? qIdleTile.tileFg : Theme.fgSubtle
                                                    opacity: dashWin.idleInhibited ? 0.85 : 1.0
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qIdleM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.toggleIdleInhibitRequested()
                                        }
                                    }

                                    // Perfil de energía
                                    Rectangle {
                                        id: qPpTile
                                        readonly property bool isPerf: PowerProfiles.profile === PowerProfile.Performance
                                        readonly property bool isSaver: PowerProfiles.profile === PowerProfile.PowerSaver
                                        readonly property color tileFg: isPerf
                                            ? (qPpM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                            : (isSaver
                                                ? (qPpM.containsMouse ? Theme.fgOnSecondary : Theme.fgOnSecondaryContainer)
                                                : Theme.fg)
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: isPerf
                                            ? (qPpM.containsMouse ? Theme.error : Theme.errorContainer)
                                            : (isSaver
                                                ? (qPpM.containsMouse ? Theme.secondary : Theme.secondaryContainer)
                                                : (qPpM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer))
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                text: dashWin.powerProfileGlyph()
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: (qPpTile.isPerf || qPpTile.isSaver) ? qPpTile.tileFg : Theme.primary
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "Energía"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: qPpTile.tileFg
                                                }
                                                Text {
                                                    text: dashWin.powerProfileLabel()
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: (qPpTile.isPerf || qPpTile.isSaver) ? qPpTile.tileFg : Theme.fgSubtle
                                                    opacity: (qPpTile.isPerf || qPpTile.isSaver) ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }
                                        MouseArea {
                                            id: qPpM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.cyclePowerProfile()
                                        }
                                    }
                                }

                                // Tarjeta Identidad (Debian / Hyprland / Uptime / Batería opcional)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 104
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 44
                                            Layout.preferredHeight: 44
                                            radius: 22
                                            color: Theme.primaryContainer

                                            Text {
                                                anchors.centerIn: parent
                                                text: ""
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(22)
                                                color: Theme.fgOnPrimaryContainer
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            Text {
                                                Layout.fillWidth: true
                                                text: dashWin.sysState ? dashWin.sysState.osLabel : "Debian Testing"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                font.weight: Font.DemiBold
                                                color: Theme.fg
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: dashWin.sysState && dashWin.sysState.hostName
                                                    ? (dashWin.sysState.userName + "@" + dashWin.sysState.hostName)
                                                    : (dashWin.sysState ? dashWin.sysState.userName : "sesión")
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(11)
                                                color: Theme.fgMuted
                                                elide: Text.ElideRight
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    text: "󰥔 " + (dashWin.sysState ? dashWin.sysState.uptimeText : "0m")
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: Theme.fgSubtle
                                                }

                                                Rectangle {
                                                    visible: dashWin.hasBattery
                                                    height: 18
                                                    width: batChipTxt.implicitWidth + 10
                                                    radius: Theme.radiusFull
                                                    color: dashWin.batteryCharging ? Theme.secondaryContainer : Theme.surfaceContainerHigh

                                                    Text {
                                                        id: batChipTxt
                                                        anchors.centerIn: parent
                                                        text: (dashWin.batteryCharging ? "󰂄 " : "󰁹 ") + dashWin.batteryPct + "%"
                                                        font.family: Theme.monoFontFamily
                                                        font.pixelSize: Theme.fs(10)
                                                        font.weight: Font.Bold
                                                        color: dashWin.batteryCharging ? Theme.fgOnSecondaryContainer : Theme.fg
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Estado en vivo 2x2 (indicadores no cubiertos en Quick Toggles / Media)
                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    // 1. Notificaciones
                                    Rectangle {
                                        id: dashNotifTile
                                        readonly property bool hasUnread: dashWin.notifCount > 0 && !dashWin.dndEnabled
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 71
                                        radius: Theme.radiusMedium
                                        color: hasUnread
                                            ? (dashNotifM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh)
                                            : (dashNotifM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Text {
                                                    text: dashWin.dndEnabled ? "󰂛" : (dashWin.notifCount > 0 ? "󰂚" : "󰂜")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(15)
                                                    color: dashWin.dndEnabled
                                                        ? Theme.error
                                                        : (dashWin.notifCount > 0 ? Theme.primary : Theme.fgSubtle)
                                                }
                                                Text {
                                                    text: "Notificaciones"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fgMuted
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                text: dashWin.notifCount > 0
                                                    ? (dashWin.notifCount + (dashWin.notifCount === 1 ? " pendiente" : " pendientes"))
                                                    : (dashWin.dndEnabled ? "DND activo" : "Al día")
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashNotifTile.hasUnread ? Theme.primary : Theme.fg
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: dashNotifM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.notifCenterRequested()
                                        }
                                    }

                                    // 2. Servicios críticos / del sistema
                                    Rectangle {
                                        id: dashSvcTile
                                        readonly property var svcList: (dashWin.sysState && Array.isArray(dashWin.sysState.services))
                                            ? dashWin.sysState.services
                                            : []
                                        readonly property int downCount: {
                                            let c = 0;
                                            for (let i = 0; i < svcList.length; i++) {
                                                if (svcList[i] && svcList[i].status === "down")
                                                    c++;
                                            }
                                            return c;
                                        }
                                        readonly property int okCount: {
                                            let c = 0;
                                            for (let i = 0; i < svcList.length; i++) {
                                                if (svcList[i] && svcList[i].status === "ok")
                                                    c++;
                                            }
                                            return c;
                                        }
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 71
                                        radius: Theme.radiusMedium
                                        color: downCount > 0
                                            ? (dashSvcM.containsMouse ? Theme.error : Theme.errorContainer)
                                            : (dashSvcM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Text {
                                                    text: "󰒍"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(15)
                                                    color: dashSvcTile.downCount > 0
                                                        ? (dashSvcM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                        : Theme.secondary
                                                }
                                                Text {
                                                    text: "Servicios"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.DemiBold
                                                    color: dashSvcTile.downCount > 0
                                                        ? (dashSvcM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                        : Theme.fgMuted
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                text: dashSvcTile.downCount > 0
                                                    ? (dashSvcTile.downCount + (dashSvcTile.downCount === 1 ? " caído" : " caídos"))
                                                    : (dashSvcTile.svcList.length > 0 ? (dashSvcTile.okCount + " activos") : "Cargando...")
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashSvcTile.downCount > 0
                                                    ? (dashSvcM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                    : Theme.fg
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: dashSvcM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.tabSelected(4)
                                        }
                                    }

                                    // 3. Túneles SSH
                                    Rectangle {
                                        id: dashSshTile
                                        readonly property int count: dashWin.sysState ? dashWin.sysState.sshTunnelCount : 0
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 71
                                        radius: Theme.radiusMedium
                                        color: count > 0
                                            ? (dashSshM.containsMouse ? Theme.tertiaryContainer : Theme.surfaceContainerHigh)
                                            : (dashSshM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Text {
                                                    text: "󰌘"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(15)
                                                    color: dashSshTile.count > 0 ? Theme.tertiary : Theme.fgSubtle
                                                }
                                                Text {
                                                    text: "Túneles SSH"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fgMuted
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                text: dashSshTile.count > 0
                                                    ? (dashSshTile.count + (dashSshTile.count === 1 ? " activo" : " activos"))
                                                    : "Ninguno"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashSshTile.count > 0 ? Theme.tertiary : Theme.fg
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: dashSshM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.tabSelected(4)
                                        }
                                    }

                                    // 4. Sesión / Grabación o IA
                                    Rectangle {
                                        id: dashSessionTile
                                        readonly property bool isRec: Boolean(dashWin.sysState && dashWin.sysState.recordingActive)
                                        readonly property bool isAi: !isRec && Boolean(dashWin.sysState && dashWin.sysState.aiActive)
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 71
                                        radius: Theme.radiusMedium
                                        color: isRec
                                            ? (dashSessM.containsMouse ? Theme.error : Theme.errorContainer)
                                            : (isAi
                                                ? (dashSessM.containsMouse ? Theme.tertiaryContainer : Theme.surfaceContainerHigh)
                                                : (dashSessM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer))
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Text {
                                                    text: dashSessionTile.isRec ? "󰑋" : "󰚩"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(15)
                                                    color: dashSessionTile.isRec
                                                        ? (dashSessM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                        : (dashSessionTile.isAi ? Theme.tertiary : Theme.fgSubtle)
                                                }
                                                Text {
                                                    text: dashSessionTile.isRec ? "Grabación" : "IA"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.DemiBold
                                                    color: dashSessionTile.isRec
                                                        ? (dashSessM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                        : Theme.fgMuted
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                text: dashSessionTile.isRec
                                                    ? "En curso"
                                                    : (dashSessionTile.isAi
                                                        ? ((dashWin.sysState && dashWin.sysState.aiDetail) ? dashWin.sysState.aiDetail : "Activa")
                                                        : "Lista")
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashSessionTile.isRec
                                                    ? (dashSessM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer)
                                                    : (dashSessionTile.isAi ? Theme.tertiary : Theme.fg)
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: dashSessM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.tabSelected(dashSessionTile.isRec ? 2 : 1)
                                        }
                                    }
                                }
                            }
                        }

                        // -----------------------------------------------------
                        // TAB 2: MEDIA, AUDIO Y CAPTURA DE PANTALLA
                        // -----------------------------------------------------
                        ColumnLayout {
                            id: tabMedia
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: 0
                            opacity: dashWin.activeTab === 2 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: dashWin.activeTab === 2
                            spacing: 10

                            Behavior on opacity {
                                enabled: dashWin.activeTab === 2
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                            // Tarjeta izquierda: Reproductor MPRIS completo
                            Rectangle {
                                Layout.preferredWidth: 360
                                Layout.preferredHeight: 316
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainer

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    // Selector de reproductor si hay >1
                                    RowLayout {
                                        visible: dashWin.playersList.length > 0
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Repeater {
                                            id: playerPillRepeater
                                            model: dashWin.playersList

                                            Rectangle {
                                                required property var modelData
                                                required property int index
                                                readonly property bool isSel: dashWin.activePlayer === modelData
                                                height: 26
                                                width: Math.min(148, pPillTxt.implicitWidth + 20)
                                                radius: Theme.radiusFull
                                                color: isSel ? Theme.primaryContainer : Theme.surfaceContainerHigh

                                                Text {
                                                    id: pPillTxt
                                                    anchors.centerIn: parent
                                                    width: Math.min(implicitWidth, 128)
                                                    text: String(modelData.identity || "Reproductor")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: isSel ? Font.Bold : Font.Medium
                                                    color: isSel ? Theme.fgOnPrimaryContainer : Theme.fgMuted
                                                    elide: Text.ElideRight
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: dashWin.selectedPlayerIndex = index
                                                }
                                            }
                                        }

                                        Item { Layout.fillWidth: true }
                                    }

                                    // Portada + info de pista
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 14

                                        ClippingRectangle {
                                            Layout.preferredWidth: 124
                                            Layout.preferredHeight: 124
                                            radius: Theme.radiusMedium
                                            antialiasing: true
                                            color: Theme.primaryContainer

                                            Image {
                                                id: tab1ArtImg
                                                anchors.fill: parent
                                                source: dashWin.activePlayer ? (dashWin.activePlayer.trackArtUrl || "") : ""
                                                fillMode: Image.PreserveAspectCrop
                                                smooth: true
                                                visible: status === Image.Ready
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                visible: tab1ArtImg.status !== Image.Ready
                                                text: "󰎆"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(42)
                                                color: Theme.fgOnPrimaryContainer
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Text {
                                                Layout.fillWidth: true
                                                text: dashWin.activePlayer
                                                    ? (dashWin.activePlayer.trackTitle || dashWin.activePlayer.identity || "Sin título")
                                                    : "Ningún reproductor activo"
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(15)
                                                font.weight: Font.Bold
                                                color: Theme.fg
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: dashWin.activePlayer
                                                    ? (dashWin.activePlayer.trackArtist || dashWin.activePlayer.identity || "")
                                                    : "Abrí un reproductor o navegador para controlar la reproducción"
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                color: Theme.fgMuted
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: Boolean(dashWin.activePlayer && dashWin.activePlayer.trackAlbum)
                                                Layout.fillWidth: true
                                                text: dashWin.activePlayer ? String(dashWin.activePlayer.trackAlbum || "") : ""
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: Theme.fgSubtle
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    // Barra de progreso + tiempos
                                    ColumnLayout {
                                        id: mediaSeekBox
                                        Layout.fillWidth: true
                                        spacing: 4

                                        readonly property real trackLen: (dashWin.activePlayer && Number(dashWin.activePlayer.length) > 0)
                                            ? Number(dashWin.activePlayer.length) : 0
                                        readonly property real trackPos: {
                                            void(dashWin.mediaTick);
                                            return dashWin.activePlayer ? Math.max(0, Number(dashWin.activePlayer.position) || 0) : 0;
                                        }
                                        readonly property real posFrac: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : 0

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 16

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                height: 6
                                                radius: 3
                                                color: Theme.surfaceContainerHighest

                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    width: Math.max(mediaSeekBox.posFrac > 0 ? 6 : 0, parent.width * mediaSeekBox.posFrac)
                                                    radius: 3
                                                    color: Theme.primary
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: Boolean(dashWin.activePlayer && dashWin.activePlayer.canSeek && mediaSeekBox.trackLen > 0)
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: mouse => {
                                                    const frac = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, width)));
                                                    dashWin.activePlayer.position = frac * mediaSeekBox.trackLen;
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: dashWin.formatTrackTime(mediaSeekBox.trackPos)
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(11)
                                                color: Theme.fgSubtle
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: mediaSeekBox.trackLen > 0 ? dashWin.formatTrackTime(mediaSeekBox.trackLen) : "--:--"
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(11)
                                                color: Theme.fgSubtle
                                            }
                                        }
                                    }

                                    // Controles grandes de transporte
                                    Row {
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 14

                                        Rectangle {
                                            width: 40
                                            height: 40
                                            radius: 20
                                            color: mPrevM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒮"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(18)
                                                color: Theme.fg
                                            }
                                            MouseArea {
                                                id: mPrevM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (dashWin.activePlayer && dashWin.activePlayer.canGoPrevious) dashWin.activePlayer.previous()
                                            }
                                        }

                                        Rectangle {
                                            width: 56
                                            height: 40
                                            radius: 20
                                            color: Theme.primary
                                            Text {
                                                anchors.centerIn: parent
                                                text: (dashWin.activePlayer && dashWin.activePlayer.isPlaying) ? "󰏤" : "󰐊"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(20)
                                                color: Theme.fgOnPrimary
                                            }
                                            MouseArea {
                                                id: mPlayM
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (dashWin.activePlayer && dashWin.activePlayer.canTogglePlaying) dashWin.activePlayer.togglePlaying()
                                            }
                                        }

                                        Rectangle {
                                            width: 40
                                            height: 40
                                            radius: 20
                                            color: mNextM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒭"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(18)
                                                color: Theme.fg
                                            }
                                            MouseArea {
                                                id: mNextM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (dashWin.activePlayer && dashWin.activePlayer.canGoNext) dashWin.activePlayer.next()
                                            }
                                        }
                                    }
                                }
                            }

                            // Columna derecha: Mezclador PipeWire + Brillo (Volumen · Micrófono · Brillo opcional · pavucontrol)
                            ColumnLayout {
                                id: mediaMixerCol
                                readonly property bool showBr: Boolean(dashWin.sysState && dashWin.sysState.hasBacklight)
                                Layout.fillWidth: true
                                Layout.preferredHeight: 316
                                spacing: showBr ? 8 : 10

                                // Tarjeta Volumen de salida
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: mediaMixerCol.showBr ? 82 : 102
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: mediaMixerCol.showBr ? 10 : 12
                                        spacing: mediaMixerCol.showBr ? 6 : 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "SALIDA DE AUDIO"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.6
                                                color: Theme.fgSubtle
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: dashWin.sinkReady
                                                    ? String(dashWin.defaultSink.description || dashWin.defaultSink.nickname || "Predeterminada")
                                                    : "No disponible"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: Theme.fgMuted
                                                elide: Text.ElideRight
                                                Layout.maximumWidth: 230
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: 17
                                                color: dashWin.sinkMuted ? Theme.errorContainer : Theme.surfaceContainerHigh
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: dashWin.sinkMuted ? "󰖁" : (dashWin.sinkVolumePct <= 33 ? "󰕿" : (dashWin.sinkVolumePct <= 66 ? "󰖀" : "󰕾"))
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(16)
                                                    color: dashWin.sinkMuted ? Theme.fgOnErrorContainer : Theme.primary
                                                }
                                                MouseArea {
                                                    id: outMuteM
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (dashWin.sinkReady) dashWin.defaultSink.audio.muted = !dashWin.defaultSink.audio.muted
                                                }
                                            }

                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 28
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: 14
                                                    radius: 7
                                                    color: Theme.surfaceContainerHighest
                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.top: parent.top
                                                        anchors.bottom: parent.bottom
                                                        width: dashWin.sinkMuted ? 0 : Math.max(14, parent.width * Math.min(1.0, dashWin.sinkVolumePct / 100.0))
                                                        radius: 7
                                                        color: dashWin.sinkVolumePct > 100 ? Theme.error : Theme.primary
                                                        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel } }
                                                    }
                                                }
                                                MouseArea {
                                                    id: outSliderM
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    function applyX(mx) {
                                                        if (!dashWin.sinkReady) return;
                                                        const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)));
                                                        dashWin.defaultSink.audio.muted = false;
                                                        dashWin.defaultSink.audio.volume = frac;
                                                    }
                                                    onPressed: mouse => applyX(mouse.x)
                                                    onPositionChanged: mouse => { if (pressed) applyX(mouse.x); }
                                                    onWheel: wheel => {
                                                        if (!dashWin.sinkReady) return;
                                                        const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                                        dashWin.defaultSink.audio.muted = false;
                                                        dashWin.defaultSink.audio.volume = Math.max(0.0, Math.min(1.0, (dashWin.defaultSink.audio.volume || 0) + step));
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.preferredWidth: 48
                                                horizontalAlignment: Text.AlignRight
                                                text: dashWin.sinkMuted ? "Mudo" : (dashWin.sinkVolumePct + "%")
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashWin.sinkMuted ? Theme.error : Theme.fg
                                            }
                                        }
                                    }
                                }

                                // Tarjeta Micrófono
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: mediaMixerCol.showBr ? 82 : 102
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: mediaMixerCol.showBr ? 10 : 12
                                        spacing: mediaMixerCol.showBr ? 6 : 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "MICRÓFONO"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.6
                                                color: Theme.fgSubtle
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: dashWin.sourceReady
                                                    ? String(dashWin.defaultSource.description || dashWin.defaultSource.nickname || "Entrada")
                                                    : "No disponible"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: Theme.fgMuted
                                                elide: Text.ElideRight
                                                Layout.maximumWidth: 230
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: 17
                                                color: dashWin.sourceMuted ? Theme.errorContainer : Theme.surfaceContainerHigh
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: dashWin.sourceMuted ? "󰍭" : "󰍬"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(16)
                                                    color: dashWin.sourceMuted ? Theme.fgOnErrorContainer : Theme.secondary
                                                }
                                                MouseArea {
                                                    id: micMuteM
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (dashWin.sourceReady) dashWin.defaultSource.audio.muted = !dashWin.defaultSource.audio.muted
                                                }
                                            }

                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 28
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: 14
                                                    radius: 7
                                                    color: Theme.surfaceContainerHighest
                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.top: parent.top
                                                        anchors.bottom: parent.bottom
                                                        width: dashWin.sourceMuted ? 0 : Math.max(14, parent.width * Math.min(1.0, dashWin.sourceVolumePct / 100.0))
                                                        radius: 7
                                                        color: Theme.secondary
                                                        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel } }
                                                    }
                                                }
                                                MouseArea {
                                                    id: micSliderHM
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    function applyX(mx) {
                                                        if (!dashWin.sourceReady) return;
                                                        const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)));
                                                        dashWin.defaultSource.audio.muted = false;
                                                        dashWin.defaultSource.audio.volume = frac;
                                                    }
                                                    onPressed: mouse => applyX(mouse.x)
                                                    onPositionChanged: mouse => { if (pressed) applyX(mouse.x); }
                                                    onWheel: wheel => {
                                                        if (!dashWin.sourceReady) return;
                                                        const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                                        dashWin.defaultSource.audio.muted = false;
                                                        dashWin.defaultSource.audio.volume = Math.max(0.0, Math.min(1.0, (dashWin.defaultSource.audio.volume || 0) + step));
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.preferredWidth: 48
                                                horizontalAlignment: Text.AlignRight
                                                text: dashWin.sourceMuted ? "Mudo" : (dashWin.sourceVolumePct + "%")
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: dashWin.sourceMuted ? Theme.error : Theme.fg
                                            }
                                        }
                                    }
                                }

                                // Tarjeta Brillo (solo equipos con backlight)
                                Rectangle {
                                    visible: mediaMixerCol.showBr
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 82
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "BRILLO"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.6
                                                color: Theme.fgSubtle
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: "Pantalla"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: Theme.fgMuted
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: 17
                                                color: Theme.surfaceContainerHigh
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰃠"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(16)
                                                    color: Theme.tertiary
                                                }
                                            }

                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 28
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: 14
                                                    radius: 7
                                                    color: Theme.surfaceContainerHighest
                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.top: parent.top
                                                        anchors.bottom: parent.bottom
                                                        readonly property int pct: dashWin.sysState ? dashWin.sysState.brightnessPercent : 0
                                                        width: Math.max(14, parent.width * Math.min(1.0, pct / 100.0))
                                                        radius: 7
                                                        color: Theme.tertiary
                                                        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel } }
                                                    }
                                                }
                                                MouseArea {
                                                    id: brSliderHM
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    function applyX(mx) {
                                                        const pct = Math.max(5, Math.min(100, Math.round((mx / Math.max(1, width)) * 100)));
                                                        if (dashWin.sysState)
                                                            dashWin.sysState.brightnessPercent = pct;
                                                        Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", pct + "%"]);
                                                    }
                                                    onPressed: mouse => {
                                                        dashWin.draggingBrightness = true;
                                                        applyX(mouse.x);
                                                    }
                                                    onPositionChanged: mouse => { if (pressed) applyX(mouse.x); }
                                                    onReleased: dashWin.draggingBrightness = false
                                                    onWheel: wheel => {
                                                        const cur = dashWin.sysState ? dashWin.sysState.brightnessPercent : 50;
                                                        const pct = Math.max(5, Math.min(100, cur + (wheel.angleDelta.y > 0 ? 5 : -5)));
                                                        if (dashWin.sysState)
                                                            dashWin.sysState.brightnessPercent = pct;
                                                        Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", pct + "%"]);
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.preferredWidth: 48
                                                horizontalAlignment: Text.AlignRight
                                                text: (dashWin.sysState ? dashWin.sysState.brightnessPercent : 0) + "%"
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: Theme.fg
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Acción inferior: Mezclador pavucontrol
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 42
                                    radius: Theme.radiusFull
                                    color: pavuM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰓃  Abrir mezclador avanzado (pavucontrol)"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        font.weight: Font.DemiBold
                                        color: pavuM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                    }

                                    MouseArea {
                                        id: pavuM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            dashWin.closeRequested();
                                            Quickshell.execDetached(["pavucontrol"]);
                                        }
                                    }
                                }
                            }
                            }

                            // Franja inferior: Captura, grabación, color y OCR
                            Text {
                                text: "CAPTURA Y PANTALLA"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Bold
                                font.letterSpacing: 0.6
                                color: Theme.fgSubtle
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 4
                                columnSpacing: 8
                                rowSpacing: 8

                                Repeater {
                                    id: capRepeater
                                    model: dashWin.captureActions

                                    Rectangle {
                                        id: capTile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 48
                                        radius: Theme.radiusMedium
                                        color: modelData.isRec
                                            ? Theme.error
                                            : (capM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer)
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: capTile.modelData.glyph
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(15)
                                                color: capTile.modelData.isRec
                                                    ? Theme.fgOnError
                                                    : (capM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.primary)
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                Text {
                                                    text: capTile.modelData.title
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: Font.DemiBold
                                                    color: capTile.modelData.isRec
                                                        ? Theme.fgOnError
                                                        : (capM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg)
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    visible: capTile.modelData.shortcut !== ""
                                                    text: capTile.modelData.shortcut
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: capTile.modelData.isRec
                                                        ? Theme.fgOnError
                                                        : (capM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fgSubtle)
                                                    opacity: capTile.modelData.isRec || capM.containsMouse ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: capM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.actionActivated(capTile.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        // -----------------------------------------------------
                        // TAB 4: SISTEMA, TELEMETRÍA Y UTILIDADES
                        // -----------------------------------------------------
                        ColumnLayout {
                            id: tabSystem
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: 0
                            opacity: dashWin.activeTab === 4 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: dashWin.activeTab === 4
                            spacing: 10

                            Behavior on opacity {
                                enabled: dashWin.activeTab === 4
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }

                            // 3 tarjetas métricas con gráficas vectoriales en vivo
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                // CPU
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 204
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "  CPU"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: Theme.primary
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                visible: Boolean(dashWin.sysState && dashWin.sysState.cpuFreqGhz > 0)
                                                text: (dashWin.sysState ? dashWin.sysState.cpuFreqGhz.toFixed(2) : "0.00") + " GHz"
                                                font.family: Theme.monoFontFamily
                                                font.features: ({ "tnum": 1 })
                                                font.pixelSize: Theme.fs(11)
                                                color: (dashWin.sysState && dashWin.sysState.cpuThrottling) ? Theme.error : Theme.fgSubtle
                                            }
                                            Text {
                                                visible: dashWin.sysState && dashWin.sysState.cpuTempC >= 0
                                                text: (dashWin.sysState ? dashWin.sysState.cpuTempC : 0) + "°C"
                                                font.family: Theme.monoFontFamily
                                                font.features: ({ "tnum": 1 })
                                                font.pixelSize: Theme.fs(12)
                                                color: (dashWin.sysState && (dashWin.sysState.cpuTempC >= 82 || dashWin.sysState.cpuThrottling)) ? Theme.error : Theme.fgSubtle
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: (dashWin.sysState ? dashWin.sysState.cpuUsage : 0) + "%"
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(26)
                                                font.weight: Font.Bold
                                                color: (dashWin.sysState && dashWin.sysState.cpuUsage >= 85) ? Theme.error : Theme.fg
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: "carga " + (dashWin.sysState ? dashWin.sysState.loadAvg : "0.00")
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: Theme.fgSubtle
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: (dashWin.sysState && dashWin.sysState.cpuModel) ? dashWin.sysState.cpuModel : "Procesador"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(11)
                                            color: Theme.fgMuted
                                            elide: Text.ElideRight
                                        }

                                        // Osciloscopio vectorial de CPU (todos los temas qs-*)
                                        HudWaveGraph {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 68
                                            values: dashWin.sysState ? dashWin.sysState.cpuHistory : []
                                            lineColor: Theme.primary
                                            warnThreshold: 70
                                            critThreshold: 85
                                        }
                                    }
                                }

                                // Memoria + Swap/zRAM
                                Rectangle {
                                    id: memPerfCard
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 204
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    readonly property int memPct: (dashWin.sysState && dashWin.sysState.memTotalGiB > 0)
                                        ? Math.round((dashWin.sysState.memUsedGiB * 100) / dashWin.sysState.memTotalGiB)
                                        : 0

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "  MEMORIA"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: Theme.secondary
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: memPerfCard.memPct + "%"
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(12)
                                                font.weight: Font.Bold
                                                color: Theme.fgMuted
                                            }
                                        }

                                        Text {
                                            text: (dashWin.sysState ? dashWin.sysState.memUsedGiB.toFixed(1) : "0.0") + " / " +
                                                  (dashWin.sysState ? dashWin.sysState.memTotalGiB.toFixed(1) : "0.0") + " GiB"
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fs(20)
                                            font.weight: Font.Bold
                                            color: Theme.fg
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: (dashWin.sysState && dashWin.sysState.swapTotalGiB > 0)
                                                ? ("Disp " + dashWin.sysState.memAvailableGiB.toFixed(1) + "G · Swap " + dashWin.sysState.swapUsedGiB.toFixed(1) + "/" + dashWin.sysState.swapTotalGiB.toFixed(1) + "G")
                                                : ("Disp " + (dashWin.sysState ? dashWin.sysState.memAvailableGiB.toFixed(1) : "0.0") + "G · Sin swap")
                                            font.family: Theme.monoFontFamily
                                            font.features: ({ "tnum": 1 })
                                            font.pixelSize: Theme.fs(11)
                                            color: (dashWin.sysState && (dashWin.sysState.swapInKBs > 10 || dashWin.sysState.swapOutKBs > 10)) ? Theme.hudAmber : Theme.fgMuted
                                            elide: Text.ElideRight
                                        }

                                        // Osciloscopio vectorial de Memoria (todos los temas qs-*)
                                        HudWaveGraph {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 68
                                            values: dashWin.sysState ? dashWin.sysState.memHistory : []
                                            lineColor: Theme.hudEmerald
                                            warnThreshold: 75
                                            critThreshold: 88
                                        }
                                    }
                                }

                                // Disco + btop + Kernel
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 204
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "󰋊  SISTEMA"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(13)
                                                font.weight: Font.Bold
                                                color: Theme.tertiary
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: (dashWin.sysState && dashWin.sysState.kernelVersion) ? ("Linux " + dashWin.sysState.kernelVersion) : ""
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(11)
                                                color: Theme.fgSubtle
                                            }
                                        }

                                        StorageBar {
                                            Layout.fillWidth: true
                                            label: "Raíz /"
                                            usedText: dashWin.sysState ? dashWin.sysState.diskUsed : "0G"
                                            totalText: dashWin.sysState ? dashWin.sysState.diskTotal : "0G"
                                            percent: dashWin.sysState ? dashWin.sysState.diskPercent : 0
                                        }

                                        Text {
                                            visible: Boolean(dashWin.sysState && dashWin.sysState.nvmeTempC >= 0)
                                            text: "NVMe " + (dashWin.sysState ? dashWin.sysState.nvmeTempC : 0) + "°C · R " +
                                                  (dashWin.sysState ? dashWin.sysState.diskReadMBs.toFixed(1) : "0.0") + " / W " +
                                                  (dashWin.sysState ? dashWin.sysState.diskWriteMBs.toFixed(1) : "0.0") + " MB/s"
                                            font.family: Theme.monoFontFamily
                                            font.features: ({ "tnum": 1 })
                                            font.pixelSize: Theme.fs(10)
                                            color: (dashWin.sysState && dashWin.sysState.nvmeTempC >= 70) ? Theme.error : Theme.fgSubtle
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Item { Layout.fillHeight: true }

                                        // Botón Abrir btop
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 38
                                            radius: Theme.radiusFull
                                            color: openBtopM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerLow
                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰄨  Abrir btop"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                font.weight: Font.DemiBold
                                                color: openBtopM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                            }

                                            MouseArea {
                                                id: openBtopM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    dashWin.closeRequested();
                                                    Quickshell.execDetached(["kitty", "--", "btop"]);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Fila extendida: GPU (VRAM/Core/Watts) + PSI & I/O/Red/Servicios
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                // Tarjeta GPU (si existe dGPU)
                                Rectangle {
                                    visible: Boolean(dashWin.sysState && dashWin.sysState.gpuAvailable)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 140
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 12

                                        TelemetryDonut {
                                            Layout.alignment: Qt.AlignVCenter
                                            implicitWidth: 94
                                            implicitHeight: 94
                                            centerPixelSize: 15
                                            subPixelSize: 10
                                            labelPixelSize: 9
                                            primaryRatio: (dashWin.sysState && dashWin.sysState.gpuVramTotalMiB > 0)
                                                ? (dashWin.sysState.gpuVramUsedMiB / dashWin.sysState.gpuVramTotalMiB)
                                                : 0
                                            warnThreshold: 0.80
                                            critThreshold: 0.92
                                            centerText: dashWin.sysState
                                                ? ((dashWin.sysState.gpuVramUsedMiB / 1024.0).toFixed(1) + "G")
                                                : "0G"
                                            subText: dashWin.sysState
                                                ? ("/ " + (dashWin.sysState.gpuVramTotalMiB / 1024.0).toFixed(1) + "G")
                                                : ""
                                            label: "VRAM"
                                            baseColor: Theme.primary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 4

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: (dashWin.sysState && dashWin.sysState.gpuName) ? dashWin.sysState.gpuName : "GPU"
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.Bold
                                                    color: Theme.primary
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: (dashWin.sysState ? dashWin.sysState.gpuCorePct : 0) + "% · " +
                                                          ((dashWin.sysState && dashWin.sysState.gpuTempC >= 0) ? (dashWin.sysState.gpuTempC + "°C") : "--") +
                                                          ((dashWin.sysState && dashWin.sysState.gpuPowerW >= 0) ? (" · " + Math.round(dashWin.sysState.gpuPowerW) + "W") : "")
                                                    font.family: Theme.monoFontFamily
                                                    font.features: ({ "tnum": 1 })
                                                    font.pixelSize: Theme.fs(10)
                                                    color: (dashWin.sysState && dashWin.sysState.gpuTempC >= 82) ? Theme.error : Theme.fgMuted
                                                }
                                            }

                                            HudWaveGraph {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                values: dashWin.sysState ? dashWin.sysState.gpuHistory : []
                                                lineColor: Theme.primary
                                                warnThreshold: 80
                                                critThreshold: 92
                                            }
                                        }
                                    }
                                }

                                // Tarjeta Contención (PSI), Red/NVMe espejo y Servicios críticos
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 140
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            PsiEqualizer {
                                                cpuPsi: dashWin.sysState ? dashWin.sysState.psiCpuAvg10 : 0
                                                memPsi: dashWin.sysState ? dashWin.sysState.psiMemAvg10 : 0
                                                ioPsi: dashWin.sysState ? dashWin.sysState.psiIoAvg10 : 0
                                                implicitHeight: 42
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    text: "PSI (avg10)  C:" + (dashWin.sysState ? dashWin.sysState.psiCpuAvg10.toFixed(1) : "0.0") +
                                                          "  M:" + (dashWin.sysState ? dashWin.sysState.psiMemAvg10.toFixed(1) : "0.0") +
                                                          "  I:" + (dashWin.sysState ? dashWin.sysState.psiIoAvg10.toFixed(1) : "0.0")
                                                    font.family: Theme.monoFontFamily
                                                    font.features: ({ "tnum": 1 })
                                                    font.pixelSize: Theme.fs(10)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    text: "NET ↓" + (dashWin.sysState ? dashWin.sysState.netRxKBs.toFixed(0) : "0") +
                                                          " ↑" + (dashWin.sysState ? dashWin.sysState.netTxKBs.toFixed(0) : "0") + " KB/s"
                                                    font.family: Theme.monoFontFamily
                                                    font.features: ({ "tnum": 1 })
                                                    font.pixelSize: Theme.fs(10)
                                                    color: Theme.fgMuted
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MirrorSparkline {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            topValues: dashWin.sysState ? dashWin.sysState.netRxHistory : []
                                            bottomValues: dashWin.sysState ? dashWin.sysState.netTxHistory : []
                                            minScale: 64.0
                                            topColor: Theme.primary
                                            bottomColor: Theme.tertiary
                                        }

                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: dashWin.sysState ? dashWin.sysState.services : []

                                                ServicePill {
                                                    required property var modelData
                                                    label: String(modelData.label || "")
                                                    status: String(modelData.status || "idle")
                                                    detail: String(modelData.detail || "")
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Bandeja del sistema (ancho completo)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 54
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainer

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    Text {
                                        text: "BANDEJA"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.6
                                        color: Theme.fgSubtle
                                    }

                                    Text {
                                        visible: SystemTray.items.values.length === 0
                                        text: "Sin aplicaciones en segundo plano"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        color: Theme.fgSubtle
                                    }

                                    Flow {
                                        visible: SystemTray.items.values.length > 0
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Repeater {
                                            id: trayRepeater
                                            model: SystemTray.items

                                            Rectangle {
                                                required property var modelData
                                                height: 32
                                                width: trayItemRow.implicitWidth + 16
                                                radius: Theme.radiusFull
                                                color: trayItemM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow
                                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                                Row {
                                                    id: trayItemRow
                                                    anchors.centerIn: parent
                                                    spacing: 6

                                                    Image {
                                                        width: 16
                                                        height: 16
                                                        source: dashWin.resolveTrayIcon(modelData.icon)
                                                        sourceSize.width: 16
                                                        sourceSize.height: 16
                                                        fillMode: Image.PreserveAspectFit
                                                        smooth: true
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }

                                                    Text {
                                                        text: dashWin.trayItemLabel(modelData)
                                                        width: Math.min(implicitWidth, 160)
                                                        elide: Text.ElideRight
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(12)
                                                        color: Theme.fg
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }

                                                MouseArea {
                                                    id: trayItemM
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                                    onClicked: mouse => {
                                                        if (mouse.button === Qt.RightButton || (mouse.button === Qt.LeftButton && modelData.onlyMenu)) {
                                                            if (modelData.hasMenu) {
                                                                const pt = mapToItem(null, width / 2, height);
                                                                modelData.display(dashWin, Math.round(pt.x), Math.round(pt.y));
                                                            } else {
                                                                modelData.secondaryActivate();
                                                            }
                                                        } else if (mouse.button === Qt.MiddleButton) {
                                                            modelData.secondaryActivate();
                                                        } else {
                                                            modelData.activate();
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Utilidades del sistema (3 columnas x 2 filas, sin repetir Dashboard)
                            Text {
                                text: "UTILIDADES DEL SISTEMA"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Bold
                                font.letterSpacing: 0.6
                                color: Theme.fgSubtle
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 3
                                columnSpacing: 8
                                rowSpacing: 8

                                Repeater {
                                    id: sysUtilRepeater
                                    model: dashWin.systemUtilActions

                                    Rectangle {
                                        id: sysUtilTile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 50
                                        radius: Theme.radiusMedium
                                        color: sysUtilM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            Text {
                                                text: sysUtilTile.modelData.glyph
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(15)
                                                color: sysUtilM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.primary
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                Text {
                                                    text: sysUtilTile.modelData.title
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: Font.DemiBold
                                                    color: sysUtilM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    text: sysUtilTile.modelData.subtitle
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: sysUtilM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                    opacity: sysUtilM.containsMouse ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: sysUtilM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.handleDashAction(sysUtilTile.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        // -----------------------------------------------------
                        // TAB 3: DEV & IA (OpenCode + herramientas dev)
                        // -----------------------------------------------------
                        ColumnLayout {
                            id: tabDevAi
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: 0
                            opacity: dashWin.activeTab === 1 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: dashWin.activeTab === 1
                            spacing: 10

                            Behavior on opacity {
                                enabled: dashWin.activeTab === 1
                                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                            }

                            readonly property bool aiOn: Boolean(dashWin.sysState && dashWin.sysState.aiActive)
                            readonly property string aiDet: dashWin.sysState ? String(dashWin.sysState.aiDetail || "") : ""

                            // Barra de estado y servicio IA (OpenCode)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 40
                                    radius: Theme.radiusFull
                                    color: tabDevAi.aiOn ? Theme.tertiaryContainer : Theme.surfaceContainer
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 8

                                        Text {
                                            text: "󰚩"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(16)
                                            color: tabDevAi.aiOn ? Theme.fgOnTertiaryContainer : Theme.tertiary
                                        }
                                        Text {
                                            text: "OpenCode · Asistente IA"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(13)
                                            font.weight: Font.Bold
                                            color: tabDevAi.aiOn ? Theme.fgOnTertiaryContainer : Theme.fg
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: tabDevAi.aiOn
                                                ? (tabDevAi.aiDet ? ("Servicio activo · " + tabDevAi.aiDet) : "Servicio activo")
                                                : "Modo independiente"
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fs(12)
                                            color: tabDevAi.aiOn ? Theme.fgOnTertiaryContainer : Theme.fgSubtle
                                        }
                                    }
                                }

                                Rectangle {
                                    id: aiSvcBtn
                                    Layout.preferredHeight: 40
                                    Layout.preferredWidth: aiSvcRow.implicitWidth + 24
                                    radius: Theme.radiusFull
                                    color: tabDevAi.aiOn
                                        ? (aiSvcM.containsMouse ? Theme.errorContainer : Theme.surfaceContainer)
                                        : (aiSvcM.containsMouse ? Theme.tertiaryContainer : Theme.surfaceContainer)
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    Row {
                                        id: aiSvcRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text {
                                            text: tabDevAi.aiOn ? "󰐥" : "󰐊"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(14)
                                            color: tabDevAi.aiOn
                                                ? (aiSvcM.containsMouse ? Theme.fgOnErrorContainer : Theme.error)
                                                : (aiSvcM.containsMouse ? Theme.fgOnTertiaryContainer : Theme.tertiary)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: tabDevAi.aiOn ? "Detener servicio" : "Iniciar servicio"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(12)
                                            font.weight: Font.DemiBold
                                            color: tabDevAi.aiOn
                                                ? (aiSvcM.containsMouse ? Theme.fgOnErrorContainer : Theme.fg)
                                                : (aiSvcM.containsMouse ? Theme.fgOnTertiaryContainer : Theme.fg)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        id: aiSvcM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: dashWin.runScript("ai.sh", ["service", "toggle"])
                                    }
                                }
                            }

                            // 4 acciones principales IA en fila
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 4
                                columnSpacing: 8
                                rowSpacing: 8

                                Repeater {
                                    id: aiQuickRepeater
                                    model: dashWin.aiQuickActions

                                    Rectangle {
                                        id: aiQTile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 62
                                        radius: Theme.radiusMedium
                                        color: aiQM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: 28
                                                Layout.preferredHeight: 28
                                                radius: 14
                                                color: aiQM.containsMouse ? Theme.primary : Theme.tertiaryContainer
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: aiQTile.modelData.glyph
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(14)
                                                    color: aiQM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnTertiaryContainer
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    text: aiQTile.modelData.title
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: aiQM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: aiQTile.modelData.subtitle
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: aiQM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                    opacity: aiQM.containsMouse ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: aiQM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.runAiAction(aiQTile.modelData.cmd, aiQTile.modelData.delay)
                                        }
                                    }
                                }
                            }

                            // 6 acciones de contexto y Git (3 columnas x 2 filas)
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 3
                                columnSpacing: 8
                                rowSpacing: 8

                                Repeater {
                                    id: aiContextRepeater
                                    model: dashWin.aiContextActions

                                    Rectangle {
                                        id: aiCTile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56
                                        radius: Theme.radiusMedium
                                        color: aiCM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            Text {
                                                text: aiCTile.modelData.glyph
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(15)
                                                color: aiCM.containsMouse ? Theme.primary : Theme.fgMuted
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: aiCTile.modelData.title
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: aiCTile.modelData.subtitle
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: Theme.fgSubtle
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: aiCM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dashWin.runAiAction(aiCTile.modelData.cmd, aiCTile.modelData.delay)
                                        }
                                    }
                                }
                            }

                            // Herramientas Dev y estación (4 columnas x 2 filas)
                            Text {
                                text: "HERRAMIENTAS DEV"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Bold
                                font.letterSpacing: 0.6
                                color: Theme.fgSubtle
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 4
                                columnSpacing: 8
                                rowSpacing: 8

                                Repeater {
                                    id: devToolsRepeater
                                    model: dashWin.devToolsActions

                                    Rectangle {
                                        id: devTile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 50
                                        radius: Theme.radiusMedium
                                        color: devM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: devTile.modelData.glyph
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(15)
                                                color: devM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.primary
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                Text {
                                                    text: devTile.modelData.title
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: Font.DemiBold
                                                    color: devM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    text: devTile.modelData.subtitle
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    color: devM.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                    opacity: devM.containsMouse ? 0.85 : 1.0
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: devM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (devTile.modelData.actionType === "manuals")
                                                    dashWin.openManualsMenu();
                                                else
                                                    dashWin.actionActivated(devTile.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // BARRA DE BÚSQUEDA GLOBAL INFERIOR (a la altura de los ojos)
                    // =========================================================
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: globalSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onClicked: {
                                if (dashWin.activeTab !== 0)
                                    dashWin.tabSelected(0);
                                globalSearchInput.forceActiveFocus();
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            Text {
                                text: "󰍉"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(17)
                                color: Theme.primary
                            }

                            TextInput {
                                id: globalSearchInput
                                Layout.fillWidth: true
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(15)
                                clip: true
                                selectByMouse: true
                                activeFocusOnTab: false
                                verticalAlignment: TextInput.AlignVCenter

                                onTextChanged: {
                                    if (dashWin.panelOpen && text !== dashWin.searchQuery) {
                                        dashWin.searchQuery = text;
                                        if (text.length > 0 && dashWin.activeTab !== 0)
                                            dashWin.tabSelected(0);
                                    }
                                }

                                Keys.onEscapePressed: dashWin.closeRequested()
                                Keys.onReturnPressed: tabApps.activateSelected()
                                Keys.onEnterPressed: tabApps.activateSelected()
                                Keys.onUpPressed: event => {
                                    event.accepted = true;
                                    tabApps.moveSelection(-1);
                                }
                                Keys.onDownPressed: event => {
                                    event.accepted = true;
                                    tabApps.moveSelection(1);
                                }
                                Keys.onTabPressed: event => {
                                    event.accepted = true;
                                    dashWin.tabSelected((dashWin.activeTab + 1) % dashWin.tabMeta.length);
                                }
                                Keys.onBacktabPressed: event => {
                                    event.accepted = true;
                                    dashWin.tabSelected((dashWin.activeTab + dashWin.tabMeta.length - 1) % dashWin.tabMeta.length);
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                                        event.accepted = true; dashWin.tabSelected(0);
                                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                                        event.accepted = true; dashWin.tabSelected(1);
                                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_3) {
                                        event.accepted = true; dashWin.tabSelected(2);
                                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_4) {
                                        event.accepted = true; dashWin.tabSelected(3);
                                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_5) {
                                        event.accepted = true; dashWin.tabSelected(4);
                                    } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_J || event.key === Qt.Key_N)) {
                                        event.accepted = true;
                                        tabApps.moveSelection(1);
                                    } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_K || event.key === Qt.Key_P)) {
                                        event.accepted = true;
                                        tabApps.moveSelection(-1);
                                    } else if (event.key === Qt.Key_PageDown) {
                                        event.accepted = true;
                                        tabApps.moveSelection(5);
                                    } else if (event.key === Qt.Key_PageUp) {
                                        event.accepted = true;
                                        tabApps.moveSelection(-5);
                                    }
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: dashWin.activeTab === 0
                                        ? "Buscar apps, PWAs o acciones del sistema..."
                                        : "Escribí desde cualquier pestaña para buscar apps o acciones..."
                                    color: Theme.fgSubtle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(14)
                                    elide: Text.ElideRight
                                    visible: !globalSearchInput.text
                                }
                            }

                            Rectangle {
                                visible: dashWin.activeTab === 0 || globalSearchInput.text.length > 0
                                height: 22
                                width: searchCountTxt.implicitWidth + 14
                                radius: Theme.radiusFull
                                color: Theme.surfaceContainerHigh

                                Text {
                                    id: searchCountTxt
                                    anchors.centerIn: parent
                                    text: tabApps.resultCount === 1
                                        ? "1 resultado"
                                        : (tabApps.resultCount + " resultados")
                                    color: Theme.fgSubtle
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.Medium
                                }
                            }

                            Rectangle {
                                visible: globalSearchInput.text.length > 0
                                width: 24
                                height: 24
                                radius: 12
                                color: clearSearchM.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅖"
                                    color: Theme.fgSubtle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                }

                                MouseArea {
                                    id: clearSearchM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        globalSearchInput.text = "";
                                        dashWin.searchQuery = "";
                                        globalSearchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Pie compacto con ayuda contextual y acceso rápido a Actividades (Super+A)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: -4
                        spacing: 12

                        Text {
                            Layout.fillWidth: true
                            text: dashWin.activeTab === 0
                                ? "↑↓: mover · Enter: ejecutar · Tab: pestaña · F1: ayuda · Esc: cerrar"
                                : "←↑→↓: mover · Enter: activar · Tab: pestaña · F1: ayuda · Esc: cerrar"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(11)
                            color: Theme.fgSubtle
                            opacity: 0.78
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: ovHintTxt.implicitWidth + 18
                            Layout.preferredHeight: 26
                            radius: Theme.radiusFull
                            color: ovHintM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            Text {
                                id: ovHintTxt
                                anchors.centerIn: parent
                                text: "󰕰  Actividades (Super+A)"
                                color: ovHintM.containsMouse ? Theme.fg : Theme.fgSubtle
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(12)
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: ovHintM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: dashWin.overviewRequested()
                            }
                        }
                    }
                }

                // Anillo de foco para navegación por teclado (pestañas 1–4)
                Rectangle {
                    id: focusRing
                    visible: dashWin.focusRingItem !== null && dashWin.activeTab !== 0 && !dashWin.anyOverlayOpen
                    x: dashWin.focusRingX
                    y: dashWin.focusRingY
                    width: dashWin.focusRingW
                    height: dashWin.focusRingH
                    z: 200
                    color: Qt.alpha(Theme.primary, 0.08)
                    border.width: 2
                    border.color: Theme.primary
                    radius: Theme.radiusMedium
                    Behavior on x { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: parent.radius + 3
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.alpha(Theme.primary, 0.35)
                    }
                }

                // Submenú modal de Atajos activos (keybinds.sh --tsv)
                Rectangle {
                    id: keybindsOverlay
                    visible: dashWin.keybindsOpen
                    anchors.fill: parent
                    z: 300
                    color: Qt.alpha(Theme.surfaceSolid, 0.95)
                    radius: Theme.radiusLarge

                    MouseArea {
                        anchors.fill: parent
                        onClicked: { dashWin.keybindsOpen = false; dashWin.applyCurrentFocus(); }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, 680)
                        height: Math.min(parent.height - 28, 460)
                        radius: Theme.radiusLarge
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        MouseArea { anchors.fill: parent }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "󰌌"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(17)
                                    color: Theme.primary
                                }
                                Text {
                                    text: "Atajos activos"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(15)
                                    font.weight: Font.Bold
                                    color: Theme.fg
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: 22
                                    width: kbCountTxt.implicitWidth + 14
                                    radius: Theme.radiusFull
                                    color: Theme.surfaceContainerHigh
                                    Text {
                                        id: kbCountTxt
                                        anchors.centerIn: parent
                                        text: dashWin.filteredKeybinds.length + " atajos"
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: Theme.fgSubtle
                                    }
                                }
                                Rectangle {
                                    width: 26; height: 26; radius: 13
                                    color: kbCloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        color: kbCloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                                    }
                                    MouseArea {
                                        id: kbCloseM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { dashWin.keybindsOpen = false; dashWin.applyCurrentFocus(); }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: kbSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                TextInput {
                                    id: kbSearchInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    color: Theme.fg
                                    clip: true
                                    onTextChanged: dashWin.keybindsFilter = text
                                    Keys.onEscapePressed: { dashWin.keybindsOpen = false; dashWin.applyCurrentFocus(); }
                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Filtrar por tecla o acción..."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        color: Theme.fgSubtle
                                        visible: !kbSearchInput.text
                                    }
                                }
                            }

                            ListView {
                                id: kbList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 4
                                boundsBehavior: Flickable.StopAtBounds
                                model: dashWin.filteredKeybinds

                                delegate: Rectangle {
                                    required property var modelData
                                    width: kbList.width
                                    height: 34
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainerHigh

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 12

                                        Text {
                                            text: modelData.combo
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fs(11)
                                            font.weight: Font.Bold
                                            color: Theme.primary
                                            Layout.preferredWidth: 190
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.action
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fs(11)
                                            color: Theme.fg
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Submenú modal de Buscar archivos (file-search.sh --list)
                Rectangle {
                    id: fileSearchOverlay
                    visible: dashWin.fileSearchOpen
                    anchors.fill: parent
                    z: 300
                    color: Qt.alpha(Theme.surfaceSolid, 0.95)
                    radius: Theme.radiusLarge

                    MouseArea {
                        anchors.fill: parent
                        onClicked: { dashWin.fileSearchOpen = false; dashWin.applyCurrentFocus(); }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, 680)
                        height: Math.min(parent.height - 28, 460)
                        radius: Theme.radiusLarge
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        MouseArea { anchors.fill: parent }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "󰈞"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(17)
                                    color: Theme.primary
                                }
                                Text {
                                    text: "Buscar archivos"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(15)
                                    font.weight: Font.Bold
                                    color: Theme.fg
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    height: 22
                                    width: fsCountTxt.implicitWidth + 14
                                    radius: Theme.radiusFull
                                    color: Theme.surfaceContainerHigh
                                    Text {
                                        id: fsCountTxt
                                        anchors.centerIn: parent
                                        text: dashWin.fileSearchLoading
                                            ? "Indexando…"
                                            : (dashWin.filteredFiles.length + (dashWin.filteredFiles.length >= 250 ? "+" : ""))
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: Theme.fgSubtle
                                    }
                                }
                                Rectangle {
                                    width: 26; height: 26; radius: 13
                                    color: fsCloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        color: fsCloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                                    }
                                    MouseArea {
                                        id: fsCloseM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { dashWin.fileSearchOpen = false; dashWin.applyCurrentFocus(); }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: fileSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                TextInput {
                                    id: fileSearchInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    color: Theme.fg
                                    clip: true
                                    onTextChanged: {
                                        dashWin.fileSearchFilter = text;
                                        dashWin.fileSearchIndex = 0;
                                    }
                                    Keys.onEscapePressed: { dashWin.fileSearchOpen = false; dashWin.applyCurrentFocus(); }
                                    Keys.onDownPressed: {
                                        if (dashWin.filteredFiles.length > 0) {
                                            dashWin.fileSearchIndex = (dashWin.fileSearchIndex + 1) % dashWin.filteredFiles.length;
                                            fsList.positionViewAtIndex(dashWin.fileSearchIndex, ListView.Contain);
                                        }
                                    }
                                    Keys.onUpPressed: {
                                        if (dashWin.filteredFiles.length > 0) {
                                            dashWin.fileSearchIndex = (dashWin.fileSearchIndex - 1 + dashWin.filteredFiles.length) % dashWin.filteredFiles.length;
                                            fsList.positionViewAtIndex(dashWin.fileSearchIndex, ListView.Contain);
                                        }
                                    }
                                    Keys.onReturnPressed: {
                                        if (dashWin.filteredFiles.length > 0)
                                            dashWin.openFileEntry(dashWin.filteredFiles[dashWin.fileSearchIndex]);
                                    }
                                    Keys.onEnterPressed: {
                                        if (dashWin.filteredFiles.length > 0)
                                            dashWin.openFileEntry(dashWin.filteredFiles[dashWin.fileSearchIndex]);
                                    }
                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Buscar archivo en $HOME..."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        color: Theme.fgSubtle
                                        visible: !fileSearchInput.text
                                    }
                                }
                            }

                            ListView {
                                id: fsList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 4
                                boundsBehavior: Flickable.StopAtBounds
                                model: dashWin.filteredFiles

                                delegate: Rectangle {
                                    id: fsRow
                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: fsRowM.containsMouse || dashWin.fileSearchIndex === index
                                    width: fsList.width
                                    height: 34
                                    radius: Theme.radiusSmall
                                    color: selected ? Theme.primaryContainer : Theme.surfaceContainerHigh

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        text: fsRow.modelData.display
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: fsRow.selected ? Theme.fgOnPrimaryContainer : Theme.fg
                                        elide: Text.ElideMiddle
                                    }

                                    MouseArea {
                                        id: fsRowM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: dashWin.fileSearchIndex = fsRow.index
                                        onClicked: dashWin.openFileEntry(fsRow.modelData)
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "↑↓: mover · Enter: abrir con xdg-open · Esc: volver"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                            }
                        }
                    }
                }

                // Submenú modal de Web Apps / PWAs (webapp-install.sh)
                Rectangle {
                    id: webappsOverlay
                    visible: dashWin.webappsOpen
                    anchors.fill: parent
                    z: 300
                    color: Qt.alpha(Theme.surfaceSolid, 0.95)
                    radius: Theme.radiusLarge

                    MouseArea {
                        anchors.fill: parent
                        onClicked: { dashWin.webappsOpen = false; dashWin.applyCurrentFocus(); }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, 580)
                        height: Math.min(parent.height - 28, 430)
                        radius: Theme.radiusLarge
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        MouseArea { anchors.fill: parent }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "󰖟"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(17)
                                    color: Theme.primary
                                }
                                Text {
                                    text: "Web Apps / PWAs"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(15)
                                    font.weight: Font.Bold
                                    color: Theme.fg
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 26; height: 26; radius: 13
                                    color: waCloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        color: waCloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                                    }
                                    MouseArea {
                                        id: waCloseM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { dashWin.webappsOpen = false; dashWin.applyCurrentFocus(); }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [
                                        { id: "open", label: "Abrir" },
                                        { id: "install", label: "Instalar" },
                                        { id: "remove", label: "Eliminar" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: dashWin.webappsTab === modelData.id
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        radius: Theme.radiusSmall
                                        color: sel ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(12)
                                            font.weight: sel ? Font.Bold : Font.Medium
                                            color: sel ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dashWin.webappsTab = modelData.id;
                                                dashWin.webappStatusMsg = "";
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: dashWin.webappStatusMsg.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: waMsgTxt.implicitHeight + 10
                                radius: Theme.radiusSmall
                                color: dashWin.webappStatusErr ? Theme.errorContainer : Theme.secondaryContainer
                                Text {
                                    id: waMsgTxt
                                    anchors.fill: parent
                                    anchors.margins: 5
                                    text: dashWin.webappStatusMsg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    color: dashWin.webappStatusErr ? Theme.fgOnErrorContainer : Theme.fgOnSecondaryContainer
                                    wrapMode: Text.WordWrap
                                }
                            }

                            // Abrir / Eliminar
                            ListView {
                                id: waList
                                visible: dashWin.webappsTab !== "install"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 6
                                boundsBehavior: Flickable.StopAtBounds
                                model: dashWin.webappEntries

                                delegate: Rectangle {
                                    id: waRow
                                    required property var modelData
                                    width: waList.width
                                    height: 46
                                    radius: Theme.radiusMedium
                                    color: waRowM.containsMouse
                                        ? (dashWin.webappsTab === "remove" ? Theme.errorContainer : Theme.primaryContainer)
                                        : Theme.surfaceContainerHigh

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                text: waRow.modelData.name + "  [" + waRow.modelData.mode + "]"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                font.weight: Font.DemiBold
                                                color: waRowM.containsMouse
                                                    ? (dashWin.webappsTab === "remove" ? Theme.fgOnErrorContainer : Theme.fgOnPrimaryContainer)
                                                    : Theme.fg
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: waRow.modelData.url || waRow.modelData.slug
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(10)
                                                color: waRowM.containsMouse
                                                    ? (dashWin.webappsTab === "remove" ? Theme.fgOnErrorContainer : Theme.fgOnPrimaryContainer)
                                                    : Theme.fgSubtle
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }
                                        Text {
                                            text: dashWin.webappsTab === "remove" ? "󰆴" : "󰏌"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(14)
                                            color: dashWin.webappsTab === "remove" ? Theme.error : Theme.primary
                                        }
                                    }

                                    MouseArea {
                                        id: waRowM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const script = (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/webapp-install.sh";
                                            if (dashWin.webappsTab === "open") {
                                                dashWin.webappsOpen = false;
                                                dashWin.closeRequested();
                                                Quickshell.execDetached([script, "open", waRow.modelData.slug]);
                                            } else {
                                                dashWebappActionProc.kind = "remove";
                                                dashWebappActionProc.command = [script, "remove", waRow.modelData.slug];
                                                dashWebappActionProc.running = true;
                                            }
                                        }
                                    }
                                }
                            }

                            // Instalar
                            ColumnLayout {
                                visible: dashWin.webappsTab === "install"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: waNameInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: waNameInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12; anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fs(12)
                                        color: Theme.fg; clip: true
                                        Text {
                                            anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                            text: "Nombre (ej. WhatsApp)"
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fs(12)
                                            color: Theme.fgSubtle; visible: !waNameInput.text
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: Theme.radiusMedium
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: waUrlInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: waUrlInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12; anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.monoFontFamily; font.pixelSize: Theme.fs(12)
                                        color: Theme.fg; clip: true
                                        Text {
                                            anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                            text: "URL (ej. https://web.whatsapp.com)"
                                            font.family: Theme.monoFontFamily; font.pixelSize: Theme.fs(12)
                                            color: Theme.fgSubtle; visible: !waUrlInput.text
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: ["tile", "float", "scratchpad"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool sel: dashWin.webappInstallMode === modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            radius: Theme.radiusSmall
                                            color: sel ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData
                                                font.family: Theme.monoFontFamily; font.pixelSize: Theme.fs(11)
                                                color: sel ? Theme.fgOnPrimaryContainer : Theme.fg
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: dashWin.webappInstallMode = modelData
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: [
                                            { val: false, label: "Perfil compartido" },
                                            { val: true, label: "Perfil aislado" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool sel: dashWin.webappInstallIsolated === modelData.val
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            radius: Theme.radiusSmall
                                            color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11)
                                                color: sel ? Theme.fgOnSecondaryContainer : Theme.fg
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: dashWin.webappInstallIsolated = modelData.val
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: Theme.radiusMedium
                                    color: waSubM.containsMouse ? Theme.primary : Theme.primaryContainer
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Instalar Web App"
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fs(12); font.weight: Font.Bold
                                        color: waSubM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                    }
                                    MouseArea {
                                        id: waSubM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const name = String(waNameInput.text || "").trim();
                                            const url = String(waUrlInput.text || "").trim();
                                            if (!name || !url) {
                                                dashWin.webappStatusErr = true;
                                                dashWin.webappStatusMsg = "Completá nombre y URL.";
                                                return;
                                            }
                                            const args = [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/webapp-install.sh", "install", name, url, "--mode", dashWin.webappInstallMode];
                                            if (dashWin.webappInstallIsolated)
                                                args.push("--isolated");
                                            dashWebappActionProc.kind = "install";
                                            dashWebappActionProc.command = args;
                                            dashWebappActionProc.running = true;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Submenú modal de Ayuda & Manuales (docs/manuales/*.md)
                Rectangle {
                    id: manualsOverlay
                    visible: dashWin.manualsOpen
                    anchors.fill: parent
                    z: 300
                    color: Qt.alpha(Theme.surfaceSolid, 0.94)
                    radius: Theme.radiusLarge

                    MouseArea {
                        anchors.fill: parent
                        onClicked: dashWin.manualsOpen = false
                    }

                    Rectangle {
                        id: manualsCard
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 48, 520)
                        readonly property int idealListHeight: dashWin.manualEntries.length > 0
                            ? (dashWin.manualEntries.length * 46 + (dashWin.manualEntries.length - 1) * 6)
                            : 52
                        height: Math.min(parent.height - 32, Math.max(170, idealListHeight + 114))
                        radius: Theme.radiusLarge
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        MouseArea {
                            anchors.fill: parent
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "󰈙"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(18)
                                    color: Theme.primary
                                }

                                Text {
                                    text: "Ayuda & Manuales"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(16)
                                    font.weight: Font.Bold
                                    color: Theme.fg
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    height: 22
                                    width: manCountTxt.implicitWidth + 14
                                    radius: Theme.radiusFull
                                    color: Theme.surfaceContainerHigh

                                    Text {
                                        id: manCountTxt
                                        anchors.centerIn: parent
                                        text: dashWin.manualEntries.length + (dashWin.manualEntries.length === 1 ? " guía" : " guías")
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.Medium
                                        color: Theme.fgSubtle
                                    }
                                }

                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: manCloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        color: manCloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                                    }

                                    MouseArea {
                                        id: manCloseM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: dashWin.manualsOpen = false
                                    }
                                }
                            }

                            Flickable {
                                id: manualsFlick
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: width
                                contentHeight: manualsCol.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                Connections {
                                    target: dashWin
                                    function onManualsFocusIndexChanged() {
                                        if (!dashWin.manualsOpen)
                                            return;
                                        const itemY = dashWin.manualsFocusIndex * 52;
                                        const itemBottom = itemY + 46;
                                        if (itemY < manualsFlick.contentY)
                                            manualsFlick.contentY = itemY;
                                        else if (itemBottom > manualsFlick.contentY + manualsFlick.height)
                                            manualsFlick.contentY = itemBottom - manualsFlick.height;
                                    }
                                }

                                ColumnLayout {
                                    id: manualsCol
                                    width: manualsFlick.width
                                    spacing: 6

                                    Text {
                                        visible: dashWin.manualEntries.length === 0
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 48
                                        text: "No hay guías disponibles en docs/manuales/."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        color: Theme.fgSubtle
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    Repeater {
                                        model: dashWin.manualEntries

                                        Rectangle {
                                            id: manModalRow
                                            required property var modelData
                                            required property int index
                                            readonly property bool isSelected: manRowM.containsMouse || dashWin.manualsFocusIndex === index
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 46
                                            radius: Theme.radiusMedium
                                            color: isSelected ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Text {
                                                    text: "󰈙"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(15)
                                                    color: manModalRow.isSelected ? Theme.fgOnPrimaryContainer : Theme.primary
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        text: manModalRow.modelData.title
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(13)
                                                        font.weight: Font.DemiBold
                                                        color: manModalRow.isSelected ? Theme.fgOnPrimaryContainer : Theme.fg
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }

                                                    Text {
                                                        text: manModalRow.modelData.id + " · glow"
                                                        font.family: Theme.monoFontFamily
                                                        font.pixelSize: Theme.fs(11)
                                                        color: manModalRow.isSelected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                        opacity: manModalRow.isSelected ? 0.85 : 1.0
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }
                                                }

                                                Text {
                                                    text: "󰁔"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(13)
                                                    color: manModalRow.isSelected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                }
                                            }

                                            MouseArea {
                                                id: manRowM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: dashWin.manualsFocusIndex = manModalRow.index
                                                onClicked: dashWin.openManualEntry(manModalRow.modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "↑↓: elegir · Enter: abrir con glow · Esc: volver"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                                opacity: 0.8
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // Ayuda contextual de teclado (F1)
                Rectangle {
                    id: helpOverlay
                    visible: dashWin.helpOpen
                    anchors.fill: parent
                    z: 300
                    color: Qt.alpha(Theme.surfaceSolid, 0.94)
                    radius: Theme.radiusLarge

                    MouseArea {
                        anchors.fill: parent
                        onClicked: dashWin.helpOpen = false
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 48, 520)
                        height: helpCol.implicitHeight + 40
                        radius: Theme.radiusLarge
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        Column {
                            id: helpCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            spacing: 10

                            Text {
                                text: "Atajos de teclado · " + (dashWin.activeTab === 0 ? "Apps" : dashWin.tabMeta[dashWin.activeTab].label)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(16)
                                font.weight: Font.Bold
                                color: Theme.fg
                            }

                            Text {
                                text: dashWin.activeTab === 0
                                    ? "↑ ↓  mover ·  Enter  abrir ·  Tab  pestaña ·  Ctrl+K  buscar ·  Esc  cerrar"
                                    : "← ↑ → ↓  mover ·  Home/End  primero/último ·  Enter/Espacio  activar\n" +
                                      "↑ ↓ o ← →  ajustar sliders ·  Enter  mute ·  Tab  pestaña ·  Esc  cerrar"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(13)
                                color: Theme.fgMuted
                                wrapMode: Text.WordWrap
                                width: parent.width
                            }

                            Text {
                                text: "1–5  pestañas ·  Escribí en cualquier pestaña para buscar ·  F1  cerrar ayuda"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(12)
                                color: Theme.fgSubtle
                                wrapMode: Text.WordWrap
                                width: parent.width
                            }
                        }
                    }
                }
            }
        }
    }
}
