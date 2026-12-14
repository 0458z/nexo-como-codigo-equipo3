#!/usr/bin/env python3
"""Resume las muestras de k6 (CSV) en una serie de 10 s y una tabla por escalón (Integrante C).

Uso: resumir.py muestras.csv.gz carpeta_salida "5,10,25,..." duracion_s
"""
import csv
import gzip
import sys
from collections import defaultdict

SLO_P95_MS, SLO_ERRORES = 800, 1.0


def pct(valores, p):
    if not valores:
        return None
    v = sorted(valores)
    k = (len(v) - 1) * p / 100
    f = int(k)
    c = min(f + 1, len(v) - 1)
    return v[f] + (v[c] - v[f]) * (k - f)


def fmt(x, d=1):
    return '' if x is None else f'{x:.{d}f}'


archivo, salida = sys.argv[1], sys.argv[2]
escalones = [int(x) for x in sys.argv[3].split(',')]
dur = int(sys.argv[4])

peticiones = []          # (t, ms, error)
vus = defaultdict(float)  # t -> vus
descartadas = defaultdict(float)
with gzip.open(archivo, 'rt', newline='') as f:
    for fila in csv.DictReader(f):
        m = fila['metric_name']
        t = float(fila['timestamp'])
        if m == 'http_req_duration':
            peticiones.append((t, float(fila['metric_value']), fila.get('status') != '200'))
        elif m == 'vus':
            vus[int(t)] = max(vus[int(t)], float(fila['metric_value']))
        elif m == 'dropped_iterations':
            descartadas[int(t)] += float(fila['metric_value'])

if not peticiones:
    sys.exit('[ERROR] k6 no registró peticiones')
t0 = min(p[0] for p in peticiones)

# Serie cada 10 s
cubetas = defaultdict(list)
for t, ms, err in peticiones:
    cubetas[int((t - t0) // 10)].append((ms, err))
with open(f'{salida}/serie.csv', 'w', newline='') as f:
    w = csv.writer(f)
    w.writerow(['segundo', 'peticiones_s', 'p50_ms', 'p95_ms', 'p99_ms', 'errores_pct', 'vus', 'descartadas'])
    for c in sorted(cubetas):
        ms = [x[0] for x in cubetas[c]]
        errs = sum(1 for x in cubetas[c] if x[1])
        seg = [int(t0) + c * 10 + i for i in range(10)]
        w.writerow([c * 10, fmt(len(ms) / 10), fmt(pct(ms, 50)), fmt(pct(ms, 95)), fmt(pct(ms, 99)),
                    fmt(100 * errs / len(ms), 2), int(max(vus.get(s, 0) for s in seg)),
                    int(sum(descartadas.get(s, 0) for s in seg))])

# Tabla por escalón (solo la parte estable de cada escalón)
filas, capacidad = [], 0
for i, objetivo in enumerate(escalones):
    a = t0 + i * (5 + dur) + 5
    b = t0 + (i + 1) * (5 + dur)
    sel = [(ms, err) for t, ms, err in peticiones if a <= t < b]
    ms = [x[0] for x in sel]
    real = len(ms) / dur if dur else 0
    errores = 100 * sum(1 for x in sel if x[1]) / len(sel) if sel else 100.0
    p95 = pct(ms, 95)
    drop = int(sum(v for s, v in descartadas.items() if a <= s < b))
    cumple = bool(sel) and p95 is not None and p95 < SLO_P95_MS and errores < SLO_ERRORES and real >= 0.95 * objetivo
    if cumple:
        capacidad = objetivo
    filas.append([objetivo, fmt(real), fmt(pct(ms, 50)), fmt(p95), fmt(pct(ms, 99)), fmt(errores, 2), drop,
                  'sí' if cumple else 'no'])
with open(f'{salida}/escalones.csv', 'w', newline='') as f:
    w = csv.writer(f)
    w.writerow(['objetivo_ps', 'real_ps', 'p50_ms', 'p95_ms', 'p99_ms', 'errores_pct', 'descartadas', 'cumple_slo'])
    w.writerows(filas)

print(f'   Resultados por escalón (SLO: p95 < {SLO_P95_MS} ms y errores < {SLO_ERRORES:g} %)')
print('   objetivo/s  real/s   p50 ms   p95 ms   p99 ms  errores %  descartadas  cumple')
for fl in filas:
    print(f'   {fl[0]:>10}  {fl[1]:>6}  {fl[2]:>7}  {fl[3]:>7}  {fl[4]:>7}  {fl[5]:>9}  {fl[6]:>11}  {fl[7]:>6}')
print(f'   CAPACIDAD SOSTENIDA (cumple el SLO): {capacidad} peticiones/s  ·  {len(peticiones)} peticiones en total')
with open(f'{salida}/capacidad.txt', 'w') as f:
    f.write(f'{capacidad}\n')
