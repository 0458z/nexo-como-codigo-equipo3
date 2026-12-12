# ADR-006 · Correo de sierraverde.test: Postfix + Dovecot + OpenDKIM instalados con Ansible

- **Estado:** Aceptado · **Responsable:** Roberto Pérez de la Garza, Integrante B (Coatepec) · **Fecha:** 2026-12-12

## Contexto
Coatepec aloja el correo del dominio `sierraverde.test` (U3): envío y recepción entre buzones, con **SPF, DKIM y
DMARC configurados por código**. El mismo servidor es el relay SMTP de las alertas de Zabbix del Integrante C. La VM
`cot-mail01` tiene 2 GB de RAM y comparte esa memoria con el NAS, el RAID y los respaldos. El simulacro del profesor
puede destruir la VM, así que la reconstrucción debe ser automática y la firma DKIM debe seguir siendo válida.

## Opciones consideradas
| Criterio | Postfix + Dovecot + OpenDKIM (paquetes Debian) | docker-mailserver | Mailcow |
|---|---|---|---|
| RAM aproximada | ~150 MB | ~500 MB (ClamAV/Rspamd desactivables) | 4–6 GB (no cabe) |
| Control de SPF/DKIM/DMARC por código | Total: plantillas Jinja en el rol `mail` | Por variables y scripts del contenedor | Desde su interfaz web |
| Idempotencia con Ansible | Nativa (archivos de configuración) | Media (estado dentro de volúmenes) | Baja |
| Explicable en la defensa | Alta: cada archivo se ve y se prueba | Media | Baja (muchas piezas) |
| Llave DKIM estable entre reconstrucciones | Sí (se guarda en `secrets/coatepec/dkim/`) | Sí, con volumen | Sí, con respaldo |

## Decisión
**Postfix** (SMTP) + **Dovecot 2.4** (IMAP, buzones Maildir) + **OpenDKIM** (firma con selector `lab`, RSA 2048),
instalados y configurados por el rol `mail` de `sedes/coatepec/ansible`. SPF (`v=spf1 mx -all`) y DMARC
(`p=quarantine`, alineación estricta) los publica el DNS de Xalapa. La llave **pública** DKIM está en
`config/nexo.yml` → `dns_txt_extra` y la **privada** en `secrets/coatepec/dkim/lab.private` (ignorada por git). La
primera construcción la genera y la guarda; las reconstrucciones la reutilizan, así que el registro DNS no cambia.
Postfix acepta relay sin autenticación solo desde `10.10.0.0/16`, para las alertas de Zabbix.

## Consecuencias aceptadas
- Sin antispam ni antivirus: es correo interno de laboratorio y no se expone a internet.
- Sin TLS en SMTP/IMAP dentro del laboratorio (red 10.10.0.0/16); se agregaría con una CA interna.
- Los buzones son usuarios locales (`ana`, `pedro`, `lucia`); el LDAP de Xalapa queda como mejora.
- Si se pierde `lab.private`, se genera otra llave y hay que actualizar `dns_txt_extra`.

## Fuentes
- Postfix: https://www.postfix.org/documentation.html · Dovecot 2.4: https://doc.dovecot.org/
- OpenDKIM: http://www.opendkim.org/opendkim-README · RFC 7208 (SPF), RFC 6376 (DKIM), RFC 7489 (DMARC)

---
**Firmado:** Roberto Pérez de la Garza — Integrante B (Sede Coatepec), responsable de la capa · Equipo 3 · 2026-12-12
