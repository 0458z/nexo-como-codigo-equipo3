# ADR-007 · Almacenamiento y respaldos de Coatepec: RAID 5 con mdadm, NAS Samba/NFS con cuotas, pg_dump + rclone

- **Estado:** Aceptado · **Responsable:** Roberto Pérez de la Garza, Integrante B (Coatepec) · **Fecha:** 2026-12-12

## Contexto
U4 pide RAID por software sobre discos virtuales, un NAS accesible desde un cliente Linux y uno Windows con
**cuotas o permisos por área**, y el respaldo automático de la BD de trazabilidad (PostgreSQL 17 del portal de C)
hacia el NAS **y** hacia almacenamiento de objetos en la nube (Azure Blob de C), con una **restauración probada**.
El runbook debe cubrir la falla de un disco del arreglo.

## Opciones consideradas
| Criterio | mdadm RAID 5 + ext4 | mdadm RAID 1 | ZFS raidz1 |
|---|---|---|---|
| Discos / capacidad útil | 3 × 1 GB → ~2 GB | 2 × 1 GB → 1 GB | 3 × 1 GB → ~2 GB |
| Tolera la falla de | 1 disco | 1 disco | 1 disco |
| Paquetes en Debian 13 | `mdadm` (main) | `mdadm` (main) | `zfs-dkms` (contrib; compila un módulo) |
| Alerta y reconstrucción | `mdmonitor` manda correo; `mdadm --add` reconstruye | Igual | `zed`; `zpool replace` |
| Cuotas por área | ext4 project quota | ext4 project quota | `zfs set quota` por dataset |

| Criterio (respaldos) | pg_dump + timer systemd + rclone | pgBackRest | restic |
|---|---|---|---|
| Funciona con un usuario de **solo lectura** | Sí | No (necesita acceso al clúster y al WAL) | Sí (vía pg_dump) |
| Azure Blob con token SAS | Sí (`azureblob`, `sas_url`) | Sí | Sí |
| Restauración verificable | `.sql.gz` + `.sha256` | Sí | Sí |
| Complejidad | Baja | Alta | Media (repositorio cifrado) |

## Decisión
- **RAID 5 con mdadm** sobre 3 discos VDI de 1 GB que crea `crear.ps1`. Los discos se identifican por tamaño, nunca
  por nombre (`sdb`/`sdc` cambian). Encima va un **ext4** montado por UUID en `/srv/nas`.
- **NAS**: Samba para Windows y NFS v4.2 para Linux, con una carpeta por área (`administracion`, `produccion`,
  `calidad`), grupo propio y setgid (`2770`): un área no entra a otra.
- **Cuotas por área**: cuotas de proyecto de ext4 (id = GID del área). Administración tiene 900 MiB porque guarda los
  respaldos; producción y calidad, 450 MiB cada una. El límite suave es el 90 %.
- **Respaldos**: `pg_dump` comprimido + `sha256`, con timer systemd diario a las 02:00. Se guarda en
  `/srv/nas/administracion/respaldos` (14 días) y se copia con **rclone** al contenedor de Azure Blob, con SAS de
  C limitado a leer/crear/escribir/listar. `restore-db.sh` restaura desde el NAS o desde la nube y compara los
  conteos de filas. Mientras C no publique la BD del portal, se respalda una BD de laboratorio en contenedor.

## Consecuencias aceptadas
- RAID 5 no es respaldo: protege de un disco, no de un borrado. Por eso existe la copia en la nube.
- Activar las cuotas de proyecto exige desmontar `/srv/nas` una vez (lo hace el rol `raid` solo la primera vez).
- La nube solo recibe copias: el respaldo nunca borra en Azure, así que el SAS no necesita permiso de borrar.
- Cuando caduque el SAS, el respaldo a la nube falla y la alerta `nexo.backup.age` de Zabbix lo avisa.

## Fuentes
- mdadm(8) y md(4): https://raid.wiki.kernel.org/ · ext4 project quotas: `man 8 tune2fs`, `man 8 setquota`
- Samba: https://www.samba.org/samba/docs/ · rclone Azure Blob: https://rclone.org/azureblob/
- PostgreSQL 17, pg_dump: https://www.postgresql.org/docs/17/app-pgdump.html

---
**Firmado:** Roberto Pérez de la Garza — Integrante B (Sede Coatepec), responsable de la capa · Equipo 3 · 2026-12-12
