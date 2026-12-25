import QtQuick

// Píldora minimalista de estado de servicio (PODMAN, VPN, AI, extras en local.json).
// Normal (ok): dot verde tenue y borde sutil; idle: discreto; down: rojo alto contraste.
Rectangle {
    id: pill

    property string label: "SVC"
    property string status: "idle" // "ok" | "idle" | "down"
    property string detail: ""

    readonly property bool isDown: status === "down"
    readonly property bool isOk: status === "ok"

    implicitHeight: 26
    implicitWidth: row.implicitWidth + 18
    radius: Theme.radiusFull

    color: isDown
        ? Theme.errorContainer
        : (isOk ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
    border.width: 1
    border.color: isDown
        ? Theme.error
        : (isOk ? Qt.alpha(Theme.hudEmerald, 0.36) : Qt.alpha(Theme.outlineVariant, 0.45))

    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            width: 7
            height: 7
            radius: 3.5
            anchors.verticalCenter: parent.verticalCenter
            color: pill.isDown
                ? Theme.error
                : (pill.isOk ? Qt.alpha(Theme.hudEmerald, 0.92) : Qt.alpha(Theme.fgSubtle, 0.45))
        }

        Text {
            text: pill.label
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(11)
            font.weight: pill.isDown ? Font.Bold : Font.DemiBold
            font.letterSpacing: 0.4
            color: pill.isDown
                ? Theme.fgOnErrorContainer
                : (pill.isOk ? Theme.fg : Theme.fgSubtle)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: pill.detail.length > 0 && (pill.isOk || pill.isDown)
            text: pill.detail
            font.family: Theme.monoFontFamily
            font.features: ({ "tnum": 1 })
            font.pixelSize: Theme.fs(10)
            color: pill.isDown ? Theme.fgOnErrorContainer : Theme.fgMuted
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
