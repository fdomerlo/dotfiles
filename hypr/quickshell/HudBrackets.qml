import QtQuick
import QtQuick.Shapes

// Retícula táctica FUI ECHO: escuadras finas (corner brackets) en las esquinas
// y opcionalmente micro-código técnico (0x01 / SYS // ...). Solo visible cuando
// Theme.isHud está activo; coste cero en los modos dark / light.
Item {
    id: root

    property bool active: Theme.isHud
    property color bracketColor: Theme.primary
    property color accentCornerColor: bracketColor
    property bool accentTopLeft: false
    property real bracketOpacity: 0.52
    property int bracketSize: 9
    property real strokeWidth: 1.0
    property int inset: 0
    property bool showTopCorners: true
    property bool showBottomCorners: true
    property bool showPerimeter: false
    property real perimeterOpacity: 0.14
    property bool showEdgeTicks: false
    property string tagText: ""
    property color tagColor: Qt.alpha(bracketColor, 0.56)
    property string tagPosition: "top-right" // "top-right" | "bottom-right"

    visible: active && width > bracketSize * 2 && height > bracketSize * 2
    z: 20

    Shape {
        id: frameShape
        anchors.fill: parent
        anchors.margins: root.inset
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        readonly property real w: Math.max(0, width)
        readonly property real h: Math.max(0, height)
        readonly property real s: Math.max(0, Math.min(root.bracketSize, Math.floor(Math.min(w, h) / 3)))
        readonly property real b: root.strokeWidth / 2.0
        readonly property color c: Qt.alpha(root.bracketColor, root.bracketOpacity)

        // Perímetro hairline opcional ultra-sutil
        ShapePath {
            strokeWidth: root.showPerimeter ? 1 : 0
            strokeColor: root.showPerimeter ? Qt.alpha(root.bracketColor, root.perimeterOpacity) : "transparent"
            fillColor: "transparent"
            startX: frameShape.b; startY: frameShape.b
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.b }
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.h - frameShape.b }
            PathLine { x: frameShape.b; y: frameShape.h - frameShape.b }
            PathLine { x: frameShape.b; y: frameShape.b }
        }

        // Esquina superior izquierda ┌
        ShapePath {
            strokeWidth: root.showTopCorners ? root.strokeWidth : 0
            strokeColor: root.showTopCorners
                ? Qt.alpha(root.accentTopLeft ? root.accentCornerColor : root.bracketColor, root.bracketOpacity)
                : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            startX: frameShape.b
            startY: frameShape.s
            PathLine { x: frameShape.b; y: frameShape.b }
            PathLine { x: frameShape.s; y: frameShape.b }
        }

        // Esquina superior derecha ┐
        ShapePath {
            strokeWidth: root.showTopCorners ? root.strokeWidth : 0
            strokeColor: root.showTopCorners ? frameShape.c : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            startX: frameShape.w - frameShape.s
            startY: frameShape.b
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.b }
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.s }
        }

        // Esquina inferior izquierda └
        ShapePath {
            strokeWidth: root.showBottomCorners ? root.strokeWidth : 0
            strokeColor: root.showBottomCorners ? frameShape.c : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            startX: frameShape.b
            startY: frameShape.h - frameShape.s
            PathLine { x: frameShape.b; y: frameShape.h - frameShape.b }
            PathLine { x: frameShape.s; y: frameShape.h - frameShape.b }
        }

        // Esquina inferior derecha ┘
        ShapePath {
            strokeWidth: root.showBottomCorners ? root.strokeWidth : 0
            strokeColor: root.showBottomCorners ? frameShape.c : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            startX: frameShape.w - frameShape.s
            startY: frameShape.h - frameShape.b
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.h - frameShape.b }
            PathLine { x: frameShape.w - frameShape.b; y: frameShape.h - frameShape.s }
        }

        // Muescas de calibración opcionales centradas en los bordes laterales e inferior
        ShapePath {
            strokeWidth: root.showEdgeTicks ? 1 : 0
            strokeColor: root.showEdgeTicks ? Qt.alpha(root.bracketColor, root.bracketOpacity * 0.72) : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            startX: frameShape.b
            startY: Math.round(frameShape.h / 2)
            PathLine { x: frameShape.b + 4; y: Math.round(frameShape.h / 2) }
            PathMove { x: frameShape.w - frameShape.b; y: Math.round(frameShape.h / 2) }
            PathLine { x: frameShape.w - frameShape.b - 4; y: Math.round(frameShape.h / 2) }
            PathMove { x: Math.round(frameShape.w / 2); y: frameShape.h - frameShape.b }
            PathLine { x: Math.round(frameShape.w / 2); y: frameShape.h - frameShape.b - 4 }
        }
    }

    Text {
        visible: root.tagText.length > 0
        anchors.top: root.tagPosition === "top-right" ? parent.top : undefined
        anchors.bottom: root.tagPosition === "bottom-right" ? parent.bottom : undefined
        anchors.right: parent.right
        anchors.topMargin: root.tagPosition === "top-right" ? (root.inset + 3) : 0
        anchors.bottomMargin: root.tagPosition === "bottom-right" ? (root.inset + 3) : 0
        anchors.rightMargin: root.inset + root.bracketSize + 4
        text: root.tagText
        font.family: Theme.monoFontFamily
        font.pixelSize: Theme.fs(9)
        font.letterSpacing: 1.0
        color: root.tagColor
    }
}
