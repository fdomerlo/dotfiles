pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: theme

    // Tema activo (cambia en caliente por IPC sin reiniciar Quickshell):
    //   "dark"     -> Cyber-Teal Material 3 oscuro
    //   "light"    -> Cyber-Teal Material 3 claro
    //   "init-hud" -> INIT // HUD (FUI ECHO / Territory Studio · Tactical HUD)
    property string themeName: "dark"
    readonly property bool isHud: themeName === "init-hud"
    readonly property bool isDark: themeName !== "light"
    readonly property string modeName: themeName

    function setMode(mode) {
        const key = String(mode || "").trim().toLowerCase();
        if (key === "qs-init-hud" || key === "init-hud" || key === "hud" || key === "fui" || key === "init-cyber") {
            themeName = "init-hud";
        } else if (key === "qs-light" || key === "light" || key === "light-stone" || key === "stone" || key === "cyber-teal-light" || key === "mr-robot-light") {
            themeName = "light";
        } else {
            themeName = "dark";
        }
    }

    function toggleMode() {
        if (themeName === "dark")
            themeName = "light";
        else if (themeName === "light")
            themeName = "init-hud";
        else
            themeName = "dark";
    }

    // =========================================================================
    // Sistema de diseño: Material 3 (Cyber-Teal) + INIT // HUD (FUI ECHO)
    // Nota QML: las propiedades de texto usan prefijo `fg*` (nunca `on*`) para
    // evitar colisiones con el espacio de nombres de signal handlers de Qt6.
    // =========================================================================

    // Superficie base opaca para barra, esquinas cóncavas/biseladas y paneles acoplados
    readonly property color surface: isHud ? "#071017" : (isDark ? "#0d1317" : "#e9edf1")
    readonly property color surfaceSolid: isHud ? "#071017" : (isDark ? "#0d1317" : "#e9edf1")
    readonly property color surfaceContainerLowest: isHud ? "#040a0f" : (isDark ? "#090e11" : "#ffffff")
    readonly property color surfaceContainerLow: isHud ? "#0a1620" : (isDark ? "#121a1f" : "#f6f8fa")
    readonly property color surfaceContainer: isHud ? "#0d1e2a" : (isDark ? "#182228" : "#ffffff")
    readonly property color surfaceContainerHigh: isHud ? "#132939" : (isDark ? "#212f37" : "#dfe5eb")
    readonly property color surfaceContainerHighest: isHud ? "#19364a" : (isDark ? "#2b3c46" : "#cfd8e0")

    // Acento primario (Cyan-Core en HUD · Cyan-Teal en Dark · Petrol-Teal en Light)
    readonly property color primary: isHud ? "#2de2e6" : (isDark ? "#22d3ee" : "#006c7f")
    readonly property color fgOnPrimary: isHud ? "#041117" : (isDark ? "#041b21" : "#ffffff")
    readonly property color primaryContainer: isHud ? "#0e3a47" : (isDark ? "#0f424e" : "#c9ecf3")
    readonly property color fgOnPrimaryContainer: isHud ? "#d8f3f8" : (isDark ? "#dcf8fe" : "#00333d")

    // Acento secundario (Emerald-OK en HUD · Mint-Teal en Dark · Esmeralda en Light)
    readonly property color secondary: isHud ? "#2ceaa3" : (isDark ? "#7dd3c8" : "#0f7b5b")
    readonly property color fgOnSecondary: isHud ? "#041a12" : (isDark ? "#05201d" : "#ffffff")
    readonly property color secondaryContainer: isHud ? "#0c3329" : (isDark ? "#18423e" : "#cdeee1")
    readonly property color fgOnSecondaryContainer: isHud ? "#c8fae6" : (isDark ? "#dbf9f4" : "#063426")

    // Acento terciario (Amber-Signal en HUD · Azul hielo en Dark · Violeta pizarra en Light)
    readonly property color tertiary: isHud ? "#ff9e2c" : (isDark ? "#89b4fa" : "#5b4db2")
    readonly property color fgOnTertiary: isHud ? "#1f1000" : (isDark ? "#081930" : "#ffffff")
    readonly property color tertiaryContainer: isHud ? "#3d250a" : (isDark ? "#1e375c" : "#e4e0fb")
    readonly property color fgOnTertiaryContainer: isHud ? "#ffd8a8" : (isDark ? "#e3eeff" : "#241b59")

    // Estado de error / alerta crítica / grabación (Crimson-Alert en HUD)
    readonly property color error: isHud ? "#ff2a4b" : (isDark ? "#f38ba8" : "#c4324f")
    readonly property color fgOnError: isHud ? "#ffffff" : (isDark ? "#300916" : "#ffffff")
    readonly property color errorContainer: isHud ? "#3b0a16" : (isDark ? "#5f1d31" : "#fde0e6")
    readonly property color fgOnErrorContainer: isHud ? "#ffd6dc" : (isDark ? "#ffe4ec" : "#591021")

    // Texto y contornos (alto contraste y baja fatiga visual)
    readonly property color fg: isHud ? "#d8f3f8" : (isDark ? "#f0f6f8" : "#171f26")
    readonly property color fgMuted: isHud ? "#98bec9" : (isDark ? "#c6d6dc" : "#3c4a56")
    readonly property color fgSubtle: isHud ? "#5c8291" : (isDark ? "#91a8b0" : "#60707e")
    readonly property color outline: isHud ? "#1b4254" : (isDark ? "#3f535c" : "#8c9aa7")
    readonly property color outlineVariant: isHud ? "#133140" : (isDark ? "#27363d" : "#cdd5dd")
    readonly property color scrim: isHud ? "#a8040a0f" : (isDark ? "#9905090c" : "#66121a22")
    readonly property color dimAround: isHud ? Qt.rgba(4/255, 10/255, 15/255, 0.48) : (isDark ? Qt.rgba(0, 0, 0, 0.40) : Qt.rgba(0, 0, 0, 0.30))

    // Tokens semánticos FUI ECHO (seguros también en dark/light)
    readonly property color hudAmber: isHud ? "#ff9e2c" : tertiary
    readonly property color hudTeal: isHud ? "#168794" : primary
    readonly property color hudEmerald: isHud ? "#2ceaa3" : secondary
    readonly property color hudHairline: isHud ? Qt.alpha("#2de2e6", 0.16) : Qt.alpha(outlineVariant, 0.45)
    readonly property int hudChamfer: isHud ? 10 : 0

    // =========================================================================
    // Alias de compatibilidad semántica (todos los componentes Quickshell)
    // =========================================================================
    readonly property color backdrop: scrim
    readonly property color panelBg: surface
    readonly property color cardBg: surfaceContainer
    readonly property color cardHoverBg: surfaceContainerHigh
    readonly property color border: outlineVariant
    readonly property color activeBorder: primary
    readonly property color popoutBorder: isHud
        ? Qt.alpha(primary, 0.24)
        : (isDark ? Qt.alpha(primary, 0.36) : Qt.alpha(primary, 0.30))
    readonly property int popoutBorderWidth: 1
    readonly property color accent: primary
    readonly property color accentText: fgOnPrimary
    readonly property color urgent: error
    readonly property color text: fgMuted
    readonly property color textBright: fg
    readonly property color muted: fgSubtle

    // =========================================================================
    // Tipografía, geometría y movimiento (M3 Expressive · FUI ECHO)
    // =========================================================================
    // Factor global de escala tipográfica exclusivo de Quickshell (no afecta Waybar/GTK).
    // Configurable desde ~/.config/quickshell/local.json ("fontScale": 0.90) o en
    // caliente con: qs ipc call theme setFontScale 0.90
    property real fontScale: 1.0

    function setFontScale(scale) {
        const v = Number(scale);
        if (!Number.isFinite(v))
            return;
        fontScale = Math.max(0.75, Math.min(1.35, Math.round(v * 100) / 100));
    }

    function fs(px) {
        return Math.max(8, Math.round(Number(px) * fontScale));
    }

    readonly property string fontFamily: isHud ? "JetBrains Mono" : "Inter"
    readonly property string monoFontFamily: "JetBrains Mono"

    readonly property int radiusSmall: isHud ? 2 : 10
    readonly property int radiusMedium: isHud ? 2 : 14
    readonly property int radiusLarge: isHud ? 2 : 20
    readonly property int radiusFull: isHud ? 2 : 999
    readonly property int concaveRadius: isHud ? 10 : 16

    readonly property int radius: radiusLarge
    readonly property int cardRadius: radiusMedium
    readonly property int borderWidth: 1

    readonly property int animFast: isHud ? 120 : 180
    readonly property int animTab: isHud ? 200 : 260
    readonly property int animCard: isHud ? 220 : 300
    readonly property int animNormal: isHud ? 240 : 340
    readonly property int animPop: isHud ? 260 : 380
    readonly property int animClose: isHud ? 180 : 240
    readonly property int animSlow: isHud ? 300 : 420

    // Curvas de movimiento
    readonly property var curveDecel: isHud ? [0.08, 1.0, 0.0, 1.0, 1.0, 1.0] : [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    readonly property var curveAccel: [0.3, 0.0, 0.8, 0.15, 1.0, 1.0]
    readonly property var curveStandard: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0]
    readonly property var curveExpressive: isHud ? [0.08, 1.0, 0.12, 1.0, 1.0, 1.0] : [0.16, 1.0, 0.24, 1.0, 1.0, 1.0]
}
