# Informe de rendimiento — Portal de trazabilidad en la nube (U2)

**Responsable:** Cristóbal Pérez Sánchez (Integrante C) · **Fecha de la prueba:** 2026-12-12, 22:08–22:14 (hora de México)
**Evidencia:** [`evidencias/carga/20261212-2208-nube/`](../evidencias/carga/20261212-2208-nube/) · **Script:** [`tests/carga/`](../tests/carga/)

## 1. Resultado en una línea
El portal en Azure atiende **50 peticiones por segundo dentro del objetivo de servicio** (95 % de las
respuestas en 177 ms, 0 errores). Su **techo es ≈ 88 peticiones/s**, cuando el CPU de la VM llega al
100 %, y **Zabbix registró esa saturación** (`system.cpu.util` de 2 % a 99.8 %).

## 2. Qué se probó y cómo
| Elemento | Detalle |
|---|---|
| Sistema bajo prueba | `nube-portal01` (Azure, Chile Central, `Standard_B2als_v2`: 2 vCPU, 4 GiB). Caddy (HTTPS) → portal Flask con gunicorn (3 procesos) → PostgreSQL 17, todo en contenedores |
| URL | `https://sierraverde-portal-eq3.chilecentral.cloudapp.azure.com` |
| Generador de carga | k6 (contenedor `grafana/k6`) dentro de `hua-mon01`, en la laptop del laboratorio (Veracruz). Cada petición cruza internet hasta Chile: la latencia de red (~170 ms) es parte del resultado |
| Automatización | `6-carga.bat` → `nexo.ps1 carga` → `tests/carga/ejecutar-carga.sh` (k6 + resumen + métricas de Zabbix) → `tests/carga/graficas.py` |
| Patrón de uso | Un consumidor que consulta un lote: 60 % `/api/consulta/<lote>` (JSON), 30 % `/consulta/<lote>` (página), 10 % `/salud` |
| Carga | Tasa de llegada por escalones: 5, 10, 25, 50, 100, 150, 200 y 300 peticiones/s; 5 s de subida + 40 s estables cada uno (≈ 6 min) |
| Objetivo de servicio (SLO) | p95 < 800 ms y errores < 1 % |

## 3. Resultados por escalón (parte estable de cada escalón)
| Solicitadas/s | Atendidas/s | p50 (ms) | p95 (ms) | p99 (ms) | Errores | No enviadas* | ¿Cumple el SLO? |
|---:|---:|---:|---:|---:|---:|---:|:---:|
| 5 | 5.0 | 172 | 176 | 178 | 0 % | 0 | sí |
| 10 | 10.0 | 172 | 176 | 181 | 0 % | 0 | sí |
| 25 | 25.0 | 171 | 175 | 179 | 0 % | 0 | sí |
| **50** | **50.0** | **171** | **177** | **192** | **0 %** | **0** | **sí** |
| 100 | 86.1 | 1 847 | 3 067 | 3 189 | 0 % | 278 | no |
| 150 | 88.1 | 4 509 | 4 739 | 4 758 | 0 % | 2 478 | no |
| 200 | 87.5 | 4 554 | 4 765 | 4 788 | 0 % | 4 503 | no |
| 300 | 87.3 | 4 559 | 4 751 | 4 783 | 0 % | 8 363 | no |

\* *No enviadas*: peticiones que k6 ya no pudo lanzar porque sus 400 usuarios virtuales estaban esperando
respuesta (señal de saturación del servidor, no de errores). Total de la prueba: 19 924 peticiones, todas
con respuesta 200.

![Capacidad por escalón](documentacion/img/nube-carga-escalones.png)

*Figura 1 — Arriba: peticiones atendidas frente a las solicitadas. Abajo: tiempo de respuesta (escala
logarítmica) y la línea del SLO.*

## 4. Relación con lo observado en el monitoreo
![Carga, respuesta y CPU en el tiempo](documentacion/img/nube-carga-tiempo.png)

*Figura 2 — Misma ventana de tiempo: peticiones/s, tiempo de respuesta y CPU de la VM (vmstat cada 5 s
y el valor que guardó Zabbix cada minuto).*

