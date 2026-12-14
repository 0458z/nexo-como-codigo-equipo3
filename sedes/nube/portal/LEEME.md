# Portal de trazabilidad de lotes (Parte C)

Aplicación web sencilla con base de datos, como pide el requisito U7. La misma aplicación corre en dos lugares:

| Dónde | Para qué |
|---|---|
| VM `hua-mon01` (Huatusco, laboratorio) | Copia local para probar y para la prueba de carga |
| VM de Azure (nube) | Copia pública con HTTPS, la que se muestra en la defensa |

## Qué hace

| Dirección | Quién entra | Qué muestra |
|---|---|---|
| `/` | Cualquiera | Portada con el botón "Iniciar sesión" y la consulta pública |
| `/lotes` | Miembros de `grp-trazabilidad` | Lista y búsqueda de lotes |
| `/lotes/nuevo` | Miembros de `grp-trazabilidad` | Registrar un lote |
| `/lotes/<código>` | Miembros de `grp-trazabilidad` | Recorrido del lote; agregar etapas |
| `/consulta/<código>` y `/api/consulta/<código>` | Cualquiera | Origen y etapas del lote, sin nombres de usuarios (como un QR en el empaque) |
| `/salud` | Cualquiera | `{"estado": "ok"}` si la base responde. Lo usan Docker, Zabbix y la prueba de carga |

## Cómo inicia sesión (en palabras simples)

1. Pulsas "Iniciar sesión" y el portal te manda a la página de **Keycloak** (Xalapa, Parte A).
2. Escribes usuario y contraseña **en Keycloak**. El portal nunca ve tu contraseña.
3. Keycloak te regresa al portal con un código de un solo uso.
4. El portal cambia el código por un **token**: un documento firmado que dice quién eres y a qué grupos perteneces.
5. El portal comprueba la firma con la llave pública de Keycloak. Si estás en `grp-trazabilidad`, entras; si no, ves el error 403.

Usa el flujo *authorization code* con **PKCE S256**, como está configurado el cliente `portal-trazabilidad` en Keycloak.

## Archivos

| Archivo | Qué es |
|---|---|
| `app/rutas.py` | Las páginas del portal |
| `app/oidc.py` | El inicio de sesión con Keycloak |
| `app/db.py` | Todo el acceso a la base de datos |
| `app/esquema.sql` | Tablas y datos de ejemplo. Es idempotente: se ejecuta en cada arranque sin duplicar nada |
| `app/templates/`, `app/static/` | Diseño de las páginas |
| `Dockerfile` | Receta de la imagen del portal |
| `docker-compose.yml` | Levanta el portal y su base PostgreSQL 17 juntos |
| `db-init/01-respaldo.sh` | Crea el usuario de solo lectura `respaldo_ro` para los respaldos de la Parte B |
| `.env.example` | Plantilla de configuración. La copia real (`.env`) **nunca** se sube a Git |
| `tests/test_portal.py` | 14 pruebas automáticas |

## Configuración (variables del archivo `.env`)

| Variable | Qué es |
|---|---|
| `PORTAL_DB_PASSWORD` | Contraseña de la base del portal |
| `RESPALDO_RO_PASSWORD` | Contraseña del usuario de respaldos de la Parte B |
| `PORTAL_SECRET_KEY` | Llave para firmar la sesión del navegador |
| `OIDC_ISSUER` | Dirección de Keycloak: `http://10.10.10.10:8080/realms/sierraverde` |
| `OIDC_CLIENT_SECRET` | El mismo valor que `cliente_portal_secret` en `secrets/secretos.yml` |
| `OIDC_REDIRECT_URI` | Dirección de regreso. Tiene que estar permitida en Keycloak |
| `OIDC_URL_NAVEGADOR` | Solo si el navegador llega a Keycloak por otra dirección que el portal. Ejemplo: el portal usa `10.10.10.10:8080` y tu navegador `localhost:8080` |
| `PORTAL_SEDE` | Texto del pie de página ("Atendido por: …"). Sirve para saber qué copia contestó |
| `PORTAL_DB_IP` | En qué IP escucha la base. `127.0.0.1` = solo dentro de la VM. En la nube, `10.10.100.10` para que la Parte B respalde por el túnel |
| `PORTAL_COOKIE_SEGURA` | `1` cuando el portal está detrás de HTTPS (nube) |

## Cómo se prueba

```bash
python -m pytest -q          # pruebas automáticas (no necesitan Keycloak ni la base)
docker compose up -d --build # dentro de la VM: levanta portal + base
curl http://localhost:8090/salud
```

## Uso de IA

Código generado con asistencia de Claude (Anthropic) el 12/12/2026. Se verificó con:
- Las 14 pruebas automáticas.
- El esquema ejecutado dos veces contra un PostgreSQL real (sin duplicados).
- Un `pg_dump` hecho con el usuario `respaldo_ro`, al que se le negó la escritura.
