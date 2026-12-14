# Ficha técnica as-built — Sede Coatepec (Integrante B)

> **Generada automáticamente** con `.\sedes\coatepec\sede.ps1 asbuilt` el 2026-12-12 15:35 a partir del código del
> repositorio (`sedes/coatepec/ansible`, `sedes/coatepec/sede.ps1`, `config/nexo.yml`) y del estado real de la VM. No editar a mano:
> regenerar después de cada cambio.

## 1. Identificación

| Campo | Valor |
|---|---|
| Organización | Grupo Sierra Verde Agroindustrial S.A. de C.V. |
| Sede | Coatepec — interlocutor: Sr. Iván Mendoza |
| Responsable | Integrante B — Roberto Pérez de la Garza |
| Función | Correo `sierraverde.test` (SMTP/IMAP, SPF, DKIM, DMARC), NAS (RAID 5, Samba, NFS), respaldos de la BD de trazabilidad |
| VM | `NEXO-COT-MAIL01` — hostname `cot-mail01`, IP `10.10.20.10/16` (UUID `2a6b9b51-1b53-4161-a7bf-43a0f02285aa`) |
| Imagen base | `sv-base-debian13` (snapshot `base`), Debian 13 instalado desde la ISO oficial con `sedes/coatepec/lib/preseed-debian13.cfg` |
| Punto de entrada | `.\sedes\coatepec\crear.ps1` / `.\sedes\coatepec\destruir.ps1` (llamados por `nexo.ps1`) |

## 2. Hardware virtual (VirtualBox 7.2.16r174877)

| Recurso | Valor |
|---|---|
| vCPU / RAM | 2 / 2048 MiB |
| Tipo de SO | Debian 13 Trixie (64-bit) |
| Carpeta | `D:\\VMS\\proyecto jc\\vms\\NEXO\\NEXO-COT-MAIL01\` |

| NIC | Tipo | Conexión | MAC |
|---|---|---|---|
| NIC1 | nat | NAT (SSH 127.0.0.1:2210 -> 22) | `080027CB60DA` |
| NIC2 | bridged | modo puente `Killer E2600 Gigabit Ethernet Controller` (red de servicios 10.10.0.0/16) | `080027A0200A` |
| NIC3 | hostonly | solo-anfitrion `VirtualBox Host-Only Ethernet Adapter #2` | `080027E23CCF` |

| Puerto SATA | Disco | Tamaño |
|---|---|---|
| SATA-0-0 | `D:\\VMS\\proyecto jc\\vms\\NEXO\\NEXO-COT-MAIL01\\Snapshots\\{16372ecc-365d-4754-a8c6-44e916b81a9e}.vdi` | 2270 MB en uso |
| SATA-1-0 | `D:\\VMS\\proyecto jc\\vms\\NEXO\\NEXO-COT-MAIL01\\raid1.vdi` | 11 MB en uso |
| SATA-2-0 | `D:\\VMS\\proyecto jc\\vms\\NEXO\\NEXO-COT-MAIL01\\raid2.vdi` | 8 MB en uso |
| SATA-3-0 | `D:\\VMS\\proyecto jc\\vms\\NEXO\\NEXO-COT-MAIL01\\raid3.vdi` | 10 MB en uso |

## 3. Sistema operativo y red

| Elemento | Valor |
|---|---|
| Nombre de host | `cot-mail01` / `mail.sierraverde.test` |
| Sistema operativo | Debian GNU/Linux 13 (trixie) |
| Kernel | 6.12.63+deb13-amd64 |
| CPU / RAM | 2 vCPU / 1973 MiB |
| Interfaz enp0s3 | 10.0.2.15/24 |
| Interfaz enp0s8 | 10.10.20.10/16 |
| Interfaz enp0s9 | 192.168.1.110/24 |
| DNS (resolv.conf) | 127.0.0.1 |

## 4. Software instalado (versiones reales)

| Servicio | Paquete | Versión |
|---|---|---|
| postfix | `postfix` | 3.10.13-0+deb13u1 |
| dovecot-imapd | `dovecot-imapd` | 1:2.4.1+dfsg1-6+deb13u7 |
| opendkim | `opendkim` | 2.11.0~beta2-9.1+b1 |
| dnsmasq | `dnsmasq` | 2.91-1+deb13u2 |
| mdadm | `mdadm` | 4.4-11+deb13u1 |
| samba | `samba` | 2:4.22.11+dfsg-0+deb13u2 |
| nfs-kernel-server | `nfs-kernel-server` | 1:2.8.3-1 |
| docker.io | `docker.io` | 26.1.5+dfsg1-9+deb13u1+b1 |
| rclone | `rclone` | 1.60.1+dfsg-4 |
| postgresql-client | `postgresql-client` | 17+278+deb13u1 |
| zabbix-agent | `zabbix-agent` | 1:7.0.22+dfsg-1~deb13u1 |
| ansible | `ansible` | 12.0.0+dfsg-0+deb13u1 |
| PostgreSQL (contenedor) | `docker.io/library/postgres:17` | 17.12 |

