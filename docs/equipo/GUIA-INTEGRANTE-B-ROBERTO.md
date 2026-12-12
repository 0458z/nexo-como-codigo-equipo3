# Guía del Integrante B — Roberto Pérez de la Garza (Sede Coatepec)

**Responsabilidad (PDF, sección 5):** correo electrónico, almacenamiento RAID/NAS y política de respaldos.
**Interlocutor del caso:** Sr. Iván Mendoza · **VM:** `cot-mail01` · **IP:** 10.10.20.10/16 (puente) · **Rama:** `sede/coatepec`

Lo que ya existe y puedes usar: el repositorio base, el punto de entrada `nexo.ps1`, el DNS interno, el directorio LDAP y Keycloak de Xalapa (Mario). Tu sede ya está declarada en `config/nexo.yml` con `habilitada: false`.

## 1. Lo que el PDF te pide (alcance obligatorio)

### U3 — Correo electrónico

| Requisito | Evidencia que debes entregar |
| --- | --- |
| Servidor de correo para `sierraverde.test` | Envío y recepción entre dos buzones |
| SPF, DKIM y DMARC **configurados por código** | Encabezados de un correo con `dkim=pass` |

### U4 — Almacenamiento

| Requisito | Evidencia que debes entregar |
| --- | --- |
| RAID por software sobre discos virtuales | Estado del arreglo (`cat /proc/mdstat`, `mdadm --detail`) |
| Recurso compartido NAS accesible desde un cliente **Linux** y uno **Windows** | Montaje desde ambos clientes (el Windows es `cor-win01` de Cristóbal) |
| Cuotas o permisos por área | Prueba de que un área no puede escribir en otra / cuota alcanzada |
| Respaldo automático de la BD de trazabilidad hacia el NAS **y** hacia almacenamiento de objetos en la nube | Un respaldo **restaurado con éxito** |

### Además
- Las **alertas de monitoreo** de Cristóbal se envían por **tu** correo (U1): necesita un relay SMTP y un buzón destino.
- **ADR** de tus decisiones (por ejemplo, servidor de correo y solución NAS/RAID), con mínimo dos opciones comparadas, firmado por ti.
- **Runbook** de tus componentes (cómo detectar la falla, cómo reconstruir, RTO medido). El simulacro puede elegir «la VM de Coatepec» o «un disco del arreglo RAID».

## 2. Plan de trabajo sugerido (un commit por paso)

| # | Paso | Archivos | Commit sugerido |
| --- | --- | --- | --- |
| 1 | Crear tu rama y activar la sede (`habilitada: true`, revisar RAM y puertos) | `config/nexo.yml` | `[B] infra: habilita la sede Coatepec` |
| 2 | Playbook de la sede con el rol `comun` (usuario `zeta`, IP de sede, hostname) | `ansible/coatepec.yml` | `[B] infra: playbook base de Coatepec` |
| 3 | Discos virtuales extra y RAID por software (mdadm) | `Vagrantfile` (bloque de discos de Coatepec), `ansible/roles/raid/` | `[B] almacenamiento: RAID 1/5 con mdadm sobre discos virtuales` |
| 4 | NAS: Samba (Windows) + NFS o Samba (Linux), carpetas por área con permisos o cuotas | `ansible/roles/nas/` | `[B] almacenamiento: NAS con recursos por área` |
| 5 | Correo: Postfix + Dovecot (o Mailcow/docker-mailserver), buzones de prueba | `ansible/roles/correo/` | `[B] correo: servidor para sierraverde.test` |
| 6 | DKIM, SPF y DMARC por código; publicar el DKIM en el DNS de Xalapa | `ansible/roles/correo/`, `config/nexo.yml` → `dns_txt_extra` | `[B] correo: DKIM y publicación en el DNS interno` |
| 7 | Webmail (Roundcube) con SSO opcional vía Keycloak (cliente `webmail` ya creado) | `ansible/roles/webmail/` | `[B] correo: Roundcube con inicio de sesión único` |
| 8 | Respaldo automático de la BD de trazabilidad a NAS y a la nube (cron/systemd timer) + script de restauración | `ansible/roles/respaldos/` | `[B] respaldos: BD de trazabilidad a NAS y nube` |
| 9 | Pruebas de aceptación | `tests/validar-coatepec.sh` | `[B] pruebas: validación de Coatepec` |
| 10 | ADR, runbook y documentación de tu parte | `docs/adr/`, `docs/documentacion/02-integrante-b-coatepec.md` | `[B] docs: documentación de la Parte B` |

