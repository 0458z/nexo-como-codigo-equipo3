# Plan de direccionamiento y nombres — 10.10.0.0/16

Fuente de verdad: `config/nexo.yml` (las zonas DNS se generan de ahí).

| Red | Sede | Responsable | Uso |
|---|---|---|---|
| 10.10.10.0/24 | Xalapa (corporativo) | Integrante A | Identidad, directorio, DNS |
| 10.10.20.0/24 | Coatepec | Integrante B | Correo, NAS, respaldos |
| 10.10.30.0/24 | Córdoba | Integrante C | Windows Server 2025 |
| 10.10.40.0/24 | Huatusco | Integrante C | Monitoreo |
| 10.10.100.0/24 | Nube (lado VPN) | Integrante C | Portal de trazabilidad |

Todas las VM usan máscara /16 en su interfaz puente, así que se alcanzan entre sí en capa 2 sin
router (laboratorio plano). Convención de nombres: `<sede3>-<función><nn>`.

| Host | IP | MAC puente | Función |
|---|---|---|---|
| xal-idm01 | 10.10.10.10 | 08:00:27:A0:10:0A | LDAP, Keycloak, DNS, intranet |
| cot-mail01 | 10.10.20.10 | 08:00:27:A0:20:0A | Correo (B) |
| nas | 10.10.20.20 | — | NAS (B) |
| cor-win01 | 10.10.30.10 | 08:00:27:A0:30:0A | Windows Server 2025 (C) |
| hua-mon01 | 10.10.40.10 | 08:00:27:A0:40:0A | Monitoreo (C) |
| portal | 10.10.100.10 | — | Portal en nube vía VPN (C) |

## Adaptadores de red de cada VM
| Adaptador | Modo | Uso |
|---|---|---|
| 1 | NAT | Canal de gestión que Vagrant exige (SSH en 127.0.0.1:2222). Sin servicios. |
| 2 | **Puente** sobre `Hyper-V Virtual Ethernet Adapter #2` (LAN 192.168.1.0/24) | Red de servicios: recibe IP de la LAN por DHCP **y** la IP del plan 10.10.x.x/16 |

## Puertos publicados en el anfitrión (127.0.0.1) para la demo
| Anfitrión | VM xal-idm01 | Servicio |
|---|---|---|
| 8080 | 8080 | Keycloak (consola: http://localhost:8080) |
| 4180 | 4180 | Intranet con SSO (http://localhost:4180) |
| 1389 | 389 | LDAP |
| 1053 | 53 (tcp) | DNS |
