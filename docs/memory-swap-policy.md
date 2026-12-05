# Política de memoria y swap (workstation ext4)

> Estado: implementado en `host/memory.sh` + `host/power.sh` + `preseed.cfg`.

## Decisión

La estación **no usa btrfs + snapper**. Se adoptó **ext4 + Timeshift (rsync)**
porque el particionado btrfs en Debian resultó más costoso que el beneficio
para este perfil. Lo que sí se replica de Fedora Workstation es el
**comportamiento** de memoria:

- `zram0` como swap principal, comprimido con `zstd`.
- `/swapfile` pequeño como colchón en disco, con prioridad menor.
- Hibernación desactivada (solo suspensión a RAM).
- Snapshots del sistema con Timeshift en modo rsync (no btrfs).

## zRAM

`/etc/systemd/zram-generator.conf`:

```ini
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
```

- **`min(ram / 2, 4096)`**: mismo tope que el default de upstream/Fedora y que
  el perfil de servidor del repo. En 16 GiB de RAM produce **4 GiB virtuales**
  (el tope); con `zstd` suelen rendir 8–12 GiB efectivos según compresibilidad,
  sin exponer más de 4 GiB de RAM real.
- **`zstd`**: mejor relación de compresión que `lz4` sin penalización relevante
  en escritorio.
- **`pri=100`**: zRAM se usa antes que el swapfile.
- Si se necesita más capacidad virtual sin exponer más RAM real, la alternativa
  es `zram-size = min(ram / 2, 8192)` + `zram-resident-limit = min(ram / 4, 4096)`
  (soportado por `systemd-zram-generator` 1.2.1 en Testing).

## Sysctls

`/etc/sysctl.d/99-zram.conf`:

```ini
vm.swappiness = 100
vm.page-cluster = 0
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
```

- `swappiness=100` favorece zRAM, pero no es el `180` agresivo que empujaría
  páginas al swapfile de disco.
- `page-cluster=0` evita readahead innecesario sobre zRAM.
- Los watermarks reducen reclaim excesivo bajo presión.

## Swapfile colchón

`host/power.sh` (solo raíz **ext4**):

- Tamaño `clamp(RAM / 4, 2..4) GiB`.
- `chmod 600`, `mkswap`, `swapon --priority 10`.
- Entrada en `/etc/fstab`: `/swapfile none swap defaults,pri=10 0 0`.
- Hibernación deshabilitada: no se necesita swap ≥ RAM ni `resume=`.

Timeshift en modo rsync excluye `/swapfile` de los snapshots.

## Aprovisionamiento idempotente

| Acción | Comando |
| :--- | :--- |
| Aplicar zRAM + sysctls | `sudo bash host/memory.sh` / `make memory` |
| Ver estado (sin root) | `bash host/memory.sh --status` / `devctl memory` |
| Swapfile + hibernación | `sudo bash host/power.sh` / `make power` |
| Instalación desde cero | `preseed.cfg` (mismos valores) |

`make host` ejecuta `host/setup.sh` y luego `host/memory.sh`.

## Monitoreo

Bajo carga (VMs, contenedores, compilaciones):

```bash
devctl memory
zramctl
awk '{print "residente:", $3, "B"}' /sys/block/zram0/mm_stat
```

- `mm_stat` campo 3 = `mem_used_total` (RAM real usada por zRAM).
- Si el uso residente se acerca al 80 % del tamaño de zRAM:
  1. bajar `vm.swappiness` (p. ej. a 80),
  2. revisar qué está consumiendo RAM,
  3. sumar RAM antes de depender del swapfile.
- `devctl doctor` avisa si zRAM supera el 80 % o si la configuración/sysctls
  están desalineados.

## Btrfs (no adoptado)

Si en el futuro se migra a btrfs:

- El swapfile debe ser **NOCOW**, sin compresión y excluido de snapshots
  (`chattr +C`, `btrfs filesystem mkswapfile`).
- `host/power.sh` hoy solo gestiona swapfile sobre ext4; habría que extenderlo.
- Timeshift cambiaría a modo btrfs; snapper requeriría su propio esquema.
- GRUB + `grub-btrfs` sigue siendo el camino maduro para arrancar snapshots en
  Debian; systemd-boot no tiene integración equivalente.
