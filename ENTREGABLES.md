# Índice de entregables y evidencias — Equipo 3

Mapa de lo que pide el documento «Proyecto Integrador Final — NEXO como Código» hacia el lugar del repositorio donde está la evidencia.

| Integrante | Rol | Sede |
| --- | --- | --- |
| Mario Gabriel Ocaña | A | Xalapa (corporativo) |
| Roberto Pérez de la Garza | B | Coatepec |
| Cristóbal Pérez Sánchez | C | Córdoba / Huatusco y nube |

Estados: ✅ terminado y verificado · 🟡 parcial · ⬜ pendiente.

## 1. Condiciones de aprobación (sección 3)

| # | Condición | Evidencia | Estado |
| --- | --- | --- | --- |
| 1 | Único punto de entrada documentado que construye desde un entorno vacío | [`nexo.ps1`](nexo.ps1) / [`nexo.sh`](nexo.sh), [README §3](README.md), [bitácora de construcción](evidencias/xalapa/01-construccion-desde-cero.log); Coatepec: [`sedes/coatepec/crear.ps1`](sedes/coatepec/crear.ps1) y [su bitácora](evidencias/coatepec/up-20261212-152635.log) | ✅ (Xalapa) · 🟡 Coatepec construye desde cero con su script; falta que `nexo.ps1` lo llame · ⬜ C |
| 2 | Ninguna contraseña, token o llave privada en el repositorio ni en su historial | [`.gitignore`](.gitignore), [`secrets/`](secrets/) (solo plantilla), flujo [`secretos`](.github/workflows/validacion.yml) con gitleaks en cada push | ✅ |
| 3 | Recursos de nube destruidos con el propio código y evidencia | `sedes/nube/destruir.ps1` (lo invoca `nexo.ps1 destroy`) + `evidencias/nube/` | ⬜ C |

## 2. Alcance obligatorio por unidad (sección 3)

| Unidad | Requisito | Responsable | Evidencia | Estado |
| --- | --- | --- | --- | --- |
| U6 | VM creadas desde código; ≥ 3 servicios en contenedores; nodo **Debian 13** | A | `xal-idm01` (Debian 13) con 6 contenedores: [construcción](evidencias/xalapa/01-construccion-desde-cero.log), [as-built](docs/as-built-xalapa.md) | ✅ |
| U6 | Nodo **Windows Server 2025** (Córdoba) | C | `cor-win01` | ⬜ |
| U5 | Directorio con OU por sede + proveedor de identidad con SSO al portal y a otro servicio; usuario de prueba creado por código entra con la misma cuenta en dos servicios | A | [validación 25/25](evidencias/xalapa/02-validacion-25-de-25.log), [SSO en navegador](evidencias/xalapa/sso-navegador-intranet.md), [Parte A §A.5](docs/documentacion/01-integrante-a-xalapa.md) | ✅ (falta captura en el portal cuando C lo despliegue) |
| U3 | Correo `sierraverde.test` con SPF, DKIM y DMARC por código | B (DNS: A) | SPF y DMARC publicados por Xalapa; DKIM en `config/nexo.yml`; envío/recepción y `dkim=pass`: [evidencias 4](evidencias/coatepec/README.md), [Parte B §B.5.1](docs/documentacion/02-integrante-b-coatepec.md), [ADR-006](docs/adr/ADR-006-correo.md) | ✅ |
| U4 | RAID por software, NAS Linux + Windows con cuotas/permisos, respaldo automático a NAS y nube | B | RAID 5, NAS Linux/Windows, cuotas, respaldo y restauración, simulacros (RTO 3.0 min): respaldo a Azure Blob y restauración desde la nube: [evidencias 5–12 y 14](evidencias/coatepec/README.md), [ADR-007](docs/adr/ADR-007-almacenamiento-respaldos.md) | ✅ (falta respaldar la BD real del portal: contraseña de `respaldo_ro` de C) |
| U7 | Portal de trazabilidad en la nube con HTTPS y conexión segura al laboratorio | C | `evidencias/nube/` | ⬜ |
| U1 | Monitoreo que registra todos los nodos (incluidos Windows y nube) y alerta por correo | C | `evidencias/huatusco/` | ⬜ |
| U2 | Prueba de carga automatizada con línea base | C | `tests/carga/` + informe | ⬜ |
| U8 | Todo en git; un punto de entrada para crear y otro para destruir; idempotente; sin secretos | A (estructura) + todos | [idempotencia `changed=0`](evidencias/xalapa/03-idempotencia-changed0.log) (ver pendiente en §6), [destrucción](evidencias/xalapa/06-destruccion.log), [CONTRIBUTING](CONTRIBUTING.md) | ✅ (Xalapa) |

## 3. Entregables finales (sección 7)

