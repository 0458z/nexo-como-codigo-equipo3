-- Esquema de la base de datos del portal de trazabilidad.
-- Es IDEMPOTENTE: se puede ejecutar muchas veces y el resultado es el mismo
-- (CREATE ... IF NOT EXISTS, INSERT ... ON CONFLICT DO NOTHING).
-- El portal lo ejecuta solo cada vez que arranca.

CREATE TABLE IF NOT EXISTS lotes (
    id             SERIAL PRIMARY KEY,
    codigo         VARCHAR(40)   NOT NULL UNIQUE,
    producto       VARCHAR(80)   NOT NULL,
    sede_origen    VARCHAR(40)   NOT NULL,
    fecha_cosecha  DATE          NOT NULL,
    cantidad_kg    NUMERIC(10,2) NOT NULL CHECK (cantidad_kg > 0),
    creado_por     VARCHAR(80)   NOT NULL,
    creado_en      TIMESTAMPTZ   NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS eventos (
    id             SERIAL PRIMARY KEY,
    lote_id        INTEGER       NOT NULL REFERENCES lotes(id) ON DELETE CASCADE,
    etapa          VARCHAR(40)   NOT NULL,
    sede           VARCHAR(40)   NOT NULL,
    descripcion    TEXT          NOT NULL DEFAULT '',
    usuario        VARCHAR(80)   NOT NULL,
    registrado_en  TIMESTAMPTZ   NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_eventos_lote ON eventos (lote_id);

-- Datos de ejemplo para la demostración (solo se insertan si no existen).
INSERT INTO lotes (codigo, producto, sede_origen, fecha_cosecha, cantidad_kg, creado_por) VALUES
    ('CAF-2026-001', 'Café pergamino lavado', 'Coatepec', '2026-11-18', 1250.00, 'sistema'),
    ('CAF-2026-002', 'Café cereza de altura', 'Huatusco', '2026-11-25',  980.50, 'sistema'),
    ('CAN-2026-014', 'Caña de azúcar',        'Córdoba',  '2026-12-02', 8400.00, 'sistema')
ON CONFLICT (codigo) DO NOTHING;

-- Historial de los lotes de ejemplo. El "NOT EXISTS" evita duplicarlos
-- si el esquema se vuelve a ejecutar.
INSERT INTO eventos (lote_id, etapa, sede, descripcion, usuario, registrado_en)
SELECT l.id, v.etapa, v.sede, v.descripcion, 'sistema', v.cuando::timestamptz
FROM lotes l
JOIN (VALUES
    ('CAF-2026-001', 'Cosecha',             'Coatepec', 'Cosecha manual, finca El Mirador', '2026-11-18 08:00-06'),
    ('CAF-2026-001', 'Recepción en planta', 'Coatepec', 'Beneficio húmedo',                 '2026-11-19 10:30-06'),
    ('CAF-2026-001', 'Control de calidad',  'Xalapa',   'Humedad 11.5 %, aprobado',         '2026-11-22 12:00-06'),
    ('CAF-2026-002', 'Cosecha',             'Huatusco', 'Cosecha selectiva',                '2026-11-25 07:45-06'),
    ('CAN-2026-014', 'Cosecha',             'Córdoba',  'Corte mecanizado',                 '2026-12-02 06:15-06'),
    ('CAN-2026-014', 'Envío',               'Córdoba',  'Enviado a ingenio',                '2026-12-03 09:00-06')
) AS v(codigo, etapa, sede, descripcion, cuando) ON v.codigo = l.codigo
WHERE l.creado_por = 'sistema'
  AND NOT EXISTS (SELECT 1 FROM eventos e WHERE e.lote_id = l.id);
