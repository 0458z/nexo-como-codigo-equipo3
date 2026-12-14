"""Punto de arranque que usa gunicorn (el servidor web dentro del contenedor)."""
from app import create_app

app = create_app()
