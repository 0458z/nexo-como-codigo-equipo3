"""Configuración de gunicorn, el servidor web que atiende al portal."""
import os

bind = "0.0.0.0:8000"
workers = int(os.environ.get("PORTAL_WORKERS", "3"))  # procesos que atienden en paralelo
timeout = 30
accesslog = "-"  # cada visita se escribe en el log del contenedor
preload_app = True  # crea las tablas una sola vez antes de repartir el trabajo
