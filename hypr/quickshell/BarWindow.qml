import QtQuick
import QtQuick.Shapes
import Quickshell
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
    required property bool powerOpen
    required property bool notchMode
    property string barStyle: "bar"
    required property bool popupsVisible
    required property var dashboardScreen
    required property var notifCenterScreen
    required property var appearanceScreen
    required property var clipboardScreen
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
    signal powerRequested(var scr)
    signal idleInhibitToggled()
    signal workspacePreviewEntered(var scr, int wsId, real anchorX)
    signal workspacePreviewExited(var scr, int wsId)
    signal workspacePreviewCleared(var scr)

    readonly property int baseBarH: sysState ? sysState.barHeight : 42
    readonly property int notchTopFrameH: 7
    readonly property int notchExtraH: 4
    readonly property int notchH: baseBarH + notchExtraH
    readonly property int barH: notchMode ? notchH : baseBarH
    readonly property int pillH: Math.max(26, baseBarH - 10)
    readonly property int pillInnerPad: 4
    readonly property int notchConcaveSize: Math.min(Theme.concaveRadius, Math.floor((notchH - notchTopFrameH) * 0.36))
    readonly property int notchCornerR: Math.min(Theme.radiusLarge, Math.floor((notchH - notchTopFrameH) * 0.44))
    readonly property real notchHalfB: Theme.popoutBorderWidth / 2.0
    readonly property int notchInnerPad: 14
    readonly property int notchGroupGap: 8
    readonly property color notchBorderColor: (anyDockedOpen || (!notchMode && hasPopupsHere))
        ? Theme.popoutBorder
        : Qt.alpha(Theme.outline, Theme.isDark ? 0.32 : 0.38)
    property bool animReady: false

    Timer {
        interval: 60
        repeat: false
        running: true
        onTriggered: barWin.animReady = true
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
    readonly property bool isPowerHere: powerOpen && (!powerScreen || powerScreen === screen)
    readonly property bool hasPopupsHere: popupsVisible && (!popupsScreen || popupsScreen === screen)
    readonly property bool anyDockedOpen: isDashboardHere || isNotifCenterHere || isAppearanceHere || isClipboardHere || isPowerHere
    readonly property var hyprMonitor: Hyprland.monitorFor(screen)

    function itemContainsBarPoint(item, px, py) {
        if (!item || !item.visible || !barFrame)
            return false;
        const pt = item.mapToItem(barFrame, 0, 0);
        return px >= pt.x && px <= pt.x + item.width
            && py >= 0 && py <= barWin.barH;
    }

    function hitTestTopBar(px, py) {
        if (py < 0 || py > barH)
            return { kind: "none", target: "", wsId: -1 };
        if (itemContainsBarPoint(appsBtn, px, py))
            return { kind: "menu", target: "apps", wsId: -1 };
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
        top: true
        left: true
        right: true
    }

    implicitHeight: barH
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: notchMode ? notchH : baseBarH
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: notchMode ? notchMask : null

    color: "transparent"

    Region {
        id: notchMask
        item: notchMaskBox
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
                    color: Theme.surface
                    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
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

        // Línea inferior sutil que se desvanece cuando un popout se acopla o en modo notch
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.isHud ? Theme.primary : Theme.outlineVariant
            opacity: (barWin.anyDockedOpen || barWin.hasPopupsHere || barWin.notchMode) ? 0.0 : (Theme.isHud ? 0.16 : 0.45)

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

        // =====================================================================
        // ZONA IZQUIERDA: [Notch] Workspaces · [Barra] Apps | Workspaces
        // =====================================================================
        Rectangle {
            id: leftIsland
            z: 5
            readonly property bool leftIslandActive: !barWin.notchMode && (barWin.isNotchAppsHere || barWin.overviewOpen)
            visible: !barWin.notchMode || barWin.monitorWorkspaces.length > 0
            anchors.verticalCenter: parent.verticalCenter
            x: barWin.notchMode ? (barFrame.notchTargetX + barWin.notchInnerPad) : 12
            height: barWin.pillH
            width: leftCluster.implicitWidth + barWin.pillInnerPad * 2
            radius: Theme.radiusFull
            color: Theme.isHud
                ? "transparent"
                : (leftIslandActive ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
            border.width: (!Theme.isHud && leftIslandActive) ? 1 : 0
            border.color: Qt.alpha(Theme.primary, 0.35)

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

                // Slot de Apps / Overview en modo barra
                Item {
                    id: barAppsSlot
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: appsBtn.targetWidth
                    height: appsBtn.targetHeight
                }

                // Separador entre Apps y Workspaces en modo barra
                Rectangle {
                    visible: !barWin.notchMode && barWin.monitorWorkspaces.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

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
                                width: Theme.isHud
                                    ? (isActive ? Math.max(32, wsLabel.implicitWidth + 16) : Math.max(26, wsLabel.implicitWidth + 12))
                                    : (isActive
                                        ? Math.max(36, wsLabel.implicitWidth + 18)
                                        : (hasWins ? Math.max(24, wsLabel.implicitWidth + 12) : 20))
                                radius: Theme.isHud ? 2 : (height / 2)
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
                                                : (hasWins ? Theme.surfaceContainerHigh : Qt.alpha(Theme.surfaceContainerHighest, 0.0)))))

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
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 12 : 14)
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
            }
        }

        // =====================================================================
        // ZONA CENTRAL UNIFICADA (Solo Notch): Apps | IA | Media | Reloj · Fecha | Sistema
        // =====================================================================
        Rectangle {
            id: centerIsland
            z: 5
            visible: barWin.notchMode
            anchors.verticalCenter: parent.verticalCenter
            x: barWin.notchMode
                ? (barFrame.notchTargetX + barWin.notchInnerPad + (barFrame.leftW > 0 ? (barFrame.leftW + barWin.notchGroupGap) : 0))
                : Math.round((barFrame.width - width) / 2)
            height: barWin.pillH
            width: centerCluster.implicitWidth + barWin.pillInnerPad * 2
            radius: Theme.radiusFull
            color: Theme.isHud
                ? "transparent"
                : (barWin.isDashboardHere
                    ? Theme.surfaceContainerHigh
                    : Theme.surfaceContainer)
            border.width: (!Theme.isHud && barWin.isDashboardHere) ? 1 : 0
            border.color: Qt.alpha(Theme.primary, 0.35)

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
                        parent: barWin.notchMode ? notchAppsSlot : barAppsSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: Theme.radiusFull
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchAppsHere && !barWin.overviewOpen && launcherM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.primary
                            opacity: (barWin.isNotchAppsHere || barWin.overviewOpen) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰀻"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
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
                        parent: barWin.notchMode ? notchAiSlot : barAiSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: Theme.radiusFull
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchAiHere && !barWin.aiActive && aiM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.tertiaryContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.tertiary, 0.45)
                            opacity: (!barWin.isNotchAiHere && barWin.aiActive) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.primary
                            opacity: barWin.isNotchAiHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰚩"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotchAiHere
                                ? Theme.fgOnPrimary
                                : (barWin.aiActive ? Theme.tertiary : Theme.fgMuted)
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
                        parent: barWin.notchMode ? notchMediaSlot : barMediaSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: 34
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: Theme.radiusFull
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchMediaHere && !barWin.mediaMuted && !barWin.mediaPlaying && mediaM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.errorContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.error, 0.45)
                            opacity: (!barWin.isNotchMediaHere && barWin.mediaMuted) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.secondaryContainer
                            border.width: 1
                            border.color: Qt.alpha(Theme.secondary, 0.45)
                            opacity: (!barWin.isNotchMediaHere && !barWin.mediaMuted && barWin.mediaPlaying) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.primary
                            opacity: barWin.isNotchMediaHere ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: barWin.mediaMuted ? "󰖁" : "󰎆"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotchMediaHere
                                ? Theme.fgOnPrimary
                                : (barWin.mediaMuted
                                    ? Theme.error
                                    : (barWin.mediaPlaying ? Theme.secondary : Theme.fgMuted))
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
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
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
                        parent: barWin.notchMode ? notchClockSlot : barClockSlot
                        x: 0
                        y: 0
                        readonly property int targetWidth: clockRow.implicitWidth + 26
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: Theme.radiusFull
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchDashHere && clkM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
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
                                    text: barWin.weatherGlyph
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(14)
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
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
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
                        parent: barWin.notchMode ? notchSysSlot : barSysSlot
                        x: 0
                        y: 0
                        visible: barWin.showTelemetry
                        readonly property int targetWidth: sysRow.implicitWidth + 18
                        readonly property int targetHeight: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                        width: targetWidth
                        height: targetHeight
                        radius: Theme.radiusFull
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
                            color: Theme.surfaceContainerHighest
                            opacity: (!barWin.anyDockedOpen && !barWin.isNotchSysHere && sysM.containsMouse) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusFull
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
        // ZONA DERECHA UNIFICADA:
        // [Notch] Apariencia | Notificaciones | Off
        // [Barra] Sistema | IA | Media | Apariencia | Notificaciones | Reloj · Fecha | Off
        // =====================================================================
        Rectangle {
            id: rightIsland
            z: 5
            readonly property bool rightIslandActive: barWin.isAppearanceHere
                || barWin.isNotifCenterHere
                || barWin.isPowerHere
                || (!barWin.notchMode && (barWin.isNotchAiHere || barWin.isNotchMediaHere || barWin.isNotchDashHere || barWin.isNotchSysHere))
            anchors.verticalCenter: parent.verticalCenter
            x: barWin.notchMode
                ? (barFrame.notchTargetX + barFrame.notchTargetW - barWin.notchInnerPad - width)
                : (barFrame.width - width - 12)
            height: barWin.pillH
            width: rightCluster.implicitWidth + barWin.pillInnerPad * 2
            radius: Theme.radiusFull
            color: Theme.isHud
                ? "transparent"
                : (rightIslandActive ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
            border.width: (!Theme.isHud && rightIslandActive) ? 1 : 0
            border.color: barWin.isPowerHere
                ? Qt.alpha(Theme.error, 0.45)
                : Qt.alpha(Theme.primary, 0.35)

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

                // Slot Sistema / Telemetría en modo barra
                Item {
                    id: barSysSlot
                    visible: !barWin.notchMode && barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: sysBtn.targetWidth
                    height: sysBtn.targetHeight
                }

                // Separador sutil de 1 px (Sistema | IA en modo barra)
                Rectangle {
                    visible: !barWin.notchMode && barWin.showTelemetry
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Slot Dev & IA en modo barra
                Item {
                    id: barAiSlot
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: aiBtn.targetWidth
                    height: aiBtn.targetHeight
                }

                // Separador sutil de 1 px (IA | Media en modo barra)
                Rectangle {
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Slot Multimedia en modo barra
                Item {
                    id: barMediaSlot
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: mediaBtn.targetWidth
                    height: mediaBtn.targetHeight
                }

                // Separador sutil de 1 px (Media | Apariencia en modo barra)
                Rectangle {
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Popout de Apariencia (clic izq) / Toggle inmediato Claro-Oscuro (clic der)
                Rectangle {
                    id: themeBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: 34
                    radius: Theme.radiusFull
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusFull
                        color: Theme.surfaceContainerHighest
                        opacity: (!barWin.anyDockedOpen && !barWin.isAppearanceHere && themeM.containsMouse) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusFull
                        color: Theme.primary
                        opacity: barWin.isAppearanceHere ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.isHud ? "󰍹" : (Theme.isDark ? "󰖔" : "󰖨")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(16)
                        color: barWin.isAppearanceHere
                            ? Theme.fgOnPrimary
                            : Theme.primary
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
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Notificaciones (clic izq.: Centro · clic der.: No Molestar)
                Rectangle {
                    id: notifBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: notifRow.implicitWidth + 20
                    radius: Theme.radiusFull
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusFull
                        color: Theme.surfaceContainerHighest
                        opacity: (!barWin.anyDockedOpen && !barWin.isNotifCenterHere && !barWin.dndEnabled && notifM.containsMouse) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusFull
                        color: Theme.errorContainer
                        opacity: (!barWin.isNotifCenterHere && barWin.dndEnabled) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusFull
                        color: Theme.primary
                        opacity: barWin.isNotifCenterHere ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        id: notifRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: barWin.dndEnabled
                                ? "󰂛"
                                : (barWin.notifCount > 0 ? "󰂚" : "󰂜")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: barWin.isNotifCenterHere
                                ? Theme.fgOnPrimary
                                : (barWin.dndEnabled
                                    ? Theme.fgOnErrorContainer
                                    : (barWin.notifCount > 0 ? Theme.primary : Theme.fgMuted))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: barWin.notifCount > 0 && !barWin.dndEnabled
                            text: String(barWin.notifCount)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: barWin.isNotifCenterHere ? Theme.fgOnPrimary : Theme.fg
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

                // Separador sutil de 1 px (Notificaciones | Reloj en modo barra)
                Rectangle {
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Slot Reloj / Dashboard en modo barra
                Item {
                    id: barClockSlot
                    visible: !barWin.notchMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: centerClock.targetWidth
                    height: centerClock.targetHeight
                }

                // Separador sutil de 1 px
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: Math.max(12, barWin.pillH - 14)
                    color: Qt.alpha(Theme.outlineVariant, 0.45)
                }

                // Botón Power / Cierre de sesión (tinte rojo + texto Off en modo barra; compacto en modo notch)
                Rectangle {
                    id: pwrBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.max(20, barWin.pillH - barWin.pillInnerPad * 2)
                    width: barWin.notchMode ? 34 : (pwrRow.implicitWidth + 20)
                    radius: Theme.radiusFull
                    color: barWin.isPowerHere
                        ? Theme.error
                        : (pwrM.containsMouse
                            ? Qt.alpha(Theme.error, Theme.isDark ? 0.34 : 0.24)
                            : Qt.alpha(Theme.error, Theme.isDark ? 0.16 : 0.12))
                    border.width: (barWin.isPowerHere || Theme.isHud) ? 0 : 1
                    border.color: Qt.alpha(Theme.error, pwrM.containsMouse ? 0.55 : 0.28)

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Row {
                        id: pwrRow
                        anchors.centerIn: parent
                        spacing: barWin.notchMode ? 0 : 5

                        Text {
                            text: "󰐥"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(barWin.notchMode ? 15 : 14)
                            color: barWin.isPowerHere ? Theme.fgOnError : Theme.error
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: !barWin.notchMode
                            text: Theme.isHud ? "PWR" : "Off"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.DemiBold
                            color: barWin.isPowerHere ? Theme.fgOnError : Theme.error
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
