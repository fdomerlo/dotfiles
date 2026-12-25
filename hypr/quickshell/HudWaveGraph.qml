import QtQuick

// Osciloscopio / gráfica vectorial FUI ECHO con micro-retícula, relleno degradado
// traslúcido, trazo vectorial nítido y punto beacon en la muestra actual.
Item {
    id: wave

    property var values: []
    property int totalSlots: 30
    property color lineColor: Theme.primary
    property real warnThreshold: 75
    property real critThreshold: 88

    readonly property real latestValue: (values && values.length > 0) ? Number(values[values.length - 1] || 0) : 0
    readonly property color effectiveColor: {
        if (latestValue >= critThreshold)
            return Theme.error;
        if (latestValue >= warnThreshold)
            return Theme.hudAmber;
        return lineColor;
    }

    implicitHeight: 68

    onValuesChanged: canvas.requestPaint()
    onEffectiveColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Connections {
        target: Theme
        function onThemeNameChanged() {
            canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 4 || h <= 4)
                return;

            const padTop = 6;
            const padBot = 4;
            const usableH = Math.max(1, h - padTop - padBot);

            // Micro-retícula de fondo (25%, 50%, 75%)
            ctx.strokeStyle = Qt.alpha(Theme.outline, 0.34);
            ctx.lineWidth = 1;
            for (let g = 1; g <= 3; g++) {
                const gy = Math.round(padTop + usableH * (g / 4.0)) + 0.5;
                ctx.beginPath();
                ctx.moveTo(0, gy);
                ctx.lineTo(w, gy);
                ctx.stroke();
            }

            // Guías verticales sutiles
            ctx.strokeStyle = Qt.alpha(Theme.outline, 0.18);
            for (let gxIdx = 1; gxIdx < 4; gxIdx++) {
                const gx = Math.round(w * (gxIdx / 4.0)) + 0.5;
                ctx.beginPath();
                ctx.moveTo(gx, padTop);
                ctx.lineTo(gx, h - padBot);
                ctx.stroke();
            }

            const raw = wave.values || [];
            const slots = Math.max(4, wave.totalSlots);
            const pts = [];
            const offset = Math.max(0, slots - raw.length);
            for (let i = 0; i < slots; i++) {
                const v = i >= offset ? Math.max(0, Math.min(100, Number(raw[i - offset] || 0))) : 0;
                const x = (i / (slots - 1)) * (w - 4) + 2;
                const y = padTop + usableH * (1.0 - v / 100.0);
                pts.push({ x: x, y: y, v: v });
            }

            const c = wave.effectiveColor;

            // Relleno degradado bajo la curva
            const grad = ctx.createLinearGradient(0, padTop, 0, h - padBot);
            grad.addColorStop(0.0, Qt.alpha(c, 0.28));
            grad.addColorStop(1.0, Qt.alpha(c, 0.02));
            ctx.fillStyle = grad;
            ctx.beginPath();
            ctx.moveTo(pts[0].x, h - padBot);
            for (let i = 0; i < pts.length; i++)
                ctx.lineTo(pts[i].x, pts[i].y);
            ctx.lineTo(pts[pts.length - 1].x, h - padBot);
            ctx.closePath();
            ctx.fill();

            // Línea vectorial principal
            ctx.strokeStyle = c;
            ctx.lineWidth = 1.6;
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length; i++)
                ctx.lineTo(pts[i].x, pts[i].y);
            ctx.stroke();

            // Línea de nivel actual + punto beacon en la última muestra
            const last = pts[pts.length - 1];
            ctx.strokeStyle = Qt.alpha(c, 0.26);
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, Math.round(last.y) + 0.5);
            ctx.lineTo(last.x - 4, Math.round(last.y) + 0.5);
            ctx.stroke();

            ctx.fillStyle = Qt.alpha(c, 0.28);
            ctx.beginPath();
            ctx.arc(last.x, last.y, 4.5, 0, Math.PI * 2);
            ctx.fill();

            ctx.fillStyle = c;
            ctx.beginPath();
            ctx.arc(last.x, last.y, 2.2, 0, Math.PI * 2);
            ctx.fill();
        }
    }
}
