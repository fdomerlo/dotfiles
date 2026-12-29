import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: utilWin

    required property bool panelOpen
    property string mode: "manuals" // "manuals" | "keybinds" | "files" | "webapps"
    property int barHeight: 40
    property bool notchMode: false
    property var barHitTester: null

    signal closeRequested()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    readonly property int barH: barHeight > 0 ? barHeight : 40
    property bool revealed: false

    // Estado por modo
    property var manualEntries: []
    property int manualsFocusIndex: 0

    property var keybindEntries: []
    property string keybindsFilter: ""

    property var fileEntries: []
    property string fileSearchFilter: ""
    property int fileSearchIndex: 0
    property bool fileSearchLoading: false

    property string webappsTab: "open" // "open" | "install" | "remove"
    property var webappEntries: []
    property string webappInstallMode: "tile"
    property bool webappInstallIsolated: false
    property string webappStatusMsg: ""
    property bool webappStatusErr: false

    readonly property int cardWidth: {
        if (mode === "keybinds" || mode === "files")
            return 680;
        if (mode === "webapps")
            return 580;
        return 520;
    }

    readonly property string headerGlyph: {
        if (mode === "keybinds") return "󰌌";
        if (mode === "files") return "󰈞";
        if (mode === "webapps") return "󰖟";
        return "󰈙";
    }

    readonly property string headerTitle: {
        if (mode === "keybinds") return "Atajos activos";
        if (mode === "files") return "Buscar archivos";
        if (mode === "webapps") return "Web Apps / PWAs";
        return "Ayuda & Manuales";
    }

    readonly property string headerBadge: {
        if (mode === "keybinds")
            return filteredKeybinds.length + " atajos";
        if (mode === "files")
            return fileSearchLoading ? "Indexando…" : (filteredFiles.length + (filteredFiles.length >= 250 ? "+" : ""));
        if (mode === "webapps")
            return webappEntries.length + (webappEntries.length === 1 ? " app" : " apps");
        return manualEntries.length + (manualEntries.length === 1 ? " guía" : " guías");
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

    function openManualEntry(entry) {
        if (!entry || !entry.id)
            return;
        closeRequested();
        const home = Quickshell.env("HOME") || "";
        Quickshell.execDetached([home + "/.config/hypr/scripts/manuals.sh", "open", entry.id]);
    }

    function openFileEntry(entry) {
        if (!entry || !entry.path)
            return;
        closeRequested();
        Quickshell.execDetached(["xdg-open", entry.path]);
    }

    function loadForMode() {
        if (mode === "manuals") {
            manualsFocusIndex = 0;
            if (!manualsProc.running)
                manualsProc.running = true;
        } else if (mode === "keybinds") {
            keybindsFilter = "";
            kbSearchInput.text = "";
            if (!keybindsProc.running)
                keybindsProc.running = true;
        } else if (mode === "files") {
            fileSearchFilter = "";
            fileSearchInput.text = "";
            fileSearchIndex = 0;
            if (!filesProc.running) {
                fileSearchLoading = true;
                filesProc.running = true;
            }
        } else if (mode === "webapps") {
            webappStatusMsg = "";
            webappStatusErr = false;
            webappsTab = "open";
            if (!webappsProc.running)
                webappsProc.running = true;
        }
        focusTimer.restart();
    }

    function applyFocus() {
        if (!panelOpen)
            return;
        if (mode === "keybinds")
            kbSearchInput.forceActiveFocus();
        else if (mode === "files")
            fileSearchInput.forceActiveFocus();
        else
            utilScope.forceActiveFocus();
    }

    Process {
        id: manualsProc
        command: [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/manuals.sh", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i].trim();
                    if (!ln)
                        continue;
                    const t = ln.indexOf("\t");
                    const mid = t >= 0 ? ln.slice(0, t).trim() : ln;
                    const mtitle = t >= 0 ? ln.slice(t + 1).trim() : mid;
                    if (mid)
                        out.push({ id: mid, title: mtitle || mid });
                }
                utilWin.manualEntries = out;
                if (out.length === 0)
                    utilWin.manualsFocusIndex = 0;
                else if (utilWin.manualsFocusIndex >= out.length)
                    utilWin.manualsFocusIndex = out.length - 1;
            }
        }
    }

    Process {
        id: keybindsProc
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
                utilWin.keybindEntries = out;
            }
        }
    }

    Process {
        id: filesProc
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
                utilWin.fileEntries = out;
                utilWin.fileSearchLoading = false;
                utilWin.fileSearchIndex = 0;
            }
        }
        onExited: utilWin.fileSearchLoading = false
    }

    Process {
        id: webappsProc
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
                utilWin.webappEntries = out;
            }
        }
    }

    Process {
        id: webappActionProc
        property string kind: ""
        stdout: StdioCollector { id: waOut }
        stderr: StdioCollector { id: waErr }
        onExited: (exitCode) => {
            const msg = String(waOut.text || waErr.text || "").trim();
            if (exitCode !== 0) {
                utilWin.webappStatusErr = true;
                utilWin.webappStatusMsg = msg || "Error al ejecutar webapp-install.sh";
                return;
            }
            utilWin.webappStatusErr = false;
            utilWin.webappStatusMsg = kind === "install" ? "Web App instalada correctamente." : "Web App eliminada.";
            if (kind === "install") {
                waNameInput.text = "";
                waUrlInput.text = "";
            }
            if (!webappsProc.running)
                webappsProc.running = true;
        }
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (utilWin.panelOpen)
                utilWin.revealed = true;
        }
    }

    Timer {
        id: focusTimer
        interval: 25
        repeat: false
        onTriggered: utilWin.applyFocus()
    }

    Component.onCompleted: {
        if (panelOpen) {
            loadForMode();
            revealTimer.restart();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            loadForMode();
            revealTimer.restart();
        } else {
            revealTimer.stop();
            focusTimer.stop();
            revealed = false;
        }
    }

    onModeChanged: {
        if (panelOpen)
            loadForMode();
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-utility"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask
    color: "transparent"

    Region {
        id: emptyMask
    }

    FocusScope {
        id: utilScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: utilWin.closeRequested()
        Keys.onPressed: event => {
            if (utilWin.mode !== "manuals")
                return;
            const count = utilWin.manualEntries.length;
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                if (count > 0)
                    utilWin.manualsFocusIndex = (utilWin.manualsFocusIndex + 1) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                if (count > 0)
                    utilWin.manualsFocusIndex = (utilWin.manualsFocusIndex - 1 + count) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Home) {
                utilWin.manualsFocusIndex = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_End) {
                if (count > 0)
                    utilWin.manualsFocusIndex = count - 1;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (count > 0 && utilWin.manualsFocusIndex >= 0 && utilWin.manualsFocusIndex < count)
                    utilWin.openManualEntry(utilWin.manualEntries[utilWin.manualsFocusIndex]);
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: utilWin.panelOpen
            onClicked: utilWin.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.isRetro ? (utilWin.barH + 6) : utilWin.barH
            z: 50
            barH: utilWin.barH
            screen: utilWin.screen
            active: utilWin.panelOpen
            currentTarget: utilWin.mode
            barHitTester: utilWin.barHitTester
            onMenuHovered: (scr, target) => utilWin.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => utilWin.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => utilWin.barWorkspaceClicked(wsId)
            onOutsideClicked: utilWin.closeRequested()
        }

        // Sombra dura offset 2px (solo Retro)
        Rectangle {
            visible: Theme.isRetro && utilCard.height > 2
            x: utilCard.x + 2
            y: utilCard.y + 2
            width: utilCard.width
            height: utilCard.height
            opacity: utilCard.opacity
            color: Theme.outline
        }

        Rectangle {
            id: utilCard
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.topMargin: Theme.isRetro ? 0 : (utilWin.notchMode ? (utilWin.barH + 10) : (utilWin.barH + 12))
            anchors.bottomMargin: Theme.isRetro ? (utilWin.barH + 14) : 0
            anchors.horizontalCenter: parent.horizontalCenter
            width: utilWin.cardWidth
            readonly property int targetHeight: {
                if (utilWin.mode === "manuals") {
                    const rows = utilWin.manualEntries.length > 0
                        ? (utilWin.manualEntries.length * 46 + (utilWin.manualEntries.length - 1) * 6)
                        : 48;
                    return Math.min(480, Math.max(170, rows + 104));
                }
                if (utilWin.mode === "webapps")
                    return 420;
                return 470;
            }
            height: utilWin.revealed ? targetHeight : 0
            opacity: utilWin.revealed ? 1.0 : 0.0
            clip: true
            radius: Theme.radiusLarge
            color: Theme.surfacePopout
            border.width: Theme.popoutBorderWidth
            border.color: Theme.popoutBorder

            Behavior on height { NumberAnimation { duration: utilWin.revealed ? Theme.animPop : Theme.animClose; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: utilWin.revealed ? Theme.animFast : Theme.animClose; easing.type: Easing.OutCubic } }

            HudGrid {
                anchors.fill: parent
                cellSize: 20
            }

            HudBrackets {
                anchors.fill: parent
                bracketColor: Theme.primary
                accentCornerColor: Theme.hudAmber
                accentTopLeft: true
                bracketOpacity: 0.48
                bracketSize: 9
                showEdgeTicks: true
                tagText: "SYS // UTIL"
            }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10

                // Cabecera compartida
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: utilWin.headerGlyph
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(17)
                        color: Theme.primary
                    }

                    Text {
                        text: utilWin.headerTitle
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(15)
                        font.weight: Font.Bold
                        color: Theme.fg
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        height: 22
                        width: utilBadgeTxt.implicitWidth + 14
                        radius: Theme.radiusFull
                        color: Theme.surfaceContainerHigh

                        Text {
                            id: utilBadgeTxt
                            anchors.centerIn: parent
                            text: utilWin.headerBadge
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
                        color: utilCloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            color: utilCloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                        }

                        MouseArea {
                            id: utilCloseM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: utilWin.closeRequested()
                        }
                    }
                }

                // =============================================================
                // MODO: MANUALES (Ayuda & Manuales)
                // =============================================================
                ColumnLayout {
                    visible: utilWin.mode === "manuals"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    Text {
                        visible: utilWin.manualEntries.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        text: "No hay guías disponibles en docs/manuales/."
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(12)
                        color: Theme.fgSubtle
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    ListView {
                        id: manList
                        visible: utilWin.manualEntries.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        boundsBehavior: Flickable.StopAtBounds
                        model: utilWin.manualEntries
                        currentIndex: utilWin.manualsFocusIndex

                        delegate: Rectangle {
                            id: manRow
                            required property var modelData
                            required property int index
                            readonly property bool selected: manRowM.containsMouse || utilWin.manualsFocusIndex === index
                            width: manList.width
                            height: 46
                            radius: Theme.radiusMedium
                            color: selected ? Theme.primaryContainer : Theme.surfaceContainer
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
                                    color: manRow.selected ? Theme.fgOnPrimaryContainer : Theme.primary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: manRow.modelData.title
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        font.weight: Font.DemiBold
                                        color: manRow.selected ? Theme.fgOnPrimaryContainer : Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: manRow.modelData.id + " · glow"
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: manRow.selected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                        opacity: manRow.selected ? 0.85 : 1.0
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Text {
                                    text: "󰁔"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    color: manRow.selected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                }
                            }

                            MouseArea {
                                id: manRowM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: utilWin.manualsFocusIndex = manRow.index
                                onClicked: utilWin.openManualEntry(manRow.modelData)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "↑↓: elegir · Enter: abrir con glow · Esc: cerrar"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: Theme.fgSubtle
                    }
                }

                // =============================================================
                // MODO: ATAJOS ACTIVOS
                // =============================================================
                ColumnLayout {
                    visible: utilWin.mode === "keybinds"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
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
                            onTextChanged: utilWin.keybindsFilter = text
                            Keys.onEscapePressed: utilWin.closeRequested()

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
                        model: utilWin.filteredKeybinds

                        delegate: Rectangle {
                            required property var modelData
                            width: kbList.width
                            height: 34
                            radius: Theme.radiusSmall
                            color: Theme.surfaceContainer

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

                    Text {
                        Layout.fillWidth: true
                        text: "Escribí para filtrar · Esc: cerrar"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: Theme.fgSubtle
                    }
                }

                // =============================================================
                // MODO: BUSCAR ARCHIVOS
                // =============================================================
                ColumnLayout {
                    visible: utilWin.mode === "files"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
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
                                utilWin.fileSearchFilter = text;
                                utilWin.fileSearchIndex = 0;
                            }
                            Keys.onEscapePressed: utilWin.closeRequested()
                            Keys.onDownPressed: {
                                if (utilWin.filteredFiles.length > 0) {
                                    utilWin.fileSearchIndex = (utilWin.fileSearchIndex + 1) % utilWin.filteredFiles.length;
                                    fsList.positionViewAtIndex(utilWin.fileSearchIndex, ListView.Contain);
                                }
                            }
                            Keys.onUpPressed: {
                                if (utilWin.filteredFiles.length > 0) {
                                    utilWin.fileSearchIndex = (utilWin.fileSearchIndex - 1 + utilWin.filteredFiles.length) % utilWin.filteredFiles.length;
                                    fsList.positionViewAtIndex(utilWin.fileSearchIndex, ListView.Contain);
                                }
                            }
                            Keys.onReturnPressed: {
                                if (utilWin.filteredFiles.length > 0)
                                    utilWin.openFileEntry(utilWin.filteredFiles[utilWin.fileSearchIndex]);
                            }
                            Keys.onEnterPressed: {
                                if (utilWin.filteredFiles.length > 0)
                                    utilWin.openFileEntry(utilWin.filteredFiles[utilWin.fileSearchIndex]);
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
                        model: utilWin.filteredFiles

                        delegate: Rectangle {
                            id: fsRow
                            required property var modelData
                            required property int index
                            readonly property bool selected: fsRowM.containsMouse || utilWin.fileSearchIndex === index
                            width: fsList.width
                            height: 34
                            radius: Theme.radiusSmall
                            color: selected ? Theme.primaryContainer : Theme.surfaceContainer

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
                                onEntered: utilWin.fileSearchIndex = fsRow.index
                                onClicked: utilWin.openFileEntry(fsRow.modelData)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "↑↓: mover · Enter: abrir con xdg-open · Esc: cerrar"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: Theme.fgSubtle
                    }
                }

                // =============================================================
                // MODO: WEB APPS / PWAs
                // =============================================================
                ColumnLayout {
                    visible: utilWin.mode === "webapps"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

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
                                readonly property bool sel: utilWin.webappsTab === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Theme.radiusSmall
                                color: sel ? Theme.primaryContainer : Theme.surfaceContainer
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
                                        utilWin.webappsTab = modelData.id;
                                        utilWin.webappStatusMsg = "";
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: utilWin.webappStatusMsg.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: waMsgTxt.implicitHeight + 10
                        radius: Theme.radiusSmall
                        color: utilWin.webappStatusErr ? Theme.errorContainer : Theme.secondaryContainer
                        Text {
                            id: waMsgTxt
                            anchors.fill: parent
                            anchors.margins: 5
                            text: utilWin.webappStatusMsg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(11)
                            color: utilWin.webappStatusErr ? Theme.fgOnErrorContainer : Theme.fgOnSecondaryContainer
                            wrapMode: Text.WordWrap
                        }
                    }

                    ListView {
                        id: waList
                        visible: utilWin.webappsTab !== "install"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        boundsBehavior: Flickable.StopAtBounds
                        model: utilWin.webappEntries

                        delegate: Rectangle {
                            id: waRow
                            required property var modelData
                            width: waList.width
                            height: 46
                            radius: Theme.radiusMedium
                            color: waRowM.containsMouse
                                ? (utilWin.webappsTab === "remove" ? Theme.errorContainer : Theme.primaryContainer)
                                : Theme.surfaceContainer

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
                                            ? (utilWin.webappsTab === "remove" ? Theme.fgOnErrorContainer : Theme.fgOnPrimaryContainer)
                                            : Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: waRow.modelData.url || waRow.modelData.slug
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(10)
                                        color: waRowM.containsMouse
                                            ? (utilWin.webappsTab === "remove" ? Theme.fgOnErrorContainer : Theme.fgOnPrimaryContainer)
                                            : Theme.fgSubtle
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                                Text {
                                    text: utilWin.webappsTab === "remove" ? "󰆴" : "󰏌"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(14)
                                    color: utilWin.webappsTab === "remove" ? Theme.error : Theme.primary
                                }
                            }

                            MouseArea {
                                id: waRowM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const script = (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/webapp-install.sh";
                                    if (utilWin.webappsTab === "open") {
                                        utilWin.closeRequested();
                                        Quickshell.execDetached([script, "open", waRow.modelData.slug]);
                                    } else {
                                        webappActionProc.kind = "remove";
                                        webappActionProc.command = [script, "remove", waRow.modelData.slug];
                                        webappActionProc.running = true;
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: utilWin.webappsTab === "install"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: Theme.radiusMedium
                            color: Theme.surfaceContainer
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
                            color: Theme.surfaceContainer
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
                                    readonly property bool sel: utilWin.webappInstallMode === modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    radius: Theme.radiusSmall
                                    color: sel ? Theme.primaryContainer : Theme.surfaceContainer
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        font.family: Theme.monoFontFamily; font.pixelSize: Theme.fs(11)
                                        color: sel ? Theme.fgOnPrimaryContainer : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: utilWin.webappInstallMode = modelData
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
                                    readonly property bool sel: utilWin.webappInstallIsolated === modelData.val
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    radius: Theme.radiusSmall
                                    color: sel ? Theme.secondaryContainer : Theme.surfaceContainer
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fs(11)
                                        color: sel ? Theme.fgOnSecondaryContainer : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: utilWin.webappInstallIsolated = modelData.val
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
                                        utilWin.webappStatusErr = true;
                                        utilWin.webappStatusMsg = "Completá nombre y URL.";
                                        return;
                                    }
                                    const args = [(Quickshell.env("HOME") || "") + "/.config/hypr/scripts/webapp-install.sh", "install", name, url, "--mode", utilWin.webappInstallMode];
                                    if (utilWin.webappInstallIsolated)
                                        args.push("--isolated");
                                    webappActionProc.kind = "install";
                                    webappActionProc.command = args;
                                    webappActionProc.running = true;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
