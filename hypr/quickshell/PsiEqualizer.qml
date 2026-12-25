import QtQuick
import QtQuick.Layouts

// Ecualizador vertical de 3 barras para Pressure Stall Information (CPU / MEM / IO).
// En reposo (0.00) casi desaparece visualmente; en ámbar >= 5.0 y rojo sólido >= 20.0.
Item {
    id: eq

    property real cpuPsi: 0.0
    property real memPsi: 0.0
    property real ioPsi: 0.0
    property bool compact: false
    property bool showLabels: !compact

    readonly property bool hasContention: cpuPsi >= 5.0 || memPsi >= 5.0 || ioPsi >= 5.0

    implicitWidth: row.implicitWidth
    implicitHeight: compact ? 16 : 44

    function barColor(v) {
        if (v >= 20.0)
            return Theme.error;
        if (v >= 5.0)
            return Theme.hudAmber;
        if (v >= 1.0)
            return Qt.alpha(Theme.primary, 0.65);
        return Qt.alpha(Theme.outline, 0.35);
    }

    function barRatio(v) {
        if (v <= 0.05)
            return 0.14;
        // Curva suave: 5.0 -> ~0.38, 20.0 -> ~0.72, 40+ -> 1.0
        return Math.max(0.16, Math.min(1.0, Math.sqrt(v / 40.0)));
    }

    Row {
        id: row
        anchors.fill: parent
        spacing: eq.compact ? 2 : 7

        Repeater {
            model: [
                { key: "C", val: eq.cpuPsi },
                { key: "M", val: eq.memPsi },
                { key: "I", val: eq.ioPsi }
            ]

            delegate: Column {
                required property var modelData
                spacing: eq.showLabels ? 3 : 0
                anchors.bottom: parent.bottom

                Item {
                    width: eq.compact ? 4 : 10
                    height: eq.showLabels ? Math.max(14, eq.height - 15) : eq.height
                    anchors.horizontalCenter: parent.horizontalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: eq.compact ? 1 : 2
                        color: Qt.alpha(Theme.outline, 0.16)
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Math.max(2, Math.round(parent.height * eq.barRatio(modelData.val)))
                        radius: eq.compact ? 1 : 2
                        color: eq.barColor(modelData.val)

                        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }
                }

                Text {
                    visible: eq.showLabels
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.key
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fs(10)
                    font.weight: modelData.val >= 5.0 ? Font.Bold : Font.DemiBold
                    color: modelData.val >= 20.0 ? Theme.error : (modelData.val >= 5.0 ? Theme.hudAmber : Theme.fgSubtle)
                }
            }
        }
    }
}
