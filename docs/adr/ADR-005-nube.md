# ADR-005 · Capa de nube pública: Azure for Students + Terraform (VM con Docker y WireGuard)

- **Estado:** Aceptado · **Responsable:** Cristóbal Pérez Sánchez, Integrante C (Córdoba / Huatusco / nube) · **Fecha:** 2026-12-12

## Contexto
El portal de trazabilidad (aplicación web + base de datos) debe publicarse en una nube pública con
**URL HTTPS**, conectado de forma segura con el laboratorio (VPN sitio-a-nube u alternativa
justificada). Además debe: ser creado y destruido por código, guardar los respaldos de la base de
datos (Parte B) en almacenamiento de objetos, ser monitoreado por Zabbix y obtener el inicio de
sesión de Keycloak (Xalapa, 10.10.10.10). Presupuesto: créditos educativos gratuitos.

## Opciones consideradas

**Proveedor**
| Criterio | Azure for Students | AWS Academy Learner Lab |
|---|---|---|
| Alta de la cuenta | Inmediata con el correo institucional, sin tarjeta | Requiere que el profesor cree un grupo e invite |
| Crédito | USD 100 por 12 meses | Crédito por grupo; sesiones que caducan (~4 h) |
| Credenciales para la IaC | `az login` (sesión del CLI) | Llaves temporales que cambian en cada sesión |
| Región cercana a México | South Central US (Texas) | us-east-1 (Virginia) |

**Herramienta de aprovisionamiento**
| Criterio | Terraform 1.17 | OpenTofu | Bicep |
|---|---|---|---|
| Declarativo / con estado | Sí / `tfstate` | Sí / `tfstate` | Sí / estado en Azure |
| Sirve también para otra nube | Sí | Sí | No (solo Azure) |
| Instalado y documentado para Azure | Sí (proveedor `azurerm`) | Mismo HCL y proveedores | Sí |
| Licencia | BSL 1.1 | MPL 2.0 (libre) | MIT |

**Cómputo y conexión con el laboratorio**
| Criterio | VM Linux + Docker + WireGuard | PaaS (App Service / Container Apps) + VPN Gateway |
|---|---|---|
| Túnel con el laboratorio | WireGuard en la propia VM (gratis) | VPN Gateway: se cobra por hora y tarda en crearse; los SKU VpnGw1-5 sin zonas ya no se pueden crear |
| Base de datos y respaldos de la Parte B por el túnel | Sí (PostgreSQL 17 en contenedor, 10.10.100.10:5432) | Requiere base administrada (costo extra) |
| HTTPS | Caddy + Let's Encrypt automático | Incluido |
| Mismo contenedor que en hua-mon01 | Sí (mismo `docker-compose.yml`) | Parcial |

## Decisión
- **Proveedor:** Azure for Students. **Región elegida por el código:** la suscripción solo permite
  algunas regiones (política *Allowed resource deployment regions*; con otra región Azure responde
  `RequestDisallowedByAzure`). `sedes/nube/sesion-azure.ps1` lee esa política, prefiere la región
  permitida más cercana a Veracruz (South Central US, México Central, Central US…) donde haya un
  tamaño de VM disponible, y la guarda en `secrets/nube-region.txt`; Keycloak la usa para aceptar la
  URL del portal.
- **Herramienta:** Terraform 1.17 (el código es HCL estándar: corre igual con OpenTofu si se prefiere
  la licencia libre). Dos raíces: `sedes/nube/respaldos/` (almacenamiento, separado para que
  sobreviva al simulacro) y `sedes/nube/infra/` (red, reglas, IP pública, VM).
- **Cómputo:** VM Ubuntu 24.04 configurada con cloud-init: portal + PostgreSQL 17 + Caddy en
  contenedores, agente de Zabbix, y restauración automática del último respaldo. Tamaño preferido
  `Standard_B1ms` (1 vCPU, 2 GiB); si la suscripción no lo ofrece en la región, el código toma el
  siguiente de una lista de tamaños x64 baratos (B2als_v2, B2as_v2, B2ls_v2, B2s_v2, D2als_v5…) y lo
  guarda en `secrets/nube-tamano.txt`. Si Azure responde `SkuNotAvailable` (sin capacidad), `crear.ps1`
  anota la combinación en `secrets/nube-descartadas.txt` y prueba la siguiente (hasta 4 intentos).
