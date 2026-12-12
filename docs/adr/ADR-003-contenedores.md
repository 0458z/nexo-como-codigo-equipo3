# ADR-003 · Capa de contenedores: Docker Engine (paquete de Debian)

- **Estado:** Aceptado · **Responsable:** Mario Gabriel Ocaña, Integrante A · **Fecha:** 2026-12-10

## Contexto
Al menos tres servicios deben correr en contenedores. La sede Xalapa aloja directorio, proveedor
de identidad, DNS y la intranet de prueba del SSO.

## Opciones consideradas
| Criterio | Docker Engine + módulos Ansible | Podman | k3s |
|---|---|---|---|
| Paquete en Debian 13 | `docker.io` | `podman` | Script externo |
| Gestión idempotente desde Ansible | `community.docker.docker_container` | `containers.podman` | `kubernetes.core` |
| Consumo de RAM | Bajo | Bajo | Alto (control plane) |
| Imágenes oficiales (Keycloak, BIND, OpenLDAP) | Sí | Sí | Sí |

## Decisión
**Docker Engine** de Debian, gestionado contenedor por contenedor con `community.docker` (sin
Compose, para que Ansible detecte y corrija la deriva de cada contenedor).

| Servicio | Contenedor | Imagen | Persistencia |
|---|---|---|---|
| DNS interno | `nexo-dns` | `internetsystemsconsortium/bind9:9.20` | Zonas generadas por Ansible |
| Directorio | `nexo-ldap` | `osixia/openldap:1.5.0` | Volúmenes `nexo-ldap-datos`, `nexo-ldap-config` |
| Proveedor de identidad | `nexo-keycloak` | `quay.io/keycloak/keycloak:26.4` | Base de datos en `nexo-keycloak-db` |
| BD de identidad | `nexo-keycloak-db` | `postgres:17-alpine` | Volumen `nexo-keycloak-db` |
| Intranet (2º servicio SSO) | `nexo-intranet-sso` + `nexo-intranet-app` | `oauth2-proxy:v7.7.1` + `traefik/whoami` | Sin estado |

**No se contenedoriza** el sistema base (SSH, chrony, IP de sede): son parte del nodo.

## Consecuencias aceptadas
- `osixia/openldap` ya no recibe actualizaciones; se mitiga fijando la versión y limitando
  `nofile`. Alternativa futura: imagen propia con `slapd` de Debian.
- Los volúmenes deben respaldarse (política de respaldos del Integrante B).

## Fuentes
- https://www.keycloak.org/server/containers · https://hub.docker.com/r/internetsystemsconsortium/bind9
- https://github.com/osixia/docker-openldap

---
**Firmado:** Mario Gabriel Ocaña — Integrante A (Sede Xalapa), responsable de la capa · Equipo 3 · 2026-12-10
