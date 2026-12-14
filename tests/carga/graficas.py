#!/usr/bin/env python3
"""Gráficas del informe de carga (Integrante C). Requiere matplotlib.

Uso: python graficas.py evidencias/carga/<carpeta> <carpeta_de_imagenes> <prefijo>
Lee serie.csv, escalones.csv, vmstat.txt, zabbix.csv y ventana.txt (los genera ejecutar-carga.sh).
"""
import csv
import sys
from datetime import datetime, timezone
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

AZUL, NARANJA, GRIS, TEXTO, REJILLA = "#257de0", "#f47230", "#666666", "#191919", "#e5e5e5"
SLO_P95 = 800
plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 10, "axes.edgecolor": "#bdbdbd",
                     "axes.labelcolor": TEXTO, "xtick.color": GRIS, "ytick.color": GRIS,
                     "axes.spines.top": False, "axes.spines.right": False})


def leer(ruta):
    with open(ruta, newline="") as f:
        return list(csv.DictReader(f))


def num(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def rejilla(ax):
    ax.grid(axis="y", color=REJILLA, linewidth=0.8)
    ax.set_axisbelow(True)


carpeta, salida, prefijo = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
salida.mkdir(parents=True, exist_ok=True)
inicio, fin = (int(x) for x in (carpeta / "ventana.txt").read_text().split()[:2])
escalones = leer(carpeta / "escalones.csv")
serie = leer(carpeta / "serie.csv")

# --- Figura 1: por escalón (dos paneles, un eje cada uno) ---
x = list(range(len(escalones)))
etiquetas = [e["objetivo_ps"] for e in escalones]
fig, (a1, a2) = plt.subplots(2, 1, figsize=(8.5, 6.4), sharex=True, constrained_layout=True)
a1.bar(x, [num(e["real_ps"]) or 0 for e in escalones], width=0.55, color=AZUL, label="Atendidas (peticiones/s)")
a1.plot(x, [num(e["objetivo_ps"]) for e in escalones], color=GRIS, linestyle="--", marker="o", markersize=4,
        linewidth=1.2, label="Objetivo de k6")
a1.set_ylabel("Peticiones por segundo")
a1.set_title("Capacidad del portal por escalón de carga", loc="left", color=TEXTO, fontsize=12)
a1.legend(frameon=False, loc="upper left")
rejilla(a1)
p95 = [num(e["p95_ms"]) for e in escalones]
p50 = [num(e["p50_ms"]) for e in escalones]
a2.plot(x, p95, color=AZUL, marker="o", markersize=5, linewidth=2, label="p95")
a2.plot(x, p50, color=NARANJA, marker="o", markersize=5, linewidth=2, label="p50 (mediana)")
a2.axhline(SLO_P95, color=GRIS, linestyle="--", linewidth=1)
a2.text(len(x) - 0.6, SLO_P95, f"  SLO p95 < {SLO_P95} ms", va="bottom", ha="right", color=GRIS, fontsize=9)
for i, e in enumerate(escalones):
    if e["cumple_slo"] != "sí":
        a2.annotate("no cumple", (i, p95[i] or 0), textcoords="offset points", xytext=(0, 8), ha="center",
                    fontsize=8, color=TEXTO)
a2.set_ylabel("Tiempo de respuesta (ms)")
a2.set_xlabel("Escalón: peticiones por segundo solicitadas")
a2.set_xticks(x, etiquetas)
a2.set_yscale("log")
a2.legend(frameon=False, loc="upper left")
rejilla(a2)
fig.savefig(salida / f"{prefijo}-escalones.png", dpi=150)
plt.close(fig)

# --- Figura 2: en el tiempo (tres paneles alineados) ---
t = [num(s["segundo"]) for s in serie]
fig, (b1, b2, b3) = plt.subplots(3, 1, figsize=(8.5, 8), sharex=True, constrained_layout=True)
b1.plot(t, [num(s["peticiones_s"]) for s in serie], color=AZUL, linewidth=2)
b1.set_ylabel("Peticiones/s")
b1.set_title("Prueba de carga en el tiempo (ventanas de 10 s)", loc="left", color=TEXTO, fontsize=12)
rejilla(b1)
b2.plot(t, [num(s["p95_ms"]) for s in serie], color=AZUL, linewidth=2, label="p95")
b2.plot(t, [num(s["p50_ms"]) for s in serie], color=NARANJA, linewidth=2, label="p50")
b2.axhline(SLO_P95, color=GRIS, linestyle="--", linewidth=1)
b2.set_yscale("log")
b2.set_ylabel("Respuesta (ms)")
b2.legend(frameon=False, loc="upper left")
rejilla(b2)

# CPU del servidor: vmstat cada 5 s (100 - id) y system.cpu.util de Zabbix
cpu_t, cpu_v = [], []
vm = (carpeta / "vmstat.txt")
if vm.exists():
    cab, zona = None, "UTC"
    for linea in vm.read_text(errors="ignore").splitlines():
        partes = linea.split()
        if "id" in partes and "us" in partes:
            cab, zona = partes, partes[-1]   # la última columna del encabezado dice la zona (UTC)
            continue
        if cab and len(partes) >= len(cab) + 1 and partes[0].isdigit():
            try:
                marca = datetime.strptime(" ".join(partes[-2:]), "%Y-%m-%d %H:%M:%S")
            except ValueError:
                continue
            if zona == "UTC":
                marca = marca.replace(tzinfo=timezone.utc)
            seg = marca.timestamp() - inicio
            if -30 <= seg <= fin - inicio + 30:
                cpu_t.append(seg)
                cpu_v.append(100 - float(partes[cab.index("id")]))
if cpu_t:
    b3.plot(cpu_t, cpu_v, color=AZUL, linewidth=2, label="CPU usada (vmstat, cada 5 s)")
zab = carpeta / "zabbix.csv"
if zab.exists():
    pts = [(int(r["clock"]) - inicio, num(r["valor"])) for r in leer(zab) if r["clave"] == "system.cpu.util"]
    pts = [p for p in pts if -60 <= p[0] <= fin - inicio + 60]
    if pts:
        b3.plot([p[0] for p in pts], [p[1] for p in pts], color=NARANJA, linestyle="none", marker="o", markersize=7,
                markeredgecolor="#ffffff", markeredgewidth=1.5, label="Zabbix system.cpu.util (cada 1 min)")
b3.set_ylim(0, 100)
b3.set_ylabel("CPU del servidor (%)")
b3.set_xlabel("Segundos desde el inicio de la prueba")
if b3.get_legend_handles_labels()[0]:
    b3.legend(frameon=False, loc="upper left")
rejilla(b3)
fig.savefig(salida / f"{prefijo}-tiempo.png", dpi=150)
plt.close(fig)
print("Gráficas:", salida / f"{prefijo}-escalones.png", salida / f"{prefijo}-tiempo.png")