| # | Entregable | Dónde | Responsable | Estado |
| --- | --- | --- | --- | --- |
| 1 | Repositorio con README reproducible (requisitos, variables, crear, destruir, tiempos) | [`README.md`](README.md) | A + todos | 🟡 completo para Xalapa |
| 2 | Diagrama de arquitectura final (lógico y de red) | [`docs/arquitectura.md`](docs/arquitectura.md), [`docs/documentacion/00-general.md` §0.3](docs/documentacion/00-general.md) | Todos | 🟡 Xalapa terminado; global pendiente |
| 3 | ADR por capa (mínimo cuatro), firmados | [`docs/adr/`](docs/adr/): 001 aprovisionamiento, 002 configuración, 003 contenedores, 004 identidad/DNS, 006 correo, 007 almacenamiento y respaldos | A (001–004), B (006–007), C (nube) | 🟡 falta ADR de nube |
| 4 | Ficha técnica as-built generada a partir del código | [`docs/as-built-coatepec.md`](docs/as-built-coatepec.md) (generada con `sedes/coatepec/sede.ps1 asbuilt`); [`docs/as-built-xalapa.md`](docs/as-built-xalapa.md); generador `nexo.ps1 asbuilt` → `docs/as-built/xalapa-generado.md` ([`tests/asbuilt-xalapa.sh`](tests/asbuilt-xalapa.sh)); falta adaptarla a la plantilla de la Unidad 6 | Cada sede | ✅ Coatepec · 🟡 Xalapa (falta ejecutar el generador y subir el resultado) |
| 5 | Informe de rendimiento | `docs/rendimiento/` | C | ⬜ |
| 6 | Runbook de recuperación con RTO medido | [`docs/runbook-xalapa.md`](docs/runbook-xalapa.md); Coatepec: [Parte B §B.10](docs/documentacion/02-integrante-b-coatepec.md) | Cada sede | 🟡 Xalapa (RTO Keycloak 2 min 28 s) · ✅ Coatepec (VM 3.0 min, disco RAID 1.8 min) |
| 7 | Video completo de la construcción hasta el tablero de monitoreo | Enlace en este archivo | Todos | ⬜ |
| 8 | Evidencia de costos y destrucción de la nube | `evidencias/nube/` | C | ⬜ |
| 9 | Declaración de uso de fuentes e IA | [`docs/declaracion-uso-ia.md`](docs/declaracion-uso-ia.md) + §13 de cada parte | Cada integrante | 🟡 A · ✅ B ([§B.13](docs/documentacion/02-integrante-b-coatepec.md)) |
| 10 | Coevaluación individual y confidencial | **No va en el repositorio** (se entrega directo al profesor) | Cada integrante | ⬜ |

## 4. Hitos (sección 6)

| Hito | Qué se entrega | Estado |
| --- | --- | --- |
| H1 — Revisión de arquitectura | Diagrama, ADR y repositorio inicial (etiqueta `h1-repositorio-inicial`) | ✅ parte A |
| H2 — Despliegue parcial | `nexo.ps1 up` levanta ≥ 2 sedes y el portal en nube; enlace al repositorio y video corto | ⬜ |
| H3 — Entrega final y defensa | Todo lo anterior | ⬜ |

## 5. Documentación del equipo

| Documento | Ubicación |
| --- | --- |
| Documentación técnica por partes (se unen con `unir.bat`) | [`docs/documentacion/`](docs/documentacion/) |
| Parte A — Xalapa | [`01-integrante-a-xalapa.md`](docs/documentacion/01-integrante-a-xalapa.md) |
| Parte B — Coatepec | [`02-integrante-b-coatepec.md`](docs/documentacion/02-integrante-b-coatepec.md) |
| Guías de trabajo de B y C | [`docs/equipo/`](docs/equipo/) |
| Cómo colaborar (ramas, commits, PR) | [`CONTRIBUTING.md`](CONTRIBUTING.md) |

## 6. Pendientes conocidos de la parte A (2026-12-11)

| Pendiente | Detalle | Siguiente paso |
| --- | --- | --- |
| Idempotencia tras reiniciar la VM | Después de reiniciar `xal-idm01`, una segunda ejecución reporta `changed=2` en el ámbito `groups` y los clientes OIDC de Keycloak (antes del reinicio daba `changed=0`, ver evidencia 3). No afecta el servicio: 25/25 pruebas en OK. | Revisar con `--diff` qué atributo reescribe Keycloak al arrancar y declararlo en `ansible/roles/keycloak/tasks/main.yml` |
| As-built generado | El generador existe (`nexo.ps1 asbuilt`); falta ejecutarlo con la VM encendida y subir `docs/as-built/xalapa-generado.md` | Ejecutar y hacer commit |
| Autor de los primeros commits | Los 4 primeros commits muestran un correo provisional (`integrante-a@sierraverde.test`) en lugar del de la cuenta `0458z` | Reescribir el autor antes de que el equipo clone el repositorio |
