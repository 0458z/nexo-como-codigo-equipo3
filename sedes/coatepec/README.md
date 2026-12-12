# Sede Coatepec — Integrante B (Roberto Pérez de la Garza)

Correo de `sierraverde.test` (Postfix, Dovecot y OpenDKIM, con SPF, DKIM y DMARC), RAID 5 por software, NAS
Samba/NFS con permisos y **cuotas por área**, y respaldo automático de la BD de trazabilidad al NAS y a la nube
(Azure Blob), con restauración probada. VM **`cot-mail01`**, Debian 13, **10.10.20.10/16** en modo puente.

## Cómo se crea

La sede no usa Vagrant: se crea con **VBoxManage** desde la ISO oficial de Debian 13 (instalación desatendida y
clon enlazado). Así la VM sale con los 3 discos del RAID y el RTO del simulacro baja. `nexo.ps1` del equipo llama
a estos scripts; el `Vagrantfile` se salta la sede porque `config/nexo.yml` tiene `aprovisionamiento:`.

| Acción | Comando |
|---|---|
| Crear desde cero (imagen base si falta, VM, configuración) | `.\sedes\coatepec\crear.ps1` |
| Destruir la VM y sus discos (`-Base` también borra la imagen base) | `.\sedes\coatepec\destruir.ps1` |
| Pruebas de aceptación (`tests/validar-coatepec.sh`) | `.\sedes\coatepec\sede.ps1 validar` |
| Idempotencia (falla si `changed > 0`) | `.\sedes\coatepec\sede.ps1 idempotencia` |
| Reaplicar la configuración / corregir deriva | `.\sedes\coatepec\sede.ps1 provision` |
| Simulacro: falla y reemplazo de un disco del RAID | `.\sedes\coatepec\sede.ps1 raid-falla` |
| Simulacro: destruir, reconstruir y medir el RTO | `.\sedes\coatepec\sede.ps1 simulacro` |
| Ficha as-built (`docs/as-built-coatepec.md`) | `.\sedes\coatepec\sede.ps1 asbuilt` |
| Cliente Linux de pruebas (NFS, SMTP, IMAP) | `.\sedes\coatepec\sede.ps1 cliente-up` y `cliente-test` |
| Cliente Windows (SMB por área) | `.\sedes\coatepec\sede.ps1 windows-test` |

Las evidencias se guardan en `evidencias/coatepec/`.

## Qué necesita la PC

- VirtualBox 7.2 y Windows 11 (se usan PowerShell 5.1, OpenSSH y `tar`, que ya trae Windows).
- La ISO `debian-13.x.x-amd64-netinst.iso` en `<carpeta padre del repositorio>\iso\debian-13-amd64-netinst.iso`,
  o su ruta en `NEXO_DEBIAN_ISO`. Solo se usa la primera vez.
- **Adaptador puente:** el de `config/nexo.yml` → `red.adaptador_puente`. Si en tu PC se llama distinto, no edites
  el archivo: define `$env:NEXO_ADAPTADOR_PUENTE = '<nombre de VBoxManage list bridgedifs>'`.
- 2 GB de RAM libres (más 768 MB para el cliente de pruebas, que es opcional).

## Configuración y secretos

| Qué | Dónde |
|---|---|
| Hostname, IP, MAC, RAM, CPU y adaptador puente | `config/nexo.yml` (sede `coatepec`) |
| Variables de los servicios (áreas, cuotas, correo, respaldos, Zabbix) | `sedes/coatepec/ansible/group_vars/all.yml` |
| DKIM público, MX, `mail` y `nas` | `config/nexo.yml` → `dns_servicios` y `dns_txt_extra` (los publica el DNS de Xalapa) |
| Contraseñas de buzones, Samba y BD de laboratorio | `secrets/coatepec/coatepec.env`: lo genera `crear.ps1` con valores aleatorios a partir de `secretos.example.env` |
| BD del portal y SAS de Azure (los entrega C por privado) | Se agregan a mano en `secrets/coatepec/coatepec.env` y se aplican con `sede.ps1 provision` |
| Llave DKIM privada, llave SSH de automatización | `secrets/coatepec/dkim/`, `secrets/coatepec/ssh/` |
| Usuario común del equipo (`usuario_vm`) | `secrets/secretos.yml`: si existe, la VM crea ese usuario con sudo |

Todo `secrets/` está en `.gitignore`.

## Integración

| Con | Dato |
|---|---|
| DNS de Xalapa (A) | MX → `mail` = 10.10.20.10; `nas` = 10.10.20.10; DKIM `lab._domainkey`. SPF y DMARC ya los publica Xalapa |
| Zabbix (C, `hua-mon01` 10.10.40.10) | Agente activo; `HostMetadata=sierraverde linux coatepec`; ítems `nexo.raid.degraded` y `nexo.backup.age`; plantilla en `ansible/roles/zabbix_server/files/plantillas/plantilla-nexo-sede.yaml` |
| Alertas por correo (C) | SMTP `10.10.20.10:25`, sin autenticación desde 10.10.0.0/16, destinatario `ana@sierraverde.test` |
| Nube (C) | Ruta persistente `10.10.100.0/24 via 10.10.40.10` (WireGuard de `hua-mon01`); respaldo con rclone a Azure Blob (SAS) |
| BD del portal (C) | PostgreSQL 17, base `trazabilidad`, usuario de solo lectura `respaldo_ro` (laboratorio: 10.10.40.10:5432) |
| Cliente Windows (C, `cor-win01`) | `\\nas.sierraverde.test\<área>` con las cuentas de cada área |

Documentación completa: [`docs/documentacion/02-integrante-b-coatepec.md`](../../docs/documentacion/02-integrante-b-coatepec.md) ·
ADR: [`ADR-006`](../../docs/adr/ADR-006-correo.md), [`ADR-007`](../../docs/adr/ADR-007-almacenamiento-respaldos.md)
