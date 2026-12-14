# Evidencias — Nube (Integrante C, Cristóbal Pérez Sánchez)

Bitácoras de `nexo.ps1` en la laptop del integrante (Windows 11, VirtualBox 7.2.22, Vagrant 2.4.9,
Terraform 1.17.3) contra Azure for Students, 2026-12-12. Sin editar salvo los códigos de color de la
terminal. Revisadas: Terraform muestra los secretos como `(sensitive value)`; no hay contraseñas, SAS ni llaves.

| # | Evidencia que pide el PDF | Archivo | Resultado |
| --- | --- | --- | --- |
| 1 | U7 — El portal se despliega en la nube con HTTPS y conexión segura con el laboratorio | [`01-creacion-con-terraform.log`](01-creacion-con-terraform.log) | 9 recursos agregados; `url_portal = https://sierraverde-portal-eq3.chilecentral.cloudapp.azure.com`; túnel activado en hua-mon01 |
| 2 | Simulacro — Despliegue de la nube destruido y recuperado solo con el código | [`02-simulacro-destruccion-y-recuperacion.log`](02-simulacro-destruccion-y-recuperacion.log) | Destruido en 2 min 16 s (13 recursos; solo queda `nexo-respaldos-rg`); recreado en 3 min 33 s; portal y túnel activos a los **4 min 1 s** (ver 3) |
| 3 | Validación posterior al simulacro (incluye SSO del portal de Azure por el túnel y alta en Zabbix) | [`03-validacion-despues-del-simulacro.log`](03-validacion-despues-del-simulacro.log) | 25 + 9 + **28** en OK; momentos clave: VM arrancó 04:00:57 UTC, portal y túnel 04:03:27–29 UTC (reconstrucción iniciada 03:59:28 UTC) |
| 4 | U2 — Prueba de carga automatizada contra el portal | [`04-prueba-de-carga.log`](04-prueba-de-carga.log) y [`../carga/`](../carga/) | Capacidad 50 peticiones/s dentro del SLO; techo ≈ 88 peticiones/s; informe en `docs/informe-carga-portal.md` |
| 5 | URL pública funcional con HTTPS | `https://sierraverde-portal-eq3.chilecentral.cloudapp.azure.com/salud` → `{"bd":"ok","estado":"ok","sede":"Nube (Azure)"}` | Comprobado desde internet el 2026-12-12 |
| 6 | Diagrama de la conexión y reglas de red mínimas | [`../../docs/documentacion/img/arquitectura-cordoba-huatusco-nube.png`](../../docs/documentacion/img/arquitectura-cordoba-huatusco-nube.png) y sección C.4 | NSG: 80/443 y 51820/UDP desde internet; 22 solo desde la IP del operador |
| 7 | Evidencia de costos y destrucción al cierre | `05-destruccion-final.log` + captura de costos | **Pendiente: después de la defensa** con `nexo.ps1 destroy` (destruye también los respaldos) |

Hallazgos de Azure for Students resueltos en el código (región por política, tamaño disponible, MFA de la
UV, nombre del grupo por región, agente de Zabbix en Ubuntu 24.04, emisor de Keycloak): ver la sección C.11 de
`docs/documentacion/03-integrante-c-cordoba-huatusco.md`.
