import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: barWin

    required property var sysState
    required property date currentDate
    required property int notifCount
    required property bool dndEnabled
    required property bool notifCenterOpen
    required property bool launcherOpen
    required property bool overviewOpen
    required property bool dashboardOpen
    required property int dashboardTab
    required property bool appearanceOpen
    required property bool clipboardOpen
    property bool networkOpen: false
    property bool vmsOpen: false
    property bool t3Open: false
    required property bool powerOpen
    required property bool notchMode
    required property bool popupsVisible
    required property var dashboardScreen
    required property var notifCenterScreen
    required property var appearanceScreen
    required property var clipboardScreen
    property var networkScreen: null
    property var vmsScreen: null
    property var t3Screen: null
    required property var powerScreen
    required property var popupsScreen
    required property bool idleInhibited
    required property bool sinkMuted
    required property bool mediaPlaying
    required property bool mediaMuted
    required property bool batteryLow
    required property int batteryPct

    signal launcherRequested(var scr)
    signal overviewRequested()
    signal notifCenterRequested()
    signal dndToggled()
    signal mediaMuteRequested()
    signal dashboardRequested(var scr, int tab)
    signal appearanceRequested(var scr)
    signal networkRequested(var scr)
    signal t3Requested(var scr)
    signal powerRequested(var scr)
    signal idleInhibitToggled()
    signal workspacePreviewEntered(var scr, int wsId, real anchorX)
    signal workspacePreviewExited(var scr, int wsId)
    signal workspacePreviewCleared(var scr)

    readonly property int baseBarH: sysState ? sysState.barHeight : 42
    readonly property int retroFloatMargin: 6
    readonly property int retroIslandH: pillH + 6
    readonly property int notchTopFrameH: 7
    readonly property int notchExtraH: 4
    readonly property int notchH: baseBarH + notchExtraH
    readonly property int barH: notchMode ? notchH : baseBarH
    readonly property int pillH: Math.max(26, baseBarH - 10)
    readonly property int pillInnerPad: 4
    readonly property int islandRadius: barWin.notchMode
        ? Theme.radiusFull
        : (Theme.isRetro ? 0 : (Theme.isHud ? 2 : 10))
    readonly property int btnRadius: barWin.notchMode
        ? Theme.radiusFull
        : (Theme.isRetro ? 0 : (Theme.isHud ? 2 : 6))
    readonly property int notchConcaveSize: Math.min(Theme.concaveRadius, Math.floor((notchH - notchTopFrameH) * 0.36))
    readonly property int notchCornerR: Math.min(Theme.radiusLarge, Math.floor((notchH - notchTopFrameH) * 0.44))
    readonly property real notchHalfB: Theme.popoutBorderWidth / 2.0
    readonly property int notchInnerPad: 14
    readonly property int notchGroupGap: 8
    readonly property color notchBorderColor: (anyDockedOpen || (!notchMode && hasPopupsHere))
        ? Theme.popoutBorder
        : Qt.alpha(Theme.outline, Theme.isDark ? 0.32 : 0.38)
    readonly property bool hudFullBar: Theme.isHud && !notchMode
    readonly property bool retroFullBar: Theme.isRetro && !notchMode
    property bool animReady: false

    // Estado del indicador t3 (solo se consulta cuando la barra completa HUD está activa)
    property bool t3Available: false
    property bool t3Active: false
    property bool t3Overdue: false
    property string t3Code: ""
    property string t3Elapsed: ""
    property int t3Pending: 0

    Timer {
        interval: 60
        repeat: false
        running: true
        onTriggered: barWin.animReady = true
    }

    Process {
        id: t3StatusProbe
        command: [
            "sh", "-c",
            "command -v t3 >/dev/null 2>&1 || { printf '{\"available\":false}\\n'; exit 0; }; " +
            "t3 status --json --warn-after 50m 2>/dev/null || printf '{\"available\":false}\\n'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (!raw) {
                    barWin.t3Available = false;
                    barWin.t3Active = false;
                    barWin.t3Overdue = false;
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (data.available === false) {
                        barWin.t3Available = false;
                        barWin.t3Active = false;
                        barWin.t3Overdue = false;
                        return;
                    }
                    barWin.t3Available = true;
                    barWin.t3Active = Boolean(data.active);
                    barWin.t3Overdue = Boolean(data.overdue);
                    barWin.t3Code = String(data.task_code || "");
                    const ef = String(data.elapsed_formatted || "");
                    barWin.t3Elapsed = ef.length >= 5 ? ef.slice(0, 5) : ef;
                    barWin.t3Pending = Number(data.pending_count || 0);
                } catch (e) {
                    barWin.t3Available = false;
                    barWin.t3Active = false;
                    barWin.t3Overdue = false;
                }
            }
        }
    }

    Timer {
        id: t3PollTimer
        interval: 3000
        repeat: true
        triggeredOnStart: true
        running: barWin.hudFullBar
        onTriggered: {
            if (!t3StatusProbe.running)
                t3StatusProbe.running = true;
        }
    }

    readonly property bool isDashboardHere: dashboardOpen && (!dashboardScreen || dashboardScreen === screen)
    readonly property bool isNotchAppsHere: isDashboardHere && dashboardTab === 0
    readonly property bool isNotchAiHere: isDashboardHere && dashboardTab === 1
    readonly property bool isNotchMediaHere: isDashboardHere && dashboardTab === 2
    readonly property bool isNotchDashHere: isDashboardHere && dashboardTab === 3
    readonly property bool isNotchSysHere: isDashboardHere && dashboardTab === 4
    readonly property bool showTelemetry: !sysState || sysState.showTelemetry
    readonly property bool aiActive: Boolean(sysState && sysState.aiActive)
    readonly property int cpuTempC: sysState ? sysState.cpuTempC : -1
    readonly property bool cpuThrottling: Boolean(sysState && sysState.cpuThrottling)
    readonly property bool hasGpu: Boolean(sysState && sysState.gpuAvailable)
    readonly property int gpuVramPct: sysState ? sysState.gpuVramPct : 0
    readonly property int gpuTempC: sysState ? sysState.gpuTempC : -1
    readonly property bool hasDownService: Boolean(sysState && sysState.hasDownCriticalService)
    readonly property int memPercent: (sysState && sysState.memTotalGiB > 0) ? Math.round((sysState.memUsedGiB / sysState.memTotalGiB) * 100) : 0
    readonly property bool weatherReady: Boolean(sysState && sysState.weatherReady)
    readonly property bool weatherStale: Boolean(sysState && sysState.weatherStale)
    readonly property int weatherTempC: sysState ? sysState.weatherTempC : 0
    readonly property string weatherGlyph: sysState ? sysState.weatherGlyph : "󰖐"
    readonly property bool isNotifCenterHere: notifCenterOpen && (!notifCenterScreen || notifCenterScreen === screen)
    readonly property bool isAppearanceHere: appearanceOpen && (!appearanceScreen || appearanceScreen === screen)
    readonly property bool isClipboardHere: clipboardOpen && (!clipboardScreen || clipboardScreen === screen)
    readonly property bool isNetworkHere: networkOpen && (!networkScreen || networkScreen === screen)
    readonly property bool isVmsHere: vmsOpen && (!vmsScreen || vmsScreen === screen)
    readonly property bool isT3Here: t3Open && (!t3Screen || t3Screen === screen)
    readonly property bool isPowerHere: powerOpen && (!powerScreen || powerScreen === screen)
    readonly property bool hasPopupsHere: popupsVisible && (!popupsScreen || popupsScreen === screen)
    readonly property bool anyDockedOpen: isDashboardHere || isNotifCenterHere || isAppearanceHere || isClipboardHere || isNetworkHere || isVmsHere || isT3Here || isPowerHere
    readonly property var hyprMonitor: Hyprland.monitorFor(screen)

    function itemContainsBarPoint(item, px, py) {
        if (!item || !item.visible || !barFrame)
            return false;
        const pt = item.mapToItem(barFrame, 0, 0);
        return px >= pt.x && px <= pt.x + item.width
            && py >= 0 && py <= barFrame.height;
    }

    function hitTestTopBar(px, py) {
        if (py < 0 || py > barFrame.height)
            return { kind: "none", target: "", wsId: -1 };
        if (itemContainsBarPoint(appsBtn, px, py))
            return { kind: "menu", target: "apps", wsId: -1 };
        if (itemContainsBarPoint(t3Btn, px, py))
            return { kind: "menu", target: "t3", wsId: -1 };
        if (itemContainsBarPoint(hudNetBtn, px, py))
            return { kind: "menu", target: "network", wsId: -1 };
        if (itemContainsBarPoint(aiBtn, px, py))
            return { kind: "menu", target: "ai", wsId: -1 };
        if (itemContainsBarPoint(mediaBtn, px, py))
            return { kind: "menu", target: "media", wsId: -1 };
        if (itemContainsBarPoint(centerClock, px, py))
            return { kind: "menu", target: "dashboard", wsId: -1 };
        if (itemContainsBarPoint(sysBtn, px, py))
            return { kind: "menu", target: "system", wsId: -1 };
        if (itemContainsBarPoint(themeBtn, px, py))
            return { kind: "menu", target: "appearance", wsId: -1 };
        if (itemContainsBarPoint(notifBtn, px, py))
            return { kind: "menu", target: "notifications", wsId: -1 };
        if (itemContainsBarPoint(pwrBtn, px, py))
            return { kind: "menu", target: "power", wsId: -1 };
        for (let i = 0; i < wsRepeater.count; i++) {
            const wsItem = wsRepeater.itemAt(i);
            if (!wsItem || !wsItem.modelData)
                continue;
            if (itemContainsBarPoint(wsItem, px, py))
                return { kind: "workspace", target: "", wsId: Number(wsItem.modelData.id) };
        }
        return { kind: "empty", target: "", wsId: -1 };
    }

    // Workspaces asignados a este monitor, ordenados por ID
    readonly property var monitorWorkspaces: {
        void(Hyprland.workspaces.values);
        const list = [];
        const vals = Hyprland.workspaces.values;
        if (!vals || !hyprMonitor)
            return list;
        for (let i = 0; i < vals.length; i++) {
            const ws = vals[i];
            if (!ws || ws.id <= 0)
                continue;
            if (ws.monitor && ws.monitor.name === hyprMonitor.name)
                list.push(ws);
        }
        list.sort((a, b) => a.id - b.id);
        return list;
    }

    function runScript(relPath, args) {
        const home = Quickshell.env("HOME") || "";
        Quickshell.execDetached([home + "/.config/hypr/scripts/" + relPath].concat(args || []));
    }

    function workspaceHasWindows(wsId) {
        void(Hyprland.toplevels.values);
        const vals = Hyprland.toplevels.values;
        if (!vals)
            return false;
        for (let i = 0; i < vals.length; i++) {
            const t = vals[i];
            if (!t)
                continue;
            const ipc = t.lastIpcObject;
            if (ipc && (ipc.mapped === false || ipc.hidden === true))
                continue;
            const tWsId = (ipc && ipc.workspace && ipc.workspace.id !== undefined)
                ? Number(ipc.workspace.id)
                : (t.workspace ? Number(t.workspace.id) : -1);
            if (tWsId === wsId)
                return true;
        }
        return false;
    }

    // Reloj en español
    readonly property var esDays: ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
    readonly property var esMonths: ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    readonly property string formattedDate: {
        const d = currentDate;
        const wd = esDays[d.getDay()] || "";
        const day = String(d.getDate()).padStart(2, "0");
        const mon = esMonths[d.getMonth()] || "";
        const base = barWin.notchMode ? (day + " " + mon) : (wd + " " + day + " " + mon);
        return Theme.isHud ? base.toUpperCase() : base;
    }
    readonly property string formattedTime: {
        const d = currentDate;
        const hh = String(d.getHours()).padStart(2, "0");
        const mm = String(d.getMinutes()).padStart(2, "0");
        return hh + ":" + mm;
    }

    // Inhibidor real de reposo Wayland
    IdleInhibitor {
        window: barWin
        enabled: barWin.idleInhibited
    }

    anchors {
        top: !Theme.isRetro
        bottom: Theme.isRetro
        left: true
        right: true
    }

    implicitHeight: Theme.isRetro ? (retroIslandH + retroFloatMargin + 4) : barH
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: Theme.isRetro ? (retroIslandH + retroFloatMargin + 4) : (notchMode ? notchH : baseBarH)
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: notchMode ? notchMask : (Theme.isRetro ? retroMask : null)

    color: "transparent"

    Region {
        id: notchMask
        item: notchMaskBox
    }

    Region {
        id: retroMask
        regions: [
            Region { item: leftIsland },
            Region { item: centerIsland },
            Region { item: rightIsland }
        ]
    }

    // Superficie superior continua estilo Material 3 / Caelestia (o notch central unificado)
    Item {
        id: barFrame
        anchors.fill: parent

        readonly property int leftW: leftIsland.visible ? leftIsland.width : 0
        readonly property int notchContentW: (leftW > 0 ? (leftW + barWin.notchGroupGap) : 0)
            + centerIsland.width + barWin.notchGroupGap + rightIsland.width
        readonly property int notchTargetW: Math.max(
            320,
            Math.min(
                Math.max(320, barFrame.width - barWin.notchConcaveSize * 2 - 24),
                notchContentW + barWin.notchInnerPad * 2
            )
        )
        readonly property real notchTargetX: Math.round((barFrame.width - notchTargetW) / 2)

        function syncSlotLayout() {
            leftCluster.forceLayout();
            centerCluster.forceLayout();
            rightCluster.forceLayout();
        }

        Connections {
            target: barWin
            function onNotchModeChanged() {
                // Evita el bug de ParentChange en Qt 6.11 al salir de barMode:
                // el parent se actualiza de forma declarativa en cada botón y
                // aquí solo forzamos el recálculo inmediato de los tres Row.
                Qt.callLater(barFrame.syncSlotLayout);
            }
            function onHudFullBarChanged() {
                Qt.callLater(barFrame.syncSlotLayout);
            }
        }

        Component.onCompleted: Qt.callLater(barFrame.syncSlotLayout)

        Item {
            id: notchMaskBox
            x: notchBody.x - barWin.notchConcaveSize
            y: 0
            width: notchBody.width + barWin.notchConcaveSize * 2
            height: barWin.barH
        }

        // Marco superior de 8 px que recorre todo el ancho del monitor en modo notch
        Rectangle {
            id: notchTopFrame
            visible: barWin.notchMode
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: barWin.notchTopFrameH
            color: Theme.surface
            z: 1

            Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        }

        Item {
            id: notchBody
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            height: barWin.barH
            width: barWin.notchMode ? barFrame.notchTargetW : barFrame.width

            Behavior on width {
                enabled: barWin.animReady
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveDecel
                }
            }

            Item {
                anchors.fill: parent
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: barWin.notchMode ? (parent.height + barWin.notchCornerR) : parent.height
                    radius: barWin.notchMode ? barWin.notchCornerR : 0
                    color: barWin.retroFullBar ? "transparent" : (barWin.hudFullBar ? Theme.surfaceGlass : Theme.surface)
                    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                }

                // Micro-retícula y ticks de regla FUI ECHO (solo en barra completa HUD)
                HudGrid {
                    anchors.fill: parent
                    active: barWin.hudFullBar
                    cellSize: 16
                    showScanTicks: true
                    tickSpacing: 28
                    tickHeight: 3
                }

                // Escuadras exteriores finas en los extremos de la barra HUD
                HudBrackets {
                    anchors.fill: parent
                    active: barWin.hudFullBar
                    bracketColor: Theme.primary
                    bracketOpacity: 0.44
                    bracketSize: 7
                    showTopCorners: false
                    showBottomCorners: true
                    inset: 1
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                visible: barWin.notchMode

                ShapePath {
                    strokeWidth: Theme.popoutBorderWidth
                    strokeColor: barWin.notchBorderColor
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    startX: barWin.notchHalfB
                    startY: barWin.notchTopFrameH + barWin.notchConcaveSize

                    PathLine {
                        x: barWin.notchHalfB
                        y: notchBody.height - barWin.notchCornerR
                    }
                    PathArc {
                        x: barWin.notchCornerR
                        y: notchBody.height - barWin.notchHalfB
                        radiusX: barWin.notchCornerR - barWin.notchHalfB
                        radiusY: barWin.notchCornerR - barWin.notchHalfB
                        direction: PathArc.Counterclockwise
                    }
                    PathLine {
                        x: notchBody.width - barWin.notchCornerR
                        y: notchBody.height - barWin.notchHalfB
                    }
                    PathArc {
                        x: notchBody.width - barWin.notchHalfB
                        y: notchBody.height - barWin.notchCornerR
                        radiusX: barWin.notchCornerR - barWin.notchHalfB
                        radiusY: barWin.notchCornerR - barWin.notchHalfB
                        direction: PathArc.Counterclockwise
                    }
                    PathLine {
                        x: notchBody.width - barWin.notchHalfB
                        y: barWin.notchTopFrameH + barWin.notchConcaveSize
                    }
                }
            }
        }

        ConcaveCorner {
            id: leftNotchCorner
            position: "top-right"
            size: barWin.notchConcaveSize
            color: Theme.surface
            borderWidth: Theme.popoutBorderWidth
            borderColor: barWin.notchBorderColor
            y: barWin.notchTopFrameH
            anchors.right: notchBody.left
            z: 2
            visible: barWin.notchMode
        }

        ConcaveCorner {
            id: rightNotchCorner
            position: "top-left"
            size: barWin.notchConcaveSize
            color: Theme.surface
            borderWidth: Theme.popoutBorderWidth
            borderColor: barWin.notchBorderColor
            y: barWin.notchTopFrameH
            anchors.left: notchBody.right
            z: 2
            visible: barWin.notchMode
        }

        // Borde inferior sutil del marco superior a ambos lados del notch (empalma con las curvas cóncavas)
        Rectangle {
            visible: barWin.notchMode
            anchors.left: parent.left
            anchors.right: leftNotchCorner.left
            y: barWin.notchTopFrameH - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: barWin.notchBorderColor
            z: 2
        }

        Rectangle {
            visible: barWin.notchMode
            anchors.left: rightNotchCorner.right
            anchors.right: parent.right
            y: barWin.notchTopFrameH - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: barWin.notchBorderColor
            z: 2
        }

        // Línea inferior sutil que se desvanece cuando un popout se acopla o en modo notch/retro
        Rectangle {
            visible: !barWin.retroFullBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.isRetro ? Theme.outline : (Theme.isHud ? Theme.primary : Theme.outlineVariant)
            opacity: (barWin.anyDockedOpen || barWin.hasPopupsHere || barWin.notchMode) ? 0.0 : (Theme.isRetro ? 1.0 : (Theme.isHud ? 0.24 : 0.45))

            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        // Segmentos ámbar de calibración en los extremos inferiores (HUD)
        Rectangle {
            visible: barWin.hudFullBar
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: 24
            height: 2
            color: Theme.hudAmber
            opacity: (barWin.anyDockedOpen || barWin.hasPopupsHere) ? 0.0 : 0.65
            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            visible: barWin.hudFullBar
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 24
            height: 2
            color: Theme.hudAmber
            opacity: (barWin.anyDockedOpen || barWin.hasPopupsHere) ? 0.0 : 0.65
            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        // Borde sutil inferior en modo barra cuando hay notificaciones push acopladas (396 = NotificationPopups.cardWidth)
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: 18 + 396 + Theme.concaveRadius
            anchors.bottom: parent.bottom
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: (!barWin.notchMode && !barWin.anyDockedOpen && barWin.hasPopupsHere) ? 1.0 : 0.0

            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: Math.max(0, 18 - Theme.concaveRadius)
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: (!barWin.notchMode && !barWin.anyDockedOpen && barWin.hasPopupsHere) ? 1.0 : 0.0

            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        // Sombras duras offset 2px estilo KDE 1 / CDE / System 7 (solo Retro)
        Rectangle {
            visible: barWin.retroFullBar && leftIsland.visible
            z: 4
            x: leftIsland.x + 2
            y: leftIsland.y + 2
            width: leftIsland.width
            height: leftIsland.height
            color: Theme.outline
        }
        Rectangle {
            visible: barWin.retroFullBar && centerIsland.visible
            z: 4
            x: centerIsland.x + 2
            y: centerIsland.y + 2
            width: centerIsland.width
            height: centerIsland.height
            color: Theme.outline
        }
        Rectangle {
            visible: barWin.retroFullBar && rightIsland.visible
            z: 4
            x: rightIsland.x + 2
            y: rightIsland.y + 2
            width: rightIsland.width
            height: rightIsland.height
            color: Theme.outline
        }

        // =====================================================================
        // ZONA IZQUIERDA: Workspaces (en notch junto al centro · en barra/retro a la izq.)
        // =====================================================================
        Rectangle {
            id: leftIsland
            z: 5
            visible: barWin.hudFullBar || barWin.monitorWorkspaces.length > 0
            y: barWin.retroFullBar ? 2 : Math.round((barFrame.height - height) / 2)
            x: barWin.notchMode ? (barFrame.notchTargetX + barWin.notchInnerPad) : 12
            height: barWin.retroFullBar ? barWin.retroIslandH : barWin.pillH
            width: leftCluster.implicitWidth + barWin.pillInnerPad * 2 + (barWin.retroFullBar ? 4 : 0)
            radius: barWin.islandRadius
            color: barWin.retroFullBar ? Theme.surface : ((!barWin.notchMode || Theme.isHud) ? "transparent" : Theme.surfaceContainer)
            border.width: barWin.retroFullBar ? 1 : 0
            border.color: barWin.retroFullBar ? Theme.outline : Qt.alpha(Theme.primary, 0.35)

            Behavior on x {
                enabled: barWin.animReady
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveDecel
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Row {
                id: leftCluster
                anchors.centerIn: parent
                spacing: 5

                Item {
                    id: wsContainer
                    visible: barWin.monitorWorkspaces.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: wsRow.implicitWidth
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)

                    MouseArea {
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        acceptedButtons: Qt.NoButton
                        onWheel: wheel => {
                            barWin.workspacePreviewCleared(barWin.screen);
                            if (wheel.angleDelta.y > 0)
                                Hyprland.dispatch("hl.dsp.focus({ workspace = 'm-1' })");
                            else if (wheel.angleDelta.y < 0)
                                Hyprland.dispatch("hl.dsp.focus({ workspace = 'm+1' })");
                        }
                    }

                    Row {
                        id: wsRow
                        anchors.centerIn: parent
                        spacing: 5

                        Repeater {
                            id: wsRepeater
                            model: barWin.monitorWorkspaces

                            Rectangle {
                                id: wsPill
                                required property var modelData
                                readonly property bool isActive: Boolean(modelData.active)
                                readonly property bool isUrgent: Boolean(modelData.urgent)
                                readonly property bool hasWins: barWin.workspaceHasWindows(modelData.id)

                                height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                                width: (Theme.isHud || Theme.isRetro)
                                    ? (isActive ? Math.max(30, wsLabel.implicitWidth + 16) : Math.max(24, wsLabel.implicitWidth + 12))
                                    : (isActive
                                        ? Math.max(36, wsLabel.implicitWidth + 18)
                                        : (hasWins ? Math.max(24, wsLabel.implicitWidth + 12) : 20))
                                radius: barWin.notchMode ? (Theme.isHud ? 2 : (height / 2)) : barWin.btnRadius
                                border.width: Theme.isRetro
                                    ? ((isActive || isUrgent || wsM.containsMouse || hasWins) ? 1 : 0)
                                    : 0
                                border.color: isUrgent
                                    ? Theme.error
                                    : ((isActive || wsM.containsMouse) ? Theme.outline : Theme.outlineVariant)
                                color: Theme.isHud
                                    ? (isUrgent
                                        ? Qt.alpha(Theme.error, 0.24)
                                        : (isActive
                                            ? Qt.alpha(Theme.primary, 0.14)
                                            : (wsM.containsMouse ? Qt.alpha(Theme.primary, 0.08) : "transparent")))
                                    : (isUrgent
                                        ? Theme.error
                                        : (isActive
                                            ? Theme.primary
                                            : (wsM.containsMouse
                                                ? Theme.surfaceContainerHighest
                                                : (hasWins ? (Theme.isRetro ? Theme.surfaceContainer : Theme.surfaceContainerHigh) : Qt.alpha(Theme.surfaceContainerHighest, 0.0)))))

                                Behavior on width {
                                    NumberAnimation {
                                        duration: 280
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.curveDecel
                                    }
                                }
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Text {
                                    id: wsLabel
                                    anchors.centerIn: parent
                                    text: {
                                        const raw = String(modelData.name);
                                        return (Theme.isHud && /^\d$/.test(raw)) ? ("0" + raw) : raw;
                                    }
                                    font.family: (Theme.isHud || Theme.isRetro) ? Theme.monoFontFamily : Theme.fontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs((Theme.isHud || Theme.isRetro) ? 12 : 14)
                                    font.weight: isActive ? Font.Bold : (hasWins ? Font.DemiBold : Font.Normal)
                                    color: Theme.isHud
                                        ? (isUrgent ? Theme.error : (isActive ? Theme.primary : (hasWins ? Theme.fg : Theme.fgSubtle)))
                                        : ((isActive || isUrgent)
                                            ? Theme.fgOnPrimary
                                            : (hasWins ? Theme.fg : Theme.fgSubtle))
                                    opacity: (isActive || isUrgent || hasWins || wsM.containsMouse) ? 1.0 : (Theme.isHud ? 0.55 : 0.75)
                                }

                                // Indicador direccional FUI ECHO (barra inferior de 2 px)
                                Rectangle {
                                    visible: Theme.isHud && (wsPill.isActive || wsPill.isUrgent || wsPill.hasWins)
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: wsPill.isActive ? 3 : 8
                                    anchors.rightMargin: wsPill.isActive ? 3 : 8
                                    height: (wsPill.isActive || wsPill.isUrgent) ? 2 : 1
                                    color: wsPill.isUrgent ? Theme.error : (wsPill.isActive ? Theme.hudAmber : Qt.alpha(Theme.primary, 0.35))
                                }

                                MouseArea {
                                    id: wsM
                                    anchors.fill: parent
                                    anchors.topMargin: -12
                                    anchors.bottomMargin: -12
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onContainsMouseChanged: {
                                        if (containsMouse) {
                                            if (!wsPill.isActive && wsPill.hasWins) {
                                                const pt = wsPill.mapToItem(barFrame, wsPill.width / 2, 0);
                                                barWin.workspacePreviewEntered(barWin.screen, Number(modelData.id), pt.x);
                                            } else {
                                                barWin.workspacePreviewCleared(barWin.screen);
                                            }
                                        } else {
                                            barWin.workspacePreviewExited(barWin.screen, Number(modelData.id));
                                        }
                                    }
                                    onClicked: {
                                        barWin.workspacePreviewCleared(barWin.screen);
                                        Hyprland.dispatch("hl.dsp.focus({ workspace = " + Number(modelData.id) + " })");
                                    }
                                }

                                Component.onDestruction: {
                                    if (wsM.containsMouse)
                                        barWin.workspacePreviewExited(barWin.screen, Number(modelData.id));
                                }
                            }
                        }
                    }
                }
                // Slots ordenados según pestañas del Menú Maestro (HUD): 0 Apps · 1 IA · 2 Media
                Rectangle {
                    visible: barWin.hudFullBar && barWin.monitorWorkspaces.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.primary, 0.22)
                }

                Item {
                    id: barAppsSlot
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: appsBtn.targetWidth
                    height: appsBtn.targetHeight
                }

                Item {
                    id: barAiSlot
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: aiBtn.targetWidth
                    height: aiBtn.targetHeight
                }

                Item {
                    id: barMediaSlot
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: mediaBtn.targetWidth
                    height: mediaBtn.targetHeight
                }
            }
        }

        // Título de ventana activa en el espacio central libre (solo HUD)
        Item {
            id: hudWindowTitleBox
            readonly property string rawTitle: (Hyprland.activeToplevel && Hyprland.activeToplevel.title)
                ? String(Hyprland.activeToplevel.title).trim()
                : ""
            readonly property real availW: Math.max(0, rightIsland.x - (leftIsland.x + leftIsland.width) - 28)
            visible: barWin.hudFullBar && rawTitle.length > 0 && availW >= 140
            x: leftIsland.x + leftIsland.width + 14
            width: availW
            height: barWin.pillH
            y: Math.round((barFrame.height - height) / 2)
            z: 4
            clip: true

            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                width: parent.width
                spacing: 6

                Text {
                    text: "::"
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fs(11)
                    color: Qt.alpha(Theme.primary, 0.55)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    width: Math.max(0, parent.width - 20)
                    text: hudWindowTitleBox.rawTitle.toUpperCase()
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fs(11)
                    font.letterSpacing: 0.5
                    color: Theme.fgSubtle
                    elide: Text.ElideRight
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // =====================================================================
        // ZONA CENTRAL UNIFICADA (Notch/Barra qs-* · vacía en barra completa HUD)
        // =====================================================================
        Rectangle {
            id: centerIsland
            z: 5
            readonly property bool centerIslandActive: barWin.isDashboardHere || barWin.overviewOpen
            visible: !barWin.hudFullBar
            y: barWin.retroFullBar ? 2 : Math.round((barFrame.height - height) / 2)
            x: barWin.notchMode
                ? (barFrame.notchTargetX + barWin.notchInnerPad + (barFrame.leftW > 0 ? (barFrame.leftW + barWin.notchGroupGap) : 0))
                : Math.round((barFrame.width - width) / 2)
            height: barWin.retroFullBar ? barWin.retroIslandH : barWin.pillH
            width: centerCluster.implicitWidth + barWin.pillInnerPad * 2 + (barWin.retroFullBar ? 4 : 0)
            radius: barWin.islandRadius
            color: barWin.retroFullBar
                ? Theme.surface
                : ((!barWin.notchMode || Theme.isHud)
                    ? "transparent"
                    : (centerIslandActive
                        ? Theme.surfaceContainerHigh
                        : Theme.surfaceContainer))
            border.width: barWin.retroFullBar ? 1 : ((barWin.notchMode && !Theme.isHud && centerIslandActive) ? 1 : 0)
            border.color: barWin.retroFullBar ? Theme.outline : Qt.alpha(Theme.primary, 0.35)

            Behavior on x {
                enabled: barWin.animReady
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveDecel
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Row {
                id: centerCluster
                anchors.centerIn: parent
                spacing: 5

                // Slot Apps / Overview (Notch) -> se mueve a leftIsland en modo barra
                Item {
                    id: notchAppsSlot
                    anchors.verticalCenter: parent.verticalCenter
                    width: appsBtn.targetWidth
                    height: appsBtn.targetHeight

                    Rectangle {
                        id: appsBtn
                        parent: barWin.hudFullBar ? barAppsSlot : notchAppsSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: Theme.isHud ? Math.max(38, appsHudTxt.implicitWidth + 14) : 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: barWin.btnRadius
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudAmberWash : Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchAppsHere && !barWin.overviewOpen && launcherM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudCyanWash : Theme.primary
                            opacity: (barWin.isNotchAppsHere || barWin.overviewOpen) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            visible: Theme.isHud && (barWin.isNotchAppsHere || barWin.overviewOpen || launcherM.containsMouse)
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            height: 2
                            color: Theme.hudAmber
                        }

                        Text {
                            visible: !Theme.isRetro && !Theme.isHud
                            anchors.centerIn: parent
                            text: "󰀻"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: (barWin.isNotchAppsHere || barWin.overviewOpen) ? Theme.fgOnPrimary : Theme.primary
                        }

                        Text {
                            id: appsHudTxt
                            visible: Theme.isHud
                            anchors.centerIn: parent
                            text: "CMD"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.Bold
                            font.letterSpacing: 0.6
                            color: (barWin.isNotchAppsHere || barWin.overviewOpen || launcherM.containsMouse) ? Theme.hudAmber : Theme.primary
                        }

                        RetroIcon {
                            anchors.centerIn: parent
                            name: "apps"
                            iconSize: Theme.fs(14)
                            color: (barWin.isNotchAppsHere || barWin.overviewOpen) ? Theme.fgOnPrimary : Theme.primary
                        }

                        MouseArea {
                            id: launcherM
                            anchors.fill: parent
                            anchors.topMargin: -12
                            anchors.bottomMargin: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    barWin.overviewRequested();
                                else
                                    barWin.dashboardRequested(barWin.screen, 0);
                            }
                        }
                    }
                }

                // Slot Dev & IA (Notch) -> se mueve a rightIsland en modo barra
                Item {
                    id: notchAiSlot
                    anchors.verticalCenter: parent.verticalCenter
                    width: aiBtn.targetWidth
                    height: aiBtn.targetHeight

                    // Botón Dev & IA (clic izq: pestaña IA · clic der: pregunta rápida · clic medio: OpenCode)
                    Rectangle {
                        id: aiBtn
                        parent: barWin.hudFullBar ? barAiSlot : notchAiSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: Theme.isHud ? Math.max(34, aiHudTxt.implicitWidth + 14) : 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: barWin.btnRadius
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudAmberWash : Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchAiHere && !barWin.aiActive && aiM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.tertiaryContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.tertiary, 0.45)
                            opacity: (!barWin.isNotchAiHere && barWin.aiActive) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudCyanWash : Theme.primary
                            opacity: barWin.isNotchAiHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            visible: Theme.isHud && (barWin.isNotchAiHere || barWin.aiActive || aiM.containsMouse)
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            height: 2
                            color: barWin.aiActive ? Theme.hudEmerald : Theme.hudAmber
                        }

                        Text {
                            visible: !Theme.isRetro && !Theme.isHud
                            anchors.centerIn: parent
                            text: "󰚩"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotchAiHere ? Theme.fgOnPrimary : (barWin.aiActive ? Theme.tertiary : Theme.fgMuted)
                        }

                        Text {
                            id: aiHudTxt
                            visible: Theme.isHud
                            anchors.centerIn: parent
                            text: "AI"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: (barWin.isNotchAiHere || barWin.aiActive) ? Font.Bold : Font.DemiBold
                            font.letterSpacing: 0.6
                            color: (barWin.isNotchAiHere || aiM.containsMouse)
                                ? Theme.hudAmber
                                : (barWin.aiActive ? Theme.hudEmerald : Theme.fgMuted)
                        }

                        RetroIcon {
                            anchors.centerIn: parent
                            name: "ai"
                            iconSize: Theme.fs(14)
                            color: barWin.isNotchAiHere ? Theme.fgOnPrimary : (barWin.aiActive ? Theme.tertiary : Theme.fgMuted)
                        }

                        MouseArea {
                            id: aiM
                            anchors.fill: parent
                            anchors.topMargin: -12
                            anchors.bottomMargin: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    barWin.runScript("ai.sh", ["ask"]);
                                else if (mouse.button === Qt.MiddleButton)
                                    barWin.runScript("ai.sh", ["open"]);
                                else
                                    barWin.dashboardRequested(barWin.screen, 1);
                            }
                        }
                    }
                }

                // Slot Multimedia (Notch) -> se mueve a rightIsland en modo barra
                Item {
                    id: notchMediaSlot
                    anchors.verticalCenter: parent.verticalCenter
                    width: mediaBtn.targetWidth
                    height: mediaBtn.targetHeight

                    // Botón Multimedia (clic izq: pestaña Media · clic der: mutear app activa)
                    Rectangle {
                        id: mediaBtn
                        parent: barWin.hudFullBar ? barMediaSlot : notchMediaSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: Theme.isHud ? Math.max(34, mediaHudTxt.implicitWidth + 14) : 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: barWin.btnRadius
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudAmberWash : Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchMediaHere && !barWin.mediaMuted && !barWin.mediaPlaying && mediaM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.errorContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.error, 0.45)
                            opacity: (!barWin.isNotchMediaHere && barWin.mediaMuted) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.secondaryContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.secondary, 0.45)
                            opacity: (!barWin.isNotchMediaHere && !barWin.mediaMuted && barWin.mediaPlaying) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.isHud ? Theme.hudCyanWash : Theme.primary
                            opacity: barWin.isNotchMediaHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            visible: Theme.isHud && (barWin.isNotchMediaHere || barWin.mediaPlaying || barWin.mediaMuted || mediaM.containsMouse)
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            height: 2
                            color: barWin.mediaMuted ? Theme.error : (barWin.mediaPlaying ? Theme.hudEmerald : Theme.hudAmber)
                        }

                        Text {
                            visible: !Theme.isRetro && !Theme.isHud
                            anchors.centerIn: parent
                            text: barWin.mediaMuted ? "󰖁" : "󰎆"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotchMediaHere
                                ? Theme.fgOnPrimary
                                : (barWin.mediaMuted ? Theme.error : (barWin.mediaPlaying ? Theme.secondary : Theme.fgMuted))
                        }

                        Text {
                            id: mediaHudTxt
                            visible: Theme.isHud
                            anchors.centerIn: parent
                            text: barWin.mediaMuted ? "MUTE" : (barWin.mediaPlaying ? "AV*" : "AV")
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: (barWin.isNotchMediaHere || barWin.mediaPlaying || barWin.mediaMuted) ? Font.Bold : Font.DemiBold
                            font.letterSpacing: 0.6
                            color: barWin.isNotchMediaHere
                                ? Theme.hudAmber
                                : (barWin.mediaMuted
                                    ? Theme.error
                                    : (barWin.mediaPlaying ? Theme.hudEmerald : (mediaM.containsMouse ? Theme.hudAmber : Theme.fgMuted)))
                        }

                        RetroIcon {
                            anchors.centerIn: parent
                            name: barWin.mediaMuted ? "muted" : "media"
                            iconSize: Theme.fs(14)
                            color: barWin.isNotchMediaHere
                                ? Theme.fgOnPrimary
                                : (barWin.mediaMuted ? Theme.error : (barWin.mediaPlaying ? Theme.secondary : Theme.fgMuted))
                        }

                        MouseArea {
                            id: mediaM
                            anchors.fill: parent
                            anchors.topMargin: -12
                            anchors.bottomMargin: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    barWin.mediaMuteRequested();
                                else
                                    barWin.dashboardRequested(barWin.screen, 2);
                            }
                        }
                    }
                }

                // Separador sutil de 1 px dentro de la isla unificada
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Theme.isRetro ? Theme.outlineVariant : Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Slot Reloj / Dashboard (Notch) -> se mueve a rightIsland en modo barra
                Item {
                    id: notchClockSlot
                    anchors.verticalCenter: parent.verticalCenter
                    width: centerClock.targetWidth
                    height: centerClock.targetHeight

                    // Reloj / Dashboard / Media / Sistema
                    Rectangle {
                        id: centerClock
                        parent: barWin.hudFullBar ? barClockSlot : notchClockSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: clockRow.implicitWidth + 26
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: barWin.btnRadius
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchDashHere && clkM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.primary
                            opacity: barWin.isNotchDashHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Row {
                            id: clockRow
                            anchors.centerIn: parent
                            spacing: 8

                            // Indicador sutil de grabación activa
                            Rectangle {
                                visible: Boolean(barWin.sysState && barWin.sysState.recordingActive)
                                width: 8
                                height: 8
                                radius: 4
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.error
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: barWin.formattedDate
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(14)
                                font.weight: Font.Medium
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.fgMuted
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Rectangle {
                                visible: !Theme.isHud
                                width: 4
                                height: 4
                                radius: 2
                                color: barWin.isNotchDashHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.outline
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                visible: Theme.isHud
                                text: "::"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                color: barWin.isNotchDashHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.fgSubtle
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: barWin.formattedTime
                                font.family: Theme.fontFamily
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Theme.fs(15)
                                font.weight: Font.Bold
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.fg
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Separador hacia el clima actual
                            Rectangle {
                                visible: barWin.weatherReady && !Theme.isHud
                                width: 4
                                height: 4
                                radius: 2
                                color: barWin.isNotchDashHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.outline
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                visible: barWin.weatherReady && Theme.isHud
                                text: "::"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                color: barWin.isNotchDashHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.fgSubtle
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Clima actual (icono + temperatura)
                            Row {
                                visible: barWin.weatherReady
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    visible: !Theme.isRetro
                                    text: Theme.isHud ? "WX" : barWin.weatherGlyph
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 11 : 14)
                                    font.weight: Theme.isHud ? Font.DemiBold : Font.Normal
                                    color: barWin.isNotchDashHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.weatherStale ? Theme.fgSubtle : (Theme.isHud ? Theme.fgSubtle : Theme.primary))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                RetroIcon {
                                    name: "cloud"
                                    iconSize: Theme.fs(12)
                                    color: barWin.isNotchDashHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.weatherStale ? Theme.fgSubtle : Theme.primary)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: barWin.weatherTempC + "°"
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(13)
                                    font.weight: Font.DemiBold
                                    color: barWin.isNotchDashHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.weatherStale ? Theme.fgSubtle : Theme.fgMuted)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            // Indicador discreto de reposo inhibido
                            Text {
                                visible: barWin.idleInhibited
                                text: "󰅶"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(14)
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.secondary
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Alerta discreta: audio silenciado
                            Text {
                                visible: barWin.sinkMuted
                                text: "󰖁"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(14)
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.error
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Alerta discreta: sin conexión de red
                            Text {
                                visible: Boolean(barWin.sysState && barWin.sysState.netReady && barWin.sysState.netKind === "disconnected")
                                text: "󰪎"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(14)
                                color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.error
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Alerta discreta: batería baja (solo laptops <= 20% sin cargar)
                            Row {
                                visible: barWin.batteryLow
                                spacing: 3
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    text: "󰂃"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(14)
                                    color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.error
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: barWin.batteryPct + "%"
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.Bold
                                    color: barWin.isNotchDashHere ? Theme.fgOnPrimary : Theme.error
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        MouseArea {
                            id: clkM
                            anchors.fill: parent
                            anchors.topMargin: -12
                            anchors.bottomMargin: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    barWin.dashboardRequested(barWin.screen, 2);
                                else if (mouse.button === Qt.MiddleButton)
                                    barWin.dashboardRequested(barWin.screen, 4);
                                else
                                    barWin.dashboardRequested(barWin.screen, 3);
                            }
                        }
                    }
                }

                // Separador sutil de 1 px dentro de la isla unificada
                Rectangle {
                    visible: barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Theme.isRetro ? Theme.outlineVariant : Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Slot Sistema / Telemetría (Notch) -> se mueve a rightIsland en modo barra
                Item {
                    id: notchSysSlot
                    visible: barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: sysBtn.targetWidth
                    height: sysBtn.targetHeight

                    // Botón Sistema / Telemetría (temperatura CPU + RAM usada)
                    Rectangle {
                        id: sysBtn
                        parent: barWin.hudFullBar ? barSysSlot : notchSysSlot
                        x: 0
                        y: 0
                        visible: barWin.showTelemetry
                        readonly property int targetWidth: sysRow.implicitWidth + 18
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: barWin.btnRadius
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchSysHere && sysM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: barWin.btnRadius
                            color: Theme.primary
                            opacity: barWin.isNotchSysHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Row {
                            id: sysRow
                            anchors.centerIn: parent
                            spacing: 7

                            // CPU Temp
                            Row {
                                visible: barWin.cpuTempC >= 0
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    visible: !Theme.isRetro
                                    text: Theme.isHud ? "CPU" : ""
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 11 : 13)
                                    font.weight: Theme.isHud ? Font.DemiBold : Font.Normal
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (Theme.isHud
                                            ? ((barWin.cpuTempC >= 85 || barWin.cpuThrottling) ? Theme.error : (barWin.cpuTempC >= 75 ? Theme.hudAmber : Theme.fgSubtle))
                                            : ((barWin.cpuTempC >= 80 || barWin.cpuThrottling) ? Theme.error : Theme.primary))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                RetroIcon {
                                    name: "cpu"
                                    iconSize: Theme.fs(12)
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : ((barWin.cpuTempC >= 80 || barWin.cpuThrottling) ? Theme.error : Theme.primary)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: Theme.isHud ? (barWin.cpuTempC + "°C") : (barWin.cpuTempC + "°")
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.DemiBold
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : ((barWin.cpuTempC >= 85 || barWin.cpuThrottling)
                                            ? Theme.error
                                            : ((Theme.isHud && barWin.cpuTempC >= 75)
                                                ? Theme.hudAmber
                                                : (barWin.cpuTempC >= 80 && !Theme.isHud ? Theme.error : Theme.fg)))
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                visible: Theme.isHud && barWin.cpuTempC >= 0 && barWin.hasGpu
                                text: "::"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                color: barWin.isNotchSysHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.fgSubtle
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // GPU VRAM % (condicional a dGPU)
                            Row {
                                visible: barWin.hasGpu
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    visible: !Theme.isRetro
                                    text: Theme.isHud ? "VRAM" : "󰢮"
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 11 : 13)
                                    font.weight: Theme.isHud ? Font.DemiBold : Font.Normal
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.gpuVramPct >= 92
                                            ? Theme.error
                                            : (barWin.gpuVramPct >= 80
                                                ? Theme.hudAmber
                                                : (Theme.isHud ? Theme.fgSubtle : Theme.primary)))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                RetroIcon {
                                    name: "gpu"
                                    iconSize: Theme.fs(12)
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.gpuVramPct >= 92 ? Theme.error : Theme.primary)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: barWin.gpuVramPct + "%"
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.DemiBold
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.gpuVramPct >= 92
                                            ? Theme.error
                                            : (barWin.gpuVramPct >= 80 ? Theme.hudAmber : Theme.fg))
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                visible: Theme.isHud && (barWin.cpuTempC >= 0 || barWin.hasGpu)
                                text: "::"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                color: barWin.isNotchSysHere ? Qt.alpha(Theme.fgOnPrimary, 0.72) : Theme.fgSubtle
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // RAM usada
                            Row {
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    visible: !Theme.isRetro
                                    text: Theme.isHud ? "MEM" : ""
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 11 : 13)
                                    font.weight: Theme.isHud ? Font.DemiBold : Font.Normal
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (Theme.isHud
                                            ? (barWin.memPercent >= 88 ? Theme.error : (barWin.memPercent >= 75 ? Theme.hudAmber : Theme.fgSubtle))
                                            : (barWin.memPercent >= 88 ? Theme.error : Theme.secondary))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                RetroIcon {
                                    name: "mem"
                                    iconSize: Theme.fs(12)
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.memPercent >= 88 ? Theme.error : Theme.secondary)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: (barWin.sysState && barWin.sysState.memTotalGiB > 0)
                                        ? (barWin.sysState.memUsedGiB.toFixed(1) + "G")
                                        : "--G"
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.DemiBold
                                    color: barWin.isNotchSysHere
                                        ? Theme.fgOnPrimary
                                        : (barWin.memPercent >= 88
                                            ? Theme.error
                                            : ((Theme.isHud && barWin.memPercent >= 75) ? Theme.hudAmber : Theme.fg))
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            // Mini-PSI (3 barritas C/M/I: tenues en reposo, ámbar/rojo bajo contención)
                            PsiEqualizer {
                                visible: Boolean(barWin.sysState && barWin.sysState.telemetryReady)
                                compact: true
                                cpuPsi: barWin.sysState ? barWin.sysState.psiCpuAvg10 : 0
                                memPsi: barWin.sysState ? barWin.sysState.psiMemAvg10 : 0
                                ioPsi: barWin.sysState ? barWin.sysState.psiIoAvg10 : 0
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Alerta puntual si cae un servicio crítico (ej. podman.socket)
                            Rectangle {
                                visible: barWin.hasDownService
                                width: 6
                                height: 6
                                radius: 3
                                color: barWin.isNotchSysHere ? Theme.fgOnPrimary : Theme.error
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: sysM
                            anchors.fill: parent
                            anchors.topMargin: -12
                            anchors.bottomMargin: -12
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: barWin.dashboardRequested(barWin.screen, 4)
                        }
                    }
                }
            }
        }

        // =====================================================================
        // ZONA DERECHA UNIFICADA (en notch junto al centro · en barra a la der.): Apariencia | Notificaciones | Off
        // =====================================================================
        Rectangle {
            id: rightIsland
            z: 5
            readonly property bool rightIslandActive: barWin.isAppearanceHere
                || barWin.isNotifCenterHere
                || barWin.isPowerHere
            y: barWin.retroFullBar ? 2 : Math.round((barFrame.height - height) / 2)
            x: barWin.notchMode
                ? (barFrame.notchTargetX + barFrame.notchTargetW - barWin.notchInnerPad - width)
                : (barFrame.width - width - 12)
            height: barWin.retroFullBar ? barWin.retroIslandH : barWin.pillH
            width: rightCluster.implicitWidth + barWin.pillInnerPad * 2 + (barWin.retroFullBar ? 4 : 0)
            radius: barWin.islandRadius
            color: barWin.retroFullBar
                ? Theme.surface
                : ((!barWin.notchMode || Theme.isHud)
                    ? "transparent"
                    : (rightIslandActive ? Theme.surfaceContainerHigh : Theme.surfaceContainer))
            border.width: barWin.retroFullBar ? 1 : ((barWin.notchMode && !Theme.isHud && rightIslandActive) ? 1 : 0)
            border.color: barWin.retroFullBar
                ? Theme.outline
                : (barWin.isPowerHere
                    ? Qt.alpha(Theme.error, 0.45)
                    : Qt.alpha(Theme.primary, 0.35))

            Behavior on x {
                enabled: barWin.animReady
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveDecel
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Row {
                id: rightCluster
                anchors.centerIn: parent
                spacing: 5

                // Slots ordenados según pestañas del Menú Maestro (HUD): 3 Dashboard · 4 Sistema
                Item {
                    id: barClockSlot
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: centerClock.targetWidth
                    height: centerClock.targetHeight
                }

                Rectangle {
                    visible: barWin.hudFullBar && barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.primary, 0.22)
                }

                Item {
                    id: barSysSlot
                    visible: barWin.hudFullBar && barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: sysBtn.targetWidth
                    height: sysBtn.targetHeight
                }

                // Uptime compacto (solo HUD en pantallas >= 1440px)
                Rectangle {
                    id: hudUptimeBadge
                    visible: barWin.hudFullBar && Boolean(barWin.sysState && barWin.sysState.telemetryReady) && barFrame.width >= 1440
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: hudUpRow.implicitWidth + 10
                    color: "transparent"

                    Row {
                        id: hudUpRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: "UP"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(10)
                            font.weight: Font.DemiBold
                            color: Qt.alpha(Theme.fgSubtle, 0.85)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: (barWin.sysState && barWin.sysState.uptimeText) ? barWin.sysState.uptimeText.toUpperCase() : "--"
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            color: Theme.fgSubtle
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // Red / VPN (clic izq: NetworkPopup)
                Rectangle {
                    id: hudNetBtn
                    visible: barWin.hudFullBar && Boolean(barWin.sysState && barWin.sysState.netReady)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: hudNetTxt.implicitWidth + 12
                    radius: barWin.btnRadius
                    readonly property string netKind: barWin.sysState ? barWin.sysState.netKind : "disconnected"
                    readonly property bool hasVpn: Boolean(barWin.sysState && barWin.sysState.vpnName)
                    readonly property bool isDown: netKind === "disconnected" || netKind === ""
                    color: barWin.isNetworkHere
                        ? Theme.hudCyanWash
                        : (netM.containsMouse ? Theme.hudAmberWash : (isDown ? Qt.alpha(Theme.error, 0.16) : (hasVpn ? Qt.alpha(Theme.hudEmerald, 0.12) : "transparent")))
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Rectangle {
                        visible: barWin.isNetworkHere || hudNetBtn.hasVpn || hudNetBtn.isDown || netM.containsMouse
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 3
                        anchors.rightMargin: 3
                        height: 2
                        color: hudNetBtn.isDown ? Theme.error : (hudNetBtn.hasVpn ? Theme.hudEmerald : Theme.hudAmber)
                    }

                    Text {
                        id: hudNetTxt
                        anchors.centerIn: parent
                        text: {
                            if (hudNetBtn.isDown) return "NET!";
                            if (hudNetBtn.hasVpn) return "VPN";
                            if (hudNetBtn.netKind === "wifi") return "WIFI";
                            if (hudNetBtn.netKind === "ethernet") return "ETH";
                            return "NET";
                        }
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fs(11)
                        font.weight: (barWin.isNetworkHere || hudNetBtn.hasVpn || hudNetBtn.isDown) ? Font.Bold : Font.DemiBold
                        font.letterSpacing: 0.6
                        color: barWin.isNetworkHere
                            ? Theme.hudAmber
                            : (hudNetBtn.isDown ? Theme.error : (hudNetBtn.hasVpn ? Theme.hudEmerald : (netM.containsMouse ? Theme.hudAmber : Theme.fgSubtle)))
                    }

                    MouseArea {
                        id: netM
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barWin.networkRequested(barWin.screen)
                    }
                }

                // Alerta SSH (solo visible si hay túneles activos)
                Rectangle {
                    id: hudSshBadge
                    visible: barWin.hudFullBar && Boolean(barWin.sysState && barWin.sysState.sshTunnelCount > 0)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: hudSshTxt.implicitWidth + 10
                    radius: barWin.btnRadius
                    color: Qt.alpha(Theme.hudAmber, 0.14)
                    border.width: 1
                    border.color: Qt.alpha(Theme.hudAmber, 0.45)

                    Text {
                        id: hudSshTxt
                        anchors.centerIn: parent
                        text: "SSH:" + (barWin.sysState ? barWin.sysState.sshTunnelCount : 0)
                        font.family: Theme.monoFontFamily
                        font.features: ({ "tnum": 1 })
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Bold
                        color: Theme.hudAmber
                    }
                }

                // Alerta SVC! (solo visible si algún servicio crítico cayó)
                Rectangle {
                    id: hudSvcBadge
                    visible: barWin.hudFullBar && Boolean(barWin.sysState && barWin.sysState.hasDownCriticalService)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: hudSvcTxt.implicitWidth + 10
                    radius: barWin.btnRadius
                    color: Qt.alpha(Theme.error, 0.20)
                    border.width: 1
                    border.color: Qt.alpha(Theme.error, 0.65)

                    Text {
                        id: hudSvcTxt
                        anchors.centerIn: parent
                        text: "SVC!"
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.Bold
                        color: Theme.error
                    }
                }

                Rectangle {
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.primary, 0.22)
                }

                // Indicador t3 (solo en barra completa HUD; clic izq: T3Popup · der: TUI · medio: stop)
                Rectangle {
                    id: t3Btn
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: t3Row.implicitWidth + 18
                    radius: barWin.btnRadius
                    color: barWin.isT3Here
                        ? Theme.hudCyanWash
                        : (barWin.t3Overdue
                            ? Qt.alpha(Theme.error, t3M.containsMouse ? 0.28 : 0.16)
                            : (barWin.t3Active
                                ? Qt.alpha(Theme.secondary, t3M.containsMouse ? 0.22 : 0.12)
                                : (t3M.containsMouse ? Theme.hudAmberWash : "transparent")))
                    border.width: (!barWin.isT3Here && barWin.t3Overdue) ? 1 : 0
                    border.color: Qt.alpha(Theme.error, 0.55)
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    // Barra inferior de estado FUI ECHO (verde en marcha · carmesí vencido · ámbar foco)
                    Rectangle {
                        visible: barWin.isT3Here || barWin.t3Active || barWin.t3Overdue || t3M.containsMouse
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 3
                        anchors.rightMargin: 3
                        height: 2
                        color: barWin.t3Overdue
                            ? Theme.error
                            : (barWin.t3Active ? Theme.hudEmerald : Theme.hudAmber)
                    }

                    Row {
                        id: t3Row
                        anchors.centerIn: parent
                        spacing: 5

                        // LED cuadrado pulsante solo cuando el timer t3 está vencido
                        Rectangle {
                            id: t3Led
                            visible: barWin.t3Active || barWin.t3Overdue
                            width: 4
                            height: 4
                            radius: 0
                            anchors.verticalCenter: parent.verticalCenter
                            color: barWin.t3Overdue ? Theme.error : Theme.hudEmerald

                            SequentialAnimation on opacity {
                                running: barWin.hudFullBar && barWin.t3Overdue
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            text: "T3::"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                            color: barWin.isT3Here ? Theme.hudAmber : Theme.fgSubtle
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: {
                                if (!barWin.t3Available)
                                    return "N/D";
                                if (barWin.t3Active) {
                                    const code = barWin.t3Code ? (barWin.t3Code + " ") : "";
                                    return code + (barWin.t3Elapsed || "RUN");
                                }
                                return String(barWin.t3Pending).padStart(2, "0");
                            }
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            font.weight: (barWin.t3Active || barWin.t3Overdue) ? Font.Bold : Font.Medium
                            color: barWin.isT3Here
                                ? Theme.primary
                                : (!barWin.t3Available
                                    ? Theme.fgSubtle
                                    : (barWin.t3Overdue
                                        ? Theme.error
                                        : (barWin.t3Active ? Theme.secondary : (t3M.containsMouse ? Theme.hudAmber : Theme.fg))))
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: t3M
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                Quickshell.execDetached(["kitty", "--class=t3", "--title=◈ t3", "--", "t3"]);
                            } else if (mouse.button === Qt.MiddleButton) {
                                Quickshell.execDetached(["sh", "-c", "t3 stop >/dev/null 2>&1 || true; rm -f /tmp/t3-overdue-\"$(id -u)\".lock"]);
                            } else {
                                barWin.t3Requested(barWin.screen);
                            }
                        }
                    }
                }

                Rectangle {
                    visible: barWin.hudFullBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.primary, 0.22)
                }

                // Popout de Apariencia (clic izq) / Toggle inmediato Claro-Oscuro (clic der)
                Rectangle {
                    id: themeBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: Theme.isHud ? Math.max(34, themeHudTxt.implicitWidth + 14) : 34
                    radius: barWin.btnRadius
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        radius: barWin.btnRadius
                        color: Theme.isHud ? Theme.hudAmberWash : Theme.surfaceContainerHighest
                        opacity: (!barWin.anyDockedOpen && !barWin.isAppearanceHere && themeM.containsMouse) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: barWin.btnRadius
                        color: Theme.isHud ? Theme.hudCyanWash : Theme.primary
                        opacity: barWin.isAppearanceHere ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        visible: Theme.isHud && (barWin.isAppearanceHere || themeM.containsMouse)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        height: 2
                        color: Theme.hudAmber
                    }

                    Text {
                        visible: !Theme.isRetro && !Theme.isHud
                        anchors.centerIn: parent
                        text: Theme.isDark ? "󰖔" : "󰖨"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(16)
                        color: barWin.isAppearanceHere ? Theme.fgOnPrimary : Theme.primary
                    }

                    Text {
                        id: themeHudTxt
                        visible: Theme.isHud
                        anchors.centerIn: parent
                        text: "UI"
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fs(11)
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                        color: (barWin.isAppearanceHere || themeM.containsMouse) ? Theme.hudAmber : Theme.primary
                    }

                    RetroIcon {
                        anchors.centerIn: parent
                        name: "theme"
                        iconSize: Theme.fs(14)
                        color: barWin.isAppearanceHere ? Theme.fgOnPrimary : Theme.primary
                    }

                    MouseArea {
                        id: themeM
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                barWin.runScript("theme-switch.sh", ["toggle"]);
                            else
                                barWin.appearanceRequested(barWin.screen);
                        }
                    }
                }

                // Separador sutil de 1 px
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Theme.isRetro ? Theme.outlineVariant : Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Notificaciones (clic izq.: Centro · clic der.: No Molestar)
                Rectangle {
                    id: notifBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: notifRow.implicitWidth + 20
                    radius: barWin.btnRadius
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        radius: barWin.btnRadius
                        color: Theme.isHud ? Theme.hudAmberWash : Theme.surfaceContainerHighest
                        opacity: (!barWin.anyDockedOpen && !barWin.isNotifCenterHere && !barWin.dndEnabled && notifM.containsMouse) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: barWin.btnRadius
                        color: Theme.errorContainer
                        opacity: (!barWin.isNotifCenterHere && barWin.dndEnabled) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: barWin.btnRadius
                        color: Theme.isHud ? Theme.hudCyanWash : Theme.primary
                        opacity: barWin.isNotifCenterHere ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        visible: Theme.isHud && (barWin.isNotifCenterHere || barWin.dndEnabled || notifM.containsMouse)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        height: 2
                        color: barWin.dndEnabled ? Theme.error : Theme.hudAmber
                    }

                    Row {
                        id: notifRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            visible: !Theme.isRetro && !Theme.isHud
                            text: barWin.dndEnabled
                                ? "󰂛"
                                : (barWin.notifCount > 0 ? "󰂚" : "󰂜")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotifCenterHere
                                ? Theme.fgOnPrimary
                                : (barWin.dndEnabled ? Theme.fgOnErrorContainer : (barWin.notifCount > 0 ? Theme.primary : Theme.fgMuted))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: Theme.isHud
                            text: barWin.dndEnabled ? "DND" : "MSG"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: (barWin.isNotifCenterHere || barWin.dndEnabled || barWin.notifCount > 0) ? Font.Bold : Font.DemiBold
                            font.letterSpacing: 0.6
                            color: barWin.isNotifCenterHere
                                ? Theme.hudAmber
                                : (barWin.dndEnabled
                                    ? Theme.error
                                    : (barWin.notifCount > 0 ? Theme.primary : (notifM.containsMouse ? Theme.hudAmber : Theme.fgSubtle)))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        RetroIcon {
                            name: barWin.dndEnabled ? "bell-off" : (barWin.notifCount > 0 ? "bell-ring" : "bell")
                            iconSize: Theme.fs(14)
                            color: barWin.isNotifCenterHere
                                ? Theme.fgOnPrimary
                                : (barWin.dndEnabled ? Theme.fgOnErrorContainer : (barWin.notifCount > 0 ? Theme.primary : Theme.fgMuted))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: barWin.notifCount > 0 && !barWin.dndEnabled
                            text: String(barWin.notifCount)
                            font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(Theme.isHud ? 12 : 13)
                            font.weight: Font.Bold
                            color: barWin.isNotifCenterHere ? (Theme.isHud ? Theme.hudAmber : Theme.fgOnPrimary) : Theme.fg
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: notifM
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                barWin.dndToggled();
                            else
                                barWin.notifCenterRequested();
                        }
                    }
                }

                // Separador sutil de 1 px
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Theme.isRetro ? Theme.outlineVariant : Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Botón Power / Cierre de sesión (sobrio en reposo en HUD; tinte rojo en otros temas)
                Rectangle {
                    id: pwrBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: barWin.notchMode ? 34 : (pwrRow.implicitWidth + 20)
                    radius: barWin.btnRadius
                    color: barWin.isPowerHere
                        ? Theme.error
                        : (pwrM.containsMouse
                            ? (Theme.isRetro ? Theme.error : Qt.alpha(Theme.error, Theme.isHud ? 0.24 : (Theme.isDark ? 0.34 : 0.24)))
                            : (Theme.isHud || Theme.isRetro ? "transparent" : Qt.alpha(Theme.error, Theme.isDark ? 0.16 : 0.12)))
                    border.width: barWin.isPowerHere ? 0 : (Theme.isRetro ? 1 : (Theme.isHud ? (pwrM.containsMouse ? 1 : 0) : 1))
                    border.color: Theme.isRetro ? Theme.error : Qt.alpha(Theme.error, pwrM.containsMouse ? 0.65 : 0.28)

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Rectangle {
                        visible: Theme.isHud && (barWin.isPowerHere || pwrM.containsMouse)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 3
                        anchors.rightMargin: 3
                        height: 2
                        color: Theme.error
                    }

                    Row {
                        id: pwrRow
                        anchors.centerIn: parent
                        spacing: barWin.notchMode ? 0 : 5

                        Text {
                            visible: !Theme.isRetro && !Theme.isHud
                            text: "󰐥"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(barWin.notchMode ? 15 : 14)
                            color: (barWin.isPowerHere || (Theme.isRetro && pwrM.containsMouse))
                                ? Theme.fgOnError
                                : Theme.error
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        RetroIcon {
                            name: "power"
                            iconSize: Theme.fs(12)
                            color: (barWin.isPowerHere || pwrM.containsMouse) ? Theme.fgOnError : Theme.error
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: !barWin.notchMode
                            text: (Theme.isHud ? "PWR" : (Theme.isRetro ? "OFF" : "Off"))
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.DemiBold
                            font.letterSpacing: (Theme.isHud || Theme.isRetro) ? 0.6 : 0.0
                            color: (barWin.isPowerHere || (Theme.isRetro && pwrM.containsMouse))
                                ? Theme.fgOnError
                                : (Theme.isHud && !pwrM.containsMouse ? Theme.fg : Theme.error)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: pwrM
                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barWin.powerRequested(barWin.screen)
                    }
                }
            }
        }
    }
}
