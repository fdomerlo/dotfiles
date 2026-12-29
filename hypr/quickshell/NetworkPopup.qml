import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: netWin

    required property bool panelOpen
    property var sysState: null
    property int barHeight: 40
    property bool notchMode: false
    property var barHitTester: null

    signal closeRequested()
    signal barMenuHovered(var scr, string target)
    signal barMenuClicked(var scr, string target, int button)
    signal barWorkspaceClicked(int wsId)

    property bool revealed: false
    property bool loading: false
    property bool scanning: false
    property bool busy: false
    property bool nmcliAvailable: true
    property bool hasWifiDevice: false
    property string wifiRadio: "disabled"
    property var activeEthernet: null
    property var activeWifi: null
    property var vpns: []
    property var wifiNetworks: []

    property string expandedSsid: ""
    property bool showPassword: false
    property string statusText: ""
    property bool statusError: false
    property string failedVpnName: ""
    property string _pendingActionLabel: ""
    property string _pendingVpnName: ""
    property string _pendingSsid: ""

    readonly property bool hasActiveVpn: {
        for (let i = 0; i < vpns.length; i++) {
            if (vpns[i] && vpns[i].active)
                return true;
        }
        return false;
    }

    readonly property string headerGlyph: {
        if (hasActiveVpn)
            return "󰒃";
        if (activeWifi)
            return signalGlyph(activeWifi.signal || 80);
        if (activeEthernet)
            return "󰈀";
        if (wifiRadio !== "enabled" && hasWifiDevice)
            return "󰤮";
        return "󰪎";
    }

    readonly property string statusBadge: {
        if (!nmcliAvailable)
            return "Sin nmcli";
        if (hasActiveVpn)
            return "VPN";
        if (activeWifi || activeEthernet)
            return "Conectado";
        if (hasWifiDevice && wifiRadio !== "enabled")
            return "Wi-Fi off";
        return "Sin red";
    }

    function signalGlyph(sig) {
        const s = Number(sig) || 0;
        if (s >= 75)
            return "󰤨";
        if (s >= 50)
            return "󰤥";
        if (s >= 25)
            return "󰤢";
        return "󰤟";
    }

    function setStatus(msg, isError, vpnFallbackName) {
        statusText = msg || "";
        statusError = Boolean(isError);
        failedVpnName = vpnFallbackName || "";
        if (msg && !isError)
            statusClearTimer.restart();
        else
            statusClearTimer.stop();
    }

    function clearExpanded() {
        expandedSsid = "";
        showPassword = false;
        netScope.forceActiveFocus();
    }

    function refresh(doRescan) {
        if (!netWin.panelOpen)
            return;
        if (probeProc.running) {
            if (doRescan && !scanning)
                rescanProc.running = true;
            return;
        }
        if (doRescan) {
            if (!scanning && wifiRadio === "enabled" && hasWifiDevice) {
                scanning = true;
                setStatus("Escaneando redes Wi-Fi...", false, "");
                rescanProc.running = true;
            }
            return;
        }
        loading = true;
        probeProc.running = true;
    }

    function toggleWifiRadio() {
        if (busy || !hasWifiDevice)
            return;
        const next = (wifiRadio === "enabled") ? "off" : "on";
        busy = true;
        expandedSsid = "";
        _pendingActionLabel = (next === "on") ? "Wi-Fi activado" : "Wi-Fi desactivado";
        _pendingVpnName = "";
        _pendingSsid = "";
        setStatus((next === "on") ? "Activando Wi-Fi..." : "Desactivando Wi-Fi...", false, "");
        actionProc.command = ["nmcli", "radio", "wifi", next];
        actionProc.running = true;
    }

    function toggleVpn(vpn) {
        if (busy || !vpn || !vpn.name)
            return;
        busy = true;
        const goingDown = Boolean(vpn.active);
        _pendingActionLabel = goingDown ? ("VPN desconectada: " + vpn.name) : ("VPN conectada: " + vpn.name);
        _pendingVpnName = goingDown ? "" : vpn.name;
        _pendingSsid = "";
        setStatus((goingDown ? "Desconectando " : "Conectando ") + vpn.name + "...", false, "");
        actionProc.command = ["nmcli", "connection", goingDown ? "down" : "up", vpn.name];
        actionProc.running = true;
    }

    function connectVpnInTerminal(vpnName) {
        if (!vpnName)
            return;
        netWin.closeRequested();
        Quickshell.execDetached([
            "kitty",
            "--title", "VPN: " + vpnName,
            "--",
            "nmcli", "--ask", "connection", "up", vpnName
        ]);
    }

    function handleWifiClick(net) {
        if (busy || !net || !net.ssid)
            return;
        if (net.active) {
            disconnectWifi(net);
            return;
        }
        if (net.saved) {
            busy = true;
            expandedSsid = "";
            _pendingActionLabel = "Conectado a " + net.ssid;
            _pendingVpnName = "";
            _pendingSsid = net.ssid;
            setStatus("Conectando a " + net.ssid + "...", false, "");
            actionProc.command = ["nmcli", "connection", "up", net.savedName || net.ssid];
            actionProc.running = true;
            return;
        }
        if (!net.security || net.security === "" || net.security === "--") {
            busy = true;
            expandedSsid = "";
            _pendingActionLabel = "Conectado a " + net.ssid;
            _pendingVpnName = "";
            _pendingSsid = net.ssid;
            setStatus("Conectando a " + net.ssid + "...", false, "");
            actionProc.command = ["nmcli", "device", "wifi", "connect", net.ssid];
            actionProc.running = true;
            return;
        }
        if (expandedSsid === net.ssid) {
            clearExpanded();
        } else {
            expandedSsid = net.ssid;
            showPassword = false;
            setStatus("", false, "");
        }
    }

    function connectWifiWithPassword(ssid, password) {
        if (busy || !ssid)
            return;
        if (!password || password.length === 0) {
            setStatus("Ingresá la contraseña para " + ssid + ".", true, "");
            return;
        }
        busy = true;
        _pendingActionLabel = "Conectado a " + ssid;
        _pendingVpnName = "";
        _pendingSsid = ssid;
        setStatus("Conectando a " + ssid + "...", false, "");
        actionProc.command = ["nmcli", "device", "wifi", "connect", ssid, "password", password];
        actionProc.running = true;
    }

    function disconnectWifi(net) {
        if (busy)
            return;
        const connName = (net && net.savedName) ? net.savedName : ((activeWifi && activeWifi.name) ? activeWifi.name : "");
        const dev = (activeWifi && activeWifi.device) ? activeWifi.device : "";
        if (!connName && !dev)
            return;
        busy = true;
        expandedSsid = "";
        _pendingActionLabel = "Wi-Fi desconectado";
        _pendingVpnName = "";
        _pendingSsid = "";
        setStatus("Desconectando Wi-Fi...", false, "");
        if (connName)
            actionProc.command = ["nmcli", "connection", "down", connName];
        else
            actionProc.command = ["nmcli", "device", "disconnect", dev];
        actionProc.running = true;
    }

    function openAdvancedEditor() {
        netWin.closeRequested();
        Quickshell.execDetached(["nm-connection-editor"]);
    }

    readonly property string probeScript: [
        "import json, os, shutil, subprocess",
        "env = dict(os.environ); env['LC_ALL'] = 'C'",
        "def run(cmd, t=8):",
        "    try:",
        "        r = subprocess.run(cmd, capture_output=True, text=True, timeout=t, env=env)",
        "        return r.returncode, (r.stdout or '')",
        "    except Exception:",
        "        return 1, ''",
        "def sp(line):",
        "    out, cur, esc = [], [], False",
        "    for ch in line:",
        "        if esc: cur.append(ch); esc = False",
        "        elif ch == '\\\\': esc = True",
        "        elif ch == ':': out.append(''.join(cur)); cur = []",
        "        else: cur.append(ch)",
        "    out.append(''.join(cur)); return out",
        "if not shutil.which('nmcli'):",
        "    print(json.dumps({'available': False})); raise SystemExit(0)",
        "_, radio = run(['nmcli', 'radio', 'wifi'])",
        "radio = radio.strip().lower()",
        "if radio not in ('enabled', 'disabled'): radio = 'disabled'",
        "ips = {}",
        "_, dout = run(['nmcli', '-t', '-f', 'GENERAL.DEVICE,IP4.ADDRESS', 'device', 'show'])",
        "cur_dev = ''",
        "for ln in dout.splitlines():",
        "    if ln.startswith('GENERAL.DEVICE:'):",
        "        cur_dev = ln.split(':', 1)[1].strip()",
        "    elif ln.startswith('IP4.ADDRESS') and cur_dev and cur_dev not in ips:",
        "        ips[cur_dev] = ln.split(':', 1)[1].split('/', 1)[0].strip()",
        "has_wifi = False",
        "active_eth = None",
        "active_wifi_dev = ''",
        "active_wifi_conn = ''",
        "_, devst = run(['nmcli', '-t', '-f', 'DEVICE,TYPE,STATE,CONNECTION', 'device', 'status'])",
        "for ln in devst.splitlines():",
        "    p = sp(ln)",
        "    if len(p) < 4: continue",
        "    dev, dtype, st, conn = p[0], p[1], p[2], p[3]",
        "    if dtype == 'wifi':",
        "        has_wifi = True",
        "        if st == 'connected' and conn and conn != '--':",
        "            active_wifi_dev, active_wifi_conn = dev, conn",
        "    elif dtype == 'ethernet' and st == 'connected' and not active_eth:",
        "        active_eth = {'name': conn or dev, 'device': dev, 'ip': ips.get(dev, '')}",
        "vpns = []",
        "saved_wifi = set()",
        "_, conns = run(['nmcli', '-t', '-f', 'NAME,TYPE,ACTIVE,DEVICE', 'connection', 'show'])",
        "for ln in conns.splitlines():",
        "    p = sp(ln)",
        "    if len(p) < 4: continue",
        "    name, ctype, act, dev = p[0], p[1], (p[2] == 'yes'), p[3]",
        "    if ctype in ('vpn', 'wireguard'):",
        "        vpns.append({'name': name, 'type': ctype, 'active': act, 'device': dev if dev != '--' else ''})",
        "    elif ctype == '802-11-wireless':",
        "        saved_wifi.add(name)",
        "vpns.sort(key=lambda x: (0 if x['active'] else 1, x['name'].lower()))",
        "nets_map = {}",
        "active_wifi = None",
        "if has_wifi and radio == 'enabled':",
        "    _, wout = run(['nmcli', '-t', '-f', 'IN-USE,SSID,SIGNAL,SECURITY', 'device', 'wifi', 'list', '--rescan', 'no'])",
        "    for ln in wout.splitlines():",
        "        p = sp(ln)",
        "        if len(p) < 4: continue",
        "        inuse = (p[0].strip() == '*')",
        "        ssid = p[1]",
        "        if not ssid: continue",
        "        try: sig = int(p[2])",
        "        except Exception: sig = 0",
        "        sec = p[3].strip()",
        "        if sec == '--': sec = ''",
        "        prev = nets_map.get(ssid)",
        "        if not prev or inuse or (not prev['active'] and sig > prev['signal']):",
        "            is_saved = (ssid in saved_wifi) or (inuse and bool(active_wifi_conn))",
        "            saved_name = active_wifi_conn if (inuse and active_wifi_conn) else (ssid if ssid in saved_wifi else '')",
        "            nets_map[ssid] = {'ssid': ssid, 'signal': sig, 'security': sec, 'active': inuse, 'saved': is_saved, 'savedName': saved_name}",
        "    nets = sorted(nets_map.values(), key=lambda x: (0 if x['active'] else 1, 0 if x['saved'] else 1, -x['signal'], x['ssid'].lower()))",
        "    for n in nets:",
        "        if n['active']:",
        "            active_wifi = {'name': n['savedName'] or n['ssid'], 'ssid': n['ssid'], 'device': active_wifi_dev, 'ip': ips.get(active_wifi_dev, ''), 'signal': n['signal'], 'security': n['security']}",
        "            break",
        "else:",
        "    nets = []",
        "if not active_wifi and active_wifi_conn:",
        "    active_wifi = {'name': active_wifi_conn, 'ssid': active_wifi_conn, 'device': active_wifi_dev, 'ip': ips.get(active_wifi_dev, ''), 'signal': 0, 'security': ''}",
        "print(json.dumps({'available': True, 'wifiRadio': radio, 'hasWifiDevice': has_wifi, 'activeEthernet': active_eth, 'activeWifi': active_wifi, 'vpns': vpns, 'wifiNetworks': nets}))"
    ].join("\n")

    Process {
        id: probeProc
        command: ["python3", "-c", netWin.probeScript]
        stdout: StdioCollector {
            onStreamFinished: {
                netWin.loading = false;
                try {
                    const data = JSON.parse(String(text || "{}"));
                    netWin.nmcliAvailable = Boolean(data.available);
                    netWin.wifiRadio = String(data.wifiRadio || "disabled");
                    netWin.hasWifiDevice = Boolean(data.hasWifiDevice);
                    netWin.activeEthernet = data.activeEthernet || null;
                    netWin.activeWifi = data.activeWifi || null;
                    netWin.vpns = Array.isArray(data.vpns) ? data.vpns : [];
                    netWin.wifiNetworks = Array.isArray(data.wifiNetworks) ? data.wifiNetworks : [];
                } catch (e) {
                    netWin.setStatus("No se pudo leer el estado de red.", true, "");
                }
            }
        }
    }

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
        onExited: (exitCode, exitStatus) => {
            netWin.scanning = false;
            if (exitCode !== 0)
                netWin.setStatus("No se pudo escanear redes (esperá unos segundos).", true, "");
            else if (netWin.statusText === "Escaneando redes Wi-Fi...")
                netWin.setStatus("", false, "");
            netWin.refresh(false);
        }
    }

    Process {
        id: actionProc
        property string errBuf: ""
        stderr: StdioCollector {
            onStreamFinished: {
                actionProc.errBuf = String(text || "").trim();
            }
        }
        onExited: (exitCode, exitStatus) => {
            netWin.busy = false;
            if (exitCode === 0) {
                netWin.expandedSsid = "";
                netWin.showPassword = false;
                netWin.setStatus(netWin._pendingActionLabel || "Listo.", false, "");
                if (netWin.sysState)
                    netWin.sysState.refreshAll();
            } else {
                const detail = actionProc.errBuf.split("\n").pop() || "";
                if (netWin._pendingVpnName) {
                    netWin.setStatus(
                        detail ? ("No se pudo conectar VPN: " + detail) : ("No se pudo conectar a " + netWin._pendingVpnName + "."),
                        true,
                        netWin._pendingVpnName
                    );
                } else {
                    netWin.setStatus(
                        detail ? detail : ("No se pudo completar la acción."),
                        true,
                        ""
                    );
                    if (netWin._pendingSsid && netWin.expandedSsid !== netWin._pendingSsid)
                        netWin.expandedSsid = netWin._pendingSsid;
                }
            }
            actionProc.errBuf = "";
            netWin._pendingActionLabel = "";
            netWin._pendingVpnName = "";
            netWin._pendingSsid = "";
            if (netWin.expandedSsid === "")
                refreshAfterActionTimer.restart();
        }
    }

    Timer {
        id: refreshAfterActionTimer
        interval: 600
        repeat: false
        onTriggered: netWin.refresh(false)
    }

    Timer {
        id: statusClearTimer
        interval: 3200
        repeat: false
        onTriggered: {
            if (!netWin.statusError)
                netWin.statusText = "";
        }
    }

    Timer {
        id: pollTimer
        interval: 8000
        repeat: true
        running: netWin.panelOpen && !netWin.busy && netWin.expandedSsid === ""
        onTriggered: netWin.refresh(false)
    }

    Timer {
        id: revealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (netWin.panelOpen)
                netWin.revealed = true;
        }
    }

    Component.onCompleted: {
        netScope.forceActiveFocus();
        if (panelOpen) {
            refresh(false);
            revealTimer.restart();
        }
    }

    onPanelOpenChanged: {
        if (panelOpen) {
            expandedSsid = "";
            showPassword = false;
            setStatus("", false, "");
            netScope.forceActiveFocus();
            refresh(false);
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
    WlrLayershell.namespace: "quickshell-network"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    mask: panelOpen ? null : emptyMask

    color: "transparent"

    Region {
        id: emptyMask
    }

    FocusScope {
        id: netScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: {
            if (netWin.expandedSsid !== "")
                netWin.clearExpanded();
            else
                netWin.closeRequested();
        }

        Keys.onPressed: event => {
            if (netWin.expandedSsid === "" && event.key === Qt.Key_R) {
                netWin.refresh(true);
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: netWin.panelOpen
            onClicked: netWin.closeRequested()
        }

        TopBarOverlayBridge {
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.isRetro ? (netWin.barHeight + 6) : netWin.barHeight
            z: 50
            barH: netWin.barHeight
            screen: netWin.screen
            active: netWin.panelOpen
            currentTarget: ""
            barHitTester: netWin.barHitTester
            onMenuHovered: (scr, target) => netWin.barMenuHovered(scr, target)
            onMenuClicked: (scr, target, btn) => netWin.barMenuClicked(scr, target, btn)
            onWorkspaceClicked: wsId => netWin.barWorkspaceClicked(wsId)
            onOutsideClicked: netWin.closeRequested()
        }

        // Borde sutil inferior de la barra superior a ambos lados del desplegable
        Rectangle {
            visible: !netWin.notchMode && !Theme.isRetro
            anchors.left: parent.left
            anchors.right: netDock.left
            anchors.rightMargin: netDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            y: netWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: netWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: netWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            visible: !netWin.notchMode && !Theme.isRetro
            anchors.left: netDock.right
            anchors.leftMargin: netDock.height >= Theme.concaveRadius ? Theme.concaveRadius : 0
            anchors.right: parent.right
            y: netWin.barHeight - Theme.popoutBorderWidth
            height: Theme.popoutBorderWidth
            color: Theme.popoutBorder
            opacity: netWin.revealed ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: netWin.revealed ? Theme.animFast : Theme.animClose
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Popout nativo de Red y VPN acoplado arriba-derecha (o centrado en modo notch)
        Item {
            id: netDock
            anchors.top: Theme.isRetro ? undefined : parent.top
            anchors.bottom: Theme.isRetro ? parent.bottom : undefined
            anchors.topMargin: Theme.isRetro ? 0 : (netWin.notchMode ? (netWin.barHeight + 8) : netWin.barHeight)
            anchors.bottomMargin: Theme.isRetro ? (netWin.barHeight + 14) : 0
            x: netWin.notchMode ? Math.round((parent.width - width) / 2) : Math.max(0, parent.width - width - 18)
            width: 416
            readonly property int maxBodyH: Math.max(260, (netWin.screen ? netWin.screen.height : 900) - netWin.barHeight - 80)
            height: netWin.revealed ? Math.min(maxBodyH, netBody.implicitHeight + 28) : 0
            opacity: netWin.revealed ? 1.0 : 0.0

            Behavior on height {
                NumberAnimation {
                    duration: netWin.revealed ? Theme.animNormal : Theme.animClose
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: netWin.revealed ? Theme.curveDecel : Theme.curveAccel
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: netWin.revealed ? Theme.animFast : Theme.animClose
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
                anchors.right: netSurface.left
                visible: !netWin.notchMode && !Theme.isRetro && netDock.height >= Theme.concaveRadius
            }

            ConcaveCorner {
                position: "top-left"
                size: Theme.concaveRadius
                color: Theme.surfacePopout
                borderWidth: Theme.popoutBorderWidth
                borderColor: Theme.popoutBorder
                anchors.top: parent.top
                anchors.left: netSurface.right
                visible: !netWin.notchMode && !Theme.isRetro && netDock.height >= Theme.concaveRadius
            }

            // Sombra dura offset 2px (solo Retro)
            Rectangle {
                visible: Theme.isRetro && netDock.height > 2
                x: 2
                y: 2
                width: parent.width
                height: parent.height
                color: Theme.outline
            }

            Item {
                id: netSurface
                anchors.fill: parent
                clip: true

                readonly property real cornerR: Math.max(2, Math.min(Theme.radiusLarge, height - Theme.concaveRadius))
                readonly property real halfB: Theme.popoutBorderWidth / 2.0

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: (netWin.notchMode || Theme.isRetro) ? parent.height : (parent.height + Theme.radiusLarge)
                    radius: Theme.radiusLarge
                    color: Theme.surfacePopout
                    border.width: (netWin.notchMode || Theme.isRetro) ? Theme.popoutBorderWidth : 0
                    border.color: Theme.popoutBorder
                    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                }

                HudGrid {
                    anchors.fill: parent
                    cellSize: 20
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    visible: !netWin.notchMode && !Theme.isRetro && netDock.height >= Theme.concaveRadius

                    ShapePath {
                        strokeWidth: Theme.popoutBorderWidth
                        strokeColor: Theme.popoutBorder
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        startX: netSurface.halfB
                        startY: Theme.concaveRadius

                        PathLine {
                            x: netSurface.halfB
                            y: netSurface.height - netSurface.cornerR
                        }
                        PathArc {
                            x: netSurface.cornerR
                            y: netSurface.height - netSurface.halfB
                            radiusX: netSurface.cornerR - netSurface.halfB
                            radiusY: netSurface.cornerR - netSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: netSurface.width - netSurface.cornerR
                            y: netSurface.height - netSurface.halfB
                        }
                        PathArc {
                            x: netSurface.width - netSurface.halfB
                            y: netSurface.height - netSurface.cornerR
                            radiusX: netSurface.cornerR - netSurface.halfB
                            radiusY: netSurface.cornerR - netSurface.halfB
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: netSurface.width - netSurface.halfB
                            y: Theme.concaveRadius
                        }
                    }
                }

                HudBrackets {
                    anchors.fill: parent
                    showTopCorners: netWin.notchMode
                    bracketColor: Theme.primary
                    accentCornerColor: Theme.hudAmber
                    accentTopLeft: netWin.notchMode
                    bracketOpacity: 0.48
                    bracketSize: 9
                    showEdgeTicks: true
                    tagText: "SYS // NET"
                }

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: netBody
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    y: netWin.revealed ? 12 : -10
                    spacing: 12

                    Behavior on y {
                        NumberAnimation {
                            duration: netWin.revealed ? Theme.animNormal : Theme.animClose
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: netWin.revealed ? Theme.curveDecel : Theme.curveAccel
                        }
                    }

                    // Cabecera
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: netWin.headerGlyph
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(17)
                            color: (netWin.hasActiveVpn || netWin.activeWifi || netWin.activeEthernet) ? Theme.primary : Theme.fgSubtle
                        }

                        Text {
                            text: "Red y VPN"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(15)
                            font.weight: Font.Bold
                            color: Theme.fg
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            height: 24
                            width: badgeTxt.implicitWidth + 14
                            radius: Theme.radiusFull
                            color: netWin.hasActiveVpn
                                ? Theme.secondaryContainer
                                : ((netWin.activeWifi || netWin.activeEthernet) ? Theme.primaryContainer : Theme.surfaceContainer)

                            Text {
                                id: badgeTxt
                                anchors.centerIn: parent
                                text: netWin.statusBadge
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(11)
                                font.weight: Font.Medium
                                color: netWin.hasActiveVpn
                                    ? Theme.fgOnSecondaryContainer
                                    : ((netWin.activeWifi || netWin.activeEthernet) ? Theme.fgOnPrimaryContainer : Theme.fgSubtle)
                            }
                        }

                        // Botón escanear
                        Rectangle {
                            visible: netWin.hasWifiDevice && netWin.wifiRadio === "enabled"
                            width: 28
                            height: 28
                            radius: Theme.radiusSmall
                            color: scanM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(15)
                                color: netWin.scanning ? Theme.primary : Theme.fgMuted

                                RotationAnimator on rotation {
                                    running: netWin.scanning
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                }
                            }

                            MouseArea {
                                id: scanM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: netWin.refresh(true)
                            }
                        }

                        // Toggle Wi-Fi
                        Rectangle {
                            visible: netWin.hasWifiDevice
                            height: 28
                            width: 44
                            radius: Theme.radiusFull
                            color: (netWin.wifiRadio === "enabled") ? Theme.primary : Theme.surfaceContainerHigh
                            opacity: netWin.busy ? 0.6 : 1.0
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 10
                                anchors.verticalCenter: parent.verticalCenter
                                x: (netWin.wifiRadio === "enabled") ? (parent.width - width - 4) : 4
                                color: (netWin.wifiRadio === "enabled") ? Theme.fgOnPrimary : Theme.fgSubtle
                                Behavior on x { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !netWin.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: netWin.toggleWifiRadio()
                            }
                        }
                    }

                    // Banner de estado / error / acción en terminal para VPN
                    Rectangle {
                        Layout.fillWidth: true
                        visible: netWin.statusText !== ""
                        implicitHeight: statusCol.implicitHeight + 14
                        radius: Theme.radiusSmall
                        color: netWin.statusError ? Theme.errorContainer : Theme.primaryContainer
                        border.width: 1
                        border.color: Qt.alpha(netWin.statusError ? Theme.error : Theme.primary, 0.35)

                        ColumnLayout {
                            id: statusCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: netWin.statusText
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(11)
                                color: netWin.statusError ? Theme.fgOnErrorContainer : Theme.fgOnPrimaryContainer
                                wrapMode: Text.WordWrap
                            }

                            Rectangle {
                                visible: netWin.failedVpnName !== ""
                                Layout.preferredHeight: 26
                                Layout.preferredWidth: termBtnTxt.implicitWidth + 18
                                radius: Theme.radiusSmall
                                color: termM.containsMouse ? Theme.error : Qt.alpha(Theme.error, 0.22)
                                border.width: 1
                                border.color: Qt.alpha(Theme.error, 0.5)

                                Text {
                                    id: termBtnTxt
                                    anchors.centerIn: parent
                                    text: "󰆍  Conectar en terminal (clave / 2FA)"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.Medium
                                    color: termM.containsMouse ? Theme.fgOnError : Theme.fgOnErrorContainer
                                }

                                MouseArea {
                                    id: termM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netWin.connectVpnInTerminal(netWin.failedVpnName)
                                }
                            }
                        }
                    }

                    // Sin nmcli
                    Rectangle {
                        Layout.fillWidth: true
                        visible: !netWin.nmcliAvailable
                        Layout.preferredHeight: 56
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer

                        Text {
                            anchors.centerIn: parent
                            text: "NetworkManager (nmcli) no está disponible."
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(12)
                            color: Theme.fgSubtle
                        }
                    }

                    // Conexión cableada activa (si existe)
                    Rectangle {
                        Layout.fillWidth: true
                        visible: netWin.nmcliAvailable && Boolean(netWin.activeEthernet)
                        implicitHeight: ethRow.implicitHeight + 16
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Qt.alpha(Theme.primary, 0.28)

                        RowLayout {
                            id: ethRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "󰈀"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(17)
                                color: Theme.primary
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: netWin.activeEthernet ? netWin.activeEthernet.name : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: {
                                        if (!netWin.activeEthernet)
                                            return "";
                                        const parts = ["Ethernet", netWin.activeEthernet.device];
                                        if (netWin.activeEthernet.ip)
                                            parts.push(netWin.activeEthernet.ip);
                                        return parts.join(" · ");
                                    }
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(10)
                                    color: Theme.fgSubtle
                                }
                            }

                            Rectangle {
                                height: 22
                                width: ethTag.implicitWidth + 12
                                radius: Theme.radiusFull
                                color: Theme.primaryContainer

                                Text {
                                    id: ethTag
                                    anchors.centerIn: parent
                                    text: "Activa"
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fs(10)
                                    color: Theme.fgOnPrimaryContainer
                                }
                            }
                        }
                    }

                    // Sección VPN / WireGuard
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: netWin.nmcliAvailable && netWin.vpns.length > 0
                        spacing: 6

                        Text {
                            text: "VPN Y TÚNELES"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fs(10)
                            font.weight: Font.Bold
                            font.letterSpacing: 0.7
                            color: Theme.fgSubtle
                        }

                        Repeater {
                            model: netWin.vpns

                            delegate: Rectangle {
                                id: vpnRow
                                required property var modelData
                                readonly property bool isAct: Boolean(modelData.active)

                                Layout.fillWidth: true
                                Layout.preferredHeight: 42
                                radius: Theme.radiusMedium
                                color: isAct
                                    ? Theme.secondaryContainer
                                    : (vpnM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                border.width: isAct ? 1 : 0
                                border.color: Qt.alpha(Theme.secondary, 0.45)
                                opacity: netWin.busy ? 0.65 : 1.0
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Text {
                                        text: "󰌆"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(15)
                                        color: vpnRow.isAct ? Theme.secondary : Theme.fgMuted
                                    }

                                    Text {
                                        text: vpnRow.modelData.name
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(12)
                                        font.weight: vpnRow.isAct ? Font.DemiBold : Font.Medium
                                        color: vpnRow.isAct ? Theme.fgOnSecondaryContainer : Theme.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Rectangle {
                                        height: 18
                                        width: vpnTypeTxt.implicitWidth + 10
                                        radius: Theme.radiusSmall
                                        color: Qt.alpha(Theme.fg, 0.08)

                                        Text {
                                            id: vpnTypeTxt
                                            anchors.centerIn: parent
                                            text: (vpnRow.modelData.type === "wireguard") ? "WG" : "VPN"
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fs(9)
                                            font.weight: Font.Bold
                                            color: vpnRow.isAct ? Theme.fgOnSecondaryContainer : Theme.fgSubtle
                                        }
                                    }

                                    Text {
                                        text: vpnRow.isAct ? "Desconectar" : "Conectar"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.Medium
                                        color: vpnRow.isAct ? Theme.secondary : Theme.primary
                                    }
                                }

                                MouseArea {
                                    id: vpnM
                                    anchors.fill: parent
                                    enabled: !netWin.busy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netWin.toggleVpn(vpnRow.modelData)
                                }
                            }
                        }
                    }

                    // Sección Wi-Fi
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: netWin.nmcliAvailable && netWin.hasWifiDevice
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "REDES WI-FI"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(10)
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                                color: Theme.fgSubtle
                                Layout.fillWidth: true
                            }

                            Text {
                                visible: netWin.wifiRadio === "enabled" && netWin.wifiNetworks.length > 0
                                text: netWin.wifiNetworks.length + (netWin.wifiNetworks.length === 1 ? " red" : " redes")
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fs(10)
                                color: Theme.fgSubtle
                            }
                        }

                        // Wi-Fi apagado
                        Rectangle {
                            Layout.fillWidth: true
                            visible: netWin.wifiRadio !== "enabled"
                            Layout.preferredHeight: 54
                            radius: Theme.radiusMedium
                            color: Theme.surfaceContainer

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    text: "󰤮"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(18)
                                    color: Theme.fgSubtle
                                }

                                Text {
                                    text: "Wi-Fi desactivado"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(12)
                                    color: Theme.fgMuted
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    height: 28
                                    width: enableWifiTxt.implicitWidth + 18
                                    radius: Theme.radiusSmall
                                    color: enWifiM.containsMouse ? Theme.primary : Theme.primaryContainer

                                    Text {
                                        id: enableWifiTxt
                                        anchors.centerIn: parent
                                        text: "Activar"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fs(11)
                                        font.weight: Font.DemiBold
                                        color: enWifiM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                    }

                                    MouseArea {
                                        id: enWifiM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: netWin.toggleWifiRadio()
                                    }
                                }
                            }
                        }

                        // Sin redes visibles
                        Rectangle {
                            Layout.fillWidth: true
                            visible: netWin.wifiRadio === "enabled" && netWin.wifiNetworks.length === 0
                            Layout.preferredHeight: 48
                            radius: Theme.radiusMedium
                            color: Theme.surfaceContainer

                            Text {
                                anchors.centerIn: parent
                                text: (netWin.loading || netWin.scanning) ? "Buscando redes cercanas..." : "No se encontraron redes Wi-Fi."
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fs(12)
                                color: Theme.fgSubtle
                            }
                        }

                        // Lista de redes Wi-Fi
                        ListView {
                            id: wifiList
                            visible: netWin.wifiRadio === "enabled" && netWin.wifiNetworks.length > 0
                            Layout.fillWidth: true
                            readonly property int desiredH: {
                                let h = 0;
                                for (let i = 0; i < netWin.wifiNetworks.length; i++) {
                                    const n = netWin.wifiNetworks[i];
                                    h += (n && n.ssid === netWin.expandedSsid) ? 94 : 44;
                                    if (i > 0)
                                        h += 4;
                                }
                                return h;
                            }
                            Layout.preferredHeight: Math.min(264, desiredH)
                            clip: true
                            spacing: 4
                            boundsBehavior: Flickable.StopAtBounds
                            model: netWin.wifiNetworks

                            delegate: Rectangle {
                                id: wifiCard
                                required property var modelData
                                readonly property bool isAct: Boolean(modelData.active)
                                readonly property bool isSaved: Boolean(modelData.saved)
                                readonly property bool isSecured: Boolean(modelData.security && modelData.security !== "")
                                readonly property bool isExpanded: netWin.expandedSsid === modelData.ssid

                                width: wifiList.width
                                height: isExpanded ? 94 : 44
                                radius: Theme.radiusMedium
                                color: isAct
                                    ? Theme.primaryContainer
                                    : ((wifiM.containsMouse || isExpanded) ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                                border.width: (isAct || isExpanded) ? 1 : 0
                                border.color: Qt.alpha(Theme.primary, isExpanded ? 0.6 : 0.45)
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                Behavior on height { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 6
                                    anchors.bottomMargin: 6
                                    spacing: 6

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32

                                        RowLayout {
                                            anchors.fill: parent
                                            spacing: 10

                                            Text {
                                                text: netWin.signalGlyph(wifiCard.modelData.signal)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(16)
                                                color: wifiCard.isAct ? Theme.primary : Theme.fgMuted
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                Text {
                                                    text: wifiCard.modelData.ssid
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    font.weight: wifiCard.isAct ? Font.DemiBold : Font.Medium
                                                    color: wifiCard.isAct ? Theme.fgOnPrimaryContainer : Theme.fg
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    visible: wifiCard.isAct || wifiCard.isSaved
                                                    text: wifiCard.isAct
                                                        ? ((netWin.activeWifi && netWin.activeWifi.ip) ? ("Conectada · " + netWin.activeWifi.ip) : "Conectada")
                                                        : "Guardada"
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: Theme.fs(10)
                                                    color: wifiCard.isAct ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                    opacity: wifiCard.isAct ? 0.8 : 1.0
                                                }
                                            }

                                            Text {
                                                visible: wifiCard.isSecured
                                                text: "󰌾"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(12)
                                                color: wifiCard.isAct ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                                opacity: 0.75
                                            }

                                            Text {
                                                text: (wifiCard.modelData.signal || 0) + "%"
                                                font.family: Theme.monoFontFamily
                                                font.pixelSize: Theme.fs(10)
                                                color: wifiCard.isAct ? Theme.fgOnPrimaryContainer : Theme.fgSubtle
                                            }
                                        }

                                        MouseArea {
                                            id: wifiM
                                            anchors.fill: parent
                                            enabled: !netWin.busy
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: netWin.handleWifiClick(wifiCard.modelData)
                                        }
                                    }

                                    // Entrada inline de contraseña Wi-Fi
                                    RowLayout {
                                        visible: wifiCard.isExpanded
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            radius: Theme.radiusSmall
                                            color: Theme.surfaceContainerLowest
                                            border.width: 1
                                            border.color: pwInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 6
                                                spacing: 4

                                                TextInput {
                                                    id: pwInput
                                                    Layout.fillWidth: true
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    echoMode: netWin.showPassword ? TextInput.Normal : TextInput.Password
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(12)
                                                    color: Theme.fg
                                                    selectionColor: Theme.primary
                                                    selectedTextColor: Theme.fgOnPrimary
                                                    clip: true
                                                    onVisibleChanged: {
                                                        if (visible) {
                                                            text = "";
                                                            forceActiveFocus();
                                                        }
                                                    }
                                                    Keys.onReturnPressed: netWin.connectWifiWithPassword(wifiCard.modelData.ssid, text)
                                                    Keys.onEnterPressed: netWin.connectWifiWithPassword(wifiCard.modelData.ssid, text)
                                                    Keys.onEscapePressed: netWin.clearExpanded()

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: pwInput.text.length === 0
                                                        text: "Contraseña..."
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fs(12)
                                                        color: Theme.fgSubtle
                                                    }
                                                }

                                                Text {
                                                    text: netWin.showPassword ? "󰈉" : "󰈈"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fs(14)
                                                    color: eyeM.containsMouse ? Theme.fg : Theme.fgSubtle

                                                    MouseArea {
                                                        id: eyeM
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: netWin.showPassword = !netWin.showPassword
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            Layout.preferredHeight: 32
                                            Layout.preferredWidth: connTxt.implicitWidth + 16
                                            radius: Theme.radiusSmall
                                            color: connM.containsMouse ? Theme.primary : Theme.primaryContainer
                                            opacity: netWin.busy ? 0.6 : 1.0

                                            Text {
                                                id: connTxt
                                                anchors.centerIn: parent
                                                text: "Conectar"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fs(11)
                                                font.weight: Font.DemiBold
                                                color: connM.containsMouse ? Theme.fgOnPrimary : Theme.fgOnPrimaryContainer
                                            }

                                            MouseArea {
                                                id: connM
                                                anchors.fill: parent
                                                enabled: !netWin.busy
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: netWin.connectWifiWithPassword(wifiCard.modelData.ssid, pwInput.text)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Separador + pie
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Qt.alpha(Theme.outlineVariant, 0.55)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: Theme.radiusSmall
                            color: advM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: "󰢻"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(13)
                                    color: Theme.primary
                                }

                                Text {
                                    text: "Configuración avanzada"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: Font.Medium
                                    color: Theme.fgMuted
                                }
                            }

                            MouseArea {
                                id: advM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: netWin.openAdvancedEditor()
                            }
                        }

                        Text {
                            visible: netWin.hasWifiDevice && netWin.wifiRadio === "enabled"
                            text: "R escanear"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fs(10)
                            color: Theme.fgSubtle
                        }
                    }
                }
            }
        }
    }
}
