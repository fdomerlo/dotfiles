import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: t3Win

    required property bool panelOpen
    property string initialView: "menu"
    property int barHeight: 40
    property bool notchMode: false
    property var barHitTester: null

    signal closeRequested()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    readonly property int barH: barHeight > 0 ? barHeight : 40
    property bool revealed: false
    property string viewMode: "menu" // "menu" | "note" | "pick"
    property string pickAction: "start" // "start" | "done"
    property string noteProject: "INBOX"
    property bool openedDirectlyInNote: false

    // Estado vivo de t3
    property bool timerActive: false
    property string activeCode: ""
    property string activeElapsed: ""
    property int pendingCount: 0
    property bool overdue: false
    property string statusMsg: ""
    property bool statusIsError: false

    // Listado de tareas y proyectos
    property var pendingTasks: []
    property var projectKeys: []
    property string pickFilter: ""
    property int pickIndex: 0
    property int menuIndex: 0

    readonly property var menuActions: [
        { id: "note", glyph: "󰝖", title: "Nota rápida / nueva tarea", subtitle: "Super+Alt+N · " + noteProject },
        { id: "agenda", glyph: "󰃭", title: "Agenda de hoy", subtitle: "Abrir en Kitty" },
        { id: "review", glyph: "󰄬", title: "Revisión diaria", subtitle: "Abrir en Kitty" },
        { id: "start", glyph: "󰐊", title: "Iniciar timer en tarea…", subtitle: pendingCount + " pendiente(s)" },
        {
            id: "stop",
            glyph: "󰓛",
            title: "Detener timer activo",
            subtitle: timerActive && activeCode ? (activeCode + " · " + activeElapsed) : "Sin timer activo"
        },
        { id: "done", glyph: "󰄬", title: "Marcar tarea como done…", subtitle: pendingCount + " pendiente(s)" },
        { id: "open", glyph: "󰆍", title: "Abrir TUI completa (t3)", subtitle: "Super+Ctrl+T" }
    ]

    readonly property var filteredTasks: {
        const q = pickFilter.trim().toLowerCase();
        if (!q)
            return pendingTasks;
        const out = [];
        for (let i = 0; i < pendingTasks.length; i++) {
            const t = pendingTasks[i];
            const hay = (String(t.code || "") + " " + String(t.status || "") + " " + String(t.title || "")).toLowerCase();
            if (hay.indexOf(q) !== -1)
                out.push(t);
        }
        return out;
    }

    function t3EnvColorFgBg() {
        return Theme.isDark ? "15;0" : "0;15";
    }

    function notify(title, body, critical) {
        const args = ["-a", "t3"];
        if (critical)
            args.push("-u", "critical");
        args.push(title, body);
        Quickshell.execDetached(["notify-send"].concat(args));
    }

    function refreshStatus() {
        if (!statusProc.running)
            statusProc.running = true;
    }

    function loadPendingTasks(actionId) {
        pickAction = actionId;
        pickFilter = "";
        pickIndex = 0;
        viewMode = "pick";
        statusMsg = "";
        if (!tasksProc.running)
            tasksProc.running = true;
        focusTimer.restart();
    }

    function openNoteView(direct) {
        openedDirectlyInNote = Boolean(direct);
        viewMode = "note";
        statusMsg = "";
        noteInput.text = "";
        if (!projectsProc.running)
            projectsProc.running = true;
        focusTimer.restart();
    }

    function openTui() {
        const cfg = t3EnvColorFgBg();
        closeRequested();
        Quickshell.execDetached([
            "sh", "-c",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; " +
            "COLORFGBG=\"$1\" setsid -f kitty --class=t3 --title='◈ t3' -- t3 >/dev/null 2>&1 </dev/null",
            "_", cfg
        ]);
    }

    function openView(title, cmd) {
        const cfg = t3EnvColorFgBg();
        closeRequested();
        Quickshell.execDetached([
            "sh", "-c",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; " +
            "COLORFGBG=\"$1\" setsid -f kitty --class=t3 --title=\"$2\" -- bash -c \"$3; echo; read -rn1 -s -p 'Presioná cualquier tecla para cerrar...'\" >/dev/null 2>&1 </dev/null",
            "_", cfg, title, cmd
        ]);
    }

    function runMenuAction(actionId) {
        if (actionId === "note") {
            openNoteView(false);
        } else if (actionId === "agenda") {
            openView("◈ t3 · Agenda", "t3 agenda");
        } else if (actionId === "review") {
            openView("◈ t3 · Revisión", "t3 review");
        } else if (actionId === "start") {
            loadPendingTasks("start");
        } else if (actionId === "done") {
            loadPendingTasks("done");
        } else if (actionId === "stop") {
            if (!timerActive) {
                statusIsError = false;
                statusMsg = "No hay ningún timer activo.";
                return;
            }
            actionProc.kind = "stop";
            actionProc.command = ["bash", "-lc", "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; t3 stop"];
            actionProc.running = true;
        } else if (actionId === "open") {
            openTui();
        }
    }

    function submitNote() {
        let raw = String(noteInput.text || "").trim();
        if (!raw)
            return;
        let project = noteProject;
        const m = raw.match(/^([A-Za-z0-9_-]+):\s+(.+)$/);
        if (m) {
            const candidate = m[1].toUpperCase();
            if (projectKeys.indexOf(candidate) !== -1) {
                project = candidate;
                raw = m[2].trim();
            }
        }
        if (!raw)
            return;
        actionProc.kind = "add";
        actionProc.targetProject = project;
        actionProc.command = [
            "bash", "-lc",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; t3 add --project \"$1\" \"$2\"",
            "_", project, raw
        ];
        actionProc.running = true;
    }

    function executeTaskAction(task) {
        if (!task || !task.code)
            return;
        const code = String(task.code);
        actionProc.kind = pickAction;
        actionProc.targetCode = code;
        actionProc.command = [
            "bash", "-lc",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; t3 \"$1\" \"$2\"",
            "_", pickAction, code
        ];
        actionProc.running = true;
    }

    function applyFocus() {
        if (!panelOpen)
            return;
        if (viewMode === "note")
            noteInput.forceActiveFocus();
        else if (viewMode === "pick")
            pickInput.forceActiveFocus();
        else
            t3Scope.forceActiveFocus();
    }

    Process {
        id: statusProc
        command: [
            "bash", "-lc",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; t3 status --json --warn-after 50m 2>/dev/null || printf '{}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || "{}"));
                    t3Win.timerActive = Boolean(data.active);
                    t3Win.activeCode = String(data.task_code || "");
                    t3Win.activeElapsed = String(data.elapsed_formatted || "");
                    t3Win.pendingCount = Number(data.pending_count || 0);
                    t3Win.overdue = Boolean(data.overdue);
                } catch (e) {
                    t3Win.timerActive = false;
                    t3Win.activeCode = "";
                    t3Win.activeElapsed = "";
                    t3Win.pendingCount = 0;
                    t3Win.overdue = false;
                }
            }
        }
    }

    Process {
        id: projectsProc
        command: [
            "bash", "-lc",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; t3 project list 2>/dev/null | awk 'NR > 1 { print toupper($1) }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const k = lines[i].trim();
                    if (k)
                        out.push(k);
                }
                t3Win.projectKeys = out;
            }
        }
    }

    Process {
        id: tasksProc
        command: [
            "bash", "-lc",
            "export PATH=\"$HOME/.local/bin:$HOME/.go/bin:/usr/local/bin:$PATH\"; " +
            "ip=$(t3 list --status in_progress --json 2>/dev/null || printf '[]'); " +
            "td=$(t3 list --status todo --json 2>/dev/null || printf '[]'); " +
            "jq -nc --argjson a \"$ip\" --argjson b \"$td\" '$a + $b' 2>/dev/null || printf '[]'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(String(text || "[]"));
                    t3Win.pendingTasks = Array.isArray(arr) ? arr : [];
                } catch (e) {
                    t3Win.pendingTasks = [];
                }
                t3Win.pickIndex = 0;
            }
        }
    }

    Process {
        id: actionProc
        property string kind: ""
        property string targetProject: ""
        property string targetCode: ""
        stdout: StdioCollector {
            id: actionOut
        }
        stderr: StdioCollector {
            id: actionErr
        }
        onExited: (exitCode) => {
            const msg = String(actionOut.text || actionErr.text || "").trim();
            if (exitCode !== 0) {
                t3Win.statusIsError = true;
                t3Win.statusMsg = msg || "Error al ejecutar t3.";
                t3Win.notify("t3 · Error", t3Win.statusMsg, true);
                return;
            }
            if (kind === "add") {
                t3Win.notify("t3 · Nota creada en " + targetProject, msg || "OK", false);
                t3Win.closeRequested();
            } else if (kind === "start") {
                t3Win.notify("t3 · Timer iniciado", msg || targetCode, false);
                t3Win.closeRequested();
            } else if (kind === "stop") {
                t3Win.notify("t3 · Timer detenido", msg || "OK", false);
                t3Win.closeRequested();
            } else if (kind === "done") {
                t3Win.notify("t3 · Tarea completada", msg || targetCode, false);
                t3Win.closeRequested();
            }
        }
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (t3Win.panelOpen)
                t3Win.revealed = true;
        }
    }

    Timer {
        id: focusTimer
        interval: 25
        repeat: false
        onTriggered: t3Win.applyFocus()
    }

    function initFromOpen() {
        statusMsg = "";
        statusIsError = false;
        menuIndex = 0;
        refreshStatus();
        if (initialView === "note") {
            openNoteView(true);
        } else {
            openedDirectlyInNote = false;
            viewMode = "menu";
            focusTimer.restart();
        }
        revealTimer.restart();
    }

    Component.onCompleted: {
        if (panelOpen)
            initFromOpen();
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            initFromOpen();
        } else {
            revealTimer.stop();
            focusTimer.stop();
            revealed = false;
        }
    }

    onInitialViewChanged: {
        if (panelOpen)
            initFromOpen();
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-t3"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask
    color: "transparent"

    Region {
        id: emptyMask
    }

    FocusScope {
        id: t3Scope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: {
            if (t3Win.viewMode === "pick" || (t3Win.viewMode === "note" && !t3Win.openedDirectlyInNote)) {
                t3Win.viewMode = "menu";
                t3Win.statusMsg = "";
                t3Win.applyFocus();
                return;
            }
            t3Win.closeRequested();
        }

        Keys.onPressed: event => {
            if (t3Win.viewMode !== "menu")
                return;
            const n = t3Win.menuActions.length;
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                t3Win.menuIndex = (t3Win.menuIndex + 1) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                t3Win.menuIndex = (t3Win.menuIndex - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                t3Win.runMenuAction(t3Win.menuActions[t3Win.menuIndex].id);
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: t3Win.panelOpen
            onClicked: t3Win.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.isRetro ? (t3Win.barH + 6) : t3Win.barH
            z: 50
            barH: t3Win.barH
            screen: t3Win.screen
            active: t3Win.panelOpen
            currentTarget: "t3"
            barHitTester: t3Win.barHitTester
            onMenuHovered: (scr, target) => t3Win.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => t3Win.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => t3Win.barWorkspaceClicked(wsId)
            onOutsideClicked: t3Win.closeRequested()
        }

        // Sombra dura offset 2px (solo Retro)
        Rectangle {
            visible: Theme.isRetro && t3Card.height > 2
            x: t3Card.x + 2
            y: t3Card.y + 2
            width: t3Card.width
            height: t3Card.height
            opacity: t3Card.opacity
            color: Theme.outline
        }

        Rectangle {
            id: t3Card
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.topMargin: Theme.isRetro ? 0 : (t3Win.notchMode ? (t3Win.barH + 10) : (t3Win.barH + 12))
            anchors.bottomMargin: Theme.isRetro ? (t3Win.barH + 14) : 0
            anchors.horizontalCenter: parent.horizontalCenter
            width: 540
            height: t3Win.revealed ? (t3Col.implicitHeight + 32) : 0
            opacity: t3Win.revealed ? 1.0 : 0.0
            clip: true
            radius: Theme.radiusLarge
            color: Theme.surfacePopout
            border.width: Theme.popoutBorderWidth
            border.color: Theme.popoutBorder

            Behavior on height { NumberAnimation { duration: t3Win.revealed ? Theme.animPop : Theme.animClose; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: t3Win.revealed ? Theme.animFast : Theme.animClose; easing.type: Easing.OutCubic } }

            HudGrid {
                anchors.fill: parent
                cellSize: 20
                showCrosshairs: true
            }

            HudBrackets {
                anchors.fill: parent
                bracketColor: t3Win.overdue ? Theme.error : Theme.primary
                accentCornerColor: Theme.hudAmber
                accentTopLeft: true
                bracketOpacity: 0.52
                bracketSize: 9
                showEdgeTicks: true
                tagText: "SYS // T3"
            }

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                id: t3Col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                // Cabecera
                HudSectionHeader {
                    visible: Theme.isHud
                    prefix: "T3 //"
                    title: t3Win.viewMode === "note"
                        ? "NOTA RAPIDA"
                        : (t3Win.viewMode === "pick"
                            ? (t3Win.pickAction === "done" ? "COMPLETAR" : "INICIAR TIMER")
                            : "TAREAS")
                    statusText: t3Win.timerActive
                        ? (t3Win.overdue ? "OVD" : "RUN")
                        : (String(t3Win.pendingCount).padStart(2, "0") + " PEND")
                    statusColor: t3Win.timerActive
                        ? (t3Win.overdue ? Theme.error : Theme.hudEmerald)
                        : Theme.primary
                    accentColor: t3Win.overdue ? Theme.error : Theme.primary
                }

                RowLayout {
                    visible: !Theme.isHud
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        visible: !Theme.isRetro
                        text: "󰃭"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(17)
                        color: Theme.primary
                    }

                    RetroIcon {
                        name: "agenda"
                        iconSize: Theme.fs(14)
                        color: Theme.primary
                    }

                    Text {
                        text: t3Win.viewMode === "note"
                            ? "Nota rápida en t3"
                            : (t3Win.viewMode === "pick"
                                ? (t3Win.pickAction === "done" ? "Completar tarea" : "Iniciar timer")
                                : "Tareas t3")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(15)
                        font.weight: Font.Bold
                        color: Theme.fg
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        height: 22
                        width: t3StateTxt.implicitWidth + 14
                        radius: Theme.radiusFull
                        border.width: Theme.isRetro ? 1 : 0
                        border.color: t3Win.overdue ? Theme.error : Theme.outline
                        color: Theme.isRetro
                            ? (t3Win.overdue ? Theme.error : (t3Win.timerActive ? Theme.primary : Theme.surfaceContainerHigh))
                            : (t3Win.timerActive
                                ? (t3Win.overdue ? Theme.errorContainer : Theme.secondaryContainer)
                                : Theme.surfaceContainerHigh)

                        Text {
                            id: t3StateTxt
                            anchors.centerIn: parent
                            text: t3Win.timerActive && t3Win.activeCode
                                ? (t3Win.activeCode + " · " + t3Win.activeElapsed)
                                : (t3Win.pendingCount + " pend.")
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            font.weight: (Theme.isRetro && t3Win.timerActive) ? Font.Bold : Font.Medium
                            color: Theme.isRetro
                                ? (t3Win.overdue ? Theme.fgOnError : (t3Win.timerActive ? Theme.fgOnPrimary : Theme.fg))
                                : (t3Win.timerActive
                                    ? (t3Win.overdue ? Theme.fgOnErrorContainer : Theme.fgOnSecondaryContainer)
                                    : Theme.fgSubtle)
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: t3CloseM.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                        Text {
                            visible: !Theme.isRetro
                            anchors.centerIn: parent
                            text: Theme.isHud ? "X" : "󰅖"
                            font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                            font.pixelSize: Theme.fs(Theme.isHud ? 12 : 13)
                            font.weight: Theme.isHud ? Font.Bold : Font.Normal
                            color: t3CloseM.containsMouse ? (Theme.isHud ? Theme.hudAmber : Theme.fg) : Theme.fgSubtle
                        }

                        RetroIcon {
                            anchors.centerIn: parent
                            name: "close"
                            iconSize: Theme.fs(12)
                            color: t3CloseM.containsMouse ? Theme.fg : Theme.fgSubtle
                        }

                        MouseArea {
                            id: t3CloseM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: t3Win.closeRequested()
                        }
                    }
                }

                // Mensaje de estado / error
                Rectangle {
                    visible: t3Win.statusMsg.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: statusLbl.implicitHeight + 12
                    radius: Theme.radiusSmall
                    color: t3Win.statusIsError ? Theme.errorContainer : Theme.surfaceContainerHigh

                    Text {
                        id: statusLbl
                        anchors.fill: parent
                        anchors.margins: 6
                        text: t3Win.statusMsg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: t3Win.statusIsError ? Theme.fgOnErrorContainer : Theme.fgMuted
                        wrapMode: Text.WordWrap
                    }
                }

                // VISTA 1: Menú rápido
                ColumnLayout {
                    visible: t3Win.viewMode === "menu"
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: t3Win.menuActions

                        Rectangle {
                            id: t3Row
                            required property var modelData
                            required property int index
                            readonly property bool selected: t3RowM.containsMouse || t3Win.menuIndex === index
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            radius: Theme.radiusMedium
                            color: selected ? Theme.primaryContainer : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    visible: !Theme.isRetro
                                    text: {
                                        if (!Theme.isHud)
                                            return t3Row.modelData.glyph;
                                        const id = t3Row.modelData.id;
                                        if (id === "note") return "[+]";
                                        if (id === "agenda") return "[#]";
                                        if (id === "review" || id === "done") return "[v]";
                                        if (id === "start") return "[>]";
                                        if (id === "stop") return "[.]";
                                        return "[_]";
                                    }
                                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                                    font.pixelSize: Theme.fs(Theme.isHud ? 12 : 15)
                                    font.weight: Theme.isHud ? Font.Bold : Font.Normal
                                    color: t3Row.selected
                                        ? (Theme.isHud ? Theme.hudAmber : Theme.fgOnPrimaryContainer)
                                        : Theme.primary
                                }

                                RetroIcon {
                                    name: {
                                        const id = t3Row.modelData.id;
                                        if (id === "note") return "note";
                                        if (id === "agenda") return "agenda";
                                        if (id === "review" || id === "done") return "check";
                                        if (id === "start") return "play";
                                        if (id === "stop") return "stop";
                                        return "terminal";
                                    }
                                    iconSize: Theme.fs(14)
                                    color: t3Row.selected ? Theme.fgOnPrimaryContainer : Theme.primary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: t3Row.modelData.title
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(13)
                                        font.weight: Font.DemiBold
                                        color: t3Row.selected ? Theme.fgOnPrimaryContainer : Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: t3Row.modelData.subtitle
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: t3Row.selected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                        opacity: t3Row.selected ? 0.85 : 1.0
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            MouseArea {
                                id: t3RowM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: t3Win.menuIndex = t3Row.index
                                onClicked: t3Win.runMenuAction(t3Row.modelData.id)
                            }
                        }
                    }
                }

                // VISTA 2: Captura rápida de nota
                ColumnLayout {
                    visible: t3Win.viewMode === "note"
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Destino: " + t3Win.noteProject + " · Podés anteponer PROYECTO: texto"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(12)
                        color: Theme.fgMuted
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: noteInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        TextInput {
                            id: noteInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(14)
                            color: Theme.fg
                            selectByMouse: true
                            clip: true
                            Keys.onReturnPressed: t3Win.submitNote()
                            Keys.onEnterPressed: t3Win.submitNote()
                            Keys.onEscapePressed: {
                                if (!t3Win.openedDirectlyInNote) {
                                    t3Win.viewMode = "menu";
                                    t3Win.applyFocus();
                                } else {
                                    t3Win.closeRequested();
                                }
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Escribir nueva tarea..."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(13)
                                color: Theme.fgSubtle
                                visible: !noteInput.text
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: t3Win.openedDirectlyInNote
                            ? "Enter: crear nota · Esc: cerrar"
                            : "Enter: crear nota · Esc: volver"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: Theme.fgSubtle
                    }
                }

                // VISTA 3: Selector de tarea pendiente (start / done)
                ColumnLayout {
                    visible: t3Win.viewMode === "pick"
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: pickInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        TextInput {
                            id: pickInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            color: Theme.fg
                            selectByMouse: true
                            clip: true
                            onTextChanged: {
                                t3Win.pickFilter = text;
                                t3Win.pickIndex = 0;
                            }
                            Keys.onEscapePressed: {
                                t3Win.viewMode = "menu";
                                t3Win.applyFocus();
                            }
                            Keys.onDownPressed: {
                                if (t3Win.filteredTasks.length > 0)
                                    t3Win.pickIndex = (t3Win.pickIndex + 1) % t3Win.filteredTasks.length;
                            }
                            Keys.onUpPressed: {
                                if (t3Win.filteredTasks.length > 0)
                                    t3Win.pickIndex = (t3Win.pickIndex - 1 + t3Win.filteredTasks.length) % t3Win.filteredTasks.length;
                            }
                            Keys.onReturnPressed: {
                                if (t3Win.filteredTasks.length > 0 && t3Win.pickIndex < t3Win.filteredTasks.length)
                                    t3Win.executeTaskAction(t3Win.filteredTasks[t3Win.pickIndex]);
                            }
                            Keys.onEnterPressed: {
                                if (t3Win.filteredTasks.length > 0 && t3Win.pickIndex < t3Win.filteredTasks.length)
                                    t3Win.executeTaskAction(t3Win.filteredTasks[t3Win.pickIndex]);
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Filtrar por código o título..."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(12)
                                color: Theme.fgSubtle
                                visible: !pickInput.text
                            }
                        }
                    }

                    Text {
                        visible: t3Win.filteredTasks.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        text: "No hay tareas pendientes."
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(12)
                        color: Theme.fgSubtle
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    ListView {
                        id: t3TaskList
                        visible: t3Win.filteredTasks.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(300, t3Win.filteredTasks.length * 48)
                        clip: true
                        spacing: 4
                        boundsBehavior: Flickable.StopAtBounds
                        model: t3Win.filteredTasks
                        currentIndex: t3Win.pickIndex

                        delegate: Rectangle {
                            id: t3TaskRow
                            required property var modelData
                            required property int index
                            readonly property bool selected: t3TaskM.containsMouse || t3Win.pickIndex === index
                            width: t3TaskList.width
                            height: 44
                            radius: Theme.radiusSmall
                            color: selected ? Theme.primaryContainer : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: "[" + String(t3TaskRow.modelData.code || "") + "]"
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.Bold
                                    color: t3TaskRow.selected ? Theme.fgOnPrimaryContainer : Theme.primary
                                }

                                Text {
                                    text: String(t3TaskRow.modelData.title || "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                    color: t3TaskRow.selected ? Theme.fgOnPrimaryContainer : Theme.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: String(t3TaskRow.modelData.status || "")
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(10)
                                    color: t3TaskRow.selected ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                }
                            }

                            MouseArea {
                                id: t3TaskM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: t3Win.pickIndex = t3TaskRow.index
                                onClicked: t3Win.executeTaskAction(t3TaskRow.modelData)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "↑↓: elegir · Enter: " + (t3Win.pickAction === "done" ? "marcar done" : "iniciar timer") + " · Esc: volver"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(11)
                        color: Theme.fgSubtle
                    }
                }

                // Pie del menú principal
                Text {
                    visible: t3Win.viewMode === "menu"
                    Layout.fillWidth: true
                    text: "↑↓: elegir · Enter: ejecutar · Esc: cerrar"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fs(11)
                    color: Theme.fgSubtle
                    opacity: 0.8
                }
            }
        }
    }
}
