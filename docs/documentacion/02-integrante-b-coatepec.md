<!-- PARTE: B | SEDE: Coatepec | RESPONSABLE: Roberto Pérez de la Garza | VERSION: 1.0 | FECHA: 2026-12-12 -->
# Parte B — Sede Coatepec (Integrante B)

> **Responsabilidad:** correo electrónico, almacenamiento RAID/NAS y política de respaldos.
> **Interlocutor del caso:** Sr. Iván Mendoza, encargado de la sede Coatepec.

## B.1 Datos generales

La sede Coatepec queda definida como código: una VM Debian 13 se crea, se configura y se verifica sin pasos
manuales, y se reconstruye sola cuando se destruye.

| Campo | Detalle |
| --- | --- |
| Proyecto | NEXO como Código — Proyecto Integrador Final |
| Experiencia educativa | Administración Avanzada de Servicios · LICIC · FEI · Universidad Veracruzana |
| Profesor | Dr. Juan Carlos Jiménez Márquez |
| Rol | Integrante B — Roberto Pérez de la Garza |
| Sede del caso | Coatepec |
| Interlocutor | Sr. Iván Mendoza, encargado de la sede |
| Responsabilidad | Correo `sierraverde.test` con SPF, DKIM y DMARC; RAID por software; NAS con permisos y cuotas por área; respaldo automático de la BD de trazabilidad a NAS y nube; relay de las alertas de monitoreo |
| Unidades que cubre | U3 Correo electrónico, U4 Almacenamiento, U6 Virtualización (nodo Debian 13), U8 Automatización; apoyo a U1 (alertas de Zabbix por correo) |
| Repositorio | `nexo-como-codigo-equipo3/`, rama `sede/coatepec` |

## B.2 Resumen ejecutivo

La sede Coatepec se construye desde cero con `sedes/coatepec/crear.ps1` y pasa todas sus pruebas de aceptación.
Su VM, `cot-mail01`, sirve el correo firmado con DKIM, un RAID 5 con NAS por área y cuotas, y el respaldo diario de
la BD de trazabilidad con restauración comprobada. Destruida por completo, vuelve a dar servicio en 3.0 min,
solo con código.

| Indicador | Resultado medido (2026-12-12) |
| --- | --- |
| Construcción desde cero (con la imagen base ya creada) | ≈ 3.5 min |
| Pruebas de aceptación (`tests/validar-coatepec.sh`) | 33 / 33 en `[OK]` (0 fallas) |
| Idempotencia (2ª ejecución) | `changed=0` en 66 tareas |
| Simulacro: un disco del RAID falla | Alerta por correo en 27 s; arreglo reconstruido en 1.8 min |
| Simulacro: VM destruida y reconstruida | RTO 3.0 min (destrucción → servicio verificado) |
| Restauración del respaldo | 1000/1000 filas en cada tabla |
| Secretos en el historial de git | 0 hallazgos (gitleaks) |

## B.3 Arquitectura y flujos

Una sola VM concentra los servicios de la sede. El correo, el NAS y los respaldos comparten el mismo arreglo RAID 5.

```mermaid
flowchart LR
  subgraph COT["cot-mail01 · Debian 13 · 10.10.20.10/16 (puente)"]
    PF["Postfix :25"] -- milter --> DK["OpenDKIM<br/>selector lab"]
    PF --> MD[("Maildir")]
    DV["Dovecot :143"] --> MD
    SMB["Samba :445"] --> NAS[("/srv/nas<br/>ext4 + cuotas")]
    NFS["NFS v4.2 :2049"] --> NAS
    NAS --- RAID["RAID 5 mdadm<br/>3 × 1 GB"]
    BK["nexo-backup.timer<br/>pg_dump 02:00"] --> NAS
    BK -- rclone --> AZ
    DB[("PostgreSQL 17<br/>BD de laboratorio")] --> BK
    AG["Agente Zabbix"]
  end
  XAL["DNS de Xalapa<br/>MX, SPF, DKIM, DMARC"] -.-> PF
  HUA["Zabbix hua-mon01<br/>10.10.40.10"] -- "alertas SMTP" --> PF
  AG -- "activo :10051" --> HUA
  PORTAL[("BD del portal<br/>10.10.40.10 / 10.10.100.10")] -- "pg_dump solo lectura" --> BK
  AZ[("Azure Blob<br/>contenedor de C")]
  WIN["cor-win01 (SMB)"] --> SMB
  LIN["Cliente Linux (NFS)"] --> NFS
```

