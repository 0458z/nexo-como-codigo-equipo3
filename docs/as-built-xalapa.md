# Ficha técnica *as-built* — Sede Xalapa (`xal-idm01`)

Generada a partir de `config/nexo.yml`, `ansible/` y las bitácoras de `logs/` del 2026-12-10.

## Identificación
| Campo | Valor |
|---|---|
| Sede / responsable | Xalapa (corporativo) / Integrante A |
| Interlocutor | Ing. Renata Solís (Directora de TI) |
| Nombre de VM (VirtualBox) | `NEXO-XAL-IDM01` (grupo `/NEXO`) |
| Hostname / FQDN | `xal-idm01` / `xal-idm01.sierraverde.test` |
| Sistema operativo | Debian GNU/Linux 13 (trixie), caja `bento/debian-13` v202510.26.0 |
| vCPU / RAM / disco | 2 / 2560 MB / 64 GB dinámico |
| Hipervisor | VirtualBox 7.2.8 sobre Windows 11 Pro (Hyper-V activo) |
| Usuario administrativo | `zeta` (sudo); contraseña en `secrets/secretos.yml` |

## Red
| Adaptador | Modo | Dirección |
|---|---|---|
| eth0 | NAT (gestión Vagrant) | 10.0.2.15/24 |
| eth1 | **Puente** sobre `Hyper-V Virtual Ethernet Adapter #2` (MAC 08:00:27:A0:10:0A) | 192.168.1.252/24 (DHCP LAN) + **10.10.10.10/16** (plan NEXO) |

## Servicios (contenedores Docker)
| Contenedor | Imagen | Puerto(s) | Volumen |
|---|---|---|---|
| nexo-dns | internetsystemsconsortium/bind9:9.20 | 53/udp, 53/tcp | zonas en `/opt/nexo/dns` |
| nexo-ldap | osixia/openldap:1.5.0 | 389 | nexo-ldap-datos, nexo-ldap-config |
| nexo-keycloak-db | postgres:17-alpine | interno | nexo-keycloak-db |
| nexo-keycloak | quay.io/keycloak/keycloak:26.4 | 8080, 127.0.0.1:9000 | (BD) |
| nexo-intranet-sso | quay.io/oauth2-proxy/oauth2-proxy:v7.7.1 | 4180 | — |
| nexo-intranet-app | traefik/whoami:v1.10.3 | 127.0.0.1:8081 | — |

## Directorio `dc=sierraverde,dc=test`
- OU por sede: `Xalapa`, `Coatepec`, `Cordoba`, `Huatusco` → cada una con `Usuarios` y `Equipos`.
- OU globales: `Grupos` (grp-ti, grp-trazabilidad, grp-intranet, grp-correo, grp-monitoreo), `Servicios`.
- Usuarios de prueba: zeta, rsolis, imendoza, turibe, preyes.

## Identidad (Keycloak, realm `sierraverde`)
- Federación LDAP `ldap-sierraverde` (READ_ONLY, bind `cn=readonly`), mapeos: username, email, nombre, apellido, grupos, sede.
- Clientes OIDC: `portal-trazabilidad` (C), `intranet-xalapa` (A), `webmail` (B); ámbito `groups` por defecto en los tres (lo requiere oauth2-proxy).

## Tiempos medidos (equipo de referencia: i5-8350U, 16 GB, internet doméstico)
| Operación | Comando | Tiempo |
|---|---|---|
| Construcción desde cero (caja ya descargada) | `nexo.ps1 up` | 35 min 39 s (dominado por la descarga de paquetes e imágenes; con caché local ≈ 10 min) |
| Destrucción | `nexo.ps1 destroy` | 14 s |
| Pruebas de aceptación (25) | `nexo.ps1 validar` | 15 s — 25/25 OK |
| Segunda ejecución (idempotencia) | `nexo.ps1 idempotencia` | 1 min 15 s — `changed=0` |
| Simulacro: contenedor Keycloak destruido | `nexo.ps1 provision` | **2 min 28 s** (solo se recreó Keycloak; datos intactos) + validación 24/24 en 15 s |
