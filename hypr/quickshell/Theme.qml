pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: theme

    // Tema activo (cambia en caliente por IPC sin reiniciar Quickshell):
    //   "dark"        -> Cyber-Teal Material 3 oscuro
    //   "light"       -> Cyber-Teal Material 3 claro
    //   "init-dark"   -> INIT // HUD (FUI ECHO) oscuro
    //   "init-light"  -> INIT // HUD Light (Tactical Daylight HUD) claro
    //   "retro-dark"  -> Olive Phosphor LCD oscuro (referencia handheld)
    //   "retro-light" -> Sage LCD claro (referencia handheld)
    property string themeName: "dark"
    readonly property bool isHud: themeName === "init-dark" || themeName === "init-light"
    readonly property bool isHudDark: themeName === "init-dark"
    readonly property bool isHudLight: themeName === "init-light"
    readonly property bool isRetro: themeName === "retro-dark" || themeName === "retro-light"
    readonly property bool isRetroLight: themeName === "retro-light"
    readonly property bool isRetroDark: themeName === "retro-dark"
    readonly property bool isDark: themeName !== "light" && themeName !== "init-light" && themeName !== "retro-light"
    readonly property string modeName: themeName

    function setMode(mode) {
        const key = String(mode || "").trim().toLowerCase();
        if (key === "init-light" || key === "hud-light" || key === "daylight-hud") {
            themeName = "init-light";
        } else if (key === "init-dark" || key === "hud-dark" || key === "hud" || key === "init") {
            themeName = "init-dark";
        } else if (key === "retro-light" || key === "sage" || key === "sage-lcd" || key === "lcd-light") {
            themeName = "retro-light";
        } else if (key === "retro-dark" || key === "olive" || key === "phosphor" || key === "olive-phosphor" || key === "lcd-dark") {
            themeName = "retro-dark";
        } else if (key === "qs-light" || key === "light" || key === "light-stone" || key === "stone" || key === "cyber-teal-light" || key === "mr-robot-light") {
            themeName = "light";
        } else {
            themeName = "dark";
        }
    }

    function toggleMode() {
        if (themeName === "init-dark") {
            themeName = "init-light";
        } else if (themeName === "init-light") {
            themeName = "init-dark";
        } else if (themeName === "retro-dark") {
            themeName = "retro-light";
        } else if (themeName === "retro-light") {
            themeName = "retro-dark";
        } else {
            themeName = (themeName === "dark") ? "light" : "dark";
        }
    }

    // =========================================================================
    // Sistema de diseño: Material 3 (Cyber-Teal) + INIT // HUD + Retro LCD
    // Nota QML: las propiedades de texto usan prefijo `fg*` (nunca `on*`) para
    // evitar colisiones con el espacio de nombres de signal handlers de Qt6.
    // =========================================================================

    // Superficie base opaca para barra, esquinas cóncavas/biseladas y paneles acoplados
    readonly property color surface: isRetroLight ? "#b4bfa2" : (isRetroDark ? "#181c15" : (isHudDark ? "#071017" : (isHudLight ? "#e8eff3" : (isDark ? "#0d1317" : "#e9edf1"))))
    readonly property color surfaceSolid: surface
    readonly property color surfaceContainerLowest: isRetroLight ? "#c2ccb2" : (isRetroDark ? "#11140f" : (isHudDark ? "#040a0f" : (isHudLight ? "#ffffff" : (isDark ? "#090e11" : "#ffffff"))))
    readonly property color surfaceContainerLow: isRetroLight ? "#bcc6ab" : (isRetroDark ? "#1d2219" : (isHudDark ? "#0a1620" : (isHudLight ? "#f3f7f9" : (isDark ? "#121a1f" : "#f6f8fa"))))
    readonly property color surfaceContainer: isRetroLight ? "#aab598" : (isRetroDark ? "#22281d" : (isHudDark ? "#0d1e2a" : (isHudLight ? "#f3f7f9" : (isDark ? "#182228" : "#ffffff"))))
    readonly property color surfaceContainerHigh: isRetroLight ? "#9da88b" : (isRetroDark ? "#2b3225" : (isHudDark ? "#132939" : (isHudLight ? "#e2ebf0" : (isDark ? "#212f37" : "#dfe5eb"))))
    readonly property color surfaceContainerHighest: isRetroLight ? "#909b7e" : (isRetroDark ? "#353d2e" : (isHudDark ? "#19364a" : (isHudLight ? "#d3e1e8" : (isDark ? "#2b3c46" : "#cfd8e0"))))

    // Acento primario (Tinta LCD en Sage · Fósforo crema en Olive · Cyan-Core/Teal en HUD · Cyber-Teal en Dark/Light)
    readonly property color primary: isRetroLight ? "#23291e" : (isRetroDark ? "#c5ccb2" : (isHudDark ? "#2de2e6" : (isHudLight ? "#00768a" : (isDark ? "#22d3ee" : "#006c7f"))))
    readonly property color fgOnPrimary: isRetroLight ? "#c8d2b8" : (isRetroDark ? "#151912" : (isHudDark ? "#041117" : (isHudLight ? "#ffffff" : (isDark ? "#041b21" : "#ffffff"))))
    readonly property color primaryContainer: isRetroLight ? "#94a082" : (isRetroDark ? "#384130" : (isHudDark ? "#0e3a47" : (isHudLight ? "#d2eaee" : (isDark ? "#0f424e" : "#c9ecf3"))))
    readonly property color fgOnPrimaryContainer: isRetroLight ? "#171c14" : (isRetroDark ? "#e2e7d2" : (isHudDark ? "#d8f3f8" : (isHudLight ? "#00424e" : (isDark ? "#dcf8fe" : "#00333d"))))

    // Acento secundario (Oliva/liquen en Retro · Emerald-OK en HUD · Mint-Teal en Dark · Esmeralda en Light)
    readonly property color secondary: isRetroLight ? "#3b4532" : (isRetroDark ? "#9ca786" : (isHudDark ? "#2ceaa3" : (isHudLight ? "#0b8057" : (isDark ? "#7dd3c8" : "#0f7b5b"))))
    readonly property color fgOnSecondary: isRetroLight ? "#c8d2b8" : (isRetroDark ? "#151912" : (isHudDark ? "#041a12" : (isHudLight ? "#ffffff" : (isDark ? "#05201d" : "#ffffff"))))
    readonly property color secondaryContainer: isRetroLight ? "#9ca88b" : (isRetroDark ? "#2b3224" : (isHudDark ? "#0c3329" : (isHudLight ? "#cceee1" : (isDark ? "#18423e" : "#cdeee1"))))
    readonly property color fgOnSecondaryContainer: isRetroLight ? "#1b2017" : (isRetroDark ? "#d3d9c1" : (isHudDark ? "#c8fae6" : (isHudLight ? "#053827" : (isDark ? "#dbf9f4" : "#063426"))))

    // Acento terciario (Latón/ámbar apagado en Retro · Amber-Signal en HUD · Azul hielo en Dark · Violeta pizarra en Light)
    readonly property color tertiary: isRetroLight ? "#5b512c" : (isRetroDark ? "#c3a568" : (isHudDark ? "#ff9e2c" : (isHudLight ? "#b85600" : (isDark ? "#89b4fa" : "#5b4db2"))))
    readonly property color fgOnTertiary: isRetroLight ? "#e2e6d8" : (isRetroDark ? "#1d170a" : (isHudDark ? "#1f1000" : (isHudLight ? "#ffffff" : (isDark ? "#081930" : "#ffffff"))))
    readonly property color tertiaryContainer: isRetroLight ? "#b4b192" : (isRetroDark ? "#3b321f" : (isHudDark ? "#3d250a" : (isHudLight ? "#f6e2cf" : (isDark ? "#1e375c" : "#e4e0fb"))))
    readonly property color fgOnTertiaryContainer: isRetroLight ? "#282411" : (isRetroDark ? "#e9d7ad" : (isHudDark ? "#ffd8a8" : (isHudLight ? "#692f00" : (isDark ? "#e3eeff" : "#241b59"))))

    // Estado de error / alerta crítica / grabación (Crimson-Alert en HUD · terracota sobria en Retro)
    readonly property color error: isRetroLight ? "#7b3328" : (isRetroDark ? "#c97463" : (isHudDark ? "#ff2a4b" : (isHudLight ? "#cc193b" : (isDark ? "#f38ba8" : "#c4324f"))))
    readonly property color fgOnError: isRetroLight ? "#ece7dc" : (isRetroDark ? "#1c0f0c" : (isHudDark ? "#ffffff" : (isHudLight ? "#ffffff" : (isDark ? "#300916" : "#ffffff"))))
    readonly property color errorContainer: isRetroLight ? "#c2a194" : (isRetroDark ? "#40231e" : (isHudDark ? "#3b0a16" : (isHudLight ? "#f8dce2" : (isDark ? "#5f1d31" : "#fde0e6"))))
    readonly property color fgOnErrorContainer: isRetroLight ? "#3e150f" : (isRetroDark ? "#f2c6bc" : (isHudDark ? "#ffd6dc" : (isHudLight ? "#6d0b20" : (isDark ? "#ffe4ec" : "#591021"))))

    // Texto y contornos (alto contraste y baja fatiga visual)
    readonly property color fg: isRetroLight ? "#1b2017" : (isRetroDark ? "#cfd5bc" : (isHudDark ? "#d8f3f8" : (isHudLight ? "#0f212b" : (isDark ? "#f0f6f8" : "#171f26"))))
    readonly property color fgMuted: isRetroLight ? "#303829" : (isRetroDark ? "#a6ae92" : (isHudDark ? "#98bec9" : (isHudLight ? "#355362" : (isDark ? "#c6d6dc" : "#3c4a56"))))
    readonly property color fgSubtle: isRetroLight ? "#414b37" : (isRetroDark ? "#80886d" : (isHudDark ? "#5c8291" : (isHudLight ? "#4f6f7e" : (isDark ? "#91a8b0" : "#60707e"))))
    readonly property color outline: isRetroLight ? "#272e21" : (isRetroDark ? "#8c9479" : (isHudDark ? "#1b4254" : (isHudLight ? "#6e98a8" : (isDark ? "#3f535c" : "#8c9aa7"))))
    readonly property color outlineVariant: isRetroLight ? "#667159" : (isRetroDark ? "#404736" : (isHudDark ? "#133140" : (isHudLight ? "#b8cfd8" : (isDark ? "#27363d" : "#cdd5dd"))))
    readonly property color scrim: isRetroLight ? "#88181d14" : (isRetroDark ? "#a80b0e09" : (isHudDark ? "#a8040a0f" : (isHudLight ? "#800f212b" : (isDark ? "#9905090c" : "#66121a22"))))
    readonly property color dimAround: isRetroLight
        ? Qt.rgba(24/255, 29/255, 20/255, 0.34)
        : (isRetroDark
            ? Qt.rgba(0, 0, 0, 0.45)
            : (isHudDark
                ? Qt.rgba(4/255, 10/255, 15/255, 0.48)
                : (isHudLight
                    ? Qt.rgba(15/255, 33/255, 43/255, 0.28)
                    : (isDark ? Qt.rgba(0, 0, 0, 0.40) : Qt.rgba(0, 0, 0, 0.30)))))

    // Tokens semánticos FUI ECHO (seguros también en dark/light/retro)
    readonly property color hudAmber: isHudDark ? "#ff9e2c" : (isHudLight ? "#b85600" : tertiary)
    readonly property color hudTeal: isHudDark ? "#168794" : (isHudLight ? "#005f70" : primary)
    readonly property color hudEmerald: isHudDark ? "#2ceaa3" : (isHudLight ? "#0b8057" : secondary)
    readonly property color hudHairline: isRetro
        ? Qt.alpha(outline, 0.65)
        : (isHudDark
            ? Qt.alpha("#2de2e6", 0.16)
            : (isHudLight ? Qt.alpha("#00768a", 0.26) : Qt.alpha(outlineVariant, 0.45)))
    readonly property int hudChamfer: isHud ? 10 : 0

    // =========================================================================
    // Alias de compatibilidad semántica (todos los componentes Quickshell)
    // =========================================================================
    readonly property color backdrop: scrim
    readonly property color panelBg: surface
    readonly property color cardBg: surfaceContainer
    readonly property color cardHoverBg: surfaceContainerHigh
    readonly property color border: isRetro ? outline : outlineVariant
    readonly property color activeBorder: primary
    readonly property color popoutBorder: isRetro
        ? Qt.alpha(outline, 0.90)
        : (isHudDark
            ? Qt.alpha(primary, 0.24)
            : (isHudLight
                ? Qt.alpha("#00768a", 0.38)
                : (isDark ? Qt.alpha(primary, 0.36) : Qt.alpha(primary, 0.30))))
    readonly property int popoutBorderWidth: 1
    readonly property color accent: primary
    readonly property color accentText: fgOnPrimary
    readonly property color urgent: error
    readonly property color text: fgMuted
    readonly property color textBright: fg
    readonly property color muted: fgSubtle

    // =========================================================================
    // Tipografía, geometría y movimiento (M3 Expressive · FUI ECHO · Retro LCD)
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

    readonly property string fontFamily: (isRetro || isHud) ? "JetBrains Mono" : "Inter"
    readonly property string monoFontFamily: "JetBrains Mono"

    readonly property int radiusSmall: isRetro ? 0 : (isHud ? 2 : 10)
    readonly property int radiusMedium: isRetro ? 0 : (isHud ? 2 : 14)
    readonly property int radiusLarge: isRetro ? 0 : (isHud ? 2 : 20)
    readonly property int radiusFull: isRetro ? 0 : (isHud ? 2 : 999)
    readonly property int concaveRadius: isRetro ? 0 : (isHud ? 10 : 16)

    readonly property int radius: radiusLarge
    readonly property int cardRadius: radiusMedium
    readonly property int borderWidth: 1

    readonly property int animFast: isRetro ? 80 : (isHud ? 120 : 180)
    readonly property int animTab: isRetro ? 120 : (isHud ? 200 : 260)
    readonly property int animCard: isRetro ? 130 : (isHud ? 220 : 300)
    readonly property int animNormal: isRetro ? 140 : (isHud ? 240 : 340)
    readonly property int animPop: isRetro ? 150 : (isHud ? 260 : 380)
    readonly property int animClose: isRetro ? 100 : (isHud ? 180 : 240)
    readonly property int animSlow: isRetro ? 180 : (isHud ? 300 : 420)

    // Curvas de movimiento
    readonly property var curveDecel: (isRetro || isHud) ? [0.08, 1.0, 0.0, 1.0, 1.0, 1.0] : [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    readonly property var curveAccel: [0.3, 0.0, 0.8, 0.15, 1.0, 1.0]
    readonly property var curveStandard: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0]
    readonly property var curveExpressive: (isRetro || isHud) ? [0.08, 1.0, 0.12, 1.0, 1.0, 1.0] : [0.16, 1.0, 0.24, 1.0, 1.0, 1.0]
}
