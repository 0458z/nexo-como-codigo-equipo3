# Evidencia U5 — Inicio de sesión único en el navegador (intranet de Xalapa)

**Fecha:** 2026-12-10 · **Usuario de prueba:** `zeta` (creado por código en `ansible/vars/directorio.yml`) · **Navegador:** Microsoft Edge en el anfitrión · **URL:** http://localhost:4180

Flujo: la intranet (oauth2-proxy) redirige a Keycloak → `zeta` inicia sesión con su contraseña del directorio LDAP → regresa a la intranet. La aplicación recibe la identidad en estas cabeceras (la línea `Cookie` de la sesión se omitió a propósito):

```text
Name: intranet-xalapa
GET / HTTP/1.1
Host: localhost:4180
X-Forwarded-Email: zeta@sierraverde.test
X-Forwarded-Groups: grp-correo,grp-intranet,grp-monitoreo,grp-ti,grp-trazabilidad,role:offline_access,role:uma_authorization,role:default-roles-sierraverde,role:account:manage-account,role:account:manage-account-links,role:account:view-profile
X-Forwarded-Preferred-Username: zeta
X-Forwarded-User: 4be83402-72c3-4f46-b639-43313704440f
```

Lo que demuestra:

| Cabecera | Significado |
| --- | --- |
| `X-Forwarded-Preferred-Username: zeta` | Keycloak autenticó al usuario del directorio LDAP |
| `X-Forwarded-Email` | El correo viene del atributo `mail` de LDAP |
| `X-Forwarded-Groups` | Los grupos de `ou=Grupos` llegan en el token; el acceso se concedió por pertenecer a `grp-intranet` |

El segundo servicio es el portal de trazabilidad (cliente `portal-trazabilidad`): `tests/validar-xalapa.sh` comprueba que `zeta` obtiene token en ambos clientes (bitácora `02-validacion-25-de-25.log`). Cuando el Integrante C despliegue el portal, se agregará aquí la captura del inicio de sesión en él.
