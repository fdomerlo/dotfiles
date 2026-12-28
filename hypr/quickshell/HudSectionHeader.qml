import QtQuick
import QtQuick.Layouts

// Cabecera técnica reutilizable FUI ECHO:
//   ◈ SYS // TÍTULO ───────────── [ STATUS ]
// En modos no-HUD se oculta automáticamente (o se usa como Row normal según el contenedor).
Item {
    id: hdr

    property string glyph: "◈"
    property string prefix: "SYS //"
    property string title: ""
    property string statusText: ""
    property color accentColor: Theme.primary
    property color glyphColor: Theme.hudAmber
    property color statusColor: Theme.primary
    property bool showLine: true

    implicitHeight: row.implicitHeight
    Layout.fillWidth: true

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 8

        Text {
            visible: hdr.glyph.length > 0
            text: hdr.glyph
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(12)
            font.weight: Font.Bold
            color: hdr.glyphColor
        }

        Text {
            visible: hdr.prefix.length > 0
            text: hdr.prefix
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(10)
            font.weight: Font.DemiBold
            font.letterSpacing: Theme.hudLabelTracking
            color: Theme.fgSubtle
        }

        Text {
            text: hdr.title.toUpperCase()
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fs(12)
            font.weight: Font.Bold
            font.letterSpacing: Theme.hudLabelTracking
            color: Theme.fg
        }

        Rectangle {
            visible: hdr.showLine
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.alignment: Qt.AlignVCenter
            color: Qt.alpha(hdr.accentColor, 0.24)
        }

        Rectangle {
            visible: hdr.statusText.length > 0
            implicitWidth: statusTxt.implicitWidth + 12
            implicitHeight: statusTxt.implicitHeight + 6
            radius: Theme.radiusSmall
            color: Qt.alpha(hdr.statusColor, 0.12)
            border.width: 1
            border.color: Qt.alpha(hdr.statusColor, 0.36)

            Text {
                id: statusTxt
                anchors.centerIn: parent
                text: "[ " + hdr.statusText.toUpperCase() + " ]"
                font.family: Theme.monoFontFamily
                font.features: ({ "tnum": 1 })
                font.pixelSize: Theme.fs(10)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                color: hdr.statusColor
            }
        }
    }
}
