import QtQuick
import Quickshell

// Motor de alertas con persistencia (3-5 s), histéresis de recuperación y
// cooldown (3-5 min) para evitar falsos positivos y spam cuando una métrica oscila.
Item {
    id: engine

    required property var sysState
    property bool enabled: Boolean(sysState && sysState.alertsEnabled)

    signal alertTriggered(string key, string title, string body)

    // Estado interno por regla: { sinceMs, lastFiredMs, coolingDown, wasOk }
    property var _rules: ({})

    function ruleState(key) {
        if (!_rules[key]) {
            _rules[key] = { sinceMs: 0, lastFiredMs: 0, coolingDown: false, wasOk: false };
        }
        return _rules[key];
    }

    function evaluateRule(key, active, recovered, persistMs, cooldownMs, title, body, now) {
        const st = ruleState(key);

        if (st.coolingDown) {
            if (recovered && (now - st.lastFiredMs) >= cooldownMs) {
                st.coolingDown = false;
                st.sinceMs = 0;
            }
            return;
        }

        if (active) {
            if (st.sinceMs === 0) {
                st.sinceMs = now;
                return;
            }
            if ((now - st.sinceMs) >= persistMs) {
                st.lastFiredMs = now;
                st.coolingDown = true;
                st.sinceMs = 0;
                fireNotification(key, title, body);
            }
        } else {
            st.sinceMs = 0;
        }
    }

    function fireNotification(key, title, body) {
        alertTriggered(key, title, body);
        Quickshell.execDetached([
            "notify-send",
            "-u", "critical",
            "-a", "Sistema",
            title,
            body
        ]);
    }

    function triggerTestAlert() {
        fireNotification(
            "test",
            "Alerta de telemetría (prueba)",
            "Push toast en capa Overlay con histéresis y cooldown operativos."
        );
    }

    function evaluateAll() {
        if (!enabled || !sysState || !sysState.telemetryReady)
            return;
        const now = Date.now();

        // 1. VRAM >= 92% durante 4 s (recupera < 85%, cooldown 3 min)
        if (sysState.gpuAvailable) {
            evaluateRule(
                "vram_high",
                sysState.gpuVramPct >= 92,
                sysState.gpuVramPct < 85,
                4000,
                180000,
                "VRAM al límite (" + sysState.gpuVramPct + "%)",
                Math.round(sysState.gpuVramUsedMiB) + " / " + Math.round(sysState.gpuVramTotalMiB) + " MiB — riesgo de offloading a RAM",
                now
            );

            // 5. Temperatura GPU >= 85°C durante 5 s (recupera < 78°C, cooldown 5 min)
            evaluateRule(
                "temp_gpu",
                sysState.gpuTempC >= 85,
                sysState.gpuTempC >= 0 && sysState.gpuTempC < 78,
                5000,
                300000,
                "GPU sobrecalentada (" + sysState.gpuTempC + "°C)",
                sysState.gpuName + " superó el umbral térmico de 85°C",
                now
            );
        }

        // 2. PSI Memory avg10 >= 15 durante 4 s (recupera < 5, cooldown 3 min)
        evaluateRule(
            "psi_mem",
            sysState.psiMemAvg10 >= 15.0,
            sysState.psiMemAvg10 < 5.0,
            4000,
            180000,
            "Presión crítica de memoria (PSI " + sysState.psiMemAvg10.toFixed(1) + ")",
            "Disponible: " + sysState.memAvailableGiB.toFixed(1) + " GiB · Swap out: " + Math.round(sysState.swapOutKBs) + " KB/s",
            now
        );

        // 3. PSI I/O avg10 >= 25 durante 5 s (recupera < 8, cooldown 3 min)
        evaluateRule(
            "psi_io",
            sysState.psiIoAvg10 >= 25.0,
            sysState.psiIoAvg10 < 8.0,
            5000,
            180000,
            "Saturación de disco (PSI I/O " + sysState.psiIoAvg10.toFixed(1) + ")",
            "Lectura " + sysState.diskReadMBs.toFixed(1) + " MB/s · Escritura " + sysState.diskWriteMBs.toFixed(1) + " MB/s",
            now
        );

        // 4. Temperatura CPU >= 85°C durante 5 s (recupera < 78°C, cooldown 5 min)
        if (sysState.cpuTempC >= 0) {
            evaluateRule(
                "temp_cpu",
                sysState.cpuTempC >= 85,
                sysState.cpuTempC < 78,
                5000,
                300000,
                "CPU sobrecalentada (" + sysState.cpuTempC + "°C)",
                "Carga: " + sysState.cpuUsage + "% · Frecuencia: " + sysState.cpuFreqGhz.toFixed(2) + " GHz",
                now
            );
        }

        // 6. Temperatura NVMe >= 70°C durante 5 s (recupera < 62°C, cooldown 5 min)
        if (sysState.nvmeTempC >= 0) {
            evaluateRule(
                "temp_nvme",
                sysState.nvmeTempC >= 70,
                sysState.nvmeTempC < 62,
                5000,
                300000,
                "NVMe caliente (" + sysState.nvmeTempC + "°C)",
                "La controladora NVMe supera los 70°C (posible throttling I/O)",
                now
            );
        }

        // 7. Servicios críticos caídos (solo si previamente estuvieron OK)
        const svcs = sysState.services || [];
        for (let i = 0; i < svcs.length; i++) {
            const sv = svcs[i];
            if (!sv || !sv.critical)
                continue;
            const key = "svc_" + String(sv.id || i);
            const st = ruleState(key);
            if (sv.status === "ok")
                st.wasOk = true;
            if (!st.wasOk)
                continue;
            evaluateRule(
                key,
                sv.status === "down",
                sv.status === "ok",
                4000,
                180000,
                "Servicio crítico caído: " + String(sv.label || sv.id),
                "El servicio dejó de responder durante los últimos segundos.",
                now
            );
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: engine.enabled && Boolean(engine.sysState && engine.sysState.telemetryReady)
        onTriggered: engine.evaluateAll()
    }
}