*Figura B.1 — Servicios de `cot-mail01` y su relación con Xalapa (DNS) y con Córdoba/Huatusco (monitoreo, portal y nube).*

Flujos principales:

1. **Correo:** un buzón envía por Postfix, OpenDKIM firma con `d=sierraverde.test; s=lab` y Postfix entrega en
   Maildir. Dovecot sirve IMAP. El DNS de Xalapa publica MX, SPF, DMARC y la llave DKIM.
2. **Alertas:** Zabbix de `hua-mon01` envía por SMTP a 10.10.20.10:25 (relay solo para 10.10.0.0/16) hacia
   `ana@sierraverde.test`. `mdmonitor` también avisa por correo de un disco fallido.
3. **Respaldo:** a las 02:00, el timer ejecuta `pg_dump` de la BD de trazabilidad, guarda `.sql.gz` + `.sha256` en
   `/srv/nas/administracion/respaldos` y lo copia con rclone al contenedor de Azure. `restore-db.sh` lo restaura
   en la BD local y compara cada tabla con el origen.

## B.4 Red y direccionamiento de la sede

La sede usa 10.10.20.0/24 dentro del plan común 10.10.0.0/16. La VM la crea `crear.ps1` con VBoxManage, con los
mismos datos de `config/nexo.yml` que usa el `Vagrantfile` para las demás sedes.

### B.4.1 Adaptadores de la VM

| Adaptador | Modo | Dirección | Uso |
| --- | --- | --- | --- |
| enp0s3 | NAT | 10.0.2.15/24 (DHCP) | Gestión: SSH en 127.0.0.1:2210 e internet para paquetes. Sin servicios. |
| enp0s8 | **Puente** sobre `red.adaptador_puente` (MAC fija 08:00:27:A0:20:0A) | **10.10.20.10/16** | Red de servicios. Ruta persistente `10.10.100.0/24 via 10.10.40.10` hacia la nube (WireGuard de `hua-mon01`) |
| enp0s9 *(opcional)* | Solo-anfitrión | 192.168.1.110/24 | Solo para probar SMB desde el Windows del anfitrión; se omite si el adaptador no existe |

### B.4.2 Puertos publicados en el anfitrión (127.0.0.1)

| Anfitrión | VM | Servicio |
| --- | --- | --- |
| 2210 | 22 | SSH de automatización (llave en `secrets/coatepec/ssh/`) |

Los servicios (25, 143, 445, 2049, 10050) se usan por la red puente, no por puertos publicados.

## B.5 Servicios implementados

### B.5.1 Correo de sierraverde.test (Postfix, Dovecot y OpenDKIM)

| Elemento | Configuración |
| --- | --- |
| Buzones | `ana` (Administración, recibe alertas, `root`, `postmaster` y `dmarc`), `pedro` (Producción), `lucia` (Calidad) |
| SMTP | Postfix en :25; `mynetworks` = 127.0.0.0/8 y 10.10.0.0/16; `reject_unauth_destination` para lo demás |
| IMAP | Dovecot 2.4 en :143, Maildir, autenticación con las cuentas del sistema |
| DKIM | OpenDKIM, RSA 2048, selector `lab`. La llave privada se conserva entre reconstrucciones (`secrets/coatepec/dkim/`) |
| SPF / DMARC | `v=spf1 mx -all` y `v=DMARC1; p=quarantine; adkim=s; aspf=s`, publicados por Xalapa |
| DNS publicado por Xalapa | `mail` A 10.10.20.10, `nas` A 10.10.20.10, `lab._domainkey` TXT (`config/nexo.yml`) |

