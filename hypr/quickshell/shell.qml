import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Services.UPower

ShellRoot {
    id: root

    property bool overviewOpen: false
    property bool overviewMounted: false
    property string searchQuery: ""
    property int selectedWorkspaceId: -1
    property bool tabNavigated: false
    property var overviewFocusedScreen: null
    property int hyprLayoutTick: 0

    property string activeThemeName: Theme.modeName
    property bool _modeSetByIpc: false
    property bool recordingActive: false
    property bool nightlightActive: false
    property var pendingCmd: null

    // Estado del popout compacto de Apariencia
    property bool appearanceOpen: false
    property bool appearanceMounted: false
    property var appearanceScreen: null

    // Estado del popout nativo de Portapapeles
    property bool clipboardOpen: false
    property bool clipboardMounted: false
    property var clipboardScreen: null

    // Estado del popout nativo de Red y VPN
    property bool networkOpen: false
    property bool networkMounted: false
    property var networkScreen: null

    // Estado del popout nativo de Máquinas Virtuales (Quickemu)
    property bool vmsOpen: false
    property bool vmsMounted: false
    property var vmsScreen: null

    // Estado del popout nativo de tareas t3
    property bool t3Open: false
    property bool t3Mounted: false
    property string t3InitialView: "menu"
    property var t3Screen: null

    // Estado del popout nativo de utilidades (manuales / atajos / archivos / webapps)
    property bool utilityOpen: false
    property bool utilityMounted: false
    property string utilityMode: "manuals"
    property var utilityScreen: null

    // Estado del OSD (volumen / micrófono / brillo / bloqueos)
    property bool osdVisible: false
    property bool osdMounted: false
    property string osdKind: "volume"
    property int osdValue: 0
    property bool osdMuted: false
    property var osdScreen: null

    // Estado del centro de notificaciones y toasts
    property bool notifCenterOpen: false
    property bool notifCenterMounted: false
    property var notifCenterScreen: null
    property bool popupsMounted: false
    property var popupsScreen: null
    property bool dndEnabled: false
    property bool popupHovered: false
    property real popupHoverStartedMs: 0
    property int nextNotifUid: 1
    property var notifEntries: []
    property real notifNowMs: Date.now()

    // Estado de popouts acoplados a la barra superior (notch unificado, energía e inhibidor)
    property bool dashboardOpen: false
    property int dashboardTab: 3
    property var dashboardScreen: null
    property bool powerOpen: false
    property bool powerMounted: false
    property var powerScreen: null
    property bool idleInhibited: false

    // Estado de miniatura de workspace en hover sobre la barra
    property bool wsPreviewOpen: false
    property bool wsPreviewMounted: false
    property int wsPreviewWorkspaceId: -1
    property var wsPreviewScreen: null
    property real wsPreviewAnchorX: 0
    property int wsPreviewPendingWsId: -1
    property var wsPreviewPendingScreen: null
    property real wsPreviewPendingAnchorX: 0
    property bool wsPreviewPillHovered: false
    property bool wsPreviewPopupHovered: false

    readonly property bool anyModalOpen: dashboardOpen || appearanceOpen || notifCenterOpen || powerOpen || clipboardOpen || networkOpen || vmsOpen || t3Open || utilityOpen
    readonly property var activeModalScreen: {
        if (dashboardOpen)
            return dashboardScreen || resolveFocusedScreen();
        if (appearanceOpen)
            return appearanceScreen || resolveFocusedScreen();
        if (notifCenterOpen)
            return notifCenterScreen || resolveFocusedScreen();
        if (powerOpen)
            return powerScreen || resolveFocusedScreen();
        if (clipboardOpen)
            return clipboardScreen || resolveFocusedScreen();
        if (networkOpen)
            return networkScreen || resolveFocusedScreen();
        if (vmsOpen)
            return vmsScreen || resolveFocusedScreen();
        if (t3Open)
            return t3Screen || resolveFocusedScreen();
        if (utilityOpen)
            return utilityScreen || resolveFocusedScreen();
        return null;
    }

    readonly property bool sinkMuted: Boolean(
        Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted
    )

    // Streams de audio de aplicaciones (PipeWire) y reproductor activo (MPRIS)
    readonly property var audioOutStreams: {
        const list = Pipewire.nodes ? Pipewire.nodes.values : null;
        if (!list || list.length === 0)
            return [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;
            if ((n.type & PwNodeType.AudioOutStream) === PwNodeType.AudioOutStream)
                out.push(n);
        }
        return out;
    }

    readonly property var activeMediaPlayer: {
        const list = Mpris.players.values;
        if (!list || list.length === 0)
            return null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying)
                return list[i];
        }
        return list[0] || null;
    }

    readonly property bool mediaPlaying: Boolean(activeMediaPlayer && activeMediaPlayer.isPlaying)

    readonly property var activeMediaStreams: {
        const streams = root.audioOutStreams.filter(n => n && n.ready && n.audio);
        if (streams.length === 0)
            return [];
        const player = root.activeMediaPlayer;
        if (player && player.isPlaying) {
            const pMatches = root.streamsForPlayer(player, streams);
            if (pMatches.length > 0)
                return pMatches;
        }
        const fMatches = root.streamsForFocusedWindow(streams);
        if (fMatches.length > 0)
            return fMatches;
        if (player) {
            const pMatches = root.streamsForPlayer(player, streams);
            if (pMatches.length > 0)
                return pMatches;
        }
        if (streams.length === 1)
            return [streams[0]];
        return [];
    }

    readonly property bool activeMediaMuted: {
        const streams = root.activeMediaStreams;
        if (!streams || streams.length === 0)
            return false;
        for (let i = 0; i < streams.length; i++) {
            if (!streams[i].audio || !streams[i].audio.muted)
                return false;
        }
        return true;
    }
    readonly property var batteryDev: UPower.displayDevice
    readonly property bool hasBattery: Boolean(batteryDev && batteryDev.isLaptopBattery && batteryDev.isPresent)
    readonly property int batteryPct: hasBattery ? Math.round((batteryDev.percentage || 0) * 100) : 0
    readonly property bool batteryCharging: hasBattery && (
        batteryDev.state === UPowerDeviceState.Charging ||
        batteryDev.state === UPowerDeviceState.PendingCharge
    )
    readonly property bool batteryLow: hasBattery && !batteryCharging && batteryPct <= 20

    readonly property var activePopups: {
        void(notifEntries);
        if (dndEnabled || notifCenterOpen)
            return [];
        const out = [];
        for (let i = 0; i < notifEntries.length && out.length < 4; i++) {
            if (notifEntries[i] && notifEntries[i].popupActive)
                out.push(notifEntries[i]);
        }
        return out;
    }

    // Pausa real del timeout de toasts durante hover (desplaza expireAt al salir el cursor)
    onPopupHoveredChanged: {
        if (popupHovered) {
            popupHoverStartedMs = Date.now();
        } else if (popupHoverStartedMs > 0) {
            const delta = Math.max(0, Date.now() - popupHoverStartedMs);
            popupHoverStartedMs = 0;
            if (delta > 0) {
                const next = [];
                let changed = false;
                for (let i = 0; i < notifEntries.length; i++) {
                    const e = notifEntries[i];
                    if (!e)
                        continue;
                    if (e.popupActive && e.expireAt > 0) {
                        changed = true;
                        next.push({
                            uid: e.uid,
                            notif: e.notif,
                            timestamp: e.timestamp,
                            durationMs: e.durationMs || 0,
                            popupActive: e.popupActive,
                            keepInHistory: e.keepInHistory,
                            expireAt: e.expireAt + delta
                        });
                    } else {
                        next.push(e);
                    }
                }
                if (changed)
                    notifEntries = next;
            }
        }
    }

    // Ciclo de montaje diferido para permitir animaciones suaves de cierre antes de destruir LazyLoader
    onAppearanceOpenChanged: {
        if (appearanceOpen) {
            appearanceUnmountTimer.stop();
            appearanceMounted = true;
        } else {
            appearanceUnmountTimer.restart();
        }
    }

    onOverviewOpenChanged: {
        if (overviewOpen) {
            overviewUnmountTimer.stop();
            overviewMounted = true;
        } else {
            overviewUnmountTimer.restart();
        }
    }

    onClipboardOpenChanged: {
        if (clipboardOpen) {
            clipboardUnmountTimer.stop();
            clipboardMounted = true;
        } else {
            clipboardUnmountTimer.restart();
        }
    }

    onNetworkOpenChanged: {
        if (networkOpen) {
            networkUnmountTimer.stop();
            networkMounted = true;
        } else {
            networkUnmountTimer.restart();
        }
    }

    onVmsOpenChanged: {
        if (vmsOpen) {
            vmsUnmountTimer.stop();
            vmsMounted = true;
        } else {
            vmsUnmountTimer.restart();
        }
    }

    onT3OpenChanged: {
        if (t3Open) {
            t3UnmountTimer.stop();
            t3Mounted = true;
        } else {
            t3UnmountTimer.restart();
        }
    }

    onUtilityOpenChanged: {
        if (utilityOpen) {
            utilityUnmountTimer.stop();
            utilityMounted = true;
        } else {
            utilityUnmountTimer.restart();
        }
    }

    onOsdVisibleChanged: {
        if (osdVisible) {
            osdUnmountTimer.stop();
            osdMounted = true;
        } else {
            osdUnmountTimer.restart();
        }
    }

    onActivePopupsChanged: {
        if (activePopups.length > 0) {
            popupsUnmountTimer.stop();
            popupsMounted = true;
        } else {
            popupsUnmountTimer.restart();
        }
    }

    onNotifCenterOpenChanged: {
        if (notifCenterOpen) {
            notifCenterUnmountTimer.stop();
            notifCenterMounted = true;
        } else {
            notifCenterUnmountTimer.restart();
        }
    }

    onPowerOpenChanged: {
        if (powerOpen) {
            powerUnmountTimer.stop();
            powerMounted = true;
        } else {
            powerUnmountTimer.restart();
        }
    }

    onWsPreviewOpenChanged: {
        if (wsPreviewOpen) {
            wsPreviewUnmountTimer.stop();
            wsPreviewMounted = true;
        } else {
            wsPreviewUnmountTimer.restart();
        }
    }

    Timer {
        id: appearanceUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.appearanceOpen) {
                root.appearanceMounted = false;
                root.appearanceScreen = null;
            }
        }
    }

    Timer {
        id: clipboardUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.clipboardOpen) {
                root.clipboardMounted = false;
                root.clipboardScreen = null;
            }
        }
    }

    Timer {
        id: networkUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.networkOpen) {
                root.networkMounted = false;
                root.networkScreen = null;
            }
        }
    }

    Timer {
        id: overviewUnmountTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!root.overviewOpen)
                root.overviewMounted = false;
        }
    }

    Timer {
        id: vmsUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.vmsOpen) {
                root.vmsMounted = false;
                root.vmsScreen = null;
            }
        }
    }

    Timer {
        id: t3UnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.t3Open) {
                root.t3Mounted = false;
                root.t3Screen = null;
            }
        }
    }

    Timer {
        id: utilityUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.utilityOpen) {
                root.utilityMounted = false;
                root.utilityScreen = null;
            }
        }
    }

    Timer {
        id: osdUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.osdVisible)
                root.osdMounted = false;
        }
    }

    Timer {
        id: popupsUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (root.activePopups.length === 0)
                root.popupsMounted = false;
        }
    }

    Timer {
        id: notifCenterUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.notifCenterOpen)
                root.notifCenterMounted = false;
        }
    }

    Timer {
        id: dashboardRefreshTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!launcherStateProbe.running)
                launcherStateProbe.running = true;
            systemState.refreshAll();
        }
    }

    Timer {
        id: powerUnmountTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.powerOpen)
                root.powerMounted = false;
        }
    }

    Timer {
        id: wsPreviewUnmountTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!root.wsPreviewOpen) {
                root.wsPreviewMounted = false;
                root.wsPreviewWorkspaceId = -1;
                root.wsPreviewScreen = null;
            }
        }
    }

    Timer {
        id: wsPreviewOpenTimer
        interval: 190
        repeat: false
        onTriggered: {
            if (root.wsPreviewPillHovered && root.wsPreviewPendingWsId > 0 && !root.anyModalOpen && !root.overviewOpen) {
                Hyprland.refreshMonitors();
                Hyprland.refreshWorkspaces();
                Hyprland.refreshToplevels();
                root.wsPreviewScreen = root.wsPreviewPendingScreen;
                root.wsPreviewWorkspaceId = root.wsPreviewPendingWsId;
                root.wsPreviewAnchorX = root.wsPreviewPendingAnchorX;
                root.wsPreviewMounted = true;
                root.wsPreviewOpen = true;
            }
        }
    }

    Timer {
        id: wsPreviewCloseTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!root.wsPreviewPillHovered && !root.wsPreviewPopupHovered)
                root.wsPreviewOpen = false;
        }
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    SystemState {
        id: systemState
    }

    AlertEngine {
        id: alertEngine
        sysState: systemState
    }

    property bool osdPipewireArmed: false

    Timer {
        id: pipewireArmTimer
        interval: 1500
        repeat: false
        running: true
        onTriggered: root.osdPipewireArmed = true
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    PwObjectTracker {
        objects: root.audioOutStreams
    }

    function normAudioToken(raw) {
        return String(raw || "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
    }

    function streamMatchesToken(node, token) {
        if (!node || !token || token.length < 3)
            return false;
        const props = node.properties || {};
        const fields = [
            props["application.name"],
            props["application.process.binary"],
            props["media.name"],
            props["node.description"],
            node.name,
            node.description,
            node.nickname
        ];
        for (let i = 0; i < fields.length; i++) {
            const f = root.normAudioToken(fields[i]);
            if (f && (f === token || f.includes(token) || (f.length >= 3 && token.includes(f))))
                return true;
        }
        return false;
    }

    function streamsForPlayer(player, streams) {
        if (!player || streams.length === 0)
            return [];
        const rawTokens = [
            player.desktopEntry,
            player.identity,
            String(player.dbusName || "")
                .replace(/^org\.mpris\.MediaPlayer2\./, "")
                .replace(/\.instance[_0-9]+$/i, "")
        ];
        const tokens = [];
        for (let i = 0; i < rawTokens.length; i++) {
            const t = root.normAudioToken(rawTokens[i]);
            if (t && t.length >= 3 && tokens.indexOf(t) === -1)
                tokens.push(t);
        }
        if (tokens.length === 0)
            return [];
        const matched = [];
        for (let i = 0; i < streams.length; i++) {
            const s = streams[i];
            for (let j = 0; j < tokens.length; j++) {
                if (root.streamMatchesToken(s, tokens[j])) {
                    matched.push(s);
                    break;
                }
            }
        }
        return matched;
    }

    function streamsForFocusedWindow(streams) {
        if (streams.length === 0)
            return [];
        const top = Hyprland.activeToplevel;
        if (!top || !top.lastIpcObject)
            return [];
        const ipc = top.lastIpcObject;
        const pid = (ipc.pid !== undefined && ipc.pid !== null) ? String(ipc.pid) : "";
        const classTokens = [
            root.normAudioToken(ipc.class),
            root.normAudioToken(ipc.initialClass)
        ].filter(t => t.length >= 3);

        const matched = [];
        for (let i = 0; i < streams.length; i++) {
            const s = streams[i];
            const props = s.properties || {};
            if (pid && String(props["application.process.id"] || "") === pid) {
                matched.push(s);
                continue;
            }
            for (let j = 0; j < classTokens.length; j++) {
                if (root.streamMatchesToken(s, classTokens[j])) {
                    matched.push(s);
                    break;
                }
            }
        }
        return matched;
    }

    function toggleActiveMediaMute() {
        const streams = root.activeMediaStreams;
        if (!streams || streams.length === 0)
            return;
        const nextMuted = !root.activeMediaMuted;
        for (let i = 0; i < streams.length; i++) {
            if (streams[i] && streams[i].ready && streams[i].audio)
                streams[i].audio.muted = nextMuted;
        }
    }

    Timer {
        id: hyprLayoutTimer
        interval: 45
        repeat: false
        running: true
        onTriggered: {
            Hyprland.refreshMonitors();
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
            root.hyprLayoutTick++;
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event ? String(event.name || "") : "";
            if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                || n === "workspace" || n === "workspacev2" || n === "changefloatingmode"
                || n === "fullscreen" || n === "focusedmon" || n === "activespecial"
                || n === "createworkspace" || n === "destroyworkspace") {
                hyprLayoutTimer.restart();
            }
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
        function onVolumesChanged() {
            if (!root.osdPipewireArmed || !Pipewire.defaultAudioSink || !Pipewire.defaultAudioSink.audio)
                return;
            const pct = Math.round(Math.max(0, Math.min(1.5, Pipewire.defaultAudioSink.audio.volume || 0)) * 100);
            root.triggerOsd("volume", pct, Boolean(Pipewire.defaultAudioSink.audio.muted));
        }
        function onMutedChanged() {
            if (!root.osdPipewireArmed || !Pipewire.defaultAudioSink || !Pipewire.defaultAudioSink.audio)
                return;
            const pct = Math.round(Math.max(0, Math.min(1.5, Pipewire.defaultAudioSink.audio.volume || 0)) * 100);
            root.triggerOsd("volume", pct, Boolean(Pipewire.defaultAudioSink.audio.muted));
        }
    }

    NotificationServer {
        id: notifServer
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: true

        onNotification: n => root.handleIncomingNotification(n)
    }

    // Reloj de expiración de toasts (500 ms; se pausa con hover sobre un toast).
    Timer {
        id: popupExpiryTimer
        interval: 500
        repeat: true
        running: root.activePopups.length > 0 && !root.popupHovered
        onTriggered: root.pruneExpiredPopups()
    }

    // Actualiza timestamps relativos cada 30 s solo mientras haya UI visible.
    Timer {
        id: relativeTimeTimer
        interval: 30000
        repeat: true
        running: root.notifCenterOpen || root.activePopups.length > 0
        onTriggered: root.notifNowMs = Date.now()
    }

    // Lee el modo activo (QS_THEME o dark / light) al iniciar el shell residente.
    Process {
        id: themeInitProbe
        command: [
            "sh", "-c",
            "t=$(\"$HOME/.config/hypr/scripts/theme-switch.sh\" current 2>/dev/null || readlink \"$HOME/.config/hypr/themes/active\" 2>/dev/null || true); " +
            "t=${t##*/}; " +
            "sw=$(readlink -f \"$HOME/.config/hypr/scripts/theme-switch.sh\" 2>/dev/null || true); " +
            "td=${sw:+${sw%/*/*}/themes}; " +
            "[ -n \"$td\" ] && [ -d \"$td\" ] || td=\"$HOME/.config/hypr/themes\"; " +
            "q=''; if [ -r \"$td/$t/theme.env\" ]; then " +
            "q=$(sed -n \"s/^[[:space:]]*QS_THEME=[[:space:]]*//p\" \"$td/$t/theme.env\" 2>/dev/null | head -n1 | tr -d \"\\\"' \\t\\r\"); fi; " +
            "case \"${q:-$t}\" in hud|init-dark|hud-dark*|init) m=hud ;; retro|retro-light|sage*) m=retro ;; *light*) m=light ;; *) m=dark ;; esac; " +
            "printf '%s|%s\\n' \"$m\" \"$t\""
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").trim().split("|");
                const mode = parts[0] || "dark";
                const actual = parts[1] || "";
                if (!root._modeSetByIpc) {
                    Theme.setMode(mode);
                    root.activeThemeName = actual || Theme.modeName;
                } else if (actual) {
                    root.activeThemeName = actual;
                }
            }
        }
    }

    Process {
        id: launcherStateProbe
        command: [
            "sh", "-c",
            "t=$(\"$HOME/.config/hypr/scripts/theme-switch.sh\" current 2>/dev/null || readlink \"$HOME/.config/hypr/themes/active\" 2>/dev/null || true); " +
            "t=${t##*/}; " +
            "r=0; pgrep -x wf-recorder >/dev/null 2>&1 && r=1; " +
            "n=0; [ -f \"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr-nightlight.state\" ] && pgrep -x hyprsunset >/dev/null 2>&1 && n=1; " +
            "printf '%s|%s|%s\\n' \"$t\" \"$r\" \"$n\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").trim().split("|");
                if (parts.length >= 3) {
                    const t = parts[0] || Theme.modeName;
                    root.activeThemeName = t;
                    root.recordingActive = (parts[1] === "1");
                    root.nightlightActive = (parts[2] === "1");
                }
            }
        }
    }

    Timer {
        id: delayedExecTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (root.pendingCmd && root.pendingCmd.length > 0) {
                const cmd = root.pendingCmd;
                root.pendingCmd = null;
                Quickshell.execDetached(cmd);
            }
        }
    }

    Timer {
        id: osdHideTimer
        interval: 1800
        repeat: false
        onTriggered: root.osdVisible = false
    }

    Component.onCompleted: {
        Hyprland.refreshMonitors();
    }

    function notifStatusJson() {
        const count = notifEntries.length;
        const alt = (dndEnabled ? "dnd-" : "") + (count > 0 ? "notification" : "none");
        const cls = [alt];
        if (notifCenterOpen)
            cls.push("cc-open");
        const tip = dndEnabled
            ? "No molestar activo (" + count + " notificaciones)"
            : (count > 0 ? (count + (count === 1 ? " notificación" : " notificaciones")) : "Sin notificaciones");
        return JSON.stringify({
            text: count > 0 ? String(count) : "",
            alt: alt,
            tooltip: tip,
            class: cls
        });
    }

    function computePopupDurationMs(n) {
        if (!n)
            return 5000;
        if (n.urgency === NotificationUrgency.Critical)
            return 0;
        if (n.expireTimeout && n.expireTimeout > 0)
            return Math.max(2000, Math.min(5000, Math.round(n.expireTimeout * 1000)));
        if (n.urgency === NotificationUrgency.Low)
            return 4000;
        return 5000;
    }

    function handleIncomingNotification(n) {
        if (!n)
            return;
        const now = Date.now();
        notifNowMs = now;
        const uid = nextNotifUid++;
        const keepTracked = !n.transient;
        n.tracked = true;

        const dur = computePopupDurationMs(n);
        const showPopup = !dndEnabled && !notifCenterOpen;
        if (showPopup)
            popupsScreen = resolveFocusedScreen();

        const item = {
            uid: uid,
            notif: n,
            timestamp: now,
            durationMs: dur,
            popupActive: showPopup,
            keepInHistory: keepTracked,
            expireAt: (showPopup && dur > 0) ? (now + dur) : 0
        };

        n.closed.connect(() => {
            root.removeNotifByUid(uid);
        });

        const next = [item];
        for (let i = 0; i < notifEntries.length; i++) {
            const cur = notifEntries[i];
            if (!cur || !cur.notif)
                continue;
            if (cur.notif.id === n.id && cur.uid !== uid)
                continue;
            next.push(cur);
        }
        while (next.length > 50) {
            const dropped = next.pop();
            if (dropped && dropped.notif && dropped.notif.tracked)
                dropped.notif.tracked = false;
        }
        notifEntries = next;
    }

    function removeNotifByUid(uid) {
        const next = [];
        let changed = false;
        for (let i = 0; i < notifEntries.length; i++) {
            if (notifEntries[i] && notifEntries[i].uid === uid) {
                changed = true;
                continue;
            }
            next.push(notifEntries[i]);
        }
        if (changed)
            notifEntries = next;
    }

    function dismissNotif(uid) {
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (e && e.uid === uid) {
                if (e.notif && e.notif.tracked) {
                    e.notif.dismiss();
                }
                removeNotifByUid(uid);
                return;
            }
        }
    }

    function hidePopup(uid) {
        const next = [];
        let changed = false;
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (!e)
                continue;
            if (e.uid === uid) {
                changed = true;
                if (!e.keepInHistory) {
                    if (e.notif && e.notif.tracked) {
                        e.notif.expire();
                    }
                    continue;
                }
                next.push({
                    uid: e.uid,
                    notif: e.notif,
                    timestamp: e.timestamp,
                    durationMs: e.durationMs || 0,
                    popupActive: false,
                    keepInHistory: e.keepInHistory,
                    expireAt: 0
                });
            } else {
                next.push(e);
            }
        }
        if (changed)
            notifEntries = next;
    }

    function closeAllPopups() {
        const next = [];
        let changed = false;
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (!e)
                continue;
            if (e.popupActive) {
                changed = true;
                if (!e.keepInHistory) {
                    if (e.notif && e.notif.tracked)
                        e.notif.expire();
                    continue;
                }
                next.push({
                    uid: e.uid,
                    notif: e.notif,
                    timestamp: e.timestamp,
                    durationMs: e.durationMs || 0,
                    popupActive: false,
                    keepInHistory: e.keepInHistory,
                    expireAt: 0
                });
            } else {
                next.push(e);
            }
        }
        popupHovered = false;
        popupHoverStartedMs = 0;
        if (changed)
            notifEntries = next;
    }

    function pruneExpiredPopups() {
        const now = Date.now();
        const next = [];
        let changed = false;
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (!e)
                continue;
            if (e.popupActive && e.expireAt > 0 && now >= e.expireAt) {
                changed = true;
                if (!e.keepInHistory) {
                    if (e.notif && e.notif.tracked) {
                        e.notif.expire();
                    }
                    continue;
                }
                next.push({
                    uid: e.uid,
                    notif: e.notif,
                    timestamp: e.timestamp,
                    durationMs: e.durationMs || 0,
                    popupActive: false,
                    keepInHistory: e.keepInHistory,
                    expireAt: 0
                });
            } else {
                next.push(e);
            }
        }
        if (changed)
            notifEntries = next;
    }

    function invokeNotifAction(uid, action) {
        if (!action)
            return;
        action.invoke();
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (e && e.uid === uid) {
                if (!e.notif || !e.notif.resident)
                    dismissNotif(uid);
                else
                    hidePopup(uid);
                break;
            }
        }
        if (notifCenterOpen)
            closeNotifCenter();
    }

    function sendNotifReply(uid, text) {
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (e && e.uid === uid && e.notif) {
                e.notif.sendInlineReply(text);
                if (!e.notif.resident)
                    dismissNotif(uid);
                return;
            }
        }
    }

    function clearAllNotifs() {
        const snapshot = notifEntries.slice();
        notifEntries = [];
        for (let i = 0; i < snapshot.length; i++) {
            const e = snapshot[i];
            if (e && e.notif && e.notif.tracked) {
                e.notif.dismiss();
            }
        }
    }

    property var barWindowInstances: []

    function registerBarWindow(win) {
        if (!win)
            return;
        const next = [];
        for (let i = 0; i < barWindowInstances.length; i++) {
            const w = barWindowInstances[i];
            if (w && w !== win)
                next.push(w);
        }
        next.push(win);
        barWindowInstances = next;
    }

    function unregisterBarWindow(win) {
        const next = [];
        for (let i = 0; i < barWindowInstances.length; i++) {
            const w = barWindowInstances[i];
            if (w && w !== win)
                next.push(w);
        }
        barWindowInstances = next;
    }

    function hitTestBar(scr, px, py) {
        const targetScr = scr || resolveFocusedScreen();
        for (let i = 0; i < barWindowInstances.length; i++) {
            const w = barWindowInstances[i];
            if (w && w.screen === targetScr && typeof w.hitTestTopBar === "function")
                return w.hitTestTopBar(px, py);
        }
        return { kind: "empty", target: "", wsId: -1 };
    }

    function closeAllMenus() {
        if (dashboardOpen)
            closeDashboard();
        if (appearanceOpen)
            closeAppearance();
        if (notifCenterOpen)
            closeNotifCenter();
        if (powerOpen)
            closePower();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
    }

    function handleMenuHover(scr, target) {
        const targetScr = scr || resolveFocusedScreen();
        if (target === "apps")
            openDashboard(targetScr, 0);
        else if (target === "ai")
            openDashboard(targetScr, 1);
        else if (target === "media")
            openDashboard(targetScr, 2);
        else if (target === "dashboard")
            openDashboard(targetScr, 3);
        else if (target === "system")
            openDashboard(targetScr, 4);
        else if (target === "appearance")
            openAppearance(targetScr);
        else if (target === "notifications")
            openNotifCenter(targetScr);
        else if (target === "t3")
            openT3(targetScr, "menu");
        else if (target === "network")
            openNetwork(targetScr);
        else if (target === "power")
            openPower(targetScr);
    }

    function handleBarBridgeClick(scr, target, button) {
        const targetScr = scr || resolveFocusedScreen();
        if (target === "apps") {
            if (button === Qt.RightButton) {
                closeAllMenus();
                openOverview();
            } else {
                toggleDashboard(targetScr, 0);
            }
        } else if (target === "t3") {
            if (button === Qt.RightButton) {
                closeAllMenus();
                Quickshell.execDetached(["kitty", "--class=t3", "--title=◈ t3", "--", "t3"]);
            } else if (button === Qt.MiddleButton) {
                Quickshell.execDetached(["sh", "-c", "t3 stop >/dev/null 2>&1 || true; rm -f /tmp/t3-overdue-\"$(id -u)\".lock"]);
            } else {
                toggleT3(targetScr, "menu");
            }
        } else if (target === "network") {
            toggleNetwork(targetScr);
        } else if (target === "ai") {
            if (button === Qt.RightButton) {
                closeAllMenus();
                Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/ai.sh", "ask"]);
            } else if (button === Qt.MiddleButton) {
                closeAllMenus();
                Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/ai.sh", "open"]);
            } else {
                toggleDashboard(targetScr, 1);
            }
        } else if (target === "media") {
            if (button === Qt.RightButton)
                toggleActiveMediaMute();
            else
                toggleDashboard(targetScr, 2);
        } else if (target === "dashboard") {
            if (button === Qt.RightButton)
                toggleDashboard(targetScr, 2);
            else if (button === Qt.MiddleButton)
                toggleDashboard(targetScr, 4);
            else
                toggleDashboard(targetScr, 3);
        } else if (target === "system") {
            toggleDashboard(targetScr, 4);
        } else if (target === "appearance") {
            if (button === Qt.RightButton) {
                closeAllMenus();
                Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/theme-switch.sh", "toggle"]);
            } else {
                toggleAppearance(targetScr);
            }
        } else if (target === "notifications") {
            if (button === Qt.RightButton)
                toggleDnd();
            else
                toggleNotifCenter();
        } else if (target === "power") {
            togglePower(targetScr);
        }
    }

    function handleWorkspacePreviewEntered(scr, wsId, anchorX) {
        if (anyModalOpen || overviewOpen || wsId <= 0)
            return;
        wsPreviewCloseTimer.stop();
        wsPreviewPillHovered = true;
        wsPreviewPendingScreen = scr;
        wsPreviewPendingWsId = wsId;
        wsPreviewPendingAnchorX = anchorX;
        if (wsPreviewOpen) {
            wsPreviewScreen = scr;
            wsPreviewWorkspaceId = wsId;
            wsPreviewAnchorX = anchorX;
        } else {
            wsPreviewOpenTimer.restart();
        }
    }

    function handleWorkspacePreviewExited(scr, wsId) {
        if (wsId !== wsPreviewPendingWsId && wsId !== wsPreviewWorkspaceId)
            return;
        wsPreviewPillHovered = false;
        wsPreviewPendingWsId = -1;
        wsPreviewOpenTimer.stop();
        if (wsPreviewOpen && !wsPreviewPopupHovered)
            wsPreviewCloseTimer.restart();
    }

    function handleWorkspacePreviewPopupHover(hovered) {
        wsPreviewPopupHovered = hovered;
        if (hovered) {
            wsPreviewCloseTimer.stop();
        } else if (wsPreviewOpen && !wsPreviewPillHovered) {
            wsPreviewCloseTimer.restart();
        }
    }

    function closeWorkspacePreview() {
        wsPreviewOpenTimer.stop();
        wsPreviewCloseTimer.stop();
        wsPreviewPillHovered = false;
        wsPreviewPopupHovered = false;
        wsPreviewPendingWsId = -1;
        wsPreviewOpen = false;
    }

    function handleBarBridgeWorkspace(wsId) {
        closeAllMenus();
        closeWorkspacePreview();
        if (wsId > 0)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + Number(wsId) + " })");
    }

    function openNotifCenter(scr) {
        closeWorkspacePreview();
        notifNowMs = Date.now();
        const next = [];
        for (let i = 0; i < notifEntries.length; i++) {
            const e = notifEntries[i];
            if (!e)
                continue;
            next.push({
                uid: e.uid,
                notif: e.notif,
                timestamp: e.timestamp,
                durationMs: e.durationMs || 0,
                popupActive: false,
                keepInHistory: e.keepInHistory,
                expireAt: 0
            });
        }
        notifEntries = next;
        popupHovered = false;
        popupHoverStartedMs = 0;
        notifCenterScreen = scr || resolveFocusedScreen();
        notifCenterOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeNotifCenter() {
        notifCenterOpen = false;
    }

    function toggleNotifCenter() {
        if (notifCenterOpen)
            closeNotifCenter();
        else
            openNotifCenter();
    }

    function toggleDnd() {
        dndEnabled = !dndEnabled;
        if (dndEnabled) {
            popupHovered = false;
            popupHoverStartedMs = 0;
        }
    }

    function openDashboard(scr, tab) {
        closeWorkspacePreview();
        if (tab !== undefined && tab >= 0 && tab <= 4)
            dashboardTab = tab;
        dashboardScreen = scr || resolveFocusedScreen();
        dashboardOpen = true;
        dashboardRefreshTimer.restart();
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (powerOpen)
            closePower();
    }

    function closeDashboard() {
        dashboardOpen = false;
    }

    function toggleDashboard(scr, tab) {
        if (dashboardOpen) {
            if (tab !== undefined && tab >= 0 && tab <= 4 && tab !== dashboardTab) {
                dashboardTab = tab;
                return;
            }
            closeDashboard();
        } else {
            openDashboard(scr, tab);
        }
    }

    function openPower(scr) {
        closeWorkspacePreview();
        powerScreen = scr || resolveFocusedScreen();
        powerOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
    }

    function closePower() {
        powerOpen = false;
    }

    function togglePower(scr) {
        if (powerOpen)
            closePower();
        else
            openPower(scr);
    }

    function orderedWorkspaceIds() {
        const list = [];
        const vals = Hyprland.workspaces.values;
        if (!vals)
            return [];
        for (let i = 0; i < vals.length; i++) {
            const ws = vals[i];
            if (!ws || ws.id <= 0)
                continue;
            list.push(ws);
        }
        list.sort((a, b) => {
            const ax = a.monitor ? a.monitor.x : 0;
            const bx = b.monitor ? b.monitor.x : 0;
            if (ax !== bx)
                return ax - bx;
            const ay = a.monitor ? a.monitor.y : 0;
            const by = b.monitor ? b.monitor.y : 0;
            if (ay !== by)
                return ay - by;
            return a.id - b.id;
        });
        const ids = [];
        for (let i = 0; i < list.length; i++) {
            ids.push(list[i].id);
        }
        return ids;
    }

    function screenSortKey(scr) {
        const hm = Hyprland.monitorFor(scr);
        const hasHypr = hm !== null && hm !== undefined;
        const x = hasHypr ? hm.x : (scr.x !== undefined ? scr.x : 0);
        const y = hasHypr ? hm.y : (scr.y !== undefined ? scr.y : 0);
        const id = hasHypr && hm.id !== undefined ? hm.id : 999999;
        const name = String(scr.name || "");
        return { x: x, y: y, id: id, name: name };
    }

    function compareScreenKeys(a, b) {
        if (a.x !== b.x)
            return a.x - b.x;
        if (a.y !== b.y)
            return a.y - b.y;
        if (a.id !== b.id)
            return a.id - b.id;
        return a.name.localeCompare(b.name);
    }

    function isScreenSmartGaps(scr) {
        void(root.hyprLayoutTick);
        void(Hyprland.toplevels.values);
        void(Hyprland.workspaces.values);
        void(Hyprland.monitors.values);
        const hm = scr ? Hyprland.monitorFor(scr) : Hyprland.focusedMonitor;
        if (!hm || !hm.activeWorkspace)
            return false;
        const wsId = hm.activeWorkspace.id;
        const vals = Hyprland.toplevels.values;
        if (!vals)
            return false;
        let tiledCount = 0;
        let hasMaximized = false;
        for (let i = 0; i < vals.length; i++) {
            const t = vals[i];
            if (!t)
                continue;
            const ipc = t.lastIpcObject;
            const tWsId = (ipc && ipc.workspace && ipc.workspace.id !== undefined)
                ? Number(ipc.workspace.id)
                : (t.workspace ? Number(t.workspace.id) : -1);
            if (tWsId !== wsId)
                continue;
            if (ipc) {
                if (ipc.mapped === false || ipc.hidden === true)
                    continue;
                if (ipc.floating === true)
                    continue;
                if (Number(ipc.fullscreen || 0) === 1)
                    hasMaximized = true;
            }
            tiledCount++;
        }
        return tiledCount === 1 || hasMaximized;
    }

    function isScreenNotchBar(_scr) {
        return !Theme.isHud && !Theme.isRetro;
    }

    function effectiveBarHeight(scr) {
        const baseH = systemState ? systemState.barHeight : 42;
        return isScreenNotchBar(scr) ? (baseH + 4) : baseH;
    }

    function resolvePrimaryScreen() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        let best = screens[0];
        let bestKey = screenSortKey(best);
        for (let i = 1; i < screens.length; i++) {
            const candidate = screens[i];
            const key = screenSortKey(candidate);
            if (compareScreenKeys(key, bestKey) < 0) {
                best = candidate;
                bestKey = key;
            }
        }
        return best;
    }

    function orderedScreens() {
        const screens = Quickshell.screens || [];
        const list = [];
        for (let i = 0; i < screens.length; i++) {
            if (screens[i])
                list.push(screens[i]);
        }
        list.sort((a, b) => compareScreenKeys(screenSortKey(a), screenSortKey(b)));
        return list;
    }

    function resolveSecondaryScreen() {
        const list = orderedScreens();
        if (list.length === 0)
            return null;
        if (list.length === 1)
            return list[0];
        return list[1];
    }

    function shouldShowDesktopWidgetsOn(scr) {
        // En Quickshell los widgets viven en el menú maestro superior; no se
        // renderizan tarjetas laterales sobre el escritorio.
        return false;
    }

    function resolveFocusedScreen() {
        const screens = Quickshell.screens || [];
        const focused = Hyprland.focusedMonitor;
        if (focused && focused.name) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === focused.name)
                    return screens[i];
            }
        }
        return resolvePrimaryScreen() || (screens.length > 0 ? screens[0] : null);
    }

    function triggerOsd(kind, value, muted) {
        osdKind = kind;
        osdValue = Math.max(0, Math.min(150, value));
        osdMuted = Boolean(muted);
        osdScreen = resolveFocusedScreen();
        osdVisible = true;
        osdHideTimer.restart();
    }

    function openOverview() {
        closeWorkspacePreview();
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
        searchQuery = "";
        tabNavigated = false;
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        const activeWs = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace
            ? Hyprland.focusedMonitor.activeWorkspace.id
            : -1;
        const ids = orderedWorkspaceIds();
        selectedWorkspaceId = (activeWs > 0 && ids.indexOf(activeWs) !== -1)
            ? activeWs
            : (ids.length > 0 ? ids[0] : -1);
        overviewFocusedScreen = resolveFocusedScreen();
        overviewOpen = true;
    }

    function closeOverview() {
        overviewOpen = false;
        searchQuery = "";
        tabNavigated = false;
        selectedWorkspaceId = -1;
    }

    function toggleOverview() {
        if (overviewOpen) {
            closeOverview();
        } else {
            openOverview();
        }
    }

    function openAppearance(scr) {
        closeWorkspacePreview();
        if (!launcherStateProbe.running)
            launcherStateProbe.running = true;
        appearanceScreen = scr || resolveFocusedScreen();
        appearanceOpen = true;
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeAppearance() {
        appearanceOpen = false;
    }

    function toggleAppearance(scr) {
        if (appearanceOpen)
            closeAppearance();
        else
            openAppearance(scr);
    }

    function openClipboard(scr) {
        closeWorkspacePreview();
        clipboardScreen = scr || resolveFocusedScreen();
        clipboardOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeClipboard() {
        clipboardOpen = false;
    }

    function toggleClipboard(scr) {
        if (clipboardOpen)
            closeClipboard();
        else
            openClipboard(scr);
    }

    function openNetwork(scr) {
        closeWorkspacePreview();
        networkScreen = scr || resolveFocusedScreen();
        networkOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeNetwork() {
        networkOpen = false;
    }

    function toggleNetwork(scr) {
        if (networkOpen)
            closeNetwork();
        else
            openNetwork(scr);
    }

    function openVms(scr) {
        closeWorkspacePreview();
        vmsScreen = scr || resolveFocusedScreen();
        vmsOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeVms() {
        vmsOpen = false;
    }

    function toggleVms(scr) {
        if (vmsOpen)
            closeVms();
        else
            openVms(scr);
    }

    function openT3(scr, initialView) {
        closeWorkspacePreview();
        t3InitialView = initialView === "note" ? "note" : "menu";
        t3Screen = scr || resolveFocusedScreen();
        t3Open = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (utilityOpen)
            closeUtility();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeT3() {
        t3Open = false;
    }

    function toggleT3(scr, initialView) {
        const view = initialView === "note" ? "note" : "menu";
        if (t3Open && t3InitialView === view)
            closeT3();
        else
            openT3(scr, view);
    }

    function openUtility(scr, mode) {
        closeWorkspacePreview();
        utilityMode = String(mode || "manuals");
        utilityScreen = scr || resolveFocusedScreen();
        utilityOpen = true;
        if (appearanceOpen)
            closeAppearance();
        if (clipboardOpen)
            closeClipboard();
        if (networkOpen)
            closeNetwork();
        if (vmsOpen)
            closeVms();
        if (t3Open)
            closeT3();
        if (overviewOpen)
            closeOverview();
        if (notifCenterOpen)
            closeNotifCenter();
        if (dashboardOpen)
            closeDashboard();
        if (powerOpen)
            closePower();
    }

    function closeUtility() {
        utilityOpen = false;
    }

    function toggleUtility(scr, mode) {
        const m = String(mode || "manuals");
        if (utilityOpen && utilityMode === m)
            closeUtility();
        else
            openUtility(scr, m);
    }

    function notchTabFromId(tabId) {
        if (!tabId)
            return 0;
        const key = String(tabId).toLowerCase();
        if (key === "dev" || key === "ia")
            return 1;
        if (key === "media" || key === "capturar")
            return 2;
        if (key === "dashboard")
            return 3;
        if (key === "sistema" || key === "rendimiento")
            return 4;
        return 0;
    }

    function launchAppEntry(entry) {
        if (!entry)
            return;
        closeDashboard();
        if (entry.runInTerminal && entry.command && entry.command.length > 0) {
            Quickshell.execDetached(["kitty", "--"].concat(entry.command));
        } else {
            entry.execute();
        }
    }

    function launchAction(act) {
        if (!act)
            return;
        closeDashboard();
        if (act.actionType === "clipboard") {
            openClipboard(null);
            return;
        }
        if (act.actionType === "appearance") {
            openAppearance(null);
            return;
        }
        if (act.actionType === "network") {
            openNetwork(null);
            return;
        }
        if (act.actionType === "vms") {
            openVms(null);
            return;
        }
        if (act.actionType === "t3") {
            openT3(null, "menu");
            return;
        }
        if (act.actionType === "t3-note") {
            openT3(null, "note");
            return;
        }
        if (act.actionType === "ai") {
            openDashboard(null, 1);
            return;
        }
        if (act.actionType === "manuals" || act.actionType === "keybinds" || act.actionType === "files" || act.actionType === "webapps") {
            openUtility(null, act.actionType);
            return;
        }
        if (act.actionType === "term-hold") {
            const wrapped =
                "export PATH=\"$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.local/share/fnm:/usr/local/bin:$PATH\"; " +
                act.termCmd +
                "; rc=$?; printf '\\n[Estado: %s] Presioná cualquier tecla para cerrar...' \"$rc\"; read -rn1 -s _";
            Quickshell.execDetached(["kitty", "--title", act.termTitle || "Terminal", "--", "bash", "-lc", wrapped]);
            return;
        }
        if (act.delayMs && act.delayMs > 0) {
            root.pendingCmd = act.cmd;
            delayedExecTimer.interval = act.delayMs;
            delayedExecTimer.restart();
            return;
        }
        if (act.cmd && act.cmd.length > 0) {
            Quickshell.execDetached(act.cmd);
        }
    }

    function cycleWorkspace(delta) {
        const ids = orderedWorkspaceIds();
        if (ids.length === 0)
            return;
        const step = delta < 0 ? -1 : 1;
        let idx = ids.indexOf(selectedWorkspaceId);
        if (idx === -1) {
            const activeWs = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace
                ? Hyprland.focusedMonitor.activeWorkspace.id
                : -1;
            idx = ids.indexOf(activeWs);
        }
        const nextIdx = idx === -1
            ? (step > 0 ? 0 : ids.length - 1)
            : (idx + step + ids.length) % ids.length;
        selectedWorkspaceId = ids[nextIdx];
        tabNavigated = true;
    }

    function focusWindow(toplevel) {
        if (!toplevel)
            return;
        const raw = String(toplevel.address || "");
        if (!raw)
            return;
        const addr = raw.startsWith("0x") ? raw : ("0x" + raw);
        closeWorkspacePreview();
        closeOverview();
        Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + addr + "' })");
    }

    function closeWindow(toplevel) {
        if (!toplevel)
            return;
        const raw = String(toplevel.address || "");
        if (!raw)
            return;
        const addr = raw.startsWith("0x") ? raw : ("0x" + raw);
        Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + addr + "' })");
        hyprLayoutTimer.restart();
    }

    function switchWorkspace(wsId) {
        if (!wsId || wsId <= 0)
            return;
        closeWorkspacePreview();
        closeOverview();
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + Number(wsId) + " })");
    }

    function moveWindowToWorkspace(toplevel, wsId) {
        if (!toplevel || !wsId || wsId <= 0)
            return;
        const raw = String(toplevel.address || "");
        if (!raw)
            return;
        const addr = raw.startsWith("0x") ? raw : ("0x" + raw);
        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + Number(wsId) + ", window = 'address:" + addr + "' })");
        hyprLayoutTimer.restart();
    }

    function handleOverviewWindowAction(action, toplevel) {
        if (!toplevel)
            return;
        const raw = String(toplevel.address || "");
        if (!raw)
            return;
        const addr = raw.startsWith("0x") ? raw : ("0x" + raw);
        const sel = "'address:" + addr + "'";
        if (action === "close") {
            Hyprland.dispatch("hl.dsp.window.close({ window = " + sel + " })");
            hyprLayoutTimer.restart();
        } else if (action === "float") {
            Hyprland.dispatch("hl.dsp.window.float({ action = 'toggle', window = " + sel + " })");
            hyprLayoutTimer.restart();
        } else if (action === "maximize") {
            Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = 'maximized', action = 'toggle', window = " + sel + " })");
            hyprLayoutTimer.restart();
        } else if (action === "bring") {
            const curWs = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace)
                ? Hyprland.focusedMonitor.activeWorkspace.id
                : -1;
            if (curWs > 0) {
                Hyprland.dispatch("hl.dsp.window.move({ workspace = " + Number(curWs) + ", window = " + sel + " })");
                hyprLayoutTimer.restart();
            }
        } else if (action === "nextMonitor") {
            const mons = Hyprland.monitors ? Hyprland.monitors.values : [];
            if (!mons || mons.length < 2)
                return;
            const curMonName = (toplevel.workspace && toplevel.workspace.monitor)
                ? toplevel.workspace.monitor.name
                : "";
            let idx = -1;
            for (let i = 0; i < mons.length; i++) {
                if (mons[i] && mons[i].name === curMonName) {
                    idx = i;
                    break;
                }
            }
            const nextMon = mons[(idx + 1 + mons.length) % mons.length];
            const destWs = (nextMon && nextMon.activeWorkspace) ? nextMon.activeWorkspace.id : -1;
            if (destWs > 0) {
                Hyprland.dispatch("hl.dsp.window.move({ workspace = " + Number(destWs) + ", window = " + sel + " })");
                hyprLayoutTimer.restart();
            }
        }
    }

    IpcHandler {
        target: "theme"

        function setMode(mode: string): void {
            root._modeSetByIpc = true;
            Theme.setMode(mode);
            root.activeThemeName = Theme.modeName;
            if (!launcherStateProbe.running)
                launcherStateProbe.running = true;
        }

        function toggle(): void {
            root._modeSetByIpc = true;
            Theme.toggleMode();
            root.activeThemeName = Theme.modeName;
        }

        function current(): string {
            return Theme.modeName;
        }

        function setBarStyle(mode: string): void {
            systemState.setBarStyle(mode);
        }

        function barStyle(): string {
            return systemState.barStyle;
        }

        function setFontScale(scale: real): void {
            systemState.setFontScale(scale);
        }

        function fontScale(): real {
            return Theme.fontScale;
        }
    }

    IpcHandler {
        target: "overview"

        function toggle(): void {
            root.toggleOverview();
        }

        function open(): void {
            root.openOverview();
        }

        function close(): void {
            root.closeOverview();
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "launcher_toggle"
        description: "Alternar menú maestro (Apps)"
        onPressed: root.toggleDashboard(null, 0)
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "launcher_dev"
        description: "Alternar menú maestro (Dev & IA)"
        onPressed: root.toggleDashboard(null, 1)
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "dashboard_toggle"
        description: "Alternar menú maestro (Dashboard)"
        onPressed: root.toggleDashboard(null, 3)
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.toggleDashboard(null, 0);
        }

        function open(): void {
            root.openDashboard(null, 0);
        }

        function openTab(tabId: string): void {
            if (tabId === "estilo") {
                root.toggleAppearance(null);
                return;
            }
            root.toggleDashboard(null, root.notchTabFromId(tabId));
        }

        function close(): void {
            root.closeDashboard();
        }
    }

    IpcHandler {
        target: "osd"

        function showVolume(percent: int, muted: bool): void {
            root.triggerOsd("volume", percent, muted);
        }

        function showMic(muted: bool): void {
            root.triggerOsd("mic", muted ? 0 : 100, muted);
        }

        function showBrightness(percent: int): void {
            root.triggerOsd("brightness", percent, false);
        }

        function showLock(lockName: string, active: bool): void {
            const kind = (lockName === "caps") ? "caps" : "num";
            root.triggerOsd(kind, active ? 100 : 0, !active);
        }

        function hide(): void {
            osdHideTimer.stop();
            root.osdVisible = false;
        }
    }

    IpcHandler {
        target: "notifications"

        function toggle(): void {
            root.toggleNotifCenter();
        }

        function open(): void {
            root.openNotifCenter();
        }

        function close(): void {
            root.closeNotifCenter();
        }

        function toggleDnd(): void {
            root.toggleDnd();
        }

        function clearAll(): void {
            root.clearAllNotifs();
        }

        function status(): string {
            return root.notifStatusJson();
        }
    }

    IpcHandler {
        target: "dashboard"

        function toggle(): void {
            root.toggleDashboard(null, 3);
        }

        function open(): void {
            root.openDashboard(null, 3);
        }

        function openTab(tabIndex: int): void {
            root.toggleDashboard(null, tabIndex);
        }

        // Abre o cambia de pestaña sin cerrar si ya está abierta en esa pestaña.
        function showTab(tabIndex: string): void {
            const idx = parseInt(tabIndex, 10);
            root.openDashboard(null, isNaN(idx) ? 3 : idx);
        }

        function close(): void {
            root.closeDashboard();
        }
    }

    IpcHandler {
        target: "quicksettings"

        function toggle(): void {
            root.toggleDashboard(null, 3);
        }

        function open(): void {
            root.openDashboard(null, 3);
        }

        function close(): void {
            root.closeDashboard();
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void {
            root.toggleDashboard(null, 3);
        }

        function open(): void {
            root.openDashboard(null, 3);
        }

        function close(): void {
            root.closeDashboard();
        }
    }

    IpcHandler {
        target: "appearance"

        function toggle(): void {
            root.toggleAppearance(null);
        }

        function open(): void {
            root.openAppearance(null);
        }

        function close(): void {
            root.closeAppearance();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.toggleClipboard(null);
        }

        function open(): void {
            root.openClipboard(null);
        }

        function close(): void {
            root.closeClipboard();
        }
    }

    IpcHandler {
        target: "network"

        function toggle(): void {
            root.toggleNetwork(null);
        }

        function open(): void {
            root.openNetwork(null);
        }

        function close(): void {
            root.closeNetwork();
        }
    }

    IpcHandler {
        target: "vms"

        function toggle(): void {
            root.toggleVms(null);
        }

        function open(): void {
            root.openVms(null);
        }

        function close(): void {
            root.closeVms();
        }
    }

    IpcHandler {
        target: "t3"

        function toggle(): void {
            root.toggleT3(null, "menu");
        }

        function open(): void {
            root.openT3(null, "menu");
        }

        function note(): void {
            root.toggleT3(null, "note");
        }

        function close(): void {
            root.closeT3();
        }
    }

    IpcHandler {
        target: "utils"

        function manuals(): void {
            root.toggleUtility(null, "manuals");
        }

        function keybinds(): void {
            root.toggleUtility(null, "keybinds");
        }

        function files(): void {
            root.toggleUtility(null, "files");
        }

        function webapps(): void {
            root.toggleUtility(null, "webapps");
        }

        function close(): void {
            root.closeUtility();
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            root.togglePower(null);
        }

        function open(): void {
            root.openPower(null);
        }

        function close(): void {
            root.closePower();
        }
    }

    IpcHandler {
        target: "ai"

        function toggle(): void {
            root.toggleDashboard(null, 1);
        }

        function open(): void {
            root.openDashboard(null, 1);
        }

        function close(): void {
            root.closeDashboard();
        }
    }

    IpcHandler {
        target: "system"

        function refresh(): void {
            systemState.refreshAll();
        }

        function toggleIdleInhibit(): void {
            root.idleInhibited = !root.idleInhibited;
        }
    }

    IpcHandler {
        target: "widgets"

        function toggle(): void {
            systemState.toggleDesktopWidgets();
        }

        function show(): void {
            systemState.setShowDesktopWidgets(true);
        }

        function hide(): void {
            systemState.setShowDesktopWidgets(false);
        }

        function status(): string {
            return JSON.stringify({
                visible: systemState.showDesktopWidgets,
                position: systemState.desktopWidgetsPosition,
                monitor: systemState.desktopWidgetsMonitor
            });
        }
    }

    IpcHandler {
        target: "alerts"

        function test(): void {
            alertEngine.triggerTestAlert();
        }

        function status(): string {
            return JSON.stringify({
                enabled: alertEngine.enabled,
                telemetryReady: systemState.telemetryReady
            });
        }
    }

    // Fondo compartido de oscurecimiento bajo los popouts modales (sin parpadeo al cambiar entre ellos)
    Variants {
        model: Quickshell.screens

        ModalBackdrop {
            required property var modelData
            screen: modelData
            active: root.anyModalOpen && (!root.activeModalScreen || root.activeModalScreen === modelData)
            barHeight: root.effectiveBarHeight(modelData)
            notchMode: root.isScreenNotchBar(modelData)
        }
    }

    // Barra superior residente en todos los monitores (siempre arriba)
    Variants {
        model: Quickshell.screens

        BarWindow {
            required property var modelData
            screen: modelData
            sysState: systemState
            currentDate: sysClock.date
            notifCount: root.notifEntries.length
            dndEnabled: root.dndEnabled
            notifCenterOpen: root.notifCenterOpen
            launcherOpen: root.dashboardOpen && root.dashboardTab === 0
            overviewOpen: root.overviewOpen
            dashboardOpen: root.dashboardOpen
            dashboardTab: root.dashboardTab
            appearanceOpen: root.appearanceOpen
            clipboardOpen: root.clipboardOpen
            networkOpen: root.networkOpen
            vmsOpen: root.vmsOpen
            t3Open: root.t3Open
            powerOpen: root.powerOpen
            notchMode: root.isScreenNotchBar(modelData)
            popupsVisible: root.popupsMounted
            dashboardScreen: root.dashboardScreen
            notifCenterScreen: root.notifCenterScreen
            appearanceScreen: root.appearanceScreen
            clipboardScreen: root.clipboardScreen
            networkScreen: root.networkScreen
            vmsScreen: root.vmsScreen
            t3Screen: root.t3Screen
            powerScreen: root.powerScreen
            popupsScreen: root.popupsScreen
            idleInhibited: root.idleInhibited
            sinkMuted: root.sinkMuted
            mediaPlaying: root.mediaPlaying
            mediaMuted: root.activeMediaMuted
            batteryLow: root.batteryLow
            batteryPct: root.batteryPct

            onLauncherRequested: scr => root.toggleDashboard(scr, 0)
            onOverviewRequested: root.toggleOverview()
            onNotifCenterRequested: root.toggleNotifCenter()
            onDndToggled: root.toggleDnd()
            onMediaMuteRequested: root.toggleActiveMediaMute()
            onDashboardRequested: (scr, tab) => root.toggleDashboard(scr, tab)
            onAppearanceRequested: scr => root.toggleAppearance(scr)
            onNetworkRequested: scr => root.toggleNetwork(scr)
            onT3Requested: scr => root.toggleT3(scr, "menu")
            onPowerRequested: scr => root.togglePower(scr)
            onIdleInhibitToggled: root.idleInhibited = !root.idleInhibited
            onWorkspacePreviewEntered: (scr, wsId, anchorX) => root.handleWorkspacePreviewEntered(scr, wsId, anchorX)
            onWorkspacePreviewExited: (scr, wsId) => root.handleWorkspacePreviewExited(scr, wsId)
            onWorkspacePreviewCleared: scr => root.closeWorkspacePreview()
            Component.onCompleted: root.registerBarWindow(this)
            Component.onDestruction: root.unregisterBarWindow(this)
        }
    }

    // Ventanas modales y overlays bajo demanda: se instancian al abrir y se desmontan tras la animación de cierre.
    LazyLoader {
        active: root.overviewMounted

        Variants {
            model: Quickshell.screens

            OverviewWindow {
                required property var modelData
                screen: modelData
                overviewOpen: root.overviewOpen
                searchQuery: root.searchQuery
                selectedWorkspaceId: root.selectedWorkspaceId
                tabNavigated: root.tabNavigated
                barHeight: root.effectiveBarHeight(modelData)
                notchMode: root.isScreenNotchBar(modelData)
                isFocusedOverviewScreen: (modelData === root.overviewFocusedScreen)
                onSearchUpdated: text => {
                    root.searchQuery = text;
                    root.tabNavigated = false;
                }
                onCloseRequested: root.closeOverview()
                onCycleWorkspaceRequested: delta => root.cycleWorkspace(delta)
                onWindowSelected: toplevel => root.focusWindow(toplevel)
                onWorkspaceSelected: wsId => root.switchWorkspace(wsId)
                onWindowActionRequested: (action, toplevel) => root.handleOverviewWindowAction(action, toplevel)
                onMoveWindowToWorkspaceRequested: (toplevel, wsId) => root.moveWindowToWorkspace(toplevel, wsId)
            }
        }
    }

    LazyLoader {
        active: root.appearanceMounted

        AppearancePopup {
            screen: root.appearanceScreen || root.resolveFocusedScreen()
            panelOpen: root.appearanceOpen
            barHeight: root.effectiveBarHeight(root.appearanceScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.appearanceScreen || root.resolveFocusedScreen())
            activeThemeName: root.activeThemeName
            barHitTester: root.hitTestBar
            desktopWidgetsVisible: systemState.showDesktopWidgets
            onDesktopWidgetsToggled: systemState.toggleDesktopWidgets()
            onCloseRequested: root.closeAppearance()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.clipboardMounted

        ClipboardPopup {
            screen: root.clipboardScreen || root.resolveFocusedScreen()
            panelOpen: root.clipboardOpen
            barHeight: root.effectiveBarHeight(root.clipboardScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.clipboardScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeClipboard()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.networkMounted

        NetworkPopup {
            screen: root.networkScreen || root.resolveFocusedScreen()
            panelOpen: root.networkOpen
            sysState: systemState
            barHeight: root.effectiveBarHeight(root.networkScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.networkScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeNetwork()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.vmsMounted

        VmPopup {
            screen: root.vmsScreen || root.resolveFocusedScreen()
            panelOpen: root.vmsOpen
            sysState: systemState
            barHeight: root.effectiveBarHeight(root.vmsScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.vmsScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeVms()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.t3Mounted

        T3Popup {
            screen: root.t3Screen || root.resolveFocusedScreen()
            panelOpen: root.t3Open
            initialView: root.t3InitialView
            barHeight: root.effectiveBarHeight(root.t3Screen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.t3Screen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeT3()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.utilityMounted

        UtilityPopup {
            screen: root.utilityScreen || root.resolveFocusedScreen()
            panelOpen: root.utilityOpen
            mode: root.utilityMode
            barHeight: root.effectiveBarHeight(root.utilityScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.utilityScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeUtility()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.osdMounted

        Variants {
            model: Quickshell.screens

            OsdWindow {
                required property var modelData
                screen: modelData
                barHeight: root.effectiveBarHeight(modelData)
                osdVisible: root.osdVisible
                osdKind: root.osdKind
                osdValue: root.osdValue
                osdMuted: root.osdMuted
            }
        }
    }

    LazyLoader {
        active: root.popupsMounted

        NotificationPopups {
            screen: root.popupsScreen || root.resolveFocusedScreen()
            popups: root.activePopups
            nowMs: root.notifNowMs
            barHeight: root.effectiveBarHeight(root.popupsScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.popupsScreen || root.resolveFocusedScreen())
            onDismissRequested: uid => root.dismissNotif(uid)
            onPopupCloseRequested: uid => root.hidePopup(uid)
            onCloseAllPopupsRequested: root.closeAllPopups()
            onActionInvoked: (uid, action) => root.invokeNotifAction(uid, action)
            onHoverChanged: h => { root.popupHovered = h; }
        }
    }

    LazyLoader {
        active: root.notifCenterMounted

        NotificationCenter {
            screen: root.notifCenterScreen || root.resolveFocusedScreen()
            panelOpen: root.notifCenterOpen
            notifications: root.notifEntries
            dndEnabled: root.dndEnabled
            nowMs: root.notifNowMs
            barHeight: root.effectiveBarHeight(root.notifCenterScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.notifCenterScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closeNotifCenter()
            onToggleDndRequested: root.toggleDnd()
            onClearAllRequested: root.clearAllNotifs()
            onDismissRequested: uid => root.dismissNotif(uid)
            onActionInvoked: (uid, action) => root.invokeNotifAction(uid, action)
            onReplySent: (uid, msg) => root.sendNotifReply(uid, msg)
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    // Menú Maestro siempre montado: evita reconstruir ~4.6k líneas de QML y
    // remapear la capa Wayland en cada apertura (principal causa del retardo).
    DashboardPopup {
        screen: root.dashboardScreen || root.resolveFocusedScreen()
        panelOpen: root.dashboardOpen
        activeTab: root.dashboardTab
        sysState: systemState
        currentDate: sysClock.date
        dndEnabled: root.dndEnabled
        idleInhibited: root.idleInhibited
        notifCount: root.notifEntries.length
        activeTheme: root.activeThemeName
        barHeight: root.effectiveBarHeight(root.dashboardScreen || root.resolveFocusedScreen())
        notchMode: root.isScreenNotchBar(root.dashboardScreen || root.resolveFocusedScreen())
        barHitTester: root.hitTestBar
        onCloseRequested: root.closeDashboard()
        onTabSelected: tabIdx => { root.dashboardTab = tabIdx; }
        onToggleDndRequested: root.toggleDnd()
        onToggleIdleInhibitRequested: root.idleInhibited = !root.idleInhibited
        onNotifCenterRequested: root.toggleNotifCenter()
        onNetworkRequested: root.openNetwork(root.dashboardScreen)
        onVmsRequested: root.openVms(root.dashboardScreen)
        onPowerRequested: root.openPower(root.dashboardScreen)
        onAppActivated: entry => root.launchAppEntry(entry)
        onActionActivated: act => root.launchAction(act)
        onOverviewRequested: root.openOverview()
        onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
        onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
        onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
    }

    LazyLoader {
        active: root.powerMounted

        PowerPopup {
            screen: root.powerScreen || root.resolveFocusedScreen()
            panelOpen: root.powerOpen
            sysState: systemState
            barHeight: root.effectiveBarHeight(root.powerScreen || root.resolveFocusedScreen())
            notchMode: root.isScreenNotchBar(root.powerScreen || root.resolveFocusedScreen())
            barHitTester: root.hitTestBar
            onCloseRequested: root.closePower()
            onBarMenuHovered: (scr, target) => root.handleMenuHover(scr, target)
            onBarMenuClicked: (scr, target, btn) => root.handleBarBridgeClick(scr, target, btn)
            onBarWorkspaceClicked: wsId => root.handleBarBridgeWorkspace(wsId)
        }
    }

    LazyLoader {
        active: root.wsPreviewMounted

        WorkspacePreviewPopup {
            screen: root.wsPreviewScreen || root.resolveFocusedScreen()
            panelOpen: root.wsPreviewOpen
            workspaceId: root.wsPreviewWorkspaceId
            anchorX: root.wsPreviewAnchorX
            barHeight: root.effectiveBarHeight(root.wsPreviewScreen || root.resolveFocusedScreen())
            layoutTick: root.hyprLayoutTick
            onHoverChanged: hovered => root.handleWorkspacePreviewPopupHover(hovered)
            onWorkspaceSelected: wsId => root.switchWorkspace(wsId)
            onWindowSelected: toplevel => root.focusWindow(toplevel)
            onWindowCloseRequested: toplevel => root.closeWindow(toplevel)
            onEmptyOrActiveDetected: root.closeWorkspacePreview()
        }
    }

}
