import QtQuick
import QtQuick.Layouts

// Indicador térmico/energético con tipografía tabular y micro-barra termómetro debajo.
// Curva térmica: < 65°C neutro/verde -> 65–82°C naranja -> > 82°C rojo.
Item {
    id: meter

    property string label: "CPU"
    property real value: -1
    property string unit: "°C"
    property real minRange: 25
    property real maxRange: 95
    property real warmThreshold: 65
    property real hotThreshold: 82
    property string subText: ""
    property bool alertFlag: false

    readonly property bool available: value >= 0
    readonly property color thermalColor: {
        if (!available)
            return Theme.fgSubtle;
        if (value > hotThreshold || alertFlag)
            return Theme.error;
        if (value >= warmThreshold)
            return Theme.hudAmber;
        return Theme.hudEmerald;
    }
    readonly property real fillRatio: available
        ? Math.max(0.06, Math.min(1.0, (value - minRange) / Math.max(1, maxRange - minRange)))
        : 0.0

    implicitHeight: col.implicitHeight
    implicitWidth: 84

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: meter.label
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Bold
                font.letterSpacing: 0.6
                color: meter.alertFlag ? Theme.error : Theme.fgSubtle
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: meter.subText.length > 0
                text: meter.subText
                font.family: Theme.monoFontFamily
                font.features: ({ "tnum": 1 })
                font.pixelSize: Theme.fs(10)
                font.weight: Font.Medium
                color: meter.alertFlag ? Theme.error : Theme.fgMuted
                elide: Text.ElideRight
            }
        }

        Text {
            text: meter.available ? (Math.round(meter.value) + meter.unit) : "--"
            font.family: Theme.monoFontFamily
            font.features: ({ "tnum": 1 })
            font.pixelSize: Theme.fs(20)
            font.weight: Font.Bold
            color: (meter.available && (meter.value > meter.hotThreshold || meter.alertFlag))
                ? Theme.error
                : Theme.fg
        }

        Rectangle {
            Layout.fillWidth: true
            height: 4
            radius: 2
            color: Qt.alpha(Theme.outline, 0.28)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * meter.fillRatio)
                radius: 2
                color: meter.thermalColor

                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
        }
    }
}