| Momento de la prueba | Peticiones/s | CPU (Zabbix `system.cpu.util`) | Lo que se ve |
|---|---:|---:|---|
| Antes de empezar | 0 | 1–3 % | VM en reposo |
| Escalones 5–25 | ≤ 25 | 3–8 % | Respuesta constante (~175 ms, casi todo es red) |
| Escalón 50 | 50 | 22 % (pico de 49 % en vmstat) | Sigue dentro del SLO |
| Escalón 100 en adelante | ≈ 88 (techo) | **64 % → 99.8 %** | CPU sin tiempo libre (51 % usuario + 49 % sistema); las peticiones hacen fila y la respuesta sube a 4.7 s |
| Al terminar | 0 | baja a reposo | Recuperación inmediata, sin reinicios |

- **El cuello de botella es el CPU de la VM:** TLS en Caddy + 3 procesos de gunicorn sobre 2 vCPU. La
  memoria y el disco no fueron problema (más de 1.2 GB libres; E/S casi nula).
- **Regla práctica derivada:** ≈ 1 % de CPU por cada petición/s. Con el disparador de la plantilla
  *Linux by Zabbix agent active* ("CPU alta, más de 90 % durante 5 min"), Zabbix avisaría por correo si
  la carga se acercara al techo de forma sostenida. En la prueba la saturación duró ≈ 3 min, por eso no
  llegó a abrirse el problema.
- **Sin errores bajo saturación:** el portal no se cae; responde más lento. Al quitar la carga vuelve solo.

## 5. Línea base y umbral de capacidad declarados
| Indicador | Valor |
|---|---|
| Latencia base (sin carga, desde Veracruz) | p50 ≈ 172 ms, p95 ≈ 176 ms |
| **Capacidad sostenida dentro del SLO** | **50 peticiones/s** (≈ 180 000 consultas por hora) |
| Techo absoluto | ≈ 88 peticiones/s (CPU al 100 %) |
| Umbral de alerta recomendado | CPU > 70 % sostenido en `nube-portal01` (≈ 70 peticiones/s): momento de crecer |

**Lectura para el negocio:** las consultas de trazabilidad de Sierra Verde (consumidores que escanean el
código de un lote) son del orden de miles por día; la capacidad medida las supera por más de dos órdenes de
magnitud con la VM más pequeña que permite la suscripción.

**Riesgo aceptado:** las VM de la serie B son de "ráfaga": su rendimiento base es una fracción del CPU y
la acumulan como créditos. Una carga alta **sostenida por horas** agotaría los créditos y bajaría la
capacidad; la prueba (6 min) no lo muestra. Si eso pasara: subir a un tamaño D o agregar procesos/hilos a
gunicorn y caché de las consultas públicas en Caddy (todo por código en `sedes/nube/`).

## 6. Cómo repetirla
```bat
6-carga.bat                                                                            & rem contra la nube
powershell -NoProfile -ExecutionPolicy Bypass -File nexo.ps1 carga -Sede huatusco      & rem contra el portal local
```
Las gráficas se regeneran con `python tests/carga/graficas.py evidencias/carga/<carpeta> docs/documentacion/img nube-carga`
(requiere matplotlib). Los escalones se cambian con las variables `ESCALONES` y `DURACION` de `ejecutar-carga.sh`.

## 7. Archivos de evidencia
| Archivo | Contenido |
|---|---|
| `k6.txt` | Resumen de k6 tal como salió (umbrales, percentiles, total de peticiones) |
| `resumen.json` | Mismo resumen en JSON |
| `escalones.csv` | Tabla de la sección 3 |
| `serie.csv` | Serie cada 10 s (Figura 2) |
| `vmstat.txt` | CPU y memoria de la VM cada 5 s, tomados por SSH dentro del túnel |
| `zabbix.csv` | Valores de Zabbix de `nube-portal01` en la ventana de la prueba ±5 min (CPU, carga, red) |
| `ventana.txt`, `capacidad.txt` | Inicio/fin (Unix) y capacidad calculada |
