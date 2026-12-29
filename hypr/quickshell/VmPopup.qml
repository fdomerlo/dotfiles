import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: vmWin

    required property bool panelOpen
    property var sysState: null
    property int barHeight: 40
    property bool notchMode: false
    property var barHitTester: null

    signal closeRequested()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    readonly property string vmScript: (Quickshell.env("HOME") || "") + "/.config/hypr/scripts/vm-menu.sh"

    property bool revealed: false
    property bool loading: false
    property bool busy: false
    property bool quickemuAvailable: true
    property bool hasVirtioShared: false
    property string vmsDir: (Quickshell.env("HOME") || "") + "/VMs"
    property var vms: []

    // Vistas: "list" | "snapshots" | "create-iso" | "import-disk"
    property string currentView: "list"
    property string expandedVmName: ""
    property string statusText: ""
    property bool statusError: false

    // Estado de Snapshots
    property var selectedVm: null
    property bool snapsLoading: false
    property var snapshots: []
    property string confirmSnapTag: ""

    // Estado de listas para wizards (ISO / Disco)
    property bool assetsLoading: false
    property string assetsScope: "vms"
    property var isoItems: []
    property var diskItems: []

    // Formulario Crear desde ISO
    property string isoPath: ""
    property string isoVmName: ""
    property string isoOsPreset: "win10"      // win10 | win11 | win-ide | linux
    property string isoDiskSize: "64G"
    property string isoRamSize: "4G"
    property string isoBootMode: "efi"        // efi | legacy
    property string isoVirtioAction: "download" // shared | download | none
    property string isoLocAction: "keep"      // keep | move | copy

    // Formulario Importar disco
    property string diskPath: ""
    property string diskVmName: ""
    property string diskOsPreset: "linux"     // win10 | win11 | win-ide | linux
    property string diskBootMode: "efi"       // efi | legacy
    property string diskLocAction: "keep"     // keep | move | copy

    readonly property int runningCount: {
        let c = 0;
        for (let i = 0; i < vms.length; i++) {
            if (vms[i] && vms[i].running)
                c += 1;
        }
        return c;
    }

    readonly property string statusBadge: {
        if (!quickemuAvailable)
            return "Sin quickemu";
        if (runningCount > 0)
            return runningCount + (runningCount === 1 ? " activa" : " activas");
        return vms.length + (vms.length === 1 ? " VM" : " VMs");
    }

    function setStatus(msg, isError) {
        statusText = msg || "";
        statusError = Boolean(isError);
        if (msg && !isError)
            statusClearTimer.restart();
        else
            statusClearTimer.stop();
    }

    function backToList() {
        currentView = "list";
        confirmSnapTag = "";
        setStatus("", false);
        vmScope.forceActiveFocus();
        refresh();
    }

    function refresh() {
        if (!panelOpen || listProc.running)
            return;
        loading = true;
        listProc.running = true;
    }

    function runVmCmd(args, closeAfter, statusMsg) {
        if (closeAfter) {
            vmWin.closeRequested();
            Quickshell.execDetached([vmScript].concat(args));
            return;
        }
        if (busy)
            return;
        busy = true;
        setStatus(statusMsg || "Ejecutando...", false);
        actionProc.command = [vmScript].concat(args);
        actionProc.running = true;
    }

    function openSnapshots(vm) {
        selectedVm = vm;
        snapshots = [];
        confirmSnapTag = "";
        currentView = "snapshots";
        snapsLoading = true;
        setStatus("", false);
        snapsProc.command = [vmScript, "json-snapshots", vm.name];
        snapsProc.running = true;
    }

    function openCreateIso() {
        isoPath = "";
        isoVmName = "";
        isoOsPreset = "win10";
        isoDiskSize = "64G";
        isoRamSize = "4G";
        isoBootMode = "efi";
        isoVirtioAction = hasVirtioShared ? "shared" : "download";
        isoLocAction = "keep";
        assetsScope = "vms";
        currentView = "create-iso";
        setStatus("", false);
        loadIsos("vms");
    }

    function loadIsos(scope) {
        assetsScope = scope || "vms";
        assetsLoading = true;
        isoItems = [];
        isoListProc.command = [vmScript, "json-isos", assetsScope === "home" ? "--home" : "vms"];
        isoListProc.running = true;
    }

    function openImportDisk() {
        diskPath = "";
        diskVmName = "";
        diskOsPreset = "linux";
        diskBootMode = "efi";
        diskLocAction = "keep";
        assetsScope = "vms";
        currentView = "import-disk";
        setStatus("", false);
        loadDisks("vms");
    }

    function loadDisks(scope) {
        assetsScope = scope || "vms";
        assetsLoading = true;
        diskItems = [];
        diskListProc.command = [vmScript, "json-disks", assetsScope === "home" ? "--home" : "vms"];
        diskListProc.running = true;
    }

    function submitCreateIso() {
        const iso = isoPathInput.text.trim();
        const name = isoNameInput.text.trim();
        const dsz = isoDiskInput.text.trim().toUpperCase();
        const ram = isoRamInput.text.trim();
        if (!iso) {
            setStatus("Indicá o elegí un archivo .iso.", true);
            return;
        }
        if (!name || !/^[A-Za-z0-9._-]+$/.test(name)) {
            setStatus("Nombre inválido (usá letras, números, '-', '_' o '.').", true);
            return;
        }
        if (!/^[0-9]+[GMK]$/.test(dsz)) {
            setStatus("Tamaño de disco inválido (ej. 64G).", true);
            return;
        }
        const ramNorm = (ram.toLowerCase() === "auto" || ram === "") ? "auto" : ram.toUpperCase();
        if (ramNorm !== "auto" && !/^[0-9]+[GM]$/.test(ramNorm)) {
            setStatus("RAM inválida (ej. 4G o auto).", true);
            return;
        }
        const needVirtio = (isoOsPreset === "win10" || isoOsPreset === "win11");
        const vAct = needVirtio ? isoVirtioAction : "none";
        const willOpenTerm = (isoLocAction === "copy" || vAct === "download");
        if (willOpenTerm) {
            vmWin.closeRequested();
            Quickshell.execDetached([vmScript, "create-from-iso", iso, name, isoOsPreset, dsz, ramNorm, isoBootMode, vAct, isoLocAction]);
            return;
        }
        busy = true;
        setStatus("Creando VM " + name + "...", false);
        wizardProc.command = [vmScript, "create-from-iso", iso, name, isoOsPreset, dsz, ramNorm, isoBootMode, vAct, isoLocAction];
        wizardProc.running = true;
    }

    function submitImportDisk() {
        const disk = diskPathInput.text.trim();
        const name = diskNameInput.text.trim();
        if (!disk) {
            setStatus("Indicá o elegí un archivo .qcow2 / .img.", true);
            return;
        }
        if (!name || !/^[A-Za-z0-9._-]+$/.test(name)) {
            setStatus("Nombre inválido (usá letras, números, '-', '_' o '.').", true);
            return;
        }
        if (diskLocAction === "copy") {
            vmWin.closeRequested();
            Quickshell.execDetached([vmScript, "import-disk", disk, name, diskOsPreset, diskBootMode, diskLocAction]);
            return;
        }
        busy = true;
        setStatus("Importando VM " + name + "...", false);
        wizardProc.command = [vmScript, "import-disk", disk, name, diskOsPreset, diskBootMode, diskLocAction];
        wizardProc.running = true;
    }

    Process {
        id: listProc
        command: [vmWin.vmScript, "json-list"]
        stdout: StdioCollector {
            onStreamFinished: {
                vmWin.loading = false;
                try {
                    const data = JSON.parse(this.text || "{}");
                    vmWin.quickemuAvailable = Boolean(data.available !== false);
                    vmWin.hasVirtioShared = Boolean(data.hasVirtioShared);
                    if (data.vmsDir)
                        vmWin.vmsDir = String(data.vmsDir);
                    vmWin.vms = Array.isArray(data.vms) ? data.vms : [];
                } catch (e) {
                    vmWin.setStatus("Error al leer listado de VMs.", true);
                }
            }
        }
        onExited: (exitCode) => {
            vmWin.loading = false;
            if (exitCode !== 0 && vmWin.vms.length === 0)
                vmWin.setStatus("No se pudo consultar vm-menu.sh.", true);
        }
    }

    Process {
        id: snapsProc
        stdout: StdioCollector {
            onStreamFinished: {
                vmWin.snapsLoading = false;
                try {
                    const data = JSON.parse(this.text || "{}");
                    vmWin.snapshots = Array.isArray(data.snapshots) ? data.snapshots : [];
                } catch (e) {
                    vmWin.setStatus("Error al leer snapshots.", true);
                }
            }
        }
        onExited: () => { vmWin.snapsLoading = false; }
    }

    Process {
        id: isoListProc
        stdout: StdioCollector {
            onStreamFinished: {
                vmWin.assetsLoading = false;
                try {
                    const data = JSON.parse(this.text || "{}");
                    vmWin.isoItems = Array.isArray(data.items) ? data.items : [];
                } catch (e) {
                    vmWin.isoItems = [];
                }
            }
        }
        onExited: () => { vmWin.assetsLoading = false; }
    }

    Process {
        id: diskListProc
        stdout: StdioCollector {
            onStreamFinished: {
                vmWin.assetsLoading = false;
                try {
                    const data = JSON.parse(this.text || "{}");
                    vmWin.diskItems = Array.isArray(data.items) ? data.items : [];
                } catch (e) {
                    vmWin.diskItems = [];
                }
            }
        }
        onExited: () => { vmWin.assetsLoading = false; }
    }

    Process {
        id: actionProc
        onExited: (exitCode) => {
            vmWin.busy = false;
            if (exitCode === 0) {
                vmWin.setStatus("Acción enviada.", false);
                delayedRefresh.restart();
            } else {
                vmWin.setStatus("Error al ejecutar la acción (código " + exitCode + ").", true);
            }
        }
    }

    Process {
        id: wizardProc
        stderr: StdioCollector {
            id: wizardErr
        }
        onExited: (exitCode) => {
            vmWin.busy = false;
            if (exitCode === 0) {
                vmWin.setStatus("VM configurada correctamente.", false);
                vmWin.currentView = "list";
                vmWin.refresh();
            } else {
                const msg = String(wizardErr.text || "").trim().replace(/^Error:\s*/i, "");
                vmWin.setStatus(msg || ("Error al configurar la VM (código " + exitCode + ")."), true);
            }
        }
    }

    Timer {
        id: delayedRefresh
        interval: 900
        repeat: false
        onTriggered: vmWin.refresh()
    }

    Timer {
        id: statusClearTimer
        interval: 3400
        repeat: false
        onTriggered: {
            if (!vmWin.statusError)
                vmWin.statusText = "";
        }
    }

    Timer {
        id: pollTimer
        interval: 6000
        repeat: true
        running: vmWin.panelOpen && vmWin.currentView === "list" && !vmWin.busy
        onTriggered: vmWin.refresh()
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (vmWin.panelOpen)
                vmWin.revealed = true;
        }
    }

    Component.onCompleted: {
        vmScope.forceActiveFocus();
        if (panelOpen) {
            refresh();
            revealTimer.restart();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            currentView = "list";
            expandedVmName = "";
            confirmSnapTag = "";
            setStatus("", false);
            vmScope.forceActiveFocus();
            refresh();
            revealTimer.restart();
        } else {
            revealTimer.stop();
            revealed = false;
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-vms"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask
    color: "transparent"

    Region { id: emptyMask }

    FocusScope {
        id: vmScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: {
            if (vmWin.currentView !== "list")
                vmWin.backToList();
            else if (vmWin.expandedVmName !== "")
                vmWin.expandedVmName = "";
            else
                vmWin.closeRequested();
        }

        Keys.onPressed: event => {
            if (vmWin.currentView === "list" && event.key === Qt.Key_R) {
                vmWin.refresh();
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: vmWin.panelOpen
            onClicked: vmWin.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.isRetro ? (vmWin.barHeight + 6) : vmWin.barHeight
            z: 50
            barH: vmWin.barHeight
            screen: vmWin.screen
            active: vmWin.panelOpen
            currentTarget: ""
            barHitTester: vmWin.barHitTester
            onMenuHovered: (scr, target) => vmWin.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => vmWin.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => vmWin.barWorkspaceClicked(wsId)
            onOutsideClicked: vmWin.closeRequested()
        }

        Rectangle {
            visible: !vmWin.notchMode && !Theme.isRetro
            anchors.left: parent.left
            anchors.right: vmDock.left
            anchors.rightMargin: vmDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            y: vmWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: vmWin.revealed ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: vmWin.revealed ? Theme.animFast : Theme.animClose; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            visible: !vmWin.notchMode && !Theme.isRetro
            anchors.left: vmDock.right
            anchors.leftMargin: vmDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            anchors.right: parent.right
            y: vmWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: vmWin.revealed ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: vmWin.revealed ? Theme.animFast : Theme.animClose; easing.type: Easing.OutCubic } }
        }

        Item {
            id: vmDock
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.topMargin: Theme.isRetro ? 0 : (vmWin.notchMode ? (vmWin.barHeight + 8) : vmWin.barHeight)
            anchors.bottomMargin: Theme.isRetro ? (vmWin.barHeight + 14) : 0
            x: vmWin.notchMode ? Math.round((parent.width - width) / 2) : Math.max(0, parent.width - width - 18)
            width: 472
            readonly property int maxBodyH: Math.max(280, (vmWin.screen ? vmWin.screen.height : 900) - vmWin.barHeight - 72)
            height: vmWin.revealed ? Math.min(maxBodyH, vmBody.implicitHeight + 28) : 0
            opacity: vmWin.revealed ? 1.0 : 0.0

            Behavior on height {
                NumberAnimation {
                    duration: vmWin.revealed ? Theme.animNormal : Theme.animClose
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: vmWin.revealed ? Theme.curveDecel : Theme.curveAccel
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: vmWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }

            ConcaveCorner {
                position: "top-right"
                size: Theme.concaveRadius
                color: Theme.surfacePopout
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.right: vmSurface.left
                visible: !vmWin.notchMode && !Theme.isRetro && vmDock.height >= Theme.concaveRadius
            }

            ConcaveCorner {
                position: "top-left"
                size: Theme.concaveRadius
                color: Theme.surfacePopout
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.left: vmSurface.right
                visible: !vmWin.notchMode && !Theme.isRetro && vmDock.height >= Theme.concaveRadius
            }

            // Sombra dura offset 2px (solo Retro)
            Rectangle {
                visible: Theme.isRetro && vmDock.height > 2
                x: 2
                y: 2
                width: parent.width
                height: parent.height
                color: Theme.outline
            }

            Item {
                id: vmSurface
                anchors.fill: parent
                clip: true

                readonly property real cornerR: Math.max(2, Math.min(Theme.radiusLarge, height - Theme.concaveRadius))
                readonly property real halfB: Theme.popoutBorderWidth / 2.0

                Rectangle {
                    anchors.fill: parent
                    radius: (vmWin.notchMode || Theme.isRetro) ? Theme.radiusLarge : 0
                    bottomLeftRadius: vmSurface.cornerR
                    bottomRightRadius: vmSurface.cornerR
                    color: Theme.surfacePopout
                    border.width: (vmWin.notchMode || Theme.isRetro) ? Theme.popoutBorderWidth : 0
                    border.color: Theme.popoutBorder
                }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 20
                    showCrosshairs: true
                }

                HudBrackets {
                    anchors.fill: parent
                    showTopCorners: vmWin.notchMode
                    bracketColor: Theme.primary
                    accentCornerColor: Theme.hudAmber
                    accentTopLeft: vmWin.notchMode
                    bracketOpacity: 0.48
                    bracketSize: 9
                    showEdgeTicks: true
                    tagText: "SYS // VMS"
                }

                Shape {
                    visible: !vmWin.notchMode && !Theme.isRetro && vmDock.height > 2
                    anchors.fill: parent
                    z: 2
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.popoutBorder
                        strokeWidth: Theme.popoutBorderWidth
                        capStyle: ShapePath.FlatCap
                        startX: vmSurface.halfB
                        startY: 0
                        PathLine { x: vmSurface.halfB; y: Math.max(0, vmSurface.height - vmSurface.cornerR) }
                        PathArc {
                            x: vmSurface.cornerR
                            y: Math.max(vmSurface.halfB, vmSurface.height - vmSurface.halfB)
                            radiusX: vmSurface.cornerR - vmSurface.halfB
                            radiusY: vmSurface.cornerR - vmSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: vmSurface.width - vmSurface.cornerR; y: Math.max(vmSurface.halfB, vmSurface.height - vmSurface.halfB) }
                        PathArc {
                            x: vmSurface.width - vmSurface.halfB
                            y: Math.max(0, vmSurface.height - vmSurface.cornerR)
                            radiusX: vmSurface.cornerR - vmSurface.halfB
                            radiusY: vmSurface.cornerR - vmSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: vmSurface.width - vmSurface.halfB; y: 0 }
                    }
                }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 14
                    contentWidth: width
                    contentHeight: vmBody.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: vmBody
                        width: parent.width
                        spacing: 10

                        // Cabecera común
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                visible: vmWin.currentView !== "list"
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: Theme.radiusSmall
                                color: backMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰁍"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(14)
                                    color: Theme.fg
                                }
                                MouseArea {
                                    id: backMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: vmWin.backToList()
                                }
                            }

                            Text {
                                text: vmWin.currentView === "snapshots" ? "󰆓" : (vmWin.currentView === "create-iso" ? "󰆧" : (vmWin.currentView === "import-disk" ? "󰋊" : "󰍹"))
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(16)
                                color: Theme.primary
                            }

                            Text {
                                text: {
                                    if (vmWin.currentView === "snapshots" && vmWin.selectedVm)
                                        return "Snapshots · " + vmWin.selectedVm.name;
                                    if (vmWin.currentView === "create-iso")
                                        return "Crear VM desde ISO";
                                    if (vmWin.currentView === "import-disk")
                                        return "Importar disco existente";
                                    return Theme.isHud ? "SYS // VMS QUICKEMU" : "Máquinas virtuales";
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(14)
                                font.weight: Font.Bold
                                color: Theme.fg
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: vmWin.currentView === "list"
                                radius: Theme.radiusFull
                                color: vmWin.runningCount > 0 ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: badgeLbl.implicitWidth + 16
                                Text {
                                    id: badgeLbl
                                    anchors.centerIn: parent
                                    text: vmWin.statusBadge
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(10)
                                    font.weight: Font.DemiBold
                                    color: vmWin.runningCount > 0 ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                }
                            }

                            Rectangle {
                                visible: vmWin.currentView === "list"
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: Theme.radiusSmall
                                color: refreshMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰑐"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    color: vmWin.loading ? Theme.primary : Theme.fgSubtle
                                }
                                MouseArea {
                                    id: refreshMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: vmWin.refresh()
                                }
                            }
                        }

                        // Banner de estado
                        Rectangle {
                            visible: vmWin.statusText !== ""
                            Layout.fillWidth: true
                            implicitHeight: stLbl.implicitHeight + 12
                            radius: Theme.radiusSmall
                            color: vmWin.statusError ? Qt.rgba(0.85, 0.25, 0.25, 0.16) : Theme.primaryContainer
                            Text {
                                id: stLbl
                                anchors.fill: parent
                                anchors.margins: 6
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                text: vmWin.statusText
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: vmWin.statusError ? "#f28b82" : Theme.fgOnPrimaryContainer
                                wrapMode: Text.WordWrap
                            }
                        }

                        // =====================================================
                        // VISTA 1: LISTA DE VMS
                        // =====================================================
                        ColumnLayout {
                            visible: vmWin.currentView === "list"
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                visible: !vmWin.quickemuAvailable
                                Layout.fillWidth: true
                                implicitHeight: noQeCol.implicitHeight + 20
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainer
                                ColumnLayout {
                                    id: noQeCol
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 6
                                    Text {
                                        text: "Quickemu no está instalado"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: Font.DemiBold
                                        color: Theme.fg
                                    }
                                    Text {
                                        text: "Ejecutá 'make virt' en ~/.dotfiles para instalar Quickemu + QEMU/KVM."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        color: Theme.fgSubtle
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            Rectangle {
                                visible: vmWin.quickemuAvailable && vmWin.vms.length === 0 && !vmWin.loading
                                Layout.fillWidth: true
                                implicitHeight: emptyCol.implicitHeight + 20
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainer
                                ColumnLayout {
                                    id: emptyCol
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 6
                                    Text {
                                        text: "No hay VMs (.conf) en " + vmWin.vmsDir
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: Font.DemiBold
                                        color: Theme.fg
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        radius: Theme.radiusSmall
                                        color: chkMa.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰒍  Comprobar entorno KVM/Quickemu"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(11)
                                            color: chkMa.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            id: chkMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.runVmCmd(["check"], true, "")
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: vmWin.vms

                                Rectangle {
                                    id: vmCard
                                    required property var modelData
                                    readonly property bool isExpanded: vmWin.expandedVmName === modelData.name
                                    Layout.fillWidth: true
                                    implicitHeight: vmCardCol.implicitHeight + 16
                                    radius: Theme.radiusMedium
                                    color: vmCard.modelData.running ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                    border.width: vmCard.isExpanded ? 1 : 0
                                    border.color: Theme.primary

                                    ColumnLayout {
                                        id: vmCardCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Text {
                                                text: vmCard.modelData.running ? "󰐊" : "󰍹"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: vmCard.modelData.running ? Theme.primary : Theme.fgSubtle
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    text: vmCard.modelData.name
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: Font.DemiBold
                                                    color: Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: vmCard.modelData.running
                                                        ? ("CORRIENDO · PID " + vmCard.modelData.pid + " · " + vmCard.modelData.display)
                                                        : ("APAGADA · " + vmCard.modelData.display + (vmCard.modelData.diskExists ? "" : " · sin disco"))
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(10)
                                                    color: vmCard.modelData.running ? Theme.primary : Theme.fgSubtle
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Rectangle {
                                                Layout.preferredHeight: 26
                                                Layout.preferredWidth: qBtnLbl.implicitWidth + 16
                                                radius: Theme.radiusSmall
                                                color: qBtnMa.containsMouse ? Theme.primary : Theme.primaryContainer
                                                Text {
                                                    id: qBtnLbl
                                                    anchors.centerIn: parent
                                                    text: vmCard.modelData.running ? "Visor" : "Iniciar"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(11)
                                                    font.weight: Font.DemiBold
                                                    color: qBtnMa.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                                }
                                                MouseArea {
                                                    id: qBtnMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: vmWin.runVmCmd(["start", vmCard.modelData.name], true, "")
                                                }
                                            }

                                            MouseArea {
                                                Layout.preferredWidth: 24
                                                Layout.preferredHeight: 24
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: vmWin.expandedVmName = vmCard.isExpanded ? "" : vmCard.modelData.name
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: vmCard.isExpanded ? "󰅃" : "󰅀"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(14)
                                                    color: Theme.fgSubtle
                                                }
                                            }
                                        }

                                        // Acciones expandibles
                                        Flow {
                                            visible: vmCard.isExpanded
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: vmCard.modelData.running
                                                    ? [
                                                        { id: "acpi", label: "󰐥  Apagar ACPI", danger: false },
                                                        { id: "kill", label: "󰅖  Forzar --kill", danger: true },
                                                        { id: "log", label: "󰜷  Log en vivo", danger: false },
                                                        { id: "edit", label: "󰒓  Editar .conf", danger: false }
                                                    ]
                                                    : [
                                                        { id: "spice", label: "󰓦  SPICE", danger: false },
                                                        { id: "statusquo", label: "󰔟  Temporal", danger: false },
                                                        { id: "snaps", label: "󰆓  Snapshots", danger: false },
                                                        { id: "edit", label: "󰒓  Editar .conf", danger: false },
                                                        { id: "log", label: "󰜷  Último log", danger: false }
                                                    ]

                                                Rectangle {
                                                    required property var modelData
                                                    height: 28
                                                    width: chipLbl.implicitWidth + 16
                                                    radius: Theme.radiusSmall
                                                    color: chipMa.containsMouse
                                                        ? (modelData.danger ? "#b33a3a" : Theme.primaryContainer)
                                                        : Theme.surface
                                                    visible: modelData.id !== "log" || vmCard.modelData.hasLog || vmCard.modelData.hasLaunchLog
                                                    Text {
                                                        id: chipLbl
                                                        anchors.centerIn: parent
                                                        text: parent.modelData.label
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(11)
                                                        color: chipMa.containsMouse
                                                            ? (modelData.danger ? "#ffffff" : Theme.fgOnPrimaryContainer)
                                                            : (modelData.danger ? "#f28b82" : Theme.fg)
                                                    }
                                                    MouseArea {
                                                        id: chipMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            const act = parent.modelData.id;
                                                            const n = vmCard.modelData.name;
                                                            if (act === "acpi") vmWin.runVmCmd(["stop", n], false, "Enviando apagado ACPI a " + n + "...");
                                                            else if (act === "kill") vmWin.runVmCmd(["kill", n], false, "Deteniendo " + n + " (--kill)...");
                                                            else if (act === "spice") vmWin.runVmCmd(["start", n, "--display", "spice"], true, "");
                                                            else if (act === "statusquo") vmWin.runVmCmd(["start", n, "--status-quo"], true, "");
                                                            else if (act === "snaps") vmWin.openSnapshots(vmCard.modelData);
                                                            else if (act === "log") vmWin.runVmCmd(["log", n], true, "");
                                                            else if (act === "edit") vmWin.runVmCmd(["edit", n], true, "");
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Separador y acciones globales
                            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outlineVariant }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 6
                                rowSpacing: 6

                                Repeater {
                                    model: [
                                        { id: "quickget", glyph: "󰐕", label: "Nueva VM (quickget)" },
                                        { id: "iso",      glyph: "󰆧", label: "Crear desde ISO" },
                                        { id: "import",   glyph: "󰋊", label: "Importar disco" },
                                        { id: "dir",      glyph: "󰉋", label: "Abrir carpeta VMs" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34
                                        radius: Theme.radiusSmall
                                        color: fMa.containsMouse ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.modelData.glyph + "  " + parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(11)
                                            font.weight: Font.DemiBold
                                            color: fMa.containsMouse ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            id: fMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const id = parent.modelData.id;
                                                if (id === "quickget") vmWin.runVmCmd(["quickget"], true, "");
                                                else if (id === "iso") vmWin.openCreateIso();
                                                else if (id === "import") vmWin.openImportDisk();
                                                else if (id === "dir") vmWin.runVmCmd(["open-dir"], true, "");
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // =====================================================
                        // VISTA 2: SNAPSHOTS
                        // =====================================================
                        ColumnLayout {
                            visible: vmWin.currentView === "snapshots"
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainer
                                    border.width: 1
                                    border.color: newSnapInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: newSnapInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        clip: true
                                        Text {
                                            visible: !newSnapInput.text
                                            text: "Nombre del snapshot (ej. pre-update)"
                                            color: Theme.fgSubtle
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(11)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredHeight: 34
                                    Layout.preferredWidth: 74
                                    radius: Theme.radiusSmall
                                    color: csMa.containsMouse ? Theme.primary : Theme.primaryContainer
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰐕 Crear"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.DemiBold
                                        color: csMa.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                    }
                                    MouseArea {
                                        id: csMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const tag = newSnapInput.text.trim();
                                            if (!tag || !vmWin.selectedVm) return;
                                            newSnapInput.text = "";
                                            vmWin.runVmCmd(["snapshots-create", vmWin.selectedVm.name, tag], true, "");
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: vmWin.snapsLoading
                                text: "Consultando snapshots..."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                            }

                            Text {
                                visible: !vmWin.snapsLoading && vmWin.snapshots.length === 0
                                text: "No hay snapshots guardados para esta VM."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                            }

                            Repeater {
                                model: vmWin.snapshots
                                Rectangle {
                                    id: snapRow
                                    required property var modelData
                                    readonly property bool isConfirming: vmWin.confirmSnapTag === modelData.tag
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainer
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Text {
                                                text: snapRow.modelData.tag
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                font.weight: Font.DemiBold
                                                color: Theme.fg
                                            }
                                            Text {
                                                visible: Boolean(snapRow.modelData.date)
                                                text: snapRow.modelData.date
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(10)
                                                color: Theme.fgSubtle
                                            }
                                        }
                                        Rectangle {
                                            Layout.preferredHeight: 24
                                            Layout.preferredWidth: rsLbl.implicitWidth + 14
                                            radius: Theme.radiusSmall
                                            color: snapRow.isConfirming ? "#b33a3a" : Theme.primaryContainer
                                            Text {
                                                id: rsLbl
                                                anchors.centerIn: parent
                                                text: snapRow.isConfirming ? "¿Confirmar?" : "Restaurar"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(10)
                                                font.weight: Font.DemiBold
                                                color: snapRow.isConfirming ? "#ffffff" : Theme.fgOnPrimaryContainer
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const tag = snapRow.modelData.tag;
                                                    if (vmWin.confirmSnapTag === tag) {
                                                        vmWin.confirmSnapTag = "";
                                                        vmWin.runVmCmd(["snapshots-apply", vmWin.selectedVm.name, tag], true, "");
                                                    } else {
                                                        vmWin.confirmSnapTag = tag;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Theme.radiusSmall
                                color: siMa.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰋼  Ver detalle en terminal (qemu-img info)"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    color: Theme.fg
                                }
                                MouseArea {
                                    id: siMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (vmWin.selectedVm)
                                            vmWin.runVmCmd(["snapshots-info", vmWin.selectedVm.name], true, "");
                                    }
                                }
                            }
                        }

                        // =====================================================
                        // VISTA 3: CREAR VM DESDE ISO
                        // =====================================================
                        ColumnLayout {
                            visible: vmWin.currentView === "create-iso"
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "ARCHIVO ISO"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(10)
                                    font.weight: Font.Bold
                                    color: Theme.fgSubtle
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    Layout.preferredHeight: 22
                                    Layout.preferredWidth: scIsoLbl.implicitWidth + 12
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainerHigh
                                    Text {
                                        id: scIsoLbl
                                        anchors.centerIn: parent
                                        text: vmWin.assetsScope === "home" ? "Ver ~/VMs" : "Buscar en ~"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(10)
                                        color: Theme.primary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: vmWin.loadIsos(vmWin.assetsScope === "home" ? "vms" : "home")
                                    }
                                }
                            }

                            Text {
                                visible: vmWin.assetsLoading
                                text: "Buscando archivos .iso..."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                            }

                            Flow {
                                visible: !vmWin.assetsLoading && vmWin.isoItems.length > 0
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: vmWin.isoItems
                                    Rectangle {
                                        required property var modelData
                                        height: 26
                                        width: Math.min(430, isoPickLbl.implicitWidth + 14)
                                        radius: Theme.radiusSmall
                                        color: vmWin.isoPath === modelData.path ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: isoPickLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label + (parent.modelData.size ? " [" + parent.modelData.size + "]" : "")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.isoPath === parent.modelData.path ? Theme.fgOnPrimaryContainer : Theme.fg
                                            elide: Text.ElideMiddle
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                vmWin.isoPath = parent.modelData.path;
                                                isoPathInput.text = parent.modelData.path;
                                                if (!isoNameInput.text)
                                                    isoNameInput.text = parent.modelData.suggested || "nueva-vm";
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Theme.radiusSmall
                                color: Theme.surfaceContainer
                                border.width: 1
                                border.color: isoPathInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                TextInput {
                                    id: isoPathInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    clip: true
                                    Text {
                                        visible: !isoPathInput.text
                                        text: "Ruta del ISO (ej. ~/VMs/windows10.iso)"
                                        color: Theme.fgSubtle
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainer
                                    border.width: 1
                                    border.color: isoNameInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: isoNameInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        clip: true
                                        Text {
                                            visible: !isoNameInput.text
                                            text: "Nombre VM (sin espacios)"
                                            color: Theme.fgSubtle
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(11)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 74
                                    Layout.preferredHeight: 32
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainer
                                    border.width: 1
                                    border.color: isoDiskInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: isoDiskInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: vmWin.isoDiskSize
                                        color: Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 74
                                    Layout.preferredHeight: 32
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainer
                                    border.width: 1
                                    border.color: isoRamInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                    TextInput {
                                        id: isoRamInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: vmWin.isoRamSize
                                        color: Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: [
                                        { id: "win10", label: "Win 10" },
                                        { id: "win11", label: "Win 11 (TPM)" },
                                        { id: "win-ide", label: "Win IDE" },
                                        { id: "linux", label: "Linux" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        height: 26
                                        width: osLbl.implicitWidth + 14
                                        radius: Theme.radiusSmall
                                        color: vmWin.isoOsPreset === modelData.id ? Theme.primary : Theme.surfaceContainer
                                        Text {
                                            id: osLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            font.weight: Font.DemiBold
                                            color: vmWin.isoOsPreset === parent.modelData.id ? Theme.fgOnPrimary : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                vmWin.isoOsPreset = parent.modelData.id;
                                                if (parent.modelData.id === "linux") {
                                                    isoDiskInput.text = "32G";
                                                    isoRamInput.text = "auto";
                                                } else {
                                                    isoDiskInput.text = "64G";
                                                    isoRamInput.text = "4G";
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: [
                                        { id: "efi", label: "UEFI" },
                                        { id: "legacy", label: "Legacy BIOS" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: btLbl.implicitWidth + 14
                                        radius: Theme.radiusSmall
                                        color: vmWin.isoBootMode === modelData.id ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: btLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.isoBootMode === parent.modelData.id ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.isoBootMode = parent.modelData.id
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                Repeater {
                                    model: [
                                        { id: "keep", label: "Mantener" },
                                        { id: "move", label: "Mover" },
                                        { id: "copy", label: "Copiar" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: locLbl.implicitWidth + 12
                                        radius: Theme.radiusSmall
                                        color: vmWin.isoLocAction === modelData.id ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: locLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.isoLocAction === parent.modelData.id ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.isoLocAction = parent.modelData.id
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                visible: vmWin.isoOsPreset === "win10" || vmWin.isoOsPreset === "win11"
                                Layout.fillWidth: true
                                spacing: 5
                                Text {
                                    text: "VirtIO:"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(10)
                                    color: Theme.fgSubtle
                                }
                                Repeater {
                                    model: (vmWin.hasVirtioShared
                                        ? [{ id: "shared", label: "Reusar ~/VMs" }, { id: "download", label: "Descargar" }, { id: "none", label: "Sin VirtIO" }]
                                        : [{ id: "download", label: "Descargar virtio-win" }, { id: "none", label: "Sin VirtIO" }])
                                    Rectangle {
                                        required property var modelData
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: voLbl.implicitWidth + 12
                                        radius: Theme.radiusSmall
                                        color: vmWin.isoVirtioAction === modelData.id ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: voLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.isoVirtioAction === parent.modelData.id ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.isoVirtioAction = parent.modelData.id
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.radiusSmall
                                color: vmWin.busy ? Theme.surfaceContainerHigh : Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: vmWin.busy ? "Creando..." : "󰄬  Crear VM desde ISO"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.Bold
                                    color: vmWin.busy ? Theme.fgSubtle : Theme.fgOnPrimary
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !vmWin.busy
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: vmWin.submitCreateIso()
                                }
                            }
                        }

                        // =====================================================
                        // VISTA 4: IMPORTAR DISCO
                        // =====================================================
                        ColumnLayout {
                            visible: vmWin.currentView === "import-disk"
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "DISCO .QCOW2 / .IMG"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(10)
                                    font.weight: Font.Bold
                                    color: Theme.fgSubtle
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    Layout.preferredHeight: 22
                                    Layout.preferredWidth: scDkLbl.implicitWidth + 12
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceContainerHigh
                                    Text {
                                        id: scDkLbl
                                        anchors.centerIn: parent
                                        text: vmWin.assetsScope === "home" ? "Ver ~/VMs" : "Buscar en ~"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(10)
                                        color: Theme.primary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: vmWin.loadDisks(vmWin.assetsScope === "home" ? "vms" : "home")
                                    }
                                }
                            }

                            Text {
                                visible: vmWin.assetsLoading
                                text: "Buscando imágenes de disco..."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: Theme.fgSubtle
                            }

                            Flow {
                                visible: !vmWin.assetsLoading && vmWin.diskItems.length > 0
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: vmWin.diskItems
                                    Rectangle {
                                        required property var modelData
                                        height: 26
                                        width: Math.min(430, dkPickLbl.implicitWidth + 14)
                                        radius: Theme.radiusSmall
                                        color: vmWin.diskPath === modelData.path ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: dkPickLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label + (parent.modelData.size ? " [" + parent.modelData.size + "]" : "")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.diskPath === parent.modelData.path ? Theme.fgOnPrimaryContainer : Theme.fg
                                            elide: Text.ElideMiddle
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                vmWin.diskPath = parent.modelData.path;
                                                diskPathInput.text = parent.modelData.path;
                                                if (!diskNameInput.text)
                                                    diskNameInput.text = parent.modelData.suggested || "vm-importada";
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Theme.radiusSmall
                                color: Theme.surfaceContainer
                                border.width: 1
                                border.color: diskPathInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                TextInput {
                                    id: diskPathInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    clip: true
                                    Text {
                                        visible: !diskPathInput.text
                                        text: "Ruta del disco (ej. ~/VMs/win10/disk.qcow2)"
                                        color: Theme.fgSubtle
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Theme.radiusSmall
                                color: Theme.surfaceContainer
                                border.width: 1
                                border.color: diskNameInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                TextInput {
                                    id: diskNameInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    clip: true
                                    Text {
                                        visible: !diskNameInput.text
                                        text: "Nombre VM (sin espacios)"
                                        color: Theme.fgSubtle
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: [
                                        { id: "win10", label: "Win 10" },
                                        { id: "win11", label: "Win 11 (TPM)" },
                                        { id: "win-ide", label: "Win IDE" },
                                        { id: "linux", label: "Linux" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        height: 26
                                        width: dosLbl.implicitWidth + 14
                                        radius: Theme.radiusSmall
                                        color: vmWin.diskOsPreset === modelData.id ? Theme.primary : Theme.surfaceContainer
                                        Text {
                                            id: dosLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            font.weight: Font.DemiBold
                                            color: vmWin.diskOsPreset === parent.modelData.id ? Theme.fgOnPrimary : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.diskOsPreset = parent.modelData.id
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: [{ id: "efi", label: "UEFI" }, { id: "legacy", label: "Legacy BIOS" }]
                                    Rectangle {
                                        required property var modelData
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: dbtLbl.implicitWidth + 14
                                        radius: Theme.radiusSmall
                                        color: vmWin.diskBootMode === modelData.id ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: dbtLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.diskBootMode === parent.modelData.id ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.diskBootMode = parent.modelData.id
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                Repeater {
                                    model: [{ id: "keep", label: "Mantener" }, { id: "move", label: "Mover" }, { id: "copy", label: "Copiar" }]
                                    Rectangle {
                                        required property var modelData
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: dlocLbl.implicitWidth + 12
                                        radius: Theme.radiusSmall
                                        color: vmWin.diskLocAction === modelData.id ? Theme.primaryContainer : Theme.surfaceContainer
                                        Text {
                                            id: dlocLbl
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fs(10)
                                            color: vmWin.diskLocAction === parent.modelData.id ? Theme.fgOnPrimaryContainer : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: vmWin.diskLocAction = parent.modelData.id
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.radiusSmall
                                color: vmWin.busy ? Theme.surfaceContainerHigh : Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: vmWin.busy ? "Importando..." : "󰄬  Importar disco como VM"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.Bold
                                    color: vmWin.busy ? Theme.fgSubtle : Theme.fgOnPrimary
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !vmWin.busy
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: vmWin.submitImportDisk()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
