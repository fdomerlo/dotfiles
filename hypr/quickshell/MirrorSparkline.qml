import QtQuick

// Doble sparkline espejo para métricas bidireccionales:
// Red (RX arriba / TX abajo) y NVMe I/O (Lectura arriba / Escritura abajo).
Item {
    id: mirror

    property var topValues: []
    property var bottomValues: []
    property real minScale: 10.0
    property color topColor: Theme.primary
    property color bottomColor: Theme.secondary

    implicitHeight: 48

    onTopValuesChanged: canvas.requestPaint()
    onBottomValuesChanged: canvas.requestPaint()
    onTopColorChanged: canvas.requestPaint()
    onBottomColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 4 || h <= 6)
                return;

            const topArr = mirror.topValues || [];
            const botArr = mirror.bottomValues || [];
            const slots = 30;
            const midY = Math.round(h / 2) + 0.5;
            const halfH = Math.max(4, (h / 2) - 3);

            // Determinar escala máxima común (suave, con piso minScale)
            let peak = mirror.minScale;
            for (let i = 0; i < topArr.length; i++)
                peak = Math.max(peak, Number(topArr[i]) || 0);
            for (let i = 0; i < botArr.length; i++)
                peak = Math.max(peak, Number(botArr[i]) || 0);

            // Eje central hairline
            ctx.strokeStyle = Qt.alpha(Theme.outline, 0.36);
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, midY);
            ctx.lineTo(w, midY);
            ctx.stroke();

            // Guías horizontales sutiles
            ctx.strokeStyle = Qt.alpha(Theme.outline, 0.14);
            for (let g = 1; g < 4; g++) {
                const gx = Math.round(w * (g / 4.0)) + 0.5;
                ctx.beginPath();
                ctx.moveTo(gx, 2);
                ctx.lineTo(gx, h - 2);
                ctx.stroke();
            }

            function drawHalf(arr, dir, col) {
                const pts = [];
                const offset = Math.max(0, slots - arr.length);
                for (let i = 0; i < slots; i++) {
                    const val = i >= offset ? Math.max(0, Number(arr[i - offset]) || 0) : 0;
                    const ratio = Math.min(1.0, val / peak);
                    const x = (i / (slots - 1)) * (w - 2) + 1;
                    const y = midY + dir * (ratio * halfH);
                    pts.push({ x: x, y: y });
                }

                const grad = ctx.createLinearGradient(0, midY, 0, midY + dir * halfH);
                grad.addColorStop(0.0, Qt.alpha(col, 0.06));
                grad.addColorStop(1.0, Qt.alpha(col, 0.34));
                ctx.fillStyle = grad;
                ctx.beginPath();
                ctx.moveTo(pts[0].x, midY);
                for (let i = 0; i < pts.length; i++)
                    ctx.lineTo(pts[i].x, pts[i].y);
                ctx.lineTo(pts[pts.length - 1].x, midY);
                ctx.closePath();
                ctx.fill();

                ctx.strokeStyle = col;
                ctx.lineWidth = 1.4;
                ctx.lineJoin = "round";
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (let i = 1; i < pts.length; i++)
                    ctx.lineTo(pts[i].x, pts[i].y);
                ctx.stroke();
            }

            drawHalf(topArr, -1, mirror.topColor);
            drawHalf(botArr, 1, mirror.bottomColor);
        }
    }
}