Para que el DNS publique tu DKIM, agrega en `config/nexo.yml`:

```yaml
dns_txt_extra:
  - { nombre: "mail._domainkey", tipo: TXT, valor: "\"v=DKIM1; k=rsa; p=TU_LLAVE_PUBLICA\"" }
```

La llave **pública** sí puede ir en el repositorio; la **privada** de DKIM no (genérala en la VM con el código o guárdala en `secrets/`).

## 3. Datos de integración que debes usar

| Para qué | Valor |
| --- | --- |
| Dominio | `sierraverde.test` (MX → `mail.sierraverde.test` → `cot-mail01`) |
| DNS de tu VM | 10.10.10.10 |
| SPF y DMARC | Ya publicados por Xalapa: `v=spf1 mx -all`, `v=DMARC1; p=quarantine; adkim=s; aspf=s` |
| NAS | `nas.sierraverde.test` → 10.10.20.20 (si el NAS vive en la misma VM, cambia el registro a 10.10.20.10 en `config/nexo.yml` → `dns_servicios`) |
| Usuarios desde el directorio (opcional, recomendado) | `ldap://10.10.10.10:389`, base `dc=sierraverde,dc=test`, bind `cn=readonly,dc=sierraverde,dc=test` (contraseña en `secretos.yml` → `ldap_readonly_password`); correo = atributo `mail`; grupo `grp-correo` |
| Áreas para permisos del NAS | Grupos LDAP `grp-ti`, `grp-trazabilidad`, `grp-correo`, `grp-monitoreo` o una OU por sede |
| Webmail con SSO | Cliente OIDC `webmail`, secreto `cliente_webmail_secret`, emisor `http://10.10.10.10:8080/realms/sierraverde` |
| Usuario de las VM | `zeta` (contraseña en `secretos.yml`) |

## 4. Tu documentación

Copia `docs/documentacion/PLANTILLA-parte.md` como `docs/documentacion/02-integrante-b-coatepec.md`, cambia todas las `X` por `B` y sigue `UNIR-DOCUMENTACIONES.md`. Usa `01-integrante-a-xalapa.md` como ejemplo del nivel de detalle.

## 5. Entregables del equipo en los que participas

| Entregable (PDF, sección 7) | Tu aporte |
| --- | --- |
| README reproducible | Requisitos y comandos de Coatepec |
| Diagrama final | Bloque de Coatepec: correo, NAS, flujo de respaldos |
| ADR por capa | ADR de correo y de almacenamiento |
| Ficha as-built | Sección B.9 |
| Runbook con RTO medido | Sección B.10 (incluye «disco RAID dañado») |
| Video completo | La construcción de Coatepec dentro del video del equipo |
| Declaración de IA | Sección B.13 |
| Coevaluación | Individual y confidencial |

## 6. Hitos

| Hito | Qué debe estar listo de tu parte |
| --- | --- |
| H1 — Revisión de arquitectura | ADR y diagrama de Coatepec; rama creada |
| H2 — Despliegue parcial | `nexo.ps1 up` levanta Xalapa + Coatepec (el PDF pide al menos dos sedes) |
| H3 — Entrega final y defensa | Todo lo anterior + simulacro de recuperación de tu sede |
