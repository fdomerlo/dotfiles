import QtQuick
import QtQuick.Shapes

// Esquina de unión vectorial con la barra superior:
// - En modos dark / light: curva cóncava invertida estilo Caelestia.
// - En modo HUD (FUI ECHO): bisel técnico recto a 45° con hairline cian.
//
// `position` indica los dos bordes sólidos del triángulo de unión:
//   - "top-right": borde superior + derecho (va a la IZQUIERDA de un popout superior)
//   - "top-left" : borde superior + izquierdo (va a la DERECHA de un popout superior)
//   - "bottom-left" / "bottom-right": variantes inferiores
Item {
    id: corner
    z: 2

    property int size: Theme.concaveRadius
    property color color: Theme.surface
    property string position: "top-left"
    property int borderWidth: 0
    property color borderColor: "transparent"

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    readonly property real rotDeg: {
        if (corner.position === "top-right")
            return 90;
        if (corner.position === "bottom-right")
            return 180;
        if (corner.position === "bottom-left")
            return 270;
        return 0;
    }

    // Variante curva (dark / light)
    Shape {
        visible: !Theme.isHud && corner.size > 0
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        rotation: corner.rotDeg

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: corner.color
            Behavior on fillColor { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
            startX: 0
            startY: 0

            PathLine { x: corner.size; y: 0 }
            PathArc {
                x: 0
                y: corner.size
                radiusX: corner.size
                radiusY: corner.size
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 0; y: 0 }
        }

        ShapePath {
            strokeWidth: corner.borderWidth
            strokeColor: corner.borderWidth > 0 ? corner.borderColor : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            startX: corner.size
            startY: -corner.borderWidth / 2.0

            PathArc {
                x: -corner.borderWidth / 2.0
                y: corner.size
                radiusX: corner.size + corner.borderWidth / 2.0
                radiusY: corner.size + corner.borderWidth / 2.0
                direction: PathArc.Counterclockwise
            }
        }
    }

    // Variante biselada 45° (INIT // HUD · FUI ECHO)
    Shape {
        visible: Theme.isHud && corner.size > 0
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        rotation: corner.rotDeg

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: corner.color
            Behavior on fillColor { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
            startX: 0
            startY: 0

            PathLine { x: corner.size; y: 0 }
            PathLine { x: 0; y: corner.size }
            PathLine { x: 0; y: 0 }
        }

        ShapePath {
            strokeWidth: corner.borderWidth
            strokeColor: corner.borderWidth > 0 ? corner.borderColor : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            startX: corner.size
            startY: 0
            PathLine { x: 0; y: corner.size }
        }
    }
}
