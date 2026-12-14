# Evidencias — Prueba de carga del portal (U2, Integrante C)

| Carpeta | Qué es |
| --- | --- |
| [`20261212-2208-nube/`](20261212-2208-nube/) | **Prueba válida** contra el portal en Azure (`6-carga.bat`, 2026-12-12 22:08). Informe: [`docs/informe-carga-portal.md`](../../docs/informe-carga-portal.md) |
| `20261212-2143-nube/` | Primer intento, **interrumpido a mano** (Ctrl+C) antes de terminar; se conserva por transparencia y no se usa en el informe |

Cada carpeta la genera `tests/carga/ejecutar-carga.sh` sola: `k6.txt` (resumen de k6), `resumen.json`,
`escalones.csv`, `serie.csv`, `vmstat.txt` (CPU de la VM cada 5 s), `zabbix.csv` (métricas de Zabbix de la
misma ventana), `ventana.txt` y `capacidad.txt`.
