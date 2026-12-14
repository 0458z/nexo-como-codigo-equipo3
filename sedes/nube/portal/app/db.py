"""Acceso a la base de datos PostgreSQL del portal.

Todo el SQL del portal vive aquí. El resto del código no habla con la base
directamente: le pide cosas a un "repositorio" (este archivo). Así, en las
pruebas automáticas se puede cambiar la base real por una de mentira.
"""
import time
from pathlib import Path

ESQUEMA = (Path(__file__).parent / "esquema.sql").read_text(encoding="utf-8")


class LoteDuplicado(Exception):
    """Se intentó registrar un código de lote que ya existe."""


def _sentencias(sql):
    """Divide el archivo de esquema en sentencias sueltas (separadas por ';')."""
    sin_comentarios = "\n".join(
        linea for linea in sql.splitlines() if not linea.strip().startswith("--")
    )
    return [s.strip() for s in sin_comentarios.split(";") if s.strip()]


class RepositorioPostgres:
    def __init__(self, url):
        self.url = url

    def _conectar(self):
        # Se importa aquí para que las pruebas no necesiten la librería instalada.
        import psycopg
        from psycopg.rows import dict_row

        return psycopg.connect(self.url, row_factory=dict_row, connect_timeout=5)

    def inicializar(self, intentos=30, espera=2):
        """Crea las tablas y los datos de ejemplo. Reintenta mientras la BD arranca."""
        ultimo_error = None
        for _ in range(intentos):
            try:
                with self._conectar() as conn:
                    # Candado para que dos procesos no creen las tablas a la vez.
                    conn.execute("SELECT pg_advisory_xact_lock(424242)")
                    for sentencia in _sentencias(ESQUEMA):
                        conn.execute(sentencia)
                return
            except Exception as error:  # la BD todavía no acepta conexiones
                ultimo_error = error
                time.sleep(espera)
        raise RuntimeError(f"No se pudo inicializar la base de datos: {ultimo_error}")

    def salud(self):
        with self._conectar() as conn:
            conn.execute("SELECT 1")
        return True

    def listar_lotes(self, texto=None, limite=100):
        sql = """
            SELECT l.codigo, l.producto, l.sede_origen, l.fecha_cosecha, l.cantidad_kg,
                   (SELECT e.etapa FROM eventos e WHERE e.lote_id = l.id
                    ORDER BY e.registrado_en DESC, e.id DESC LIMIT 1) AS ultima_etapa
            FROM lotes l
        """
        parametros = []
        if texto:
            sql += " WHERE l.codigo ILIKE %s OR l.producto ILIKE %s"
            patron = f"%{texto}%"
            parametros += [patron, patron]
        sql += " ORDER BY l.creado_en DESC, l.id DESC LIMIT %s"
        parametros.append(limite)
        with self._conectar() as conn:
            return conn.execute(sql, parametros).fetchall()

    def obtener_lote(self, codigo):
        with self._conectar() as conn:
            lote = conn.execute(
                "SELECT id, codigo, producto, sede_origen, fecha_cosecha, cantidad_kg,"
                " creado_por, creado_en FROM lotes WHERE codigo = %s",
                [codigo],
            ).fetchone()
            if lote is None:
                return None
            lote["eventos"] = conn.execute(
                "SELECT etapa, sede, descripcion, usuario, registrado_en FROM eventos"
                " WHERE lote_id = %s ORDER BY registrado_en, id",
                [lote["id"]],
            ).fetchall()
            return lote

    def crear_lote(self, datos, usuario):
        import psycopg

        try:
            with self._conectar() as conn:  # una sola transacción
                fila = conn.execute(
                    "INSERT INTO lotes (codigo, producto, sede_origen, fecha_cosecha,"
                    " cantidad_kg, creado_por) VALUES (%s, %s, %s, %s, %s, %s) RETURNING id",
                    [datos["codigo"], datos["producto"], datos["sede_origen"],
                     datos["fecha_cosecha"], datos["cantidad_kg"], usuario],
                ).fetchone()
                conn.execute(
                    "INSERT INTO eventos (lote_id, etapa, sede, descripcion, usuario)"
                    " VALUES (%s, 'Registro', %s, 'Alta del lote en el portal', %s)",
                    [fila["id"], datos["sede_origen"], usuario],
                )
        except psycopg.errors.UniqueViolation as error:
            raise LoteDuplicado(datos["codigo"]) from error

    def agregar_evento(self, codigo, etapa, sede, descripcion, usuario):
        with self._conectar() as conn:
            fila = conn.execute(
                "INSERT INTO eventos (lote_id, etapa, sede, descripcion, usuario)"
                " SELECT id, %s, %s, %s, %s FROM lotes WHERE codigo = %s RETURNING id",
                [etapa, sede, descripcion, usuario, codigo],
            ).fetchone()
            return fila is not None

    def consulta_publica(self, codigo):
        """Lo que cualquier persona puede ver de un lote (sin nombres de usuarios)."""
        lote = self.obtener_lote(codigo)
        if lote is None:
            return None
        return {
            "codigo": lote["codigo"],
            "producto": lote["producto"],
            "sede_origen": lote["sede_origen"],
            "fecha_cosecha": lote["fecha_cosecha"],
            "etapas": [
                {"etapa": e["etapa"], "sede": e["sede"], "registrado_en": e["registrado_en"]}
                for e in lote["eventos"]
            ],
        }