Mientras las sedes no comparten red, la VM resuelve `sierraverde.test` con un dnsmasq local que replica los mismos
registros, de modo que la firma DKIM se valida igual que contra el DNS de Xalapa.

### B.5.2 RAID 5 y NAS por área con cuotas

| Elemento | Configuración |
| --- | --- |
| Arreglo | `/dev/md/nas`, RAID 5 con mdadm sobre 3 discos VDI de 1 GB (~2 GiB útiles), detectados por tamaño |
| Sistema de archivos | ext4 montado por UUID en `/srv/nas`, con cuotas de proyecto (`prjquota`) |
| Monitoreo del arreglo | `mdmonitor` envía correo a `ana` ante un fallo; Zabbix lee `nexo.raid.degraded` |
| Recursos | Samba (`\\nas.sierraverde.test\<área>`) y NFS v4.2 (`nas.sierraverde.test:/srv/nas/<área>`, `root_squash`) |

| Área | Grupo (GID) | Permisos | Cuota (suave / dura) |
| --- | --- | --- | --- |
| administracion | `area_admin` (3001) | `2770` | 810 / 900 MiB (guarda los respaldos) |
| produccion | `area_prod` (3002) | `2770` | 405 / 450 MiB |
| calidad | `area_calidad` (3003) | `2770` | 405 / 450 MiB |

Un usuario solo entra a la carpeta de su área (por ejemplo, `pedro` es denegado en `administracion`) y no puede
pasar de la cuota (`Disk quota exceeded`).

### B.5.3 Respaldo de la BD de trazabilidad (NAS y nube)

| Elemento | Configuración |
| --- | --- |
| Origen | BD del portal de C (PostgreSQL 17, `trazabilidad`, usuario de solo lectura `respaldo_ro`) cuando se definen `PORTAL_DB_*`; mientras tanto, una BD de laboratorio en contenedor con 1000 lotes y 1000 movimientos |
| Programación | `nexo-backup.timer` (systemd), diario a las 02:00 (hasta 5 min de retraso aleatorio; `Persistent=true` recupera una ejecución perdida) |
| Formato | `pg_dump --no-owner --no-privileges` comprimido + `sha256` |
| Destino 1 | `/srv/nas/administracion/respaldos` (retención de 14 días) |
| Destino 2 | Azure Blob con rclone (`azureblob`, SAS de C limitado al contenedor `respaldos-trazabilidad`, permisos leer/crear/escribir/listar, caduca el 2026-12-31). Se activa con `RCLONE_CONFIG_NUBE_*` y `BACKUP_BUCKET`. Probado el 2026-12-12: subida y restauración desde la nube correctas (evidencia 14) |
| Restauración | `restore-db.sh [archivo] [--desde-nube] [--destino BD]`: verifica el `sha256`, restaura en la BD local y compara filas por tabla |
| Alerta | `nexo.backup.age` (segundos desde el último respaldo correcto) para el disparador de Zabbix (> 24 h) |

## B.6 Código y automatización

| Archivo | Función |
| --- | --- |
| `sedes/coatepec/crear.ps1` / `destruir.ps1` | Punto de entrada de la sede (los llama `nexo.ps1`) |
| `sedes/coatepec/sede.ps1` | Acciones: `up`, `provision`, `validar`, `idempotencia`, `raid-falla`, `simulacro`, `asbuilt`, clientes de prueba |
| `sedes/coatepec/lib/vbox.psm1`, `common.ps1`, `preseed-debian13.cfg` | Imagen base desde la ISO de Debian 13 (instalación desatendida), clon enlazado, discos del RAID, NIC puente; lectura de `config/nexo.yml` |
| `sedes/coatepec/ansible/site.yml` | Playbook de la sede: roles `common, network, raid, nas, mail, dns_lab, db_lab, backup, monitoring` |
| `sedes/coatepec/ansible/group_vars/all.yml` | Variables no secretas (áreas, cuotas, correo, respaldos, Zabbix, rutas) |
| `sedes/coatepec/secretos.example.env` | Plantilla de secretos; el real es `secrets/coatepec/coatepec.env` (ignorado) |
| `tests/validar-coatepec.sh` | Pruebas de aceptación dentro de la VM |
| `sedes/coatepec/scripts/asbuilt.sh`, `test-cliente-linux.sh` | Ficha as-built y pruebas desde un cliente Linux |
| `ansible/roles/zabbix_server/files/plantillas/plantilla-nexo-sede.yaml` | Plantilla «NEXO Sede» que importa el Zabbix de C |
| `config/nexo.yml` | Datos de la VM y registros DNS de Coatepec (`mail`, `nas`, DKIM) |