## 5. Servicios y puertos en escucha

| Puerto | Dirección | Proceso |
|---|---|---|
| 22/tcp | 0.0.0.0 | sshd |
| 25/tcp | 0.0.0.0 | master |
| 53/tcp | 10.10.20.10 | dnsmasq |
| 111/tcp | 0.0.0.0 | rpcbind |
| 139/tcp | 192.168.1.110 | smbd |
| 143/tcp | 0.0.0.0 | dovecot |
| 445/tcp | 192.168.1.110 | smbd |
| 993/tcp | 0.0.0.0 | dovecot |
| 2049/tcp | 0.0.0.0 |  |
| 5432/tcp | 127.0.0.1 | docker-proxy |
| 8891/tcp | 127.0.0.1 | opendkim |
| 10050/tcp | 127.0.0.1 | zabbix_agentd |
| 34085/tcp | 0.0.0.0 | rpc.mountd |
| 35401/tcp | 0.0.0.0 |  |
| 36187/tcp | [::] | rpc.mountd |
| 40221/tcp | 0.0.0.0 | rpc.statd |
| 43539/tcp | [::] |  |
| 46761/tcp | 127.0.0.1 | containerd |
| 52985/tcp | [::] | rpc.mountd |
| 55355/tcp | 0.0.0.0 | rpc.mountd |
| 56027/tcp | 0.0.0.0 | rpc.mountd |
| 58937/tcp | [::] | rpc.statd |
| 59503/tcp | [::] | rpc.mountd |

## 6. Almacenamiento

```
NAME     SIZE TYPE  FSTYPE            MOUNTPOINT SERIAL
sda       20G disk                               VBdfa3a076-0a52baea
├─sda1  18.9G part  ext4              /          
├─sda2     1K part                               
└─sda5   1.1G part  swap              [SWAP]     
sdb        1G disk  linux_raid_member            VB109dabd3-8cc3408f
└─md127    2G raid5 ext4              /srv/nas   
sdc        1G disk  linux_raid_member            VBa9dde300-9b2c5430
└─md127    2G raid5 ext4              /srv/nas   
sdd        1G disk  linux_raid_member            VBb8e69a6c-122ba952
└─md127    2G raid5 ext4              /srv/nas   
sr0     1024M rom                                VB0-01f003f6

           Version : 1.2
        Raid Level : raid5
        Array Size : 2093056 (2044.00 MiB 2143.29 MB)
      Raid Devices : 3
             State : clean 
              Name : cot-mail01:nas  (local to host cot-mail01)
              UUID : 9126da04:03149ce2:f13edb0d:2153bb31
       0       8       16        0      active sync   /dev/sdb
       1       8       32        1      active sync   /dev/sdc
       3       8       48        2      active sync   /dev/sdd

Filesystem      Size  Used Avail Use% Mounted on
/dev/md127      2.0G  580K  1.9G   1% /srv/nas
```

| Área (recurso NAS) | Ruta | Grupo | Permisos | Cuota (usado / límite) | Samba | NFS |
|---|---|---|---|---|---|---|
| administracion | `/srv/nas/administracion/` | area_admin | drwxrws--- | 32K / 900M | `\\nas.sierraverde.test\administracion` | `10.10.20.10:/srv/nas/administracion` |
| calidad | `/srv/nas/calidad/` | area_calidad | drwxrws--- | 4K / 450M | `\\nas.sierraverde.test\calidad` | `10.10.20.10:/srv/nas/calidad` |
| produccion | `/srv/nas/produccion/` | area_prod | drwxrws--- | 4K / 450M | `\\nas.sierraverde.test\produccion` | `10.10.20.10:/srv/nas/produccion` |

## 7. Cuentas de la sede

| Usuario | UID | Grupo (GID) | Buzón | Samba |
|---|---|---|---|---|
| ana | 2001 | area_admin (3001) | ana@sierraverde.test | sí |
| pedro | 2002 | area_prod (3002) | pedro@sierraverde.test | sí |
| lucia | 2003 | area_calidad (3003) | lucia@sierraverde.test | sí |

