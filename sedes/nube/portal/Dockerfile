# Imagen del portal de trazabilidad.
# Una "imagen" es la receta; un "contenedor" es esa receta funcionando.
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /srv/portal

# 1) Librerías de Python (se instalan al construir la imagen, con internet de la VM)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 2) Código del portal
COPY app ./app
COPY wsgi.py gunicorn.conf.py ./

# 3) No se ejecuta como administrador (root) por seguridad
RUN useradd --system --uid 10001 portal
USER portal

EXPOSE 8000

# Docker revisa cada 30 s que el portal responda en /salud
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD python -c "import sys,urllib.request; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/salud', timeout=4).status == 200 else 1)"

CMD ["gunicorn", "--config", "gunicorn.conf.py", "wsgi:app"]
