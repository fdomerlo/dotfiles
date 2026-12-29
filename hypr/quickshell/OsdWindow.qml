import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: osdWin

    required property bool osdVisible
    required property string osdKind
    required property int osdValue
    required property bool osdMuted
    property int barHeight: 42

    property bool revealed: false

    readonly property bool isMic: osdKind === "mic"
    readonly property bool isBrightness: osdKind === "brightness"
    readonly property bool isCaps: osdKind === "caps"
    readonly property bool isNum: osdKind === "num"
    readonly property bool isLock: isCaps || isNum
    readonly property bool isVolume: !isMic && !isBrightness && !isLock
    readonly property bool isBoosted: isVolume && !osdMuted && osdValue > 100
    readonly property bool lockActive: isLock && !osdMuted

    readonly property real barFraction: {
        if (isLock)
            return lockActive ? 1.0 : 0.0;
        if (isMic)
            return osdMuted ? 0.0 : 1.0;
        if (isVolume && osdMuted)
            return 0.0;
        const maxVal = isVolume && osdValue > 100 ? 150.0 : 100.0;
        return Math.max(0.0, Math.min(1.0, osdValue / maxVal));
    }

    readonly property string iconGlyph: {
        if (isCaps)
            return "󰪛";
        if (isNum)
            return "󰎠";
        if (isMic)
            return osdMuted ? "󰍭" : "󰍬";
        if (isBrightness) {
            if (osdValue <= 33)
                return "󰃞";
            if (osdValue <= 66)
                return "󰃟";
            return "󰃠";
        }
        if (osdMuted || osdValue <= 0)
            return "󰖁";
        if (osdValue <= 33)
            return "󰕿";
        if (osdValue <= 66)
            return "󰖀";
        return "󰕾";
    }

    readonly property string titleText: {
        if (Theme.isHud) {
            if (isCaps)
                return "KEY // CAPS";
            if (isNum)
                return "KEY // NUM";
            if (isMic)
                return "MIC // INPUT";
            if (isBrightness)
                return "DISP // BRT";
            return "AUDIO // VOL";
        }
        if (isCaps)
            return "Bloq Mayús";
        if (isNum)
            return "Bloq Num";
        if (isMic)
            return "Micrófono";
        if (isBrightness)
            return "Brillo";
        return "Volumen";
    }

    readonly property string valueText: {
        if (isLock)
            return lockActive ? "Activado" : "Desactivado";
        if (isMic)
            return osdMuted ? "Silenciado" : "Activo";
        if (isVolume && osdMuted)
            return "Mudo";
        return osdValue + "%";
    }

    readonly property bool isAlertState: (!isLock && (osdMuted || isBoosted))

    readonly property color stateAccent: {
        if (isLock)
            return lockActive ? Theme.primary : Theme.fgSubtle;
        if (isAlertState)
            return Theme.error;
        if (isBrightness)
            return Theme.secondary;
        return Theme.primary;
    }

    readonly property color badgeBg: {
        if (isLock)
            return lockActive ? Theme.primaryContainer : Theme.surfaceContainer;
        if (isAlertState)
            return Theme.errorContainer;
        if (isBrightness)
            return Theme.secondaryContainer;
        return Theme.primaryContainer;
    }

    readonly property color badgeFg: {
        if (isLock)
            return lockActive ? Theme.fgOnPrimaryContainer : Theme.fgSubtle;
        if (isAlertState)
            return Theme.fgOnErrorContainer;
        if (isBrightness)
            return Theme.fgOnSecondaryContainer;
        return Theme.fgOnPrimaryContainer;
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (osdWin.osdVisible)
                osdWin.revealed = true;
        }
    }

    Component.onCompleted: {
        if (osdVisible)
            revealTimer.restart();
    }

    onOsdVisibleChanged: {
        if (osdVisible) {
            revealTimer.restart();
        } else {
            revealTimer.stop();
            revealed = false;
        }
    }

    anchors {
        bottom: true
    }
    margins {
        bottom: Theme.isRetro ? (osdWin.barHeight + 24) : 48
    }

    implicitWidth: 304
    implicitHeight: 76

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    color: "transparent"

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        width: 288
        height: 62
        y: osdWin.revealed ? 7 : 24
        opacity: osdWin.revealed ? 1.0 : 0.0
        scale: osdWin.revealed ? 1.0 : 0.90
        radius: Theme.isRetro ? 0 : (Theme.isHud ? 2 : (height / 2))
        color: Theme.isHud ? Qt.alpha(Theme.surface, 0.94) : Theme.surface
        border.width: (Theme.isHud || Theme.isRetro) ? 1 : 2
        border.color: Theme.isHud
            ? Qt.alpha(osdWin.isAlertState ? Theme.error : (osdWin.isLock && !osdWin.lockActive ? Theme.outline : Theme.primary), 0.28)
            : (Theme.isRetro
                ? (osdWin.isAlertState ? Theme.error : Theme.outline)
                : (osdWin.isAlertState ? Theme.error : (osdWin.isLock && !osdWin.lockActive ? Theme.outline : Theme.primary)))
        clip: true

        HudBrackets {
            anchors.fill: parent
            bracketColor: osdWin.isAlertState ? Theme.error : (osdWin.barFraction >= 0.85 && !osdWin.isLock ? Theme.hudAmber : Theme.primary)
            bracketOpacity: 0.72
            bracketSize: 8
        }

        Behavior on y {
            NumberAnimation {
                duration: osdWin.revealed ? Theme.animTab : Theme.animClose
                easing.type: Easing.BezierSpline
                easing.bezierCurve: osdWin.revealed ? Theme.curveExpressive : Theme.curveAccel
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: osdWin.revealed ? Theme.animFast : Theme.animClose
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: osdWin.revealed ? Theme.animCard : Theme.animClose
                easing.type: osdWin.revealed ? Easing.OutBack : Easing.BezierSpline
                easing.overshoot: 1.15
                easing.bezierCurve: osdWin.revealed ? Theme.curveExpressive : Theme.curveAccel
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 18
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: Theme.isRetro ? 0 : (Theme.isHud ? 2 : 19)
                border.width: Theme.isRetro ? 1 : 0
                border.color: osdWin.isAlertState ? Theme.error : Theme.outline
                color: Theme.isRetro
                    ? (osdWin.isAlertState ? Theme.error : Theme.primary)
                    : osdWin.badgeBg

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                Text {
                    visible: !Theme.isRetro
                    anchors.centerIn: parent
                    text: {
                        if (!Theme.isHud)
                            return osdWin.iconGlyph;
                        if (osdWin.isCaps) return "CAP";
                        if (osdWin.isNum) return "NUM";
                        if (osdWin.isMic) return osdWin.osdMuted ? "OFF" : "MIC";
                        if (osdWin.isBrightness) return "BRT";
                        return (osdWin.osdMuted || osdWin.osdValue <= 0) ? "MUT" : "VOL";
                    }
                    font.family: Theme.isHud ? Theme.monoFontFamily : Theme.fontFamily
                    font.pixelSize: Theme.fs(Theme.isHud ? 11 : 18)
                    font.weight: Theme.isHud ? Font.Bold : Font.Normal
                    font.letterSpacing: Theme.isHud ? 0.6 : 0.0
                    color: osdWin.badgeFg
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                RetroIcon {
                    anchors.centerIn: parent
                    name: {
                        if (osdWin.isCaps) return "caps";
                        if (osdWin.isNum) return "num";
                        if (osdWin.isMic) return osdWin.osdMuted ? "mic-off" : "mic";
                        if (osdWin.isBrightness) return "brightness";
                        if (osdWin.osdMuted || osdWin.osdValue <= 0) return "muted";
                        if (osdWin.osdValue <= 33) return "vol-low";
                        if (osdWin.osdValue <= 66) return "vol-mid";
                        return "vol-high";
                    }
                    iconSize: Theme.fs(18)
                    color: osdWin.isAlertState ? Theme.fgOnError : Theme.fgOnPrimary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: osdWin.titleText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fs(13)
                        font.weight: Font.DemiBold
                        color: Theme.fg
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Text {
                        text: osdWin.valueText
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fs(12)
                        font.weight: Font.Bold
                        color: osdWin.isAlertState
                            ? Theme.error
                            : (osdWin.isLock && !osdWin.lockActive ? Theme.fgSubtle : Theme.fgMuted)
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8

                    // Barra continua Material 3 (dark / light)
                    Rectangle {
                        id: track
                        visible: !Theme.isHud && !Theme.isRetro
                        anchors.fill: parent
                        radius: 4
                        color: Theme.surfaceContainerHighest
                    }

                    Rectangle {
                        id: fill
                        visible: !Theme.isHud && !Theme.isRetro
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(osdWin.barFraction > 0 ? 8 : 0, track.width * osdWin.barFraction)
                        radius: 4
                        color: osdWin.stateAccent

                        Behavior on width {
                            NumberAnimation {
                                duration: 180
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.curveDecel
                            }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }
                    }

                    // Barra segmentada (FUI ECHO en HUD · bloques LCD secos en Retro)
                    Row {
                        visible: Theme.isHud || Theme.isRetro
                        anchors.fill: parent
                        spacing: Theme.isRetro ? 2 : 3

                        Repeater {
                            model: 20
                            Rectangle {
                                required property int index
                                readonly property real segFrac: (index + 1) / 20.0
                                readonly property bool lit: osdWin.barFraction > 0 && segFrac <= osdWin.barFraction + 0.025
                                width: Math.max(3, Math.floor((parent.width - 19 * (Theme.isRetro ? 2 : 3)) / 20))
                                height: parent.height
                                radius: Theme.isRetro ? 0 : 1
                                color: !lit
                                    ? (Theme.isRetro ? Theme.surfaceContainerHigh : Qt.alpha(Theme.outline, 0.38))
                                    : (osdWin.isAlertState
                                        ? Theme.error
                                        : (Theme.isRetro
                                            ? Theme.primary
                                            : (segFrac > 0.85 && !osdWin.isLock ? Theme.hudAmber : osdWin.stateAccent)))
                                Behavior on color { ColorAnimation { duration: Theme.isRetro ? 40 : 90 } }
                            }
                        }
                    }
                }
            }
        }
    }
}
