import QtQuick
import QtQuick.Shapes

// Medidor radial abierto (arco 240° con marcas radiales de escala y anillo hairline interior),
// alineado al estilo HudGauge de la pestaña Sistema. Soporta 1 o 2 segmentos
// (ej. RAM comprometida + caché/zRAM) y regla de color anti-fatiga visual.
Item {
    id: donut

    property real primaryRatio: 0.0     // 0.0 .. 1.0
    property real secondaryRatio: 0.0   // 0.0 .. 1.0 (opcional, se apila tras primaryRatio)
    property real warnThreshold: 0.80
    property real critThreshold: 0.92
    property string centerText: "0%"
    property string subText: ""
    property string label: ""
    property color baseColor: Theme.primary
    property color secondaryColor: Qt.alpha(Theme.secondary, 0.45)
    property int strokeWidth: 5
    property int centerPixelSize: 15
    property int subPixelSize: 10
    property int labelPixelSize: 9

    readonly property real clampedPrimary: Math.max(0.0, Math.min(1.0, primaryRatio))
    readonly property real clampedSecondary: Math.max(0.0, Math.min(1.0 - clampedPrimary, secondaryRatio))

    property real animPrimary: clampedPrimary
    property real animSecondary: clampedSecondary

    Behavior on animPrimary {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }
    Behavior on animSecondary {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    readonly property color activeColor: {
        if (clampedPrimary >= critThreshold)
            return Theme.error;
        if (clampedPrimary >= warnThreshold)
            return Theme.hudAmber;
        return baseColor;
    }

    implicitWidth: 98
    implicitHeight: 98

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real outerR: Math.max(20, Math.min(width, height) / 2 - 7)
    readonly property real startDeg: 150
    readonly property real sweepMax: 240

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Pista de fondo (arco abierto 240°)
        ShapePath {
            strokeWidth: donut.strokeWidth
            strokeColor: Qt.alpha(Theme.outline, 0.36)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: donut.cx
                centerY: donut.cy
                radiusX: donut.outerR
                radiusY: donut.outerR
                startAngle: donut.startDeg
                sweepAngle: donut.sweepMax
            }
        }

        // Anillo interior hairline táctico
        ShapePath {
            strokeWidth: 1
            strokeColor: Qt.alpha(donut.activeColor, 0.18)
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: donut.cx
                centerY: donut.cy
                radiusX: Math.max(12, donut.outerR - 8)
                radiusY: Math.max(12, donut.outerR - 8)
                startAngle: donut.startDeg
                sweepAngle: donut.sweepMax
            }
        }

        // Segmento secundario (caché / zRAM)
        ShapePath {
            strokeWidth: donut.animSecondary > 0.005 ? donut.strokeWidth : 0
            strokeColor: donut.secondaryColor
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: donut.cx
                centerY: donut.cy
                radiusX: donut.outerR
                radiusY: donut.outerR
                startAngle: donut.startDeg + (donut.sweepMax * donut.animPrimary)
                sweepAngle: Math.max(0, donut.sweepMax * donut.animSecondary)
            }
        }

        // Segmento primario (VRAM o RAM comprometida)
        ShapePath {
            strokeWidth: donut.animPrimary > 0.004 ? donut.strokeWidth : 0
            strokeColor: donut.activeColor
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            Behavior on strokeColor { ColorAnimation { duration: Theme.animFast } }

            PathAngleArc {
                centerX: donut.cx
                centerY: donut.cy
                radiusX: donut.outerR
                radiusY: donut.outerR
                startAngle: donut.startDeg
                sweepAngle: Math.max(3, donut.sweepMax * donut.animPrimary)
            }
        }
    }

    // Marcas radiales de escala (13 ticks a lo largo de los 240°)
    Repeater {
        model: 13
        Rectangle {
            required property int index
            readonly property real deg: donut.startDeg + (donut.sweepMax / 12.0) * index
            readonly property real rad: deg * Math.PI / 180.0
            readonly property bool lit: (index / 12.0) <= donut.animPrimary + 0.01
            readonly property bool litSecondary: !lit && (donut.animSecondary > 0.005)
                && ((index / 12.0) <= (donut.animPrimary + donut.animSecondary + 0.01))
            readonly property real rTick: donut.outerR + 4.5
            x: donut.cx + Math.cos(rad) * rTick - width / 2
            y: donut.cy + Math.sin(rad) * rTick - height / 2
            width: (index % 3 === 0) ? 4 : 2
            height: 1.5
            rotation: deg
            color: lit
                ? Qt.alpha(donut.activeColor, 0.88)
                : (litSecondary ? Qt.alpha(donut.secondaryColor, 0.80) : Qt.alpha(Theme.outline, 0.45))
        }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: donut.centerText
            font.family: Theme.monoFontFamily
            font.features: ({ "tnum": 1 })
            font.pixelSize: Theme.fs(donut.centerPixelSize)
            font.weight: Font.Bold
            color: donut.clampedPrimary >= donut.critThreshold ? Theme.error : Theme.fg
        }

        Text {
            visible: donut.subText.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: donut.subText
            font.family: Theme.monoFontFamily
            font.features: ({ "tnum": 1 })
            font.pixelSize: Theme.fs(donut.subPixelSize)
            color: Theme.fgMuted
        }

        Text {
            visible: donut.label.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: donut.label
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(donut.labelPixelSize)
            font.weight: Font.DemiBold
            font.letterSpacing: 1.0
            color: Theme.fgSubtle
        }
    }
}