- **Conexión segura (alternativa justificada a la VPN de Azure):** túnel **WireGuard** nube
  (10.10.250.1) ⇄ hua-mon01 (10.10.250.2). La nube enruta 10.10.0.0/18 por el túnel; hua-mon01 enruta
  hacia 10.10.100.0/24.
- **Reglas de red mínimas (NSG):** entrada solo 80/443 y UDP 51820 desde internet; 22 solo desde la
  IP pública de quien despliega; todo lo demás bloqueado. Recursos con etiquetas de costo.

## Costo estimado mensual (si se dejara encendido al acabarse los créditos)
| Recurso | USD/mes (aprox.) |
|---|---|
| VM Standard_B2als_v2 (Chile Central, 730 h; B1ms no se ofrece a la suscripción en las regiones permitidas) | 38.40 |
| IP pública estándar estática | 3.65 |
| Disco de sistema 30 GB (Standard HDD) | 1.50 |
| Almacenamiento de respaldos (LRS, < 1 GB) | < 0.10 |
| **Total** | **≈ 43.65** |

Referencia: con B1ms en South Central US serían ≈ 23.50 USD/mes. En el proyecto la nube vive solo
durante las pruebas y la defensa (unas 48 h ≈ 0.0526 USD/h × 48 ≈ 2.50 USD de VM), por lo que el gasto
real es de unos pocos dólares del crédito educativo. Al cierre se destruye con `.\nexo.ps1 destroy`.

## Latencia y región
Preferida: South Central US (latencia típica 40-70 ms desde Veracruz). En la suscripción del equipo la
política de Azure for Students solo permite **belgiumcentral, brazilsouth, swedencentral, chilecentral y
francecentral**, así que el código eligió **Brazil South** (São Paulo, la más cercana de esas; latencia
aproximada 130-170 ms), suficiente para un portal web de consulta. Los respaldos quedan en la misma
región y no se mueven aunque el portal cambie de región (`ignore_changes` en su grupo de recursos).

## Riesgo de dependencia del proveedor
Bajo-moderado: el código de Terraform usa el proveedor `azurerm`, pero la aplicación es un
contenedor con `docker-compose`, cloud-init es estándar, y Caddy y WireGuard funcionan en cualquier
VM Linux. Migrar a otra nube implica reescribir ~200 líneas de Terraform, no la aplicación.

## Consecuencias aceptadas
- El estado de Terraform (`*.tfstate`) es local (ignorado por git): la nube la crea y destruye el
  Integrante C; mejora futura: estado remoto en una cuenta de almacenamiento.
- Los secretos se leen de `secrets/secretos.yml` y viajan en el `custom_data` de la VM (visible solo
  para el dueño de la suscripción) y en el estado de Terraform.
- Si se recrea la VM cambia su IP pública: Terraform regenera la configuración del túnel y
  `nexo.ps1 up -Sede nube` reaprovisiona hua-mon01 para actualizarlo.
- El inicio de sesión necesita que el navegador alcance Keycloak (desde la laptop con Xalapa:
  `http://localhost:8080`; en la red del laboratorio: `10.10.10.10:8080`).
  Como Keycloak no tiene un nombre fijo, firma el token con la dirección que usó el navegador; el portal
  acepta los dos nombres del mismo Keycloak (interno y del navegador) y rechaza cualquier otro emisor.
- Cada VM nueva pide su certificado HTTPS a Let's Encrypt; el límite es 5 por semana para el mismo
  nombre, así que la nube no se recrea sin necesidad (Caddy recurre a ZeroSSL si se agotara).
- Medido el 2026-12-12: destruir el portal tarda 2 min 16 s y recuperarlo 4 min 1 s; capacidad de
  50 peticiones/s dentro del SLO (`docs/informe-carga-portal.md`).

## Fuentes
- Azure for Students (FAQ): https://azure.microsoft.com/free/free-account-students-faq/
- Proveedor azurerm: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
- Precios de VM por región: https://www.azurespeed.com/AzureVmPricing/Regions/southcentralus
- VPN Gateway, consolidación de SKU: https://learn.microsoft.com/azure/vpn-gateway/gateway-sku-consolidation
- WireGuard: https://www.wireguard.com/ · Caddy (HTTPS automático): https://caddyserver.com/docs/automatic-https
- Proveedor de llaves WireGuard para Terraform: https://registry.terraform.io/providers/OJFord/wireguard/latest/docs

---
**Firmado:** Cristóbal Pérez Sánchez — Integrante C (Córdoba / Huatusco / nube), responsable de la capa · Equipo 3 · 2026-12-12
