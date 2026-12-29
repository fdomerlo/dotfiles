import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: popupWin

    required property bool panelOpen
    required property int workspaceId
    required property real anchorX
    property int barHeight: 42
    property int layoutTick: 0

    signal hoverChanged(bool hovered)
    signal workspaceSelected(int wsId)
    signal windowSelected(var toplevel)
    signal windowCloseRequested(var toplevel)
    signal emptyOrActiveDetected()

    property bool revealed: false
    property bool posAnimReady: false
    property string wallpaperPath: ""
    property var hoveredToplevel: null

    readonly property var hyprMonitor: Hyprland.monitorFor(screen)
    readonly property real monScale: (hyprMonitor && hyprMonitor.scale > 0) ? hyprMonitor.scale : 1.0
    readonly property int rawMonW: hyprMonitor ? hyprMonitor.width : (screen ? screen.width : 1920)
    readonly property int rawMonH: hyprMonitor ? hyprMonitor.height : (screen ? screen.height : 1080)
    readonly property int monTransform: (hyprMonitor && hyprMonitor.lastIpcObject && hyprMonitor.lastIpcObject.transform !== undefined)
        ? Number(hyprMonitor.lastIpcObject.transform)
        : 0
    readonly property bool monRotated: (monTransform % 2) === 1
    readonly property real logicalW: Math.max(1, (monRotated ? rawMonH : rawMonW) / monScale)
    readonly property real logicalH: Math.max(1, (monRotated ? rawMonW : rawMonH) / monScale)
    readonly property real monX: hyprMonitor ? hyprMonitor.x : 0
    readonly property real monY: hyprMonitor ? hyprMonitor.y : 0

    readonly property real scaleFactor: Math.min(320 / logicalW, 210 / logicalH)
    readonly property int canvasW: Math.max(120, Math.round(logicalW * scaleFactor))
    readonly property int canvasH: Math.max(90, Math.round(logicalH * scaleFactor))
    readonly property int cardInnerW: Math.max(240, canvasW) + 20

    readonly property var targetWorkspace: {
        void(Hyprland.workspaces.values);
        void(workspaceId);
        void(panelOpen);
        void(layoutTick);
        const vals = Hyprland.workspaces.values;
        if (!vals || workspaceId <= 0)
            return null;
        for (let i = 0; i < vals.length; i++) {
            const ws = vals[i];
            if (ws && Number(ws.id) === workspaceId)
                return ws;
        }
        return null;
    }

    readonly property bool isTargetActive: Boolean(
        (targetWorkspace && targetWorkspace.active)
        || (hyprMonitor && hyprMonitor.activeWorkspace && Number(hyprMonitor.activeWorkspace.id) === workspaceId)
    )

    readonly property var wsWindows: {
        void(Hyprland.toplevels.values);
        void(workspaceId);
        void(panelOpen);
        void(layoutTick);
        const out = [];
        const vals = Hyprland.toplevels.values;
        if (!vals || workspaceId <= 0)
            return out;
        for (let i = 0; i < vals.length; i++) {
            const t = vals[i];
            if (!t)
                continue;
            const ipc = t.lastIpcObject;
            const tWsId = (ipc && ipc.workspace && ipc.workspace.id !== undefined)
                ? Number(ipc.workspace.id)
                : (t.workspace ? Number(t.workspace.id) : -1);
            if (tWsId !== workspaceId)
                continue;
            if (ipc && (ipc.mapped === false || ipc.hidden === true))
                continue;
            out.push(t);
        }
        out.sort((a, b) => {
            const aIpc = a.lastIpcObject;
            const bIpc = b.lastIpcObject;
            const aFloat = Boolean(aIpc && aIpc.floating === true);
            const bFloat = Boolean(bIpc && bIpc.floating === true);
            if (aFloat !== bFloat)
                return aFloat ? 1 : -1;
            const aHist = (aIpc && aIpc.focusHistoryID !== undefined) ? Number(aIpc.focusHistoryID) : 9999;
            const bHist = (bIpc && bIpc.focusHistoryID !== undefined) ? Number(bIpc.focusHistoryID) : 9999;
            return bHist - aHist;
        });
        return out;
    }

    function resolveDesktopEntry(cls) {
        const raw = String(cls || "").trim();
        if (!raw)
            return null;
        if (DesktopEntries.heuristicLookup) {
            const h = DesktopEntries.heuristicLookup(raw);
            if (h)
                return h;
        }
        if (DesktopEntries.byId) {
            const direct = DesktopEntries.byId(raw) || DesktopEntries.byId(raw.toLowerCase());
            if (direct)
                return direct;
        }
        const rawLow = raw.toLowerCase();
        const apps = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        if (apps) {
            for (let i = 0; i < apps.length; i++) {
                const e = apps[i];
                if (!e)
                    continue;
                const eid = String(e.id || "").toLowerCase().replace(/\.desktop$/, "");
                const sc = String(e.startupClass || "").toLowerCase();
                const nm = String(e.name || "").toLowerCase();
                if (eid === rawLow || sc === rawLow || nm === rawLow)
                    return e;
            }
        }
        return null;
    }

    function friendlyAppName(cls, entry) {
        if (entry && entry.name)
            return String(entry.name);
        const raw = String(cls || "").trim();
        if (!raw)
            return "Ventana";
        let clean = raw;
        if (clean.indexOf(".") !== -1) {
            const parts = clean.split(".").filter(p => p.length > 0);
            if (parts.length > 0)
                clean = parts[parts.length - 1];
        }
        if (clean.length > 0 && clean === clean.toLowerCase())
            return clean.charAt(0).toUpperCase() + clean.slice(1);
        return clean;
    }

    function resolveAppIcon(cls, entry) {
        if (entry && entry.icon) {
            const p = Quickshell.iconPath(String(entry.icon), true);
            if (p)
                return p;
        }
        const raw = String(cls || "").trim();
        if (!raw)
            return "";
        return Quickshell.iconPath(raw, true) || Quickshell.iconPath(raw.toLowerCase(), true);
    }

    function parseWallpaperFile() {
        wallpaperPath = String(wallpaperFile.text() || "").trim();
    }

    function checkAutoClose() {
        if (panelOpen && (wsWindows.length === 0 || isTargetActive))
            emptyOrActiveDetected();
    }

    FileView {
        id: wallpaperFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hypr_current_wallpaper"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: popupWin.parseWallpaperFile()
        onFileChanged: reload()
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (popupWin.panelOpen)
                popupWin.revealed = true;
        }
    }

    Timer {
        id: posAnimTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (popupWin.panelOpen)
                popupWin.posAnimReady = true;
        }
    }

    Component.onCompleted: {
        parseWallpaperFile();
        if (panelOpen) {
            revealTimer.restart();
            posAnimTimer.restart();
            checkAutoClose();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            hoveredToplevel = null;
            revealTimer.restart();
            posAnimTimer.restart();
            checkAutoClose();
        } else {
            revealTimer.stop();
            posAnimTimer.stop();
            revealed = false;
            posAnimReady = false;
            hoveredToplevel = null;
        }
    }

    onWorkspaceIdChanged: {
        hoveredToplevel = null;
        checkAutoClose();
    }

    onWsWindowsChanged: checkAutoClose()
    onIsTargetActiveChanged: checkAutoClose()

    anchors {
        top: !Theme.isRetro
        bottom: Theme.isRetro
        left: true
        right: true
    }
    margins {
        top: Theme.isRetro ? 0 : (popupWin.barHeight + 8)
        bottom: Theme.isRetro ? (popupWin.barHeight + 14) : 0
    }

    implicitHeight: cardContainer.implicitHeight + 16

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-workspace-preview"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: (revealed && cardContainer.opacity > 0.01) ? cardMask : emptyMask

    color: "transparent"

    Region {
        id: emptyMask
    }

    Region {
        id: cardMask
        item: cardContainer
    }

    Item {
        id: cardContainer
        x: Math.max(12, Math.min(popupWin.width - width - 12, Math.round(popupWin.anchorX - width / 2)))
        y: popupWin.revealed ? 0 : -6
        width: popupWin.cardInnerW
        implicitHeight: cardCol.implicitHeight + 20
        height: implicitHeight
        opacity: popupWin.revealed ? 1.0 : 0.0

        Behavior on x {
            enabled: popupWin.posAnimReady
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecel
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecel
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }

        HoverHandler {
            id: cardHover
            onHoveredChanged: popupWin.hoverChanged(hovered)
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.surface
            radius: Theme.radiusLarge
            border.width: Theme.popoutBorderWidth
            border.color: Theme.popoutBorder
        }

        HudBrackets {
            anchors.fill: parent
            bracketColor: Theme.primary
            bracketOpacity: 0.48
            bracketSize: 8
        }

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // Encabezado compacto: clic cambia al workspace
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 26

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (popupWin.workspaceId > 0)
                            popupWin.workspaceSelected(popupWin.workspaceId);
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    readonly property bool hasHoveredWin: popupWin.hoveredToplevel !== null
                    readonly property string hoveredCls: hasHoveredWin
                        ? String((popupWin.hoveredToplevel.lastIpcObject && popupWin.hoveredToplevel.lastIpcObject.class) || "")
                        : ""
                    readonly property string hoveredFriendly: hasHoveredWin
                        ? popupWin.friendlyAppName(hoveredCls, popupWin.resolveDesktopEntry(hoveredCls))
                        : ""
                    readonly property string hoveredTitle: hasHoveredWin
                        ? String(popupWin.hoveredToplevel.title || "")
                        : ""

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: Math.max(24, wsBadgeText.implicitWidth + 12)
                        radius: Theme.radiusFull
                        color: (popupWin.targetWorkspace && popupWin.targetWorkspace.urgent)
                            ? Theme.error
                            : Theme.primaryContainer

                        Text {
                            id: wsBadgeText
                            anchors.centerIn: parent
                            text: popupWin.targetWorkspace
                                ? String(popupWin.targetWorkspace.name)
                                : String(popupWin.workspaceId)
                            color: (popupWin.targetWorkspace && popupWin.targetWorkspace.urgent)
                                ? Theme.fgOnError
                                : Theme.fgOnPrimaryContainer
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            font.bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (parent.hasHoveredWin) {
                                return parent.hoveredTitle
                                    ? (parent.hoveredFriendly + " · " + parent.hoveredTitle)
                                    : parent.hoveredFriendly;
                            }
                            const n = popupWin.wsWindows.length;
                            return n === 1 ? "1 ventana" : (n + " ventanas");
                        }
                        color: parent.hasHoveredWin ? Theme.fg : Theme.fgMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(12)
                        font.weight: parent.hasHoveredWin ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    Text {
                        text: parent.hasHoveredWin ? "Medio: cerrar" : "Clic"
                        color: Theme.fgSubtle
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                    }
                }
            }

            // Lienzo en miniatura fiel al layout real del workspace
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: popupWin.canvasW
                Layout.preferredHeight: popupWin.canvasH
                radius: Theme.radiusSmall
                color: Theme.surfaceContainerLowest
                border.width: 1
                border.color: Theme.outlineVariant
                clip: true

                Image {
                    anchors.fill: parent
                    source: popupWin.wallpaperPath ? ("file://" + popupWin.wallpaperPath) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(popupWin.canvasW, popupWin.canvasH)
                    opacity: Theme.isDark ? 0.55 : 0.75
                    visible: status === Image.Ready && popupWin.wallpaperPath !== ""
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (popupWin.workspaceId > 0)
                            popupWin.workspaceSelected(popupWin.workspaceId);
                    }
                }

                Repeater {
                    model: popupWin.wsWindows

                    delegate: Rectangle {
                        id: miniWin
                        required property var modelData
                        required property int index
                        readonly property var toplevel: modelData
                        readonly property var ipc: toplevel ? toplevel.lastIpcObject : null
                        readonly property bool isFloating: Boolean(ipc && ipc.floating === true)
                        readonly property bool isUrgent: Boolean(toplevel && toplevel.urgent)
                        readonly property string appClass: String((ipc && ipc.class) || "")
                        readonly property var desktopEntry: popupWin.resolveDesktopEntry(appClass)
                        readonly property string appIconSource: popupWin.resolveAppIcon(appClass, desktopEntry)
                        readonly property bool isHovered: winMouse.containsMouse

                        readonly property real rawWinX: ((ipc && ipc.at && ipc.at.length >= 2) ? Number(ipc.at[0]) : popupWin.monX) - popupWin.monX
                        readonly property real rawWinY: ((ipc && ipc.at && ipc.at.length >= 2) ? Number(ipc.at[1]) : popupWin.monY) - popupWin.monY
                        readonly property real rawWinW: (ipc && ipc.size && ipc.size.length >= 2) ? Number(ipc.size[0]) : popupWin.logicalW
                        readonly property real rawWinH: (ipc && ipc.size && ipc.size.length >= 2) ? Number(ipc.size[1]) : popupWin.logicalH

                        readonly property int scaledW: Math.max(18, Math.min(popupWin.canvasW, Math.round(rawWinW * popupWin.scaleFactor)))
                        readonly property int scaledH: Math.max(14, Math.min(popupWin.canvasH, Math.round(rawWinH * popupWin.scaleFactor)))

                        x: Math.max(0, Math.min(popupWin.canvasW - scaledW, Math.round(rawWinX * popupWin.scaleFactor)))
                        y: Math.max(0, Math.min(popupWin.canvasH - scaledH, Math.round(rawWinY * popupWin.scaleFactor)))
                        width: scaledW
                        height: scaledH
                        z: isHovered ? 200 : ((isFloating ? 100 : 0) + index)

                        radius: 5
                        clip: true
                        color: Theme.surfaceContainer
                        border.width: (isHovered || isUrgent) ? 2 : 1
                        border.color: isUrgent
                            ? Theme.error
                            : (isHovered ? Theme.primary : Theme.outline)

                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: (popupWin.panelOpen && miniWin.toplevel) ? miniWin.toplevel.wayland : null
                            live: false
                            paintCursor: false
                            constraintSize: Qt.size(Math.max(1, Math.round(width)), Math.max(1, Math.round(height)))
                            visible: popupWin.panelOpen && miniWin.toplevel && miniWin.toplevel.wayland !== null
                        }

                        // Badge compacto con el ícono de la aplicación
                        Rectangle {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.margins: 4
                            width: 18
                            height: 18
                            radius: 5
                            color: Qt.alpha(Theme.surface, 0.85)
                            border.width: 1
                            border.color: Qt.alpha(Theme.outlineVariant, 0.7)
                            visible: miniWin.width >= 44 && miniWin.height >= 34 && miniWin.toplevel && miniWin.toplevel.wayland !== null

                            Image {
                                id: cornerIcon
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                source: miniWin.appIconSource
                                sourceSize.width: 12
                                sourceSize.height: 12
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                visible: status === Image.Ready && miniWin.appIconSource !== ""
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !cornerIcon.visible
                                text: "󰖯"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(10)
                            }
                        }

                        // Respaldo centrado si aún no hay handle Wayland
                        Item {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            visible: !miniWin.toplevel || !miniWin.toplevel.wayland

                            Image {
                                id: fallbackIcon
                                anchors.fill: parent
                                source: miniWin.appIconSource
                                sourceSize.width: 18
                                sourceSize.height: 18
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                visible: status === Image.Ready && miniWin.appIconSource !== ""
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !fallbackIcon.visible
                                text: "󰖯"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(13)
                            }
                        }

                        MouseArea {
                            id: winMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: {
                                if (containsMouse) {
                                    popupWin.hoveredToplevel = miniWin.toplevel;
                                } else if (popupWin.hoveredToplevel === miniWin.toplevel) {
                                    popupWin.hoveredToplevel = null;
                                }
                            }
                            onClicked: mouse => {
                                mouse.accepted = true;
                                if (mouse.button === Qt.MiddleButton)
                                    popupWin.windowCloseRequested(miniWin.toplevel);
                                else if (mouse.button === Qt.LeftButton)
                                    popupWin.windowSelected(miniWin.toplevel);
                            }
                        }
                    }
                }
            }
        }
    }
}
