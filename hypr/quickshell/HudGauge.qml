import QtQuick
import QtQuick.Shapes

// Medidor radial vectorial FUI ECHO (arco 240° con marcas de escala y transición
// de temperatura de color cian -> ámbar -> carmesí). Imposible en CSS/Waybar.
Item {
    id: gauge

    property real value: 0
    property real minValue: 0
    property real maxValue: 100
    property real warnThreshold: 75
    property real critThreshold: 88
    property string label: "SYS"
    property string valueText: ""
    property string unit: "%"
    property color normalColor: Theme.primary

    readonly property real normVal: Math.max(0.0, Math.min(1.0, (value - minValue) / Math.max(1, maxValue - minValue)))
    property real animatedNorm: normVal

    Behavior on animatedNorm {
        NumberAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }

    readonly property color activeColor: {
        if (value >= critThreshold)
            return Theme.error;
        if (value >= warnThreshold)
            return Theme.hudAmber;
        return normalColor;
    }

    implicitWidth: 96
    implicitHeight: 96

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real outerR: Math.max(20, Math.min(width, height) / 2 - 6)
    readonly property real startDeg: 150
    readonly property real sweepMax: 240

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Pista de fondo sutil
        ShapePath {
            strokeWidth: 4
            strokeColor: Qt.alpha(Theme.outline, 0.36)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: gauge.cx
                centerY: gauge.cy
                radiusX: gauge.outerR
                radiusY: gauge.outerR
                startAngle: gauge.startDeg
                sweepAngle: gauge.sweepMax
            }
        }

        // Anillo interior hairline táctico
        ShapePath {
            strokeWidth: 1
            strokeColor: Qt.alpha(gauge.activeColor, 0.16)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: gauge.cx
                centerY: gauge.cy
                radiusX: Math.max(12, gauge.outerR - 7)
                radiusY: Math.max(12, gauge.outerR - 7)
                startAngle: gauge.startDeg
                sweepAngle: gauge.sweepMax
            }
        }

        // Arco activo de telemetría
        ShapePath {
            strokeWidth: 4
            strokeColor: gauge.activeColor
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            Behavior on strokeColor { ColorAnimation { duration: Theme.animFast } }

            PathAngleArc {
                centerX: gauge.cx
                centerY: gauge.cy
                radiusX: gauge.outerR
                radiusY: gauge.outerR
                startAngle: gauge.startDeg
                sweepAngle: Math.max(3, gauge.sweepMax * gauge.animatedNorm)
            }
        }
    }

    // Marcas radiales de escala (13 ticks a lo largo de los 240°)
    Repeater {
        model: 13
        Rectangle {
            required property int index
            readonly property real deg: gauge.startDeg + (gauge.sweepMax / 12.0) * index
            readonly property real rad: deg * Math.PI / 180.0
            readonly property bool lit: (index / 12.0) <= gauge.animatedNorm + 0.01
            readonly property real rTick: gauge.outerR + 4.5
            x: gauge.cx + Math.cos(rad) * rTick - width / 2
            y: gauge.cy + Math.sin(rad) * rTick - height / 2
            width: (index % 3 === 0) ? 4 : 2
            height: 1.5
            rotation: deg
            color: lit ? Qt.alpha(gauge.activeColor, 0.85) : Qt.alpha(Theme.outline, 0.45)
        }
    }

    // Lectura central en monoespaciada
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        spacing: 1

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.valueText.length > 0 ? gauge.valueText : (Math.round(gauge.value) + gauge.unit)
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(15)
            font.weight: Font.Bold
            color: gauge.value >= gauge.critThreshold ? Theme.error : Theme.fg
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.label
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(9)
            font.weight: Font.DemiBold
            font.letterSpacing: 1.1
            color: Theme.fgSubtle
        }
    }
}
