import QtQuick
import QtQuick.Layouts

// Barra horizontal fina para almacenamiento NVMe / contenedores con marcas en 80% y 90%.
Item {
    id: bar

    property string label: "Raíz /"
    property string usedText: "0G"
    property string totalText: "0G"
    property int percent: 0

    readonly property int clampedPct: Math.max(0, Math.min(100, percent))
    readonly property color fillColor: {
        if (clampedPct >= 90)
            return Theme.error;
        if (clampedPct >= 80)
            return Theme.hudAmber;
        return Theme.primary;
    }

    implicitHeight: col.implicitHeight
    implicitWidth: 200

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: bar.label
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fs(11)
                font.weight: Font.Medium
                color: Theme.fgMuted
            }

            Item { Layout.fillWidth: true }

            Text {
                text: bar.usedText + " / " + bar.totalText + " (" + bar.clampedPct + "%)"
                font.family: Theme.monoFontFamily
                font.features: ({ "tnum": 1 })
                font.pixelSize: Theme.fs(11)
                font.weight: Font.Medium
                color: bar.clampedPct >= 90 ? Theme.error : (bar.clampedPct >= 80 ? Theme.hudAmber : Theme.fg)
            }
        }

        Item {
            Layout.fillWidth: true
            height: 7

            Rectangle {
                anchors.fill: parent
                radius: 3.5
                color: Theme.surfaceContainerHighest
            }

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(6, Math.round(parent.width * (bar.clampedPct / 100.0)))
                radius: 3.5
                color: bar.fillColor
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            // Marcador umbral 80%
            Rectangle {
                x: Math.round(parent.width * 0.80)
                width: 1
                height: parent.height + 2
                y: -1
                color: Qt.alpha(Theme.hudAmber, 0.70)
            }

            // Marcador umbral 90%
            Rectangle {
                x: Math.round(parent.width * 0.90)
                width: 1
                height: parent.height + 2
                y: -1
                color: Qt.alpha(Theme.error, 0.80)
            }
        }
    }
}
