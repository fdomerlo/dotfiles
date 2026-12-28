import QtQuick

// Micro-retícula ortogonal y ticks de regla FUI ECHO.
// Se pinta una sola vez con Canvas al cambiar tamaño o tema (sin timers ni CPU en reposo).
// Coste cero fuera del modo HUD.
Item {
    id: grid

    property bool active: Theme.isHud
    property int cellSize: 16
    property color lineColor: Theme.hudGridLine
    property color crossColor: Qt.alpha(Theme.primary, 0.09)
    property color tickColor: Theme.hudTickColor
    property bool showCrosshairs: false
    property int crosshairEvery: 4
    property bool showScanTicks: false
    property int tickSpacing: 24
    property int tickHeight: 3

    visible: active && width > 2 && height > 2
    z: 0

    onWidthChanged: if (visible) canvas.requestPaint()
    onHeightChanged: if (visible) canvas.requestPaint()
    onVisibleChanged: if (visible) canvas.requestPaint()
    onLineColorChanged: if (visible) canvas.requestPaint()
    onShowCrosshairsChanged: if (visible) canvas.requestPaint()
    onShowScanTicksChanged: if (visible) canvas.requestPaint()

    Connections {
        target: Theme
        function onThemeNameChanged() {
            if (grid.visible)
                canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (!grid.active || w <= 2 || h <= 2)
                return;

            const step = Math.max(8, grid.cellSize);

            // Grilla ortogonal ultra-sutil
            ctx.strokeStyle = grid.lineColor;
            ctx.lineWidth = 1;
            ctx.beginPath();
            for (let x = step; x < w; x += step) {
                const px = Math.floor(x) + 0.5;
                ctx.moveTo(px, 0);
                ctx.lineTo(px, h);
            }
            for (let y = step; y < h; y += step) {
                const py = Math.floor(y) + 0.5;
                ctx.moveTo(0, py);
                ctx.lineTo(w, py);
            }
            ctx.stroke();

            // Cruces (+) de calibración cada N celdas
            if (grid.showCrosshairs && grid.crosshairEvery > 0) {
                const cs = step * grid.crosshairEvery;
                ctx.strokeStyle = grid.crossColor;
                ctx.beginPath();
                for (let x = cs; x < w; x += cs) {
                    const px = Math.floor(x) + 0.5;
                    for (let y = cs; y < h; y += cs) {
                        const py = Math.floor(y) + 0.5;
                        ctx.moveTo(px - 3, py);
                        ctx.lineTo(px + 3, py);
                        ctx.moveTo(px, py - 3);
                        ctx.lineTo(px, py + 3);
                    }
                }
                ctx.stroke();
            }

            // Micro-muescas de regla en el borde inferior (ideal para chasis de barra)
            if (grid.showScanTicks && grid.tickSpacing > 0) {
                const ts = Math.max(8, grid.tickSpacing);
                ctx.strokeStyle = grid.tickColor;
                ctx.beginPath();
                let idx = 0;
                for (let x = ts; x < w - 8; x += ts) {
                    const px = Math.floor(x) + 0.5;
                    const th = (idx % 4 === 0) ? (grid.tickHeight + 2) : grid.tickHeight;
                    ctx.moveTo(px, h);
                    ctx.lineTo(px, h - th);
                    idx++;
                }
                ctx.stroke();
            }
        }
    }
}
