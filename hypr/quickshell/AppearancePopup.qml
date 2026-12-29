import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: appWin

    required property bool panelOpen
    property int barHeight: 40
    property bool notchMode: true
    property string activeThemeName: ""
    property var barHitTester: null
    property bool desktopWidgetsVisible: true

    signal closeRequested()
    signal desktopWidgetsToggled()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    property bool revealed: false
    property string activeLockscreen: "theme"

    function runTheme(mode) {
        const home = Quickshell.env("HOME") || "";
        Quickshell.execDetached([home + "/.config/hypr/scripts/theme-switch.sh", mode]);
    }

    function setLockscreenPreset(presetId) {
        const home = Quickshell.env("HOME") || "";
        activeLockscreen = presetId;
        Quickshell.execDetached([home + "/.config/hypr/scripts/lockscreen-switch.sh", "set", presetId]);
    }

    function refreshLockscreen() {
        if (!lockscreenProbe.running)
            lockscreenProbe.running = true;
    }

    function nextWallpaper() {
        const home = Quickshell.env("HOME") || "";
        Quickshell.execDetached([home + "/.config/hypr/scripts/wallpaper.sh", "--next"]);
    }

    Process {
        id: lockscreenProbe
        command: [
            (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/lockscreen-switch.sh",
            "current-id"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const val = String(text || "").trim();
                if (val)
                    appWin.activeLockscreen = val;
            }
        }
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (appWin.panelOpen)
                appWin.revealed = true;
        }
    }

    Component.onCompleted: {
        appScope.forceActiveFocus();
        if (panelOpen) {
            refreshLockscreen();
            revealTimer.restart();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            appScope.forceActiveFocus();
            refreshLockscreen();
            revealTimer.restart();
        } else {
            revealTimer.stop();
            revealed = false;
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
    WlrLayershell.namespace: "quickshell-appearance"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask

    color: "transparent"

    Region {
        id: emptyMask
    }

    FocusScope {
        id: appScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: appWin.closeRequested()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_D) {
                appWin.runTheme("qs-dark");
                event.accepted = true;
            } else if (event.key === Qt.Key_L) {
                appWin.runTheme("qs-light");
                event.accepted = true;
            } else if (event.key === Qt.Key_T) {
                appWin.runTheme("toggle");
                event.accepted = true;
            } else if (event.key === Qt.Key_W) {
                appWin.nextWallpaper();
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: appWin.panelOpen
            onClicked: appWin.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.isRetro ? (appWin.barHeight + 6) : appWin.barHeight
            z: 50
            barH: appWin.barHeight
            screen: appWin.screen
            active: appWin.panelOpen
            currentTarget: "appearance"
            barHitTester: appWin.barHitTester
            onMenuHovered: (scr, target) => appWin.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => appWin.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => appWin.barWorkspaceClicked(wsId)
            onOutsideClicked: appWin.closeRequested()
        }

        // Borde sutil inferior de la barra superior a ambos lados del desplegable
        Rectangle {
            visible: !appWin.notchMode && !Theme.isRetro
            anchors.left: parent.left
            anchors.right: appDock.left
            anchors.rightMargin: appDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            y: appWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: appWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: appWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            visible: !appWin.notchMode && !Theme.isRetro
            anchors.left: appDock.right
            anchors.leftMargin: appDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            anchors.right: parent.right
            y: appWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: appWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: appWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Popout compacto de Apariencia acoplado arriba-derecha (o centrado flotante a 8px en modo notch)
        Item {
            id: appDock
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.topMargin: Theme.isRetro ? 0 : (appWin.notchMode ? (appWin.barHeight + 8) : appWin.barHeight)
            anchors.bottomMargin: Theme.isRetro ? (appWin.barHeight + 14) : 0
            x: appWin.notchMode ? Math.round((parent.width - width) / 2) : Math.max(0, parent.width - width - 18)
            width: 392
            height: appWin.revealed ? (appBody.implicitHeight + 28) : 0
            opacity: appWin.revealed ? 1.0 : 0.0

            Behavior on height {
                NumberAnimation {
                    duration: appWin.revealed ? Theme.animNormal : Theme.animClose
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: appWin.revealed ? Theme.curveDecel : Theme.curveAccel
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: appWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }

            ConcaveCorner {
                position: "top-right"
                size: Theme.concaveRadius
                color: Theme.surfacePopout
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.right: appSurface.left
                visible: !appWin.notchMode && !Theme.isRetro && appDock.height >= Theme.concaveRadius
            }

            ConcaveCorner {
                position: "top-left"
                size: Theme.concaveRadius
                color: Theme.surfacePopout
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.left: appSurface.right
                visible: !appWin.notchMode && !Theme.isRetro && appDock.height >= Theme.concaveRadius
            }

            // Sombra dura offset 2px (solo Retro)
            Rectangle {
                visible: Theme.isRetro && appDock.height > 2
                x: 2
                y: 2
                width: parent.width
                height: parent.height
                color: Theme.outline
            }

            Item {
                id: appSurface
                anchors.fill: parent
                clip: true

                readonly property real cornerR: Math.max(2, Math.min(Theme.radiusLarge, height - Theme.concaveRadius))
                readonly property real halfB: Theme.popoutBorderWidth / 2.0

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: (appWin.notchMode || Theme.isRetro) ? parent.height : (parent.height + Theme.radiusLarge)
                    radius: Theme.radiusLarge
                    color: Theme.surfacePopout
                    border.width: (appWin.notchMode || Theme.isRetro) ? Theme.popoutBorderWidth : 0
                    border.color: Theme.popoutBorder
                    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 20
                    showCrosshairs: true
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    visible: !appWin.notchMode && !Theme.isRetro && appDock.height >= Theme.concaveRadius

                    ShapePath {
                        strokeWidth: Theme.popoutBorderWidth
                        strokeColor: Theme.popoutBorder
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        startX: appSurface.halfB
                        startY: Theme.concaveRadius

                        PathLine {
                            x: appSurface.halfB
                            y: appSurface.height - appSurface.cornerR
                        }
                        PathArc {
                            x: appSurface.cornerR
                            y: appSurface.height - appSurface.halfB
                            radiusX: appSurface.cornerR - appSurface.halfB
                            radiusY: appSurface.cornerR - appSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: appSurface.width - appSurface.cornerR
                            y: appSurface.height - appSurface.halfB
                        }
                        PathArc {
                            x: appSurface.width - appSurface.halfB
                            y: appSurface.height - appSurface.cornerR
                            radiusX: appSurface.cornerR - appSurface.halfB
                            radiusY: appSurface.cornerR - appSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: appSurface.width - appSurface.halfB
                            y: Theme.concaveRadius
                        }
                    }
                }

                HudBrackets {
                    anchors.fill: parent
                    showTopCorners: appWin.notchMode
                    bracketColor: Theme.primary
                    accentCornerColor: Theme.hudAmber
                    accentTopLeft: appWin.notchMode
                    bracketOpacity: 0.48
                    bracketSize: 9
                    showEdgeTicks: true
                    tagText: "CFG // UI"
                }

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: appBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    y: appWin.revealed ? 12 : -10
                    spacing: 12

                    Behavior on y {
                        NumberAnimation {
                            duration: appWin.revealed ? Theme.animNormal : Theme.animClose
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: appWin.revealed ? Theme.curveDecel : Theme.curveAccel
                        }
                    }

                    // Cabecera
                    HudSectionHeader {
                        visible: Theme.isHud
                        prefix: "SYS //"
                        title: "APARIENCIA"
                        statusText: "HUD"
                    }

                    RowLayout {
                        visible: !Theme.isHud
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            visible: !Theme.isRetro
                            text: "󰏘"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(16)
                            color: Theme.primary
                        }

                        RetroIcon {
                            name: "theme"
                            iconSize: Theme.fs(14)
                            color: Theme.primary
                        }

                        Text {
                            text: Theme.isHud ? "SYS // APARIENCIA" : "Apariencia"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(15)
                            font.weight: Font.Bold
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            height: 24
                            width: modePillTxt.implicitWidth + 14
                            radius: Theme.radiusFull
                            color: Theme.isRetro ? Theme.primary : Theme.surfaceContainer

                            Text {
                                id: modePillTxt
                                anchors.centerIn: parent
                                text: Theme.isRetro ? "RETRO" : (Theme.isHud ? "HUD" : (Theme.isDark ? "Oscuro" : "Claro"))
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Theme.isRetro ? Font.Bold : Font.Normal
                                color: Theme.isRetro ? Theme.fgOnPrimary : Theme.fgSubtle
                            }
                        }
                    }

                    // Selector rápido de temas Quickshell
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 6
                        rowSpacing: 6

                        Repeater {
                            model: [
                                { id: "qs-dark",  mode: "dark",  glyph: "󰖔", label: "Cyber Osc.", span: 1 },
                                { id: "qs-light", mode: "light", glyph: "󰖨", label: "Cyber Cla.", span: 1 },
                                { id: "hud",      mode: "hud",   glyph: "◈", label: "HUD",        span: 1 },
                                { id: "retro",    mode: "retro", glyph: "󰌽", label: "Retro",      span: 1 }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: Theme.themeName === modelData.mode

                                Layout.columnSpan: modelData.span || 1
                                Layout.fillWidth: true
                                Layout.preferredHeight: 40
                                radius: Theme.radiusMedium
                                color: selected
                                    ? (Theme.isRetro ? Theme.primary : Theme.primaryContainer)
                                    : (tBtnM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                border.width: (selected || Theme.isRetro) ? 1 : 0
                                border.color: selected
                                    ? (Theme.isRetro ? Theme.primary : Qt.alpha(Theme.isHud ? Theme.hudAmber : Theme.primary, 0.65))
                                    : Theme.outlineVariant
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Rectangle {
                                    visible: Theme.isHud && selected
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 2
                                    color: Theme.hudAmber
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    RetroIcon {
                                        name: {
                                            if (modelData.mode === "dark") return "moon";
                                            if (modelData.mode === "light") return "sun";
                                            if (modelData.mode === "hud") return "hud";
                                            return "retro";
                                        }
                                        iconSize: Theme.fs(12)
                                        color: selected ? Theme.fgOnPrimary : Theme.fg
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: {
                                            if (Theme.isRetro)
                                                return modelData.label;
                                            if (Theme.isHud) {
                                                if (modelData.mode === "dark") return "[D] " + modelData.label;
                                                if (modelData.mode === "light") return "[L] " + modelData.label;
                                                if (modelData.mode === "hud") return "[>] " + modelData.label;
                                                return "[R] " + modelData.label;
                                            }
                                            return modelData.glyph + "  " + modelData.label;
                                        }
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: selected ? Font.Bold : Font.Medium
                                        color: selected
                                            ? (Theme.isRetro ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer)
                                            : Theme.fg
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: tBtnM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: appWin.runTheme(modelData.id)
                                }
                            }
                        }
                    }

                    // Siguiente wallpaper
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54
                        radius: Theme.radiusMedium
                        color: wallM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 16
                                color: wallM.containsMouse ? Theme.primary : Theme.primaryContainer
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰸨"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(16)
                                    color: wallM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: "Siguiente wallpaper"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: "Rotar fondo del tema activo"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    color: Theme.fgSubtle
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: wallKeyTxt.implicitWidth + 12
                                radius: Theme.radiusFull
                                color: Theme.surfaceContainerHigh

                                Text {
                                    id: wallKeyTxt
                                    anchors.centerIn: parent
                                    text: "Super+W"
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(11)
                                    color: Theme.fgSubtle
                                }
                            }
                        }

                        MouseArea {
                            id: wallM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: appWin.nextWallpaper()
                        }
                    }

                    // Estilo de pantalla de bloqueo (Hyprlock · nativo Quickshell)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "󰌾"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(13)
                                color: Theme.primary
                            }

                            Text {
                                text: "LOCKSCREEN"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Bold
                                font.letterSpacing: 0.6
                                color: Theme.fgSubtle
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: lockPillTxt.implicitWidth + 14
                                radius: Theme.radiusFull
                                color: Theme.surfaceContainer

                                Text {
                                    id: lockPillTxt
                                    anchors.centerIn: parent
                                    text: appWin.activeLockscreen === "editorial"
                                        ? "Editorial"
                                        : (appWin.activeLockscreen === "login-panel" ? "Login Panel" : "Tema")
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(11)
                                    color: Theme.fgSubtle
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    { id: "theme", label: "Tema" },
                                    { id: "editorial", label: "Editorial" },
                                    { id: "login-panel", label: "Login Panel" }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool selected: appWin.activeLockscreen === modelData.id

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 36
                                    radius: Theme.radiusSmall
                                    color: selected
                                        ? Theme.primaryContainer
                                        : (lkOptM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                    border.width: selected ? 1 : 0
                                    border.color: Qt.alpha(Theme.primary, 0.55)
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: selected ? Font.Bold : Font.Medium
                                        color: selected ? Theme.fgOnPrimaryContainer : Theme.fg
                                    }

                                    MouseArea {
                                        id: lkOptM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: appWin.setLockscreenPreset(modelData.id)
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