Ansible corre dentro de la VM (`-c local`); `sede.ps1` copia el código y un `vars.json` con los secretos (0600) por
SSH. Los datos de `config/nexo.yml` llegan como variables extra, así que el equipo mantiene una sola fuente.

## B.7 Decisiones de arquitectura (ADR)

| ADR | Capa | Decisión | Alternativas descartadas | Por qué | Consecuencia aceptada |
| --- | --- | --- | --- | --- | --- |
| [006](../adr/ADR-006-correo.md) | Correo | Postfix + Dovecot + OpenDKIM con Ansible | docker-mailserver, Mailcow | Menos RAM, control total de SPF/DKIM/DMARC por código, idempotente | Sin antispam ni TLS interno |
| [007](../adr/ADR-007-almacenamiento-respaldos.md) | Almacenamiento y respaldos | RAID 5 mdadm + ext4 con cuotas de proyecto; Samba/NFS; pg_dump + rclone | RAID 1, ZFS raidz1; pgBackRest, restic | Paquetes de Debian, alertas nativas, funciona con usuario de solo lectura y SAS de Azure | Activar cuotas desmonta el NAS una vez; RAID no sustituye al respaldo |
| [001](../adr/ADR-001-aprovisionamiento.md) (equipo) | Aprovisionamiento | Coatepec usa VBoxManage (`crear.ps1`) con los datos de `config/nexo.yml` | Vagrant para esta sede | La VM nace con los discos del RAID y desde la ISO oficial; RTO menor | Dos mecanismos on-premise; el `Vagrantfile` salta las sedes con `aprovisionamiento` |

## B.8 Validación y evidencias

`tests/validar-coatepec.sh` imprime `[OK]` o `[FALLA]` por comprobación y termina con `RESULTADO: N falla(s)`.

| Grupo | Pruebas | Qué comprueba |
| --- | --- | --- |
| RAID | 2 | Arreglo `clean` 3/3 y montado en `/srv/nas` |
| NAS | 5 | Exports NFS por área; Samba permite a `pedro` en `produccion` y lo niega en `administracion` |
| Cuotas | 4 | Cuota activa en las 3 áreas; `lucia` no puede escribir más de 450 MiB en `calidad` |
| DNS y DKIM | 4 | MX, SPF, DMARC y `opendkim-testkey` = `key OK` |
| Correo | 4 | Entrega ana → pedro, firma DKIM presente y válida (`dkimverify`), IMAP |
| Respaldo | 2 | Servicio de respaldo correcto y restauración con filas iguales al origen (más la prueba de la nube, evidencia 14: `restore-db.sh --desde-nube`) |
| Monitoreo y red | 4 | Agente activo hacia 10.10.40.10, metadata de autorregistro, IP 10.10.20.10/16, ruta a la nube |
| Servicios | 8 | postfix, dovecot, opendkim, dnsmasq, smbd, nfs-server, docker, mdmonitor |

Índice de bitácoras: [`evidencias/coatepec/README.md`](../../evidencias/coatepec/README.md).

## B.9 Tiempos medidos y ficha as-built

### B.9.1 Ficha *as-built*

La ficha completa se genera desde el código y la VM con `.\sedes\coatepec\sede.ps1 asbuilt` en
[`docs/as-built-coatepec.md`](../as-built-coatepec.md).

