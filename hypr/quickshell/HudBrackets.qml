import QtQuick
import QtQuick.Shapes

// Retícula táctica FUI ECHO: escuadras finas (corner brackets) en las esquinas
// y opcionalmente micro-código técnico (0x01 / SYS // ...). Solo visible cuando
// Theme.isHud está activo; coste cero en los modos dark / light.
Item {
    id: root

    property bool active: Theme.isHud
    property color bracketColor: Theme.primary
    property real bracketOpacity: 0.52
    property int bracketSize: 9
    property real strokeWidth: 1.0
    property int inset: 0
    property bool showTopCorners: true
    property bool showBottomCorners: true
    property bool showPerimeter: false
    property real perimeterOpacity: 0.14
    property string tagText: ""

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
            strokeColor: root.showTopCorners ? frameShape.c : "transparent"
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
    }

    Text {
        visible: root.tagText.length > 0
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: root.inset + 3
        anchors.rightMargin: root.inset + root.bracketSize + 4
        text: root.tagText
        font.family: Theme.monoFontFamily
        font.pixelSize: Theme.fs(9)
        font.letterSpacing: 1.0
        color: Qt.alpha(root.bracketColor, 0.48)
    }
}
