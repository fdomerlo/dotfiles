import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Tarjetas flotantes de telemetría en la capa de escritorio (WlrLayer.Bottom),
// click-through (mask vacía) y sin reserva de espacio (ExclusionMode.Ignore).
// Estructuradas en los 4 cuellos de botella del desarrollo asistido por IA:
// GPU/VRAM, Memoria/zRAM, Contención PSI/Térmica y NVMe/Red/Servicios,
// siguiendo la estética y legibilidad de tarjetas de la pestaña Sistema.
PanelWindow {
    id: win

    required property var sysState
    property int barHeight: 42
    property bool activeOnScreen: true
    property string position: "right" // "right" | "left"

    readonly property bool isLeft: position === "left"
    readonly property int panelWidth: 396
    readonly property bool ready: Boolean(sysState && sysState.telemetryReady)
    readonly property bool hasGpu: Boolean(sysState && sysState.gpuAvailable)

    readonly property color cardBg: Theme.isHud ? Theme.surfaceGlass : Qt.alpha(Theme.surfaceContainer, Theme.isDark ? 0.88 : 0.94)
    readonly property color cardBorder: Theme.isHud ? Theme.hudRim : Qt.alpha(Theme.outlineVariant, 0.55)

    readonly property int memPct: (sysState && sysState.memTotalGiB > 0)
        ? Math.round((sysState.memUsedGiB * 100) / sysState.memTotalGiB)
        : 0
    readonly property real maxPsi: sysState
        ? Math.max(sysState.psiCpuAvg10, sysState.psiMemAvg10, sysState.psiIoAvg10)
        : 0.0

    visible: activeOnScreen
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: isLeft
        right: !isLeft
    }
    margins {
        top: barHeight + 14
        bottom: 14
        left: isLeft ? 18 : 0
        right: isLeft ? 0 : 18
    }

    implicitWidth: panelWidth
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    function fmtRateKB(kbs) {
        const v = Number(kbs) || 0;
        if (v >= 1024)
            return (v / 1024.0).toFixed(1) + " M/s";
        if (v >= 100)
            return Math.round(v) + " K/s";
        return v.toFixed(1) + " K/s";
    }

    function fmtDiskRateMB(mbs) {
        const v = Number(mbs) || 0;
        if (v >= 100)
            return Math.round(v) + " MB/s";
        return v.toFixed(1) + " MB/s";
    }

    function fmtGiBFromMiB(mib) {
        return (Number(mib || 0) / 1024.0).toFixed(1);
    }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: cardsCol.implicitHeight
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: cardsCol
            width: parent.width
            spacing: 12

            // 1. TARJETA GPU & VRAM (visible si existe dGPU)
            Rectangle {
                visible: win.hasGpu
                Layout.fillWidth: true
                Layout.preferredHeight: gpuCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.primary, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.primary
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: gpuCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "󰢮  GPU"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.primary
                        }

                        Text {
                            text: (win.sysState && win.sysState.gpuName) ? win.sysState.gpuName : ""
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(11)
                            color: Theme.fgSubtle
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: ((win.sysState && win.sysState.gpuTempC >= 0) ? (win.sysState.gpuTempC + "°C") : "--") +
                                  ((win.sysState && win.sysState.gpuPowerW >= 0) ? (" · " + Math.round(win.sysState.gpuPowerW) + "W") : "")
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.Bold
                            color: (win.sysState && win.sysState.gpuTempC >= 82) ? Theme.error : Theme.fgMuted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        TelemetryDonut {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 98
                            implicitHeight: 98
                            strokeWidth: 5
                            centerPixelSize: 15
                            subPixelSize: 10
                            labelPixelSize: 9
                            primaryRatio: (win.sysState && win.sysState.gpuVramTotalMiB > 0)
                                ? (win.sysState.gpuVramUsedMiB / win.sysState.gpuVramTotalMiB)
                                : 0
                            warnThreshold: 0.80
                            critThreshold: 0.92
                            centerText: win.sysState ? (win.fmtGiBFromMiB(win.sysState.gpuVramUsedMiB) + "G") : "0G"
                            subText: win.sysState ? ("/ " + win.fmtGiBFromMiB(win.sysState.gpuVramTotalMiB) + "G") : ""
                            label: "VRAM"
                            baseColor: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: (win.sysState ? win.sysState.gpuCorePct : 0) + "%"
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(24)
                                    font.weight: Font.Bold
                                    color: (win.sysState && win.sysState.gpuCorePct >= 90) ? Theme.error : Theme.fg
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "VRAM " + (win.sysState ? win.sysState.gpuVramPct : 0) + "%"
                                    font.family: Theme.monoFontFamily
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.Bold
                                    color: (win.sysState && win.sysState.gpuVramPct >= 92)
                                        ? Theme.error
                                        : ((win.sysState && win.sysState.gpuVramPct >= 80) ? Theme.hudAmber : Theme.primary)
                                }
                            }

                            HudWaveGraph {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 56
                                values: win.sysState ? win.sysState.gpuHistory : []
                                lineColor: Theme.primary
                                warnThreshold: 80
                                critThreshold: 92
                            }
                        }
                    }
                }
            }

            // 2. TARJETA MEMORIA & ZRAM (Arco abierto de 2 segmentos + cifras limpias)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: memCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.secondary, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.secondary
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: memCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "  MEMORIA"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.secondary
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: win.memPct + "%"
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.Bold
                            color: win.memPct >= 90 ? Theme.error : Theme.fgMuted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        TelemetryDonut {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 98
                            implicitHeight: 98
                            strokeWidth: 5
                            centerPixelSize: 15
                            subPixelSize: 10
                            labelPixelSize: 9
                            primaryRatio: (win.sysState && win.sysState.memTotalGiB > 0)
                                ? (win.sysState.memUsedGiB / win.sysState.memTotalGiB)
                                : 0
                            secondaryRatio: (win.sysState && win.sysState.memTotalGiB > 0)
                                ? (win.sysState.memCacheGiB / win.sysState.memTotalGiB)
                                : 0
                            warnThreshold: 0.78
                            critThreshold: 0.90
                            centerText: win.sysState ? (win.sysState.memAvailableGiB.toFixed(1) + "G") : "0G"
                            subText: "LIBRE"
                            label: "RAM"
                            baseColor: Theme.secondary
                            secondaryColor: Qt.alpha(Theme.primary, 0.32)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: win.sysState
                                    ? (win.sysState.memUsedGiB.toFixed(1) + " / " + win.sysState.memTotalGiB.toFixed(1) + " GiB")
                                    : "0.0 / 0.0 GiB"
                                font.family: Theme.monoFontFamily
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Theme.fs(20)
                                font.weight: Font.Bold
                                color: win.memPct >= 90 ? Theme.error : Theme.fg
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: win.sysState
                                    ? ("Caché " + win.sysState.memCacheGiB.toFixed(1) + "G · Disp " + win.sysState.memAvailableGiB.toFixed(1) + "G")
                                    : ""
                                font.family: Theme.monoFontFamily
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgMuted
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (win.sysState && win.sysState.swapTotalGiB > 0)
                                    ? ("Swap " + win.sysState.swapUsedGiB.toFixed(1) + " / " + win.sysState.swapTotalGiB.toFixed(1) + " GiB")
                                    : "Sin swap"
                                font.family: Theme.monoFontFamily
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Theme.fs(11)
                                color: (win.sysState && (win.sysState.swapInKBs > 10 || win.sysState.swapOutKBs > 10))
                                    ? Theme.hudAmber
                                    : Theme.fgSubtle
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: Boolean(win.sysState && (win.sysState.swapInKBs > 0 || win.sysState.swapOutKBs > 0))
                                Layout.fillWidth: true
                                text: "Paginación ↓" + Math.round(win.sysState ? win.sysState.swapInKBs : 0) +
                                      " ↑" + Math.round(win.sysState ? win.sysState.swapOutKBs : 0) + " K/s"
                                font.family: Theme.monoFontFamily
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Bold
                                color: Theme.hudAmber
                            }
                        }
                    }
                }
            }

            // 3. TARJETA CPU (Frecuencia, carga y sparkline ~60s)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: cpuCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.primary, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.primary
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: cpuCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "  CPU"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.primary
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            visible: Boolean(win.sysState && win.sysState.cpuFreqGhz > 0)
                            text: (win.sysState ? win.sysState.cpuFreqGhz.toFixed(2) : "0.00") + " GHz"
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(12)
                            color: (win.sysState && win.sysState.cpuThrottling) ? Theme.error : Theme.fgSubtle
                        }

                        Text {
                            visible: Boolean(win.sysState && win.sysState.cpuTempC >= 0)
                            text: (win.sysState ? win.sysState.cpuTempC : 0) + "°C"
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.Bold
                            color: (win.sysState && (win.sysState.cpuTempC >= 82 || win.sysState.cpuThrottling))
                                ? Theme.error
                                : Theme.fgMuted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: (win.sysState ? win.sysState.cpuUsage : 0) + "%"
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(24)
                            font.weight: Font.Bold
                            color: (win.sysState && win.sysState.cpuUsage >= 85) ? Theme.error : Theme.fg
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (win.sysState && win.sysState.cpuModel) ? win.sysState.cpuModel : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(11)
                            color: Theme.fgMuted
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "carga " + (win.sysState ? win.sysState.loadAvg : "0.00")
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(12)
                            color: Theme.fgSubtle
                        }
                    }

                    HudWaveGraph {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 56
                        values: win.sysState ? win.sysState.cpuHistory : []
                        lineColor: Theme.primary
                        warnThreshold: 75
                        critThreshold: 90
                    }
                }
            }

            // 4. TARJETA CONTENCIÓN (PSI) & TÉRMICA
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: psiCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.hudAmber, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.hudAmber
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: psiCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "󰓅  PSI & TÉRMICA"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.hudAmber
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "C:" + (win.sysState ? win.sysState.psiCpuAvg10.toFixed(1) : "0.0") +
                                  " M:" + (win.sysState ? win.sysState.psiMemAvg10.toFixed(1) : "0.0") +
                                  " I:" + (win.sysState ? win.sysState.psiIoAvg10.toFixed(1) : "0.0")
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                            color: win.maxPsi >= 20.0
                                ? Theme.error
                                : (win.maxPsi >= 5.0 ? Theme.hudAmber : Theme.fgMuted)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        PsiEqualizer {
                            cpuPsi: win.sysState ? win.sysState.psiCpuAvg10 : 0
                            memPsi: win.sysState ? win.sysState.psiMemAvg10 : 0
                            ioPsi: win.sysState ? win.sysState.psiIoAvg10 : 0
                            implicitHeight: 50
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Rectangle {
                            width: 1
                            Layout.fillHeight: true
                            color: Qt.alpha(Theme.outlineVariant, 0.55)
                        }

                        ThermalMeter {
                            Layout.fillWidth: true
                            label: "CPU"
                            value: win.sysState ? win.sysState.cpuTempC : -1
                            alertFlag: Boolean(win.sysState && win.sysState.cpuThrottling)
                            subText: (win.sysState && win.sysState.cpuThrottling) ? "THROT" : ""
                        }

                        ThermalMeter {
                            visible: win.hasGpu
                            Layout.fillWidth: true
                            label: "GPU"
                            value: win.sysState ? win.sysState.gpuTempC : -1
                            subText: (win.sysState && win.sysState.gpuPowerW >= 0)
                                ? (Math.round(win.sysState.gpuPowerW) + "W")
                                : ""
                        }

                        ThermalMeter {
                            visible: Boolean(win.sysState && win.sysState.nvmeTempC >= 0)
                            Layout.fillWidth: true
                            label: "NVME"
                            value: win.sysState ? win.sysState.nvmeTempC : -1
                            warmThreshold: 55
                            hotThreshold: 70
                            maxRange: 80
                        }
                    }
                }
            }

            // 5. TARJETA NVME & DISCO (I/O espejo + uso raíz)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: diskCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.tertiary, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.tertiary
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: diskCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "󰋊  NVME & DISCO"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.tertiary
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "R " + win.fmtDiskRateMB(win.sysState ? win.sysState.diskReadMBs : 0) +
                                  " · W " + win.fmtDiskRateMB(win.sysState ? win.sysState.diskWriteMBs : 0)
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                            color: Theme.fgMuted
                        }
                    }

                    MirrorSparkline {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        topValues: win.sysState ? win.sysState.diskReadHistory : []
                        bottomValues: win.sysState ? win.sysState.diskWriteHistory : []
                        minScale: 8.0
                        topColor: Theme.secondary
                        bottomColor: Theme.hudAmber
                    }

                    StorageBar {
                        Layout.fillWidth: true
                        label: "Raíz /"
                        usedText: win.sysState ? win.sysState.diskUsed : "0G"
                        totalText: win.sysState ? win.sysState.diskTotal : "0G"
                        percent: win.sysState ? win.sysState.diskPercent : 0
                    }
                }
            }

            // 6. TARJETA RED & SERVICIOS CRÍTICOS
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: netCardCol.implicitHeight + 40
                radius: Theme.radiusMedium
                color: win.cardBg
                border.width: 1
                border.color: win.cardBorder

                Behavior on color { ColorAnimation { duration: Theme.animNormal } }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 16
                    lineColor: Qt.alpha(Theme.primary, 0.03)
                }

                HudBrackets {
                    anchors.fill: parent
                    bracketColor: Theme.primary
                    bracketOpacity: 0.42
                    bracketSize: 7
                }

                ColumnLayout {
                    id: netCardCol
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: (win.sysState && win.sysState.netLabel)
                                ? ("󰛳  RED · " + win.sysState.netLabel.toUpperCase())
                                : "󰛳  RED & SERVICIOS"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(13)
                            font.weight: Font.Bold
                            color: Theme.primary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: "↓" + win.fmtRateKB(win.sysState ? win.sysState.netRxKBs : 0) +
                                  " · ↑" + win.fmtRateKB(win.sysState ? win.sysState.netTxKBs : 0)
                            font.family: Theme.monoFontFamily
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                            color: Theme.fgMuted
                        }
                    }

                    MirrorSparkline {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        topValues: win.sysState ? win.sysState.netRxHistory : []
                        bottomValues: win.sysState ? win.sysState.netTxHistory : []
                        minScale: 64.0
                        topColor: Theme.primary
                        bottomColor: Theme.tertiary
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: Boolean(win.sysState && win.sysState.services && win.sysState.services.length > 0)

                        Repeater {
                            model: win.sysState ? win.sysState.services : []

                            ServicePill {
                                required property var modelData
                                label: String(modelData.label || "")
                                status: String(modelData.status || "idle")
                                detail: String(modelData.detail || "")
                            }
                        }
                    }
                }
            }
        }
    }
}
