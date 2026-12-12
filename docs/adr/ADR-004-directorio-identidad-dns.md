# ADR-004 · Directorio, proveedor de identidad y DNS interno

- **Estado:** Aceptado · **Responsable:** Mario Gabriel Ocaña, Integrante A (Xalapa) · **Fecha:** 2026-12-10

## Contexto
Se requiere un directorio con OU por sede y un proveedor de identidad que dé inicio de sesión único
(SSO) al portal de trazabilidad y al menos a otro servicio; además un DNS interno para
`sierraverde.test` que publique los registros de correo (MX, SPF, DMARC, DKIM).

## Opciones consideradas
| Criterio | OpenLDAP + Keycloak | Active Directory (WS 2025) + AD FS | FreeIPA | Samba AD + Keycloak |
|---|---|---|---|---|
| Contenedorizable | Sí | No | Difícil | Parcial |
| Automatización desde Linux | Alta (módulos LDAP/Keycloak) | Media (WinRM/DSC) | Media | Media |
| OIDC/SAML para web | Keycloak (ambos) | AD FS (pesado) | Sí (limitado) | Keycloak |
| RAM | ~1.2 GB | >4 GB | ~2 GB | ~1.5 GB |
| Licencia | Libre | Evaluación 180 días | Libre | Libre |

## Decisión
- **OpenLDAP** como directorio (`dc=sierraverde,dc=test`), con `ou=Xalapa|Coatepec|Cordoba|Huatusco`
  y dentro `ou=Usuarios` y `ou=Equipos`; `ou=Grupos` y `ou=Servicios` globales. Usuarios y grupos
  definidos en `ansible/vars/directorio.yml`.
- **Keycloak 26** como proveedor de identidad: realm `sierraverde`, federación LDAP en **solo
  lectura** con cuenta `cn=readonly`, mapeo de grupos y del atributo `l` (sede). Clientes OIDC:
  `portal-trazabilidad` (C), `intranet-xalapa` (A) y `webmail` (B).
- **BIND 9** como DNS autoritativo de `sierraverde.test` y de la inversa `10.10.in-addr.arpa`,
  recursivo solo para redes confiables. Las zonas se generan desde `config/nexo.yml`.

## Respuesta a "si se cae el proveedor de identidad, ¿quién entra a qué?"
Las sesiones activas siguen vigentes hasta su expiración; no se pueden iniciar sesiones nuevas
en el portal, la intranet ni el webmail. El directorio sigue disponible, así que el acceso
administrativo por SSH a las VM (cuenta local) no se pierde. Keycloak se recupera con
`nexo.ps1 provision`; su configuración está en código y sus datos en un volumen respaldable.

## Consecuencias aceptadas
- El nodo Windows no se une a un dominio AD; si se requiere, se usará autenticación LDAP.
- `ssl_required: none` en el realm solo para el laboratorio; el portal en nube usa HTTPS.

## Fuentes
- https://www.keycloak.org/docs/latest/server_admin/#_ldap · https://www.openldap.org/doc/admin26/
- https://bind9.readthedocs.io/

---
**Firmado:** Mario Gabriel Ocaña — Integrante A (Sede Xalapa), responsable de la capa · Equipo 3 · 2026-12-10