| Campo | Valor |
| --- | --- |
| VM | `NEXO-COT-MAIL01` (grupo `/NEXO`), hostname `cot-mail01`, Debian 13, 2 vCPU, 2048 MiB |
| Discos | Sistema (clon enlazado de `sv-base-debian13`) + 3 × 1 GB para el RAID 5 |
| Red | NAT (SSH 127.0.0.1:2210) + puente 10.10.20.10/16 + solo-anfitrión opcional |
| Software | Postfix, Dovecot 2.4, OpenDKIM, mdadm, Samba, nfs-kernel-server, quota, dnsmasq, Docker (PostgreSQL 17), rclone, Zabbix agent |

### B.9.2 Tiempos

| Operación | Comando | Tiempo | Resultado |
| --- | --- | --- | --- |
| Construcción desde cero (imagen base existente) | `.\sedes\coatepec\crear.ps1` | ≈ 3.5 min | `failed=0` |
| Pruebas de aceptación | `sede.ps1 validar` | ≈ 6 s | 33 / 33 |
| Segunda ejecución | `sede.ps1 idempotencia` | ≈ 34 s | `changed=0` |
| Falla y reemplazo de un disco | `sede.ps1 raid-falla` | 1.8 min | Arreglo `clean` 3/3 |
| VM destruida y reconstruida | `sede.ps1 simulacro` | 3.0 min | Validación 0 fallas |
| Restauración desde Azure Blob | `restore-db.sh --desde-nube` | 4 s | 1000 / 1000 filas por tabla |

## B.10 Runbook de recuperación

| Componente | Cómo se detecta | Cómo se reconstruye | RTO |
| --- | --- | --- | --- |
| Un disco del RAID | Correo de `mdmonitor` a `ana` («Fail event»); disparador «RAID degradado» de Zabbix | Apagar, cambiar el VDI por uno en blanco, `sede.ps1 provision` (vuelve a agregar el disco y reconstruye) | 1.8 min |
| VM completa | Zabbix `nodata(agent.ping,3m)`; no responde SMTP/SMB | `.\sedes\coatepec\destruir.ps1` y `crear.ps1` (o `sede.ps1 simulacro`) | 3.0 min |
| Deriva de configuración | `sede.ps1 idempotencia` reporta `changed>0` | `sede.ps1 provision` | < 1 min |
| BD de trazabilidad perdida | Falla del portal o del respaldo | `restore-db.sh ultimo --destino trazabilidad` (o `--desde-nube` si se perdió el NAS) | < 1 min |
| Respaldo que no corre / SAS caducado | Disparador «Respaldo con más de 24 h» (`nexo.backup.age`) | Revisar `journalctl -u nexo-backup`; actualizar el SAS en `coatepec.env` y `provision` | — |

Pasos detallados del simulacro de disco: `sede.ps1 raid-falla` registra la detección, el reemplazo y la
reconstrucción en `evidencias/coatepec/simulacro-raid-*.log`.

## B.11 Problemas encontrados y lecciones

| Problema | Causa | Corrección en el código |
| --- | --- | --- |
| La box `debian/trixie64` de Vagrant no existe para VirtualBox | Solo se publica para libvirt | Imagen base propia desde la ISO oficial (`VBoxManage unattended`) |
| Idempotencia rota tras crear el RAID | `mdadm --detail --scan` muestra `spares=1` mientras sincroniza | Se filtra `spares=` antes de escribir `mdadm.conf` |
| Dovecot 2.4 creaba `.INBOX` | Cambió la sintaxis de `mail_path` / `mail_inbox_path` | Plantilla adaptada a 2.4 |
| OpenDKIM no resolvía `.test` | libunbound bloquea el TLD reservado | Resolver propio apuntando al DNS local |
| El simulacro quitaba el disco equivocado | `ataN` no coincide con el puerto SATA en clones | Se identifica el VDI por el número de serie |
| `nexo.backup.age` no llegaba a Zabbix | El agente (usuario `zabbix`) no puede leer la carpeta de respaldos (2770) | El respaldo escribe la hora en `/var/lib/nexo/ultimo-respaldo` |
| La restauración habría escrito en el servidor del portal | El origen pasa a ser la BD de C con un usuario de solo lectura | `restore-db.sh` restaura siempre en la BD local (`RESTORE_PG*`) y compara todas las tablas |
| Al cambiar la IP quedaba la anterior | `ifdown` usa la configuración nueva y no borra la vieja | `ip addr flush` antes de `ifup` |
| `tar` equivocado al lanzar desde Git Bash | PowerShell tomaba el `tar` de Git | Se llama `System32\tar.exe` con ruta completa |
| La primera subida a Azure falló (`no authentication method configured`) | Los scripts cargan `/etc/nexo-backup.env` con `.` de bash, y el SAS lleva `&` sin comillas: bash cortaba el valor en el primer `&` | Cada valor de la plantilla pasa por `\| quote` (comillas de shell) |

