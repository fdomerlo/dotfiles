import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: win

    required property bool overviewOpen
    required property string searchQuery
    required property int selectedWorkspaceId
    required property bool tabNavigated
    required property bool isFocusedOverviewScreen
    property int barHeight: 40
    property bool notchMode: false

    signal searchUpdated(string text)
    signal closeRequested()
    signal cycleWorkspaceRequested(int delta)
    signal windowSelected(var toplevel)
    signal workspaceSelected(int wsId)
    signal windowActionRequested(string action, var toplevel)
    signal moveWindowToWorkspaceRequested(var toplevel, int wsId)

    // Estado local de vista, navegación por teclado y animación
    property bool revealed: false
    property string viewMode: "workspaces"   // "workspaces" | "recent"
    property bool showEmpty: true
    property int selectedWindowIndex: -1
    property var draggingToplevel: null

    readonly property var hyprMonitor: Hyprland.monitorFor(screen)
    readonly property bool isFocusedMonitor: {
        if (Hyprland.focusedMonitor && hyprMonitor)
            return Hyprland.focusedMonitor.name === hyprMonitor.name;
        return isFocusedOverviewScreen;
    }

    readonly property int monitorCount: Hyprland.monitors ? (Hyprland.monitors.values || []).length : 1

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

    function isWindowFloating(toplevel) {
        return Boolean(toplevel && toplevel.lastIpcObject && toplevel.lastIpcObject.floating);
    }

    function isWindowMaximized(toplevel) {
        if (!toplevel || !toplevel.lastIpcObject)
            return false;
        const fs = toplevel.lastIpcObject.fullscreen;
        return typeof fs === "number" ? fs > 0 : Boolean(fs);
    }

    function isWindowPinned(toplevel) {
        return Boolean(toplevel && toplevel.lastIpcObject && toplevel.lastIpcObject.pinned);
    }

    function isWindowOnCurrentWs(toplevel) {
        if (!toplevel || !toplevel.workspace || !Hyprland.focusedMonitor || !Hyprland.focusedMonitor.activeWorkspace)
            return false;
        return toplevel.workspace.id === Hyprland.focusedMonitor.activeWorkspace.id;
    }

    readonly property var monitorWorkspaces: {
        void(Hyprland.workspaces.values);
        void(overviewOpen);
        const list = [];
        const vals = Hyprland.workspaces.values;
        if (!vals || !hyprMonitor)
            return list;
        for (let i = 0; i < vals.length; i++) {
            const ws = vals[i];
            if (!ws || ws.id <= 0)
                continue;
            if (ws.monitor && ws.monitor.name === hyprMonitor.name) {
                list.push(ws);
            }
        }
        list.sort((a, b) => a.id - b.id);
        return list;
    }

    function matchesQuery(toplevel) {
        const q = searchQuery.trim().toLowerCase();
        if (!q)
            return true;
        const title = String(toplevel.title || "").toLowerCase();
        const cls = String((toplevel.lastIpcObject && toplevel.lastIpcObject.class) || "");
        const clsLow = cls.toLowerCase();
        const friendly = friendlyAppName(cls, resolveDesktopEntry(cls)).toLowerCase();
        return title.indexOf(q) !== -1 || clsLow.indexOf(q) !== -1 || friendly.indexOf(q) !== -1;
    }

    function windowsForWorkspace(wsId) {
        void(Hyprland.toplevels.values);
        void(overviewOpen);
        void(searchQuery);
        const out = [];
        const vals = Hyprland.toplevels.values;
        if (!vals)
            return out;
        for (let i = 0; i < vals.length; i++) {
            const t = vals[i];
            if (!t || !t.workspace || t.workspace.id !== wsId)
                continue;
            if (matchesQuery(t)) {
                out.push(t);
            }
        }
        return out;
    }

    readonly property var visibleWorkspaces: {
        void(Hyprland.toplevels.values);
        void(searchQuery);
        if (showEmpty)
            return monitorWorkspaces;
        const out = [];
        for (let i = 0; i < monitorWorkspaces.length; i++) {
            const ws = monitorWorkspaces[i];
            if (windowsForWorkspace(ws.id).length > 0)
                out.push(ws);
        }
        return out.length > 0 ? out : monitorWorkspaces;
    }

    readonly property var emptyWorkspaceIds: {
        void(Hyprland.toplevels.values);
        void(searchQuery);
        const out = [];
        for (let i = 0; i < monitorWorkspaces.length; i++) {
            const ws = monitorWorkspaces[i];
            if (windowsForWorkspace(ws.id).length === 0)
                out.push(ws);
        }
        return out;
    }

    readonly property var flatWindows: {
        void(Hyprland.toplevels.values);
        void(overviewOpen);
        void(searchQuery);
        const out = [];
        const vals = Hyprland.toplevels.values;
        if (!vals)
            return out;
        for (let i = 0; i < vals.length; i++) {
            const t = vals[i];
            if (!t || !t.workspace)
                continue;
            if (matchesQuery(t))
                out.push(t);
        }
        if (viewMode === "recent") {
            out.sort((a, b) => {
                const fa = (a.lastIpcObject && typeof a.lastIpcObject.focusHistoryID === "number") ? a.lastIpcObject.focusHistoryID : 9999;
                const fb = (b.lastIpcObject && typeof b.lastIpcObject.focusHistoryID === "number") ? b.lastIpcObject.focusHistoryID : 9999;
                return fa - fb;
            });
        } else {
            out.sort((a, b) => {
                const wa = a.workspace ? a.workspace.id : 9999;
                const wb = b.workspace ? b.workspace.id : 9999;
                if (wa !== wb)
                    return wa - wb;
                const fa = (a.lastIpcObject && typeof a.lastIpcObject.focusHistoryID === "number") ? a.lastIpcObject.focusHistoryID : 9999;
                const fb = (b.lastIpcObject && typeof b.lastIpcObject.focusHistoryID === "number") ? b.lastIpcObject.focusHistoryID : 9999;
                return fa - fb;
            });
        }
        return out;
    }

    readonly property int gridColumns: {
        const n = viewMode === "recent" ? flatWindows.length : visibleWorkspaces.length;
        if (n <= 1)
            return 1;
        if (n <= 4)
            return 2;
        if (n <= 6)
            return win.width >= 1200 ? 3 : 2;
        return win.width >= 1600 ? 4 : (win.width >= 1200 ? 3 : 2);
    }

    function currentTargetWindow() {
        if (flatWindows.length === 0)
            return null;
        if (selectedWindowIndex >= 0 && selectedWindowIndex < flatWindows.length)
            return flatWindows[selectedWindowIndex];
        if (searchQuery.trim().length > 0)
            return flatWindows[0];
        return null;
    }

    function moveWindowSelection(delta) {
        const n = flatWindows.length;
        if (n === 0) {
            selectedWindowIndex = -1;
            return;
        }
        if (selectedWindowIndex < 0)
            selectedWindowIndex = delta > 0 ? 0 : (n - 1);
        else
            selectedWindowIndex = (selectedWindowIndex + delta + n) % n;
    }

    function confirmSelection() {
        const target = currentTargetWindow();
        if (target && (!win.tabNavigated || win.viewMode === "recent")) {
            win.windowSelected(target);
            return;
        }
        if (win.selectedWorkspaceId > 0) {
            win.workspaceSelected(win.selectedWorkspaceId);
        } else {
            win.closeRequested();
        }
    }

    function handleKey(event) {
        const ctrl = Boolean(event.modifiers & Qt.ControlModifier);
        const alt = Boolean(event.modifiers & Qt.AltModifier);

        if (ctrl && event.key === Qt.Key_X) {
            const w = currentTargetWindow();
            if (w) {
                win.windowActionRequested("close", w);
                event.accepted = true;
            }
            return;
        }
        if (alt && event.key === Qt.Key_W) {
            win.viewMode = (win.viewMode === "workspaces") ? "recent" : "workspaces";
            win.selectedWindowIndex = -1;
            event.accepted = true;
            return;
        }
        if (alt && event.key === Qt.Key_E) {
            win.showEmpty = !win.showEmpty;
            event.accepted = true;
            return;
        }
        if (alt && event.key === Qt.Key_M) {
            const w = currentTargetWindow();
            if (w) {
                win.windowActionRequested("float", w);
                event.accepted = true;
            }
            return;
        }
        if (alt && event.key === Qt.Key_X) {
            const w = currentTargetWindow();
            if (w) {
                win.windowActionRequested("maximize", w);
                event.accepted = true;
            }
            return;
        }
        if (alt && event.key === Qt.Key_T) {
            const w = currentTargetWindow();
            if (w) {
                win.windowActionRequested("bring", w);
                event.accepted = true;
            }
            return;
        }
        if (alt && event.key === Qt.Key_N) {
            const w = currentTargetWindow();
            if (w) {
                win.windowActionRequested("nextMonitor", w);
                event.accepted = true;
            }
            return;
        }
        if (alt && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            win.workspaceSelected(event.key - Qt.Key_0);
            event.accepted = true;
            return;
        }
        if (!searchInput.text && event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !ctrl && !alt) {
            win.workspaceSelected(event.key - Qt.Key_0);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            moveWindowSelection(1);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            moveWindowSelection(-1);
            event.accepted = true;
            return;
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-overview"
    WlrLayershell.keyboardFocus: (overviewOpen && isFocusedMonitor)
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    color: "transparent"

    Timer {
        id: focusTimer
        interval: 20
        repeat: false
        onTriggered: {
            if (win.overviewOpen && win.isFocusedMonitor)
                searchInput.forceActiveFocus();
        }
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (win.overviewOpen)
                win.revealed = true;
        }
    }

    onOverviewOpenChanged: {
        if (overviewOpen) {
            selectedWindowIndex = -1;
            draggingToplevel = null;
            if (isFocusedMonitor) {
                searchInput.text = "";
                searchInput.forceActiveFocus();
                focusTimer.restart();
            }
            revealTimer.restart();
        } else {
            revealTimer.stop();
            revealed = false;
            draggingToplevel = null;
        }
    }

    onIsFocusedMonitorChanged: {
        if (overviewOpen && isFocusedMonitor) {
            searchInput.forceActiveFocus();
            focusTimer.restart();
        }
    }

    onSearchQueryChanged: {
        selectedWindowIndex = searchQuery.trim().length > 0 && flatWindows.length > 0 ? 0 : -1;
    }

    Component.onCompleted: {
        if (overviewOpen) {
            if (isFocusedMonitor) {
                searchInput.text = "";
                searchInput.forceActiveFocus();
                focusTimer.restart();
            }
            revealTimer.restart();
        }
    }

    Item {
        id: ovRoot
        anchors.fill: parent
        opacity: win.revealed ? 1.0 : 0.0
        scale: win.revealed ? 1.0 : 0.985

        Behavior on opacity {
            NumberAnimation {
                duration: win.revealed ? Theme.animFast : Theme.animClose
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: win.revealed ? Theme.animNormal : Theme.animClose
                easing.type: Easing.BezierSpline
                easing.bezierCurve: win.revealed ? Theme.curveDecel : Theme.curveAccel
            }
        }

        // Oscurecimiento suave del fondo respetando la barra (o el notch visible)
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: win.notchMode ? 0 : win.barHeight
            color: Theme.dimAround
        }

        // Línea cyan inferior solo en modo barra completa (en modo notch se respeta el notch intacto)
        Rectangle {
            visible: !win.notchMode
            anchors.left: parent.left
            anchors.right: parent.right
            y: win.barHeight - 2
            height: 2
            color: Theme.activeBorder
        }

        MouseArea {
            anchors.fill: parent
            enabled: win.overviewOpen
            onClicked: win.closeRequested()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: win.barHeight + 20
            anchors.bottomMargin: 22
            anchors.leftMargin: 32
            anchors.rightMargin: 32
            spacing: 14

            // Barra superior: buscador + toggles de vista
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: win.isFocusedMonitor
                    Layout.preferredWidth: Math.min(540, win.width * 0.48)
                    Layout.preferredHeight: 44
                    color: Theme.surfacePopout
                    radius: Theme.radiusLarge
                    border.width: (Theme.isHud || Theme.isRetro) ? 1 : 2
                    border.color: Theme.isHud ? Theme.hudRim : (Theme.isRetro ? Theme.outline : Theme.activeBorder)
                    clip: true

                    Rectangle {
                        visible: Theme.isHud
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 2
                        color: Theme.hudAmber
                    }

                    HudBrackets {
                        anchors.fill: parent
                        bracketColor: Theme.hudAmber
                        bracketOpacity: 0.62
                        bracketSize: 7
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: searchInput.forceActiveFocus()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            visible: !Theme.isRetro
                            text: Theme.isHud ? ">_" : "󰍉"
                            color: Theme.isHud ? Theme.hudAmber : Theme.accent
                            font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                            font.pixelSize: Theme.fs(Theme.isHud ? 13 : 15)
                            font.weight: Theme.isHud ? Font.Bold : Font.Normal
                        }

                        RetroIcon {
                            name: "search"
                            iconSize: Theme.fs(14)
                            color: Theme.accent
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.textBright
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            clip: true
                            selectByMouse: true
                            activeFocusOnTab: false
                            verticalAlignment: TextInput.AlignVCenter

                            onTextChanged: {
                                if (win.isFocusedMonitor && win.overviewOpen && text !== win.searchQuery) {
                                    win.searchUpdated(text);
                                }
                            }

                            Keys.onEscapePressed: win.closeRequested()
                            Keys.onReturnPressed: win.confirmSelection()
                            Keys.onEnterPressed: win.confirmSelection()
                            Keys.onTabPressed: event => {
                                event.accepted = true;
                                win.cycleWorkspaceRequested((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                            }
                            Keys.onBacktabPressed: event => {
                                event.accepted = true;
                                win.cycleWorkspaceRequested(-1);
                            }
                            Keys.onPressed: event => win.handleKey(event)

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: Theme.isHud
                                    ? "QUERY // APPS · WINDOWS · WORKSPACES..."
                                    : "Buscar ventana... (flechas · Enter · Tab · Esc)"
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(12)
                                elide: Text.ElideRight
                                visible: !searchInput.text
                            }
                        }
                    }
                }

                // Toggle Workspaces / Recientes
                Rectangle {
                    visible: win.isFocusedMonitor
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: vmRow.implicitWidth + 20
                    radius: Theme.radiusMedium
                    color: vmMa.containsMouse ? Theme.primaryContainer : Theme.surface
                    border.width: 1
                    border.color: win.viewMode === "recent" ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        id: vmRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: win.viewMode === "recent" ? "󰋚" : "󰕰"
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                        }
                        Text {
                            text: win.viewMode === "recent" ? "Recientes" : "Workspaces"
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: vmMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            win.viewMode = (win.viewMode === "workspaces") ? "recent" : "workspaces";
                            win.selectedWindowIndex = -1;
                        }
                    }
                }

                // Toggle Mostrar/ocultar vacíos
                Rectangle {
                    visible: win.isFocusedMonitor && win.viewMode === "workspaces"
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: empRow.implicitWidth + 20
                    radius: Theme.radiusMedium
                    color: empMa.containsMouse ? Theme.primaryContainer : Theme.surface
                    border.width: 1
                    border.color: !win.showEmpty ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        id: empRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: win.showEmpty ? "󰈈" : "󰈉"
                            color: win.showEmpty ? Theme.fgSubtle : Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                        }
                        Text {
                            text: win.showEmpty ? "Vacíos: sí" : "Compacto"
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: empMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.showEmpty = !win.showEmpty
                    }
                }

                Rectangle {
                    visible: !win.isFocusedMonitor
                    Layout.preferredHeight: 36
                    Layout.preferredWidth: monLabel.implicitWidth + 28
                    color: Theme.surfacePopout
                    radius: Theme.radiusLarge
                    border.width: 1
                    border.color: Theme.isHud ? Theme.hudRim : Theme.outlineVariant

                    HudBrackets {
                        anchors.fill: parent
                        bracketColor: Theme.primary
                        bracketOpacity: 0.45
                        bracketSize: 6
                    }

                    Text {
                        id: monLabel
                        anchors.centerIn: parent
                        text: win.hyprMonitor ? win.hyprMonitor.name : ""
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(13)
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }
            }

            // Chips rápidos de workspaces vacíos cuando el modo compacto está activo
            Flow {
                visible: win.viewMode === "workspaces" && !win.showEmpty && win.emptyWorkspaceIds.length > 0
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Libres:"
                    color: Theme.fgSubtle
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fs(11)
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                }

                Repeater {
                    model: win.emptyWorkspaceIds
                    Rectangle {
                        id: freeWsChip
                        required property var modelData
                        height: 24
                        width: freeWsLbl.implicitWidth + 16
                        radius: Theme.radiusSmall
                        color: freeWsDrop.containsDrag || freeWsMa.containsMouse ? Theme.primaryContainer : Theme.surface
                        border.width: 1
                        border.color: freeWsDrop.containsDrag ? Theme.activeBorder : Theme.outlineVariant

                        Text {
                            id: freeWsLbl
                            anchors.centerIn: parent
                            text: "WS " + freeWsChip.modelData.name
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                        }

                        DropArea {
                            id: freeWsDrop
                            anchors.fill: parent
                            onDropped: drop => {
                                if (win.draggingToplevel) {
                                    win.moveWindowToWorkspaceRequested(win.draggingToplevel, freeWsChip.modelData.id);
                                    win.draggingToplevel = null;
                                }
                                drop.accept();
                            }
                        }

                        MouseArea {
                            id: freeWsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.workspaceSelected(freeWsChip.modelData.id)
                        }
                    }
                }
            }

            // =================================================================
            // MODO RECIENTES (grilla plana ordenada por foco reciente)
            // =================================================================
            GridLayout {
                visible: win.viewMode === "recent"
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: win.gridColumns
                columnSpacing: 14
                rowSpacing: 14

                Repeater {
                    model: win.viewMode === "recent" ? win.flatWindows : []

                    delegate: Rectangle {
                        id: recCard
                        required property var modelData
                        required property int index
                        readonly property var toplevel: modelData
                        readonly property string appClass: String((toplevel.lastIpcObject && toplevel.lastIpcObject.class) || "")
                        readonly property var desktopEntry: win.resolveDesktopEntry(appClass)
                        readonly property string appDisplayName: win.friendlyAppName(appClass, desktopEntry)
                        readonly property string appIconSource: win.resolveAppIcon(appClass, desktopEntry)
                        readonly property bool isKeySel: win.selectedWindowIndex === index

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: recHover.containsMouse ? Theme.cardHoverBg : Theme.surface
                        radius: Theme.radiusLarge
                        border.width: (recHover.containsMouse || isKeySel || toplevel.activated) ? 2 : 1
                        border.color: toplevel.urgent
                            ? Theme.error
                            : ((recHover.containsMouse || isKeySel || toplevel.activated) ? Theme.activeBorder : Theme.outlineVariant)
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            Item {
                                id: recPreviewBox
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                ScreencopyView {
                                    anchors.centerIn: parent
                                    captureSource: (win.overviewOpen && recCard.toplevel) ? recCard.toplevel.wayland : null
                                    live: false
                                    paintCursor: false
                                    constraintSize: Qt.size(Math.max(1, recPreviewBox.width), Math.max(1, recPreviewBox.height))
                                    readonly property real srcAspect: (sourceSize.width > 0 && sourceSize.height > 0)
                                        ? (sourceSize.width / sourceSize.height)
                                        : (recPreviewBox.width / Math.max(1, recPreviewBox.height))
                                    readonly property real boxAspect: recPreviewBox.width / Math.max(1, recPreviewBox.height)
                                    width: srcAspect >= boxAspect ? recPreviewBox.width : Math.round(recPreviewBox.height * srcAspect)
                                    height: srcAspect >= boxAspect ? Math.round(recPreviewBox.width / Math.max(0.01, srcAspect)) : recPreviewBox.height
                                    visible: win.overviewOpen && recCard.toplevel.wayland !== null
                                }

                                // Badges de estado (esquina superior izquierda)
                                Row {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 4
                                    spacing: 4

                                    Rectangle {
                                        height: 18
                                        width: wsTagLbl.implicitWidth + 10
                                        radius: Theme.radiusSmall
                                        color: Theme.primaryContainer
                                        Text {
                                            id: wsTagLbl
                                            anchors.centerIn: parent
                                            text: recCard.toplevel.workspace ? ("WS " + recCard.toplevel.workspace.name) : "WS"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(9)
                                            font.weight: Font.Bold
                                            color: Theme.fgOnPrimaryContainer
                                        }
                                    }
                                    Rectangle {
                                        visible: win.isWindowFloating(recCard.toplevel)
                                        height: 18; width: 46; radius: Theme.radiusSmall; color: Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "Flotante"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.fg }
                                    }
                                    Rectangle {
                                        visible: win.isWindowMaximized(recCard.toplevel)
                                        height: 18; width: 32; radius: Theme.radiusSmall; color: Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "Max"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.fg }
                                    }
                                    Rectangle {
                                        visible: win.isWindowPinned(recCard.toplevel)
                                        height: 18; width: 28; radius: Theme.radiusSmall; color: Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "Pin"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.primary }
                                    }
                                }

                                // Acciones rápidas al hover (esquina superior derecha)
                                Row {
                                    visible: recHover.containsMouse || rBrMa.containsMouse || rFlMa.containsMouse || rClMa.containsMouse
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    spacing: 4
                                    z: 5

                                    Rectangle {
                                        visible: !win.isWindowOnCurrentWs(recCard.toplevel)
                                        width: 22; height: 22; radius: Theme.radiusSmall
                                        color: rBrMa.containsMouse ? Theme.primary : Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "󰐕"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: rBrMa.containsMouse ? Theme.fgOnPrimary : Theme.fg }
                                        MouseArea { id: rBrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("bring", recCard.toplevel); } }
                                    }
                                    Rectangle {
                                        width: 22; height: 22; radius: Theme.radiusSmall
                                        color: rFlMa.containsMouse ? Theme.primary : Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "󰖲"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: rFlMa.containsMouse ? Theme.fgOnPrimary : Theme.fg }
                                        MouseArea { id: rFlMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("float", recCard.toplevel); } }
                                    }
                                    Rectangle {
                                        width: 22; height: 22; radius: Theme.radiusSmall
                                        color: rClMa.containsMouse ? Theme.error : Theme.surfaceContainerHigh
                                        Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: rClMa.containsMouse ? "#ffffff" : Theme.error }
                                        MouseArea { id: rClMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("close", recCard.toplevel); } }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                color: Theme.surfaceContainerLow
                                radius: Theme.radiusSmall

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Image {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        source: recCard.appIconSource
                                        sourceSize.width: 16
                                        sourceSize.height: 16
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        visible: status === Image.Ready && recCard.appIconSource !== ""
                                    }

                                    Text {
                                        Layout.maximumWidth: 130
                                        elide: Text.ElideRight
                                        text: recCard.appDisplayName
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: Font.DemiBold
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: recCard.toplevel.title || ""
                                        color: Theme.fgMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: recHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            z: -1
                            onClicked: mouse => {
                                mouse.accepted = true;
                                win.windowSelected(recCard.toplevel);
                            }
                        }
                    }
                }
            }

            // =================================================================
            // MODO WORKSPACES (con Drag & Drop entre workspaces)
            // =================================================================
            GridLayout {
                visible: win.viewMode === "workspaces"
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: win.gridColumns
                columnSpacing: 16
                rowSpacing: 16

                Repeater {
                    model: win.visibleWorkspaces

                    delegate: Rectangle {
                        id: wsCard
                        required property var modelData
                        readonly property var ws: modelData
                        readonly property var wsWindows: win.windowsForWorkspace(ws.id)
                        readonly property bool isCurrentWs: Boolean(
                            win.hyprMonitor && win.hyprMonitor.activeWorkspace && win.hyprMonitor.activeWorkspace.id === ws.id
                        )
                        readonly property bool isSelectedWs: win.selectedWorkspaceId > 0 && ws.id === win.selectedWorkspaceId

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: wsDrop.containsDrag
                            ? Theme.primaryContainer
                            : ((isSelectedWs && win.tabNavigated) ? Theme.surfaceContainerHigh : Theme.surface)
                        radius: Theme.radiusLarge
                        border.width: (wsDrop.containsDrag || isSelectedWs || wsHover.containsMouse || isCurrentWs) ? 2 : 1
                        border.color: wsDrop.containsDrag
                            ? Theme.activeBorder
                            : (ws.urgent
                                ? Theme.error
                                : ((isSelectedWs || wsHover.containsMouse)
                                    ? Theme.activeBorder
                                    : (isCurrentWs ? Theme.primary : Theme.outlineVariant)))

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        DropArea {
                            id: wsDrop
                            anchors.fill: parent
                            onDropped: drop => {
                                if (win.draggingToplevel) {
                                    win.moveWindowToWorkspaceRequested(win.draggingToplevel, wsCard.ws.id);
                                    win.draggingToplevel = null;
                                }
                                drop.accept();
                            }
                        }

                        MouseArea {
                            id: wsHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.workspaceSelected(ws.id)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 28
                                    height: 24
                                    radius: Theme.cardRadius
                                    color: (wsCard.isCurrentWs || wsCard.isSelectedWs) ? Theme.accent : Theme.cardBg
                                    border.width: Theme.borderWidth
                                    border.color: (wsCard.isCurrentWs || wsCard.isSelectedWs) ? Theme.accent : Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: ws.name
                                        color: (wsCard.isCurrentWs || wsCard.isSelectedWs) ? Theme.accentText : Theme.textBright
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        font.bold: true
                                    }
                                }

                                Text {
                                    text: wsDrop.containsDrag
                                        ? "Soltar para mover aquí"
                                        : (wsWindows.length === 0
                                            ? "Vacío"
                                            : (wsWindows.length === 1 ? "1 ventana" : wsWindows.length + " ventanas"))
                                    color: wsDrop.containsDrag ? Theme.fgOnPrimaryContainer : Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    visible: wsCard.isSelectedWs && win.tabNavigated
                                    width: enterHint.implicitWidth + 12
                                    height: 22
                                    radius: Theme.cardRadius
                                    color: Theme.cardBg
                                    border.width: Theme.borderWidth
                                    border.color: Theme.activeBorder

                                    Text {
                                        id: enterHint
                                        anchors.centerIn: parent
                                        text: "Enter ↵"
                                        color: Theme.activeBorder
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.bold: true
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.centerIn: parent
                                    visible: wsWindows.length === 0 && win.searchQuery.trim().length > 0
                                    text: "Sin coincidencias"
                                    color: Theme.fgSubtle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                }

                                Column {
                                    anchors.centerIn: parent
                                    visible: wsWindows.length === 0 && win.searchQuery.trim().length === 0
                                    spacing: 8

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 34
                                        height: 34
                                        radius: 17
                                        color: (wsHover.containsMouse || wsCard.isSelectedWs) ? Theme.primaryContainer : Theme.surfaceContainer
                                        opacity: (wsHover.containsMouse || wsCard.isSelectedWs) ? 1.0 : 0.45

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰐕"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(16)
                                            color: (wsHover.containsMouse || wsCard.isSelectedWs) ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                        }
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "Clic para ir al workspace " + ws.name
                                        color: Theme.fgMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        opacity: (wsHover.containsMouse || wsCard.isSelectedWs) ? 1.0 : 0.0
                                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                                    }
                                }

                                GridLayout {
                                    anchors.fill: parent
                                    visible: wsWindows.length > 0
                                    columns: wsWindows.length <= 1 ? 1 : (wsWindows.length <= 4 ? 2 : 3)
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: wsWindows

                                        delegate: Rectangle {
                                            id: clientCard
                                            required property var modelData
                                            readonly property var toplevel: modelData
                                            readonly property string appClass: String(
                                                (toplevel.lastIpcObject && toplevel.lastIpcObject.class) || ""
                                            )
                                            readonly property var desktopEntry: win.resolveDesktopEntry(appClass)
                                            readonly property string appDisplayName: win.friendlyAppName(appClass, desktopEntry)
                                            readonly property string appIconSource: win.resolveAppIcon(appClass, desktopEntry)
                                            readonly property bool isKeySel: {
                                                const cur = win.currentTargetWindow();
                                                return Boolean(cur && toplevel && cur.address === toplevel.address);
                                            }

                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            color: clientHover.containsMouse ? Theme.cardHoverBg : Theme.cardBg
                                            radius: Theme.cardRadius
                                            border.width: (clientHover.containsMouse || isKeySel || toplevel.activated) ? 2 : Theme.borderWidth
                                            border.color: toplevel.urgent
                                                ? Theme.urgent
                                                : (clientHover.containsMouse || isKeySel || toplevel.activated ? Theme.activeBorder : Theme.border)
                                            clip: true
                                            opacity: clientDrag.active ? 0.55 : 1.0

                                            Drag.active: clientDrag.active
                                            Drag.source: clientCard
                                            Drag.hotSpot.x: width / 2
                                            Drag.hotSpot.y: height / 2

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 6

                                                Item {
                                                    id: previewBox
                                                    Layout.fillWidth: true
                                                    Layout.fillHeight: true

                                                    ScreencopyView {
                                                        anchors.centerIn: parent
                                                        captureSource: (win.overviewOpen && clientCard.toplevel) ? clientCard.toplevel.wayland : null
                                                        live: false
                                                        paintCursor: false
                                                        constraintSize: Qt.size(Math.max(1, previewBox.width), Math.max(1, previewBox.height))
                                                        readonly property real srcAspect: (sourceSize.width > 0 && sourceSize.height > 0)
                                                            ? (sourceSize.width / sourceSize.height)
                                                            : (previewBox.width / Math.max(1, previewBox.height))
                                                        readonly property real boxAspect: previewBox.width / Math.max(1, previewBox.height)
                                                        width: srcAspect >= boxAspect
                                                            ? previewBox.width
                                                            : Math.round(previewBox.height * srcAspect)
                                                        height: srcAspect >= boxAspect
                                                            ? Math.round(previewBox.width / Math.max(0.01, srcAspect))
                                                            : previewBox.height
                                                        visible: win.overviewOpen && clientCard.toplevel.wayland !== null
                                                    }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: !clientCard.toplevel.wayland
                                                        text: clientCard.appDisplayName
                                                        color: Theme.muted
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(13)
                                                    }

                                                    // Badges discretos de estado (arriba-izquierda)
                                                    Row {
                                                        anchors.top: parent.top
                                                        anchors.left: parent.left
                                                        anchors.margins: 4
                                                        spacing: 4

                                                        Rectangle {
                                                            visible: win.isWindowFloating(clientCard.toplevel)
                                                            height: 17; width: 44; radius: Theme.radiusSmall
                                                            color: Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "Flotante"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.fg }
                                                        }
                                                        Rectangle {
                                                            visible: win.isWindowMaximized(clientCard.toplevel)
                                                            height: 17; width: 28; radius: Theme.radiusSmall
                                                            color: Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "Max"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.fg }
                                                        }
                                                        Rectangle {
                                                            visible: win.isWindowPinned(clientCard.toplevel)
                                                            height: 17; width: 26; radius: Theme.radiusSmall
                                                            color: Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "Pin"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(9); color: Theme.primary }
                                                        }
                                                    }

                                                    // Acciones rápidas al hover (arriba-derecha)
                                                    Row {
                                                        visible: (clientHover.containsMouse || bringMa.containsMouse || floatMa.containsMouse || closeMa.containsMouse) && !clientDrag.active
                                                        anchors.top: parent.top
                                                        anchors.right: parent.right
                                                        anchors.margins: 4
                                                        spacing: 4
                                                        z: 5

                                                        Rectangle {
                                                            visible: !win.isWindowOnCurrentWs(clientCard.toplevel)
                                                            width: 22; height: 22; radius: Theme.radiusSmall
                                                            color: bringMa.containsMouse ? Theme.primary : Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "󰐕"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: bringMa.containsMouse ? Theme.fgOnPrimary : Theme.fg }
                                                            MouseArea { id: bringMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("bring", clientCard.toplevel); } }
                                                        }
                                                        Rectangle {
                                                            width: 22; height: 22; radius: Theme.radiusSmall
                                                            color: floatMa.containsMouse ? Theme.primary : Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "󰖲"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: floatMa.containsMouse ? Theme.fgOnPrimary : Theme.fg }
                                                            MouseArea { id: floatMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("float", clientCard.toplevel); } }
                                                        }
                                                        Rectangle {
                                                            width: 22; height: 22; radius: Theme.radiusSmall
                                                            color: closeMa.containsMouse ? Theme.error : Theme.surfaceContainerHigh
                                                            Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11); color: closeMa.containsMouse ? "#ffffff" : Theme.error }
                                                            MouseArea { id: closeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { mouse.accepted = true; win.windowActionRequested("close", clientCard.toplevel); } }
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 28
                                                    color: Theme.surfaceContainerLow
                                                    radius: Theme.radiusSmall

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        spacing: 6

                                                        Item {
                                                            Layout.preferredWidth: 16
                                                            Layout.preferredHeight: 16

                                                            Image {
                                                                id: clientIconImg
                                                                anchors.fill: parent
                                                                source: clientCard.appIconSource
                                                                sourceSize.width: 16
                                                                sourceSize.height: 16
                                                                fillMode: Image.PreserveAspectFit
                                                                smooth: true
                                                                visible: status === Image.Ready && clientCard.appIconSource !== ""
                                                            }

                                                            Text {
                                                                anchors.centerIn: parent
                                                                visible: !clientIconImg.visible
                                                                text: "󰖯"
                                                                color: Theme.primary
                                                                font.family: Theme.fontFamily
                                                                font.pixelSize: Theme.fs(13)
                                                            }
                                                        }

                                                        Text {
                                                            Layout.maximumWidth: 130
                                                            elide: Text.ElideRight
                                                            text: clientCard.appDisplayName
                                                            color: Theme.primary
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fs(12)
                                                            font.weight: Font.DemiBold
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: clientCard.toplevel.title || ""
                                                            color: Theme.fgMuted
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fs(12)
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }

                                            DragHandler {
                                                id: clientDrag
                                                target: null
                                                dragThreshold: 10
                                                onActiveChanged: {
                                                    if (active) {
                                                        win.draggingToplevel = clientCard.toplevel;
                                                    } else {
                                                        clientCard.Drag.drop();
                                                        win.draggingToplevel = null;
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: clientHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: clientDrag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                                z: -1
                                                onClicked: mouse => {
                                                    mouse.accepted = true;
                                                    win.windowSelected(clientCard.toplevel);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Pie compacto con hints de atajos
            Text {
                visible: win.isFocusedMonitor
                Layout.alignment: Qt.AlignHCenter
                text: "↑↓←→ seleccionar · Enter ir · 1-9 WS · Alt+T traer · Alt+N monitor · Alt+M flotante · Alt+X max · Ctrl+X cerrar · Alt+W vista · Alt+E compactar · Arrastrar mueve"
                color: Theme.fgSubtle
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fs(11)
                elide: Text.ElideRight
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
