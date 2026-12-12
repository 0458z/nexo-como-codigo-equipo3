# Sede Coatepec — Integrante B (Roberto Pérez de la Garza)
Pendiente: `ansible/coatepec.yml` (correo con SPF/DKIM/DMARC, RAID/NAS, respaldos).
Para activarla: `habilitada: true` en `config/nexo.yml`. El registro DKIM se publica agregándolo a
`dns_txt_extra` en `config/nexo.yml`; el DNS de Xalapa lo sirve en la siguiente ejecución.
Cliente OIDC para webmail ya creado en Keycloak: `webmail` (secreto `cliente_webmail_secret`).

Guía completa: [`docs/equipo/GUIA-INTEGRANTE-B-ROBERTO.md`](../../docs/equipo/GUIA-INTEGRANTE-B-ROBERTO.md)