## B.12 Integración con otras sedes

| Sede | Integrante | Qué toma de esta sede | Qué debe hacer |
| --- | --- | --- | --- |
| Xalapa | A — Mario | MX, `mail`, `nas` y DKIM (`config/nexo.yml`) | Publicarlos en BIND (ya están en `config/nexo.yml`); que `nexo.ps1` llame a `sedes/coatepec/crear.ps1` y `destruir.ps1` |
| Huatusco | C — Cristóbal | SMTP 10.10.20.10:25 para alertas; agente de Coatepec; plantilla «NEXO Sede» | Importar la plantilla, acción de autorregistro (`sierraverde`), medio Email hacia 10.10.20.10; `ip_forward` en `hua-mon01` y `AllowedIPs` con 10.10.0.0/16 en el peer de Azure |
| Córdoba | C — Cristóbal | NAS por SMB desde `cor-win01` | Montar `\\10.10.20.10\administracion` (o `produccion`, `calidad`) con `SIERRAVERDE\ana` (o `pedro`, `lucia`); contraseña en `coatepec_smb_password` de `secrets/secretos.yml`, que `sede.ps1` también aplica a Samba |
| Nube | C — Cristóbal | Copias de la BD en Azure Blob y origen del respaldo | SAS recibido y probado (caduca el 2026-12-31). Contraseña de `respaldo_ro` recibida; el respaldo apunta a 10.10.40.10 en cuanto las VM estén en la misma red (`PORTAL_DB_HOST` en `coatepec.env` y `provision`) |

## B.13 Declaración de uso de IA y fuentes

| Aspecto | Detalle |
| --- | --- |
| Herramienta | Claude (Anthropic), modelo Claude Opus 5.5, usado desde Claude Code |
| Qué generó | Borradores de los scripts de PowerShell (`crear.ps1`, `sede.ps1`, `lib/`), los roles de Ansible, `tests/validar-coatepec.sh`, los ADR 006 y 007 y esta documentación; también la adaptación al repositorio del equipo |
| Cómo se verificó | Construcción desde cero, pruebas de aceptación (0 fallas), idempotencia (`changed=0`), simulacros de disco y de VM completa, restauración con conteo de filas y búsqueda de secretos con gitleaks; las bitácoras están en `evidencias/coatepec/` |
| Responsabilidad | Roberto Pérez de la Garza revisó, ejecutó y es responsable de todo el código y la documentación de esta parte |

### B.13.1 Fuentes consultadas

- Proyecto Integrador Final «NEXO como Código» (Dr. J. C. Jiménez Márquez).
- VirtualBox 7.2 — VBoxManage y `unattended`: https://www.virtualbox.org/manual/
- Debian 13: preseed, ifupdown, mdadm, quota (`tune2fs`, `setquota`).
- Postfix, Dovecot 2.4 y OpenDKIM (documentación oficial); RFC 7208, 6376 y 7489.
- Samba y NFS (nfs-utils); rclone (`azureblob`); PostgreSQL 17 (`pg_dump`); Zabbix 7.0 (agente y autorregistro).

---
**Firmado:** Roberto Pérez de la Garza — Integrante B (Sede Coatepec) · Equipo 3 · 2026-12-12
