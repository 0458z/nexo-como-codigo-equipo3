# Evidencias — Sede Coatepec (Integrante B, Roberto Pérez de la Garza)

Todas las bitácoras son la salida sin editar de `sedes/coatepec/sede.ps1` y `crear.ps1`, ejecutados el 2026-12-12 en
Windows 11 con VirtualBox 7.2, con la NIC2 de la VM en modo puente. Se revisaron antes de subirlas: no contienen
contraseñas ni secretos (gitleaks: 0 hallazgos).

| # | Evidencia que pide el PDF | Archivo | Resultado |
| --- | --- | --- | --- |
| 1 | U6/U8 — Tras ejecutar el punto de entrada, la VM existe y está configurada sin intervención manual | [`up-20261212-152635.log`](up-20261212-152635.log) | `crear.ps1` → `ok=79 changed=60 failed=0` en ≈ 3.5 min (imagen base existente) |
| 2 | Pruebas de aceptación de la sede | [`verify-20261212-153029.log`](verify-20261212-153029.log) | 33 / 33 en `[OK]`, `RESULTADO: 0 falla(s)` |
| 3 | U8 — Dos ejecuciones seguidas no producen cambios | [`idempotencia-20261212-152955.log`](idempotencia-20261212-152955.log) | `changed=0` (66 tareas) |
| 4 | U3 — Correo con SPF, DKIM y DMARC; envío y recepción entre dos buzones | [`verify-20261212-153029.log`](verify-20261212-153029.log) (sección «Correo») y [`cliente-linux-20261212-153649.log`](cliente-linux-20261212-153649.log) | `dkim=pass` (`signature ok`), `opendkim-testkey` = `key OK`; ana → pedro por SMTP y lectura por IMAP |
| 5 | U4 — Estado del arreglo RAID | [`verify-20261212-153029.log`](verify-20261212-153029.log) (sección «RAID») | RAID 5 `clean`, 3/3 `[UUU]` |
| 6 | U4 — NAS desde un cliente **Linux** | [`cliente-linux-20261212-153649.log`](cliente-linux-20261212-153649.log) | NFS v4.2 por área; escrituras permitidas y denegadas según el área; `root_squash` |
| 7 | U4 — NAS desde un cliente **Windows** | [`cliente-windows-20261212-153558.log`](cliente-windows-20261212-153558.log) | SMB: pedro entra a `produccion` y es denegado en `administracion`; ana entra a `administracion` |
| 8 | U4 — Cuotas y permisos por área | [`verify-20261212-153029.log`](verify-20261212-153029.log) (sección «cuotas») | 900 / 450 / 450 MiB; `lucia` no pasa de 450 MiB (`Disk quota exceeded`) |
| 9 | U4 — Respaldo automático y **restauración con éxito** | [`verify-20261212-153029.log`](verify-20261212-153029.log) (sección «Respaldo») | `nexo-backup.service` OK; restauración 1000/1000 filas por tabla |
| 10 | Simulacro — Un disco del RAID falla | [`simulacro-raid-20261212-153041.log`](simulacro-raid-20261212-153041.log) y [`simulacro-raid-provision-20261212-153148.log`](simulacro-raid-provision-20261212-153148.log) | Alerta por correo en 27 s; disco nuevo; reconstruido solo con `provision` en 1.8 min |
| 11 | Simulacro — La VM de Coatepec se destruye y se reconstruye con código | [`simulacro-rto-20261212-153236.log`](simulacro-rto-20261212-153236.log), [`up-20261212-153314.log`](up-20261212-153314.log) | **RTO 3.0 min** (destrucción → servicio verificado) |
| 12 | Validación posterior al simulacro | [`verify-20261212-153534.log`](verify-20261212-153534.log) | `RESULTADO: 0 falla(s)` |
| 13 | Ficha as-built generada desde el sistema real | [`../../docs/as-built-coatepec.md`](../../docs/as-built-coatepec.md) | `sede.ps1 asbuilt` |
| 14 | U4 — Respaldo **a la nube** (Azure Blob de C) y restauración `--desde-nube` | [`respaldo-nube-20261212-222252.log`](respaldo-nube-20261212-222252.log), [`provision-20261212-222154.log`](provision-20261212-222154.log), [`idempotencia-20261212-222359.log`](idempotencia-20261212-222359.log) (`changed=0`) y [`verify-20261212-222502.log`](verify-20261212-222502.log) (0 fallas, `NUBE OK`) | `nexo-backup.service` → `NUBE OK`; objeto y `sha256` en el contenedor `respaldos-trazabilidad`; restauración desde la nube 1000/1000 filas por tabla en 4 s |

Otras bitácoras:
- [`verify-20261212-152910.log`](verify-20261212-152910.log): primera validación tras la construcción (0 fallas), antes de ajustar la restauración.
- [`provision-20261212-152921.log`](provision-20261212-152921.log): reaplicación de esa corrección (`changed=2`).

En las bitácoras de la evidencia 14 el nombre de la cuenta de almacenamiento de C se reemplazó por `<cuenta-de-C>`; el token SAS nunca
sale de `secrets/coatepec/coatepec.env` ni de `/etc/nexo-backup.env` (modo 0600) en la VM.

**Pendiente de integración con C:** respaldo de la BD real del portal (falta la contraseña de `respaldo_ro`), alerta de
Zabbix por correo desde `hua-mon01` y montaje SMB desde `cor-win01`. El código ya está preparado; solo faltan esos datos.