## 8. Correo y DNS publicado

```
; Registros que A debe publicar en el DNS interno de sierraverde.test (generado por Ansible)
; La llave DKIM es estable entre reconstrucciones: se guarda en secrets\dkim\ fuera del repositorio.
mail.sierraverde.test.                     IN A     10.10.20.10
nas.sierraverde.test.               IN A     10.10.20.10
sierraverde.test.                   IN MX 10 mail.sierraverde.test.
sierraverde.test.                   IN TXT   "v=spf1 mx ip4:10.10.20.10 -all"
_dmarc.sierraverde.test.            IN TXT   "v=DMARC1; p=quarantine; rua=mailto:dmarc@sierraverde.test; adkim=s; aspf=s"
lab._domainkey.sierraverde.test. IN TXT ( "v=DKIM1; h=sha256; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA4lKt5SPx21EeNnUxoMvjSWJOnCaVGk1/sIB5N+WgQNK9gcbaTQIv/JHvpaqylyNRkCHUULep+TPxM2yIT/LPdzZiAFlq5+sKD62vFBJQuVkt/JEGzOzKqMVm3U2RmTc1vaD2hwLRyHju9eZu7/W0FsySYuem2XE2CaogJ2Vt2P0YpLqFEX" "nMzNJ5PrtGTOpi48N9Tn9J2Cl2arWmmKLU2pb5HjRe+oGG6h7jL2D52j131pJ3A40cVTjFUGkkcBb6wLayi3XKE4ksvDuLZW4iZ9IVfm/q4Gq/6c0D3xFsvIpN7uqc5JBG2yR/O44NG6faJIQuhp05NepyXdoV4vbw7wIDAQAB" )
```

- Postfix: `mail.sierraverde.test`, destino `$mydomain, $myhostname, cot-mail01, localhost`, redes permitidas `127.0.0.0/8 [::1]/128 10.10.0.0/16 192.168.1.0/24`
- Milter DKIM: `inet:localhost:8891`; selector `lab`; llave RSA 2048 bit
- IMAP: Dovecot 2.4.1-4, Maildir en `~/Maildir`

## 9. Respaldos

| Elemento | Valor |
|---|---|
| Programación | `OnCalendar=*-*-* 02:00:00 ` (persistente) |
| Próxima ejecución | Sun 2026-12-13 02:03:40 |
| Destino 1 (NAS/RAID) | `/srv/nas/administracion/respaldos` |
| Destino 2 (nube) | PENDIENTE: credenciales de la nube (C) |
| Retención NAS | 14 días |
| Último respaldo | trazabilidad-20261212-153537.sql.gz |

## 10. Monitoreo

```
Server=10.10.40.10
ServerActive=10.10.40.10
Hostname=cot-mail01
HostMetadata=sierraverde linux coatepec
ListenIP=10.10.20.10,127.0.0.1
UserParameter=nexo.raid.degraded,grep -c '_' /proc/mdstat
UserParameter=nexo.backup.age,echo $(( $(date +%s) - $(cat /var/lib/nexo/ultimo-respaldo 2>/dev/null || echo 0) ))
```

## 11. Código que define esta sede

| Capa | Archivo |
|---|---|
| Aprovisionamiento (VM, discos, NICs) | `sedes/coatepec/lib/vbox.psm1`, `sedes/coatepec/sede.ps1`, `crear.ps1`, `destruir.ps1` |
| Configuración | `sedes/coatepec/ansible/site.yml` → roles `common, network, raid, nas, mail, dns_lab, db_lab, backup, monitoring` |
| Variables no secretas | `config/nexo.yml` (sede `coatepec`) y `sedes/coatepec/ansible/group_vars/all.yml` |
| Secretos | `secrets/coatepec/coatepec.env` y `secrets/coatepec/dkim/lab.private` (ignorados por git) |
| Verificación | `tests/validar-coatepec.sh`, `sedes/coatepec/scripts/test-cliente-linux.sh`, `sede.ps1 windows-test` |

## 12. Última verificación

- Verificación funcional: `evidencias/coatepec/verify-20261212-153534.log` — RESULTADO: 0 falla(s)
- Simulacro (destruir y reconstruir): `evidencias/coatepec/simulacro-rto-20261212-153236.log` — RTO MEDIDO (destruccion -> servicio verificado): 3.0 min