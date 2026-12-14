<!-- PARTE: C | SEDE: Córdoba, Huatusco y nube | RESPONSABLE: Cristóbal Pérez Sánchez | VERSION: 1.0 | FECHA: 2026-12-13 -->
# Parte C — Sedes Córdoba y Huatusco, y nube (Integrante C)

> **Responsabilidad:** hipervisor y VM por código, nodo Windows Server 2025, monitoreo con registro
> automático de todos los nodos y alertas, portal de trazabilidad en contenedor y su despliegue en la nube
> con HTTPS y conexión segura con el laboratorio; prueba de carga y destrucción de la nube con el propio código.
> **Interlocutores del caso:** Ing. Tomás Uribe (Córdoba) y Sra. Paola Reyes (Huatusco).

## C.1 Datos generales

| Campo | Detalle |
| --- | --- |
| Rol | Integrante C — Cristóbal Pérez Sánchez |
| Sede del caso | Córdoba (`cor-win01`, 10.10.30.10), Huatusco (`hua-mon01`, 10.10.40.10) y nube (`nube-portal01`, 10.10.100.10) |
| Interlocutor | Ing. Tomás Uribe / Sra. Paola Reyes |
| Responsabilidad | Hipervisor, Windows Server 2025, monitoreo y alertas, portal en contenedor y en la nube |
| Unidades que cubre | U1 Monitoreo, U2 Rendimiento, U6 Virtualización, U7 Servicios en la nube, U8 Automatización |

## C.2 Resumen ejecutivo

Las tres piezas de la Parte C se crean, validan y destruyen **solo con el código del repositorio**:
dos VM en VirtualBox (Windows Server 2025 Core y Debian 13), una VM en Azure con el portal en HTTPS unida
al laboratorio por un túnel WireGuard, y un Zabbix que registra solos a todos los nodos.

| Indicador | Resultado medido (2026-12-12) |
| --- | --- |
| Construcción desde cero (Xalapa + Huatusco, caja descargada) | `nexo.ps1 up` → OK en 10 min 41 s |
| Alta de Córdoba (Windows Server 2025) en una ejecución posterior | `nexo.ps1 up` → OK en 6 min 16 s (`configurar.ps1`: `changed=9`) |
| Creación de la nube (13 recursos + túnel) | 3 min 33 s de Terraform; portal en línea a los 4 min 1 s |
| Pruebas de aceptación | Huatusco **28/28** (incluye 6 de la nube) · Córdoba **9/9** |
| Idempotencia (2ª ejecución) | `changed=0` en Huatusco y en Córdoba; Terraform `0 to add, 0 to change` |
| Monitoreo | 3 equipos registrados solos: `hua-mon01`, `cor-win01`, `nube-portal01` (todos en verde) |
| Simulacro de la nube | destruida en 2 min 16 s y recuperada en **4 min 1 s** sin intervención manual |
| Simulacro de Córdoba | VM destruida en 8 s y recuperada en **5 min 29 s** con 9/9 pruebas |
| Simulacro de Huatusco | VM destruida en 6 s y recuperada en **5 min 38 s** con 28/28 pruebas; Zabbix se reconfiguró solo y los agentes se volvieron a registrar |
| Prueba de carga | **50 peticiones/s** dentro del SLO (p95 177 ms, 0 errores); techo ≈ 88 peticiones/s con CPU al 100 % (visto en Zabbix) |
| Costo de la nube | ≈ 43.65 USD/mes si quedara encendida; ≈ 2.50 USD en los días del proyecto |

## C.3 Arquitectura y flujos

![Arquitectura de la Parte C](img/arquitectura-cordoba-huatusco-nube.png)

*Figura C.1 — Laptop anfitriona con las VM del laboratorio (red puente 10.10.0.0/16) y la nube de Azure
unida por WireGuard.*

Flujos principales:
1. **Consulta pública:** navegador → `https://sierraverde-portal-eq3.chilecentral.cloudapp.azure.com`
   → Caddy (certificado de Let's Encrypt) → portal → PostgreSQL 17.
2. **Inicio de sesión único:** el portal redirige a Keycloak (Parte A). El navegador habla con Keycloak en
   `localhost:8080`; el portal canjea el código y lee las llaves **por el túnel** (`10.10.10.10:8080`).
   Solo entra quien pertenece al grupo `grp-trazabilidad`.
3. **Monitoreo:** los agentes 2 de Zabbix de Córdoba, Huatusco y la nube se conectan al puerto 10051 de
   `hua-mon01` (la nube, por el túnel) y se registran solos por su `HostMetadata`.
4. **Alertas:** Zabbix envía correo por el SMTP de Coatepec (10.10.20.10:25) a `ana@sierraverde.test`.
5. **Respaldos (con la Parte B):** Coatepec saca `pg_dump` de la base de la nube por el túnel
   (10.10.100.10:5432, usuario de solo lectura `respaldo_ro`) y lo sube al almacenamiento de Azure con
   un SAS que solo permite leer, crear, escribir y listar. Al crearse, la VM de la nube **restaura sola**
   el respaldo más reciente.

## C.4 Red y direccionamiento de la sede

### C.4.1 Adaptadores de la VM

| Equipo | Adaptador | Modo | Dirección | Uso |
| --- | --- | --- | --- | --- |
| `cor-win01` | 1 | NAT (Vagrant) | 10.0.2.15 | WinRM para el aprovisionamiento |
| `cor-win01` | 2 (`NEXO-Sede`) | Puente, MAC 08:00:27:A0:30:0A | 10.10.30.10/16, DNS 10.10.10.10 | Red de las sedes |
| `hua-mon01` | eth0 | NAT (Vagrant) | 10.0.2.15 | SSH y salida a internet |
| `hua-mon01` | eth1 | Puente, MAC 08:00:27:A0:40:0A | 10.10.40.10/16 | Red de las sedes |
| `hua-mon01` | wg0 | WireGuard | 10.10.250.2/24 | Túnel hacia la nube (rutas 10.10.100.0/24 y 10.10.250.0/24) |
| `nube-portal01` | eth0 | VNet de Azure | 10.10.100.10/24 + IP pública estándar | Internet (80/443) |
| `nube-portal01` | wg0 | WireGuard (UDP 51820) | 10.10.250.1/24 | Túnel hacia el laboratorio (10.10.0.0/18) |

**Reglas de red mínimas en Azure (NSG):** 80 y 443/TCP y 51820/UDP desde internet; 22/TCP **solo desde
la IP pública de quien despliega** (Terraform la obtiene al momento). Todo lo demás se niega.

### C.4.2 Puertos publicados en el anfitrión (127.0.0.1)

| Anfitrión | VM | Servicio |
| --- | --- | --- |
| 8081 | `hua-mon01:8081` | Tablero de Zabbix |
| 8090 | `hua-mon01:8090` | Portal de trazabilidad (copia del laboratorio) |
| 55985 (automático) | `cor-win01:5985` | WinRM (lo usa Vagrant) |

## C.5 Servicios implementados

### C.5.1 Hipervisor y VM por código
VirtualBox 7.2 + Vagrant 2.4.9 (decisión del equipo, ADR-001). El `Vagrantfile` lee `config/nexo.yml`
(y `config/nexo.local.yml` por PC para el adaptador puente) y crea cada sede habilitada; las Linux se
configuran con Ansible dentro de la VM y la Windows con PowerShell por WinRM.

### C.5.2 Nodo Windows Server 2025 (Córdoba)
Caja `gusztavvargadr/windows-server-2025-standard-core` 2601.0.0 (la 2607.0.0 publica un archivo que no
existe). `sedes/cordoba/configurar.ps1` es idempotente e informa `changed=N`: zona horaria de México,
nombre `cor-win01`, NIC encontrada por su MAC y renombrada `NEXO-Sede`, IP 10.10.30.10/16, DNS de Xalapa
y sufijo `sierraverde.test`, reglas de firewall (ping y 10050) solo para 10.10.0.0/16 e instalación del
agente 2 de Zabbix 7.0.22 (MSI oficial) con su metadata de autorregistro.

### C.5.3 Monitoreo y alertas (Huatusco)
Zabbix 7.0 LTS en tres contenedores (PostgreSQL 16, servidor, web :8081). `configurar-zabbix.py` usa la
API (idempotente): cambia la contraseña de fábrica del Admin por la de `secretos.yml`, desactiva el equipo
de fábrica, crea el grupo «Sedes NEXO», importa plantillas, configura el correo (SMTP de Coatepec) y las
acciones de autorregistro:

| Palabra en `HostMetadata` | Plantilla |
| --- | --- |
| `sierraverde` | alta del equipo + grupo «Sedes NEXO» |
| `linux` | Linux by Zabbix agent active |
| `windows` | Windows by Zabbix agent active |
| `coatepec` | NEXO Sede (Parte B) |

### C.5.4 Portal de trazabilidad
Aplicación Flask (gunicorn, 3 procesos) + PostgreSQL 17 en contenedores. Consulta pública de un lote
(`/consulta/<código>`, `/api/consulta/<código>`), registro de lotes y etapas para usuarios autenticados,
`/salud` para el monitoreo. OIDC con PKCE S256, `state` y `nonce`; el `id_token` se valida con las llaves
de Keycloak (firma RS256, audiencia, emisor y reloj); CSRF en formularios; usuario de base de solo lectura
`respaldo_ro` para la Parte B. 16 pruebas automáticas (`python -m pytest -q`).

### C.5.5 Nube (Azure, Terraform)
Dos raíces de Terraform: `sedes/nube/respaldos` (cuenta de almacenamiento, contenedor y dos SAS) e
`sedes/nube/infra` (grupo, VNet, NSG, IP pública con nombre DNS, NIC, VM, llaves SSH y de WireGuard).
La VM se configura con **cloud-init**: Docker, el portal, Caddy (HTTPS automático), WireGuard, el agente 2
de Zabbix 7.0 (repositorio oficial) y la restauración del último respaldo. `crear.ps1`:
- comprueba la sesión de Azure y la verificación en dos pasos que exige la UV;
- **elige la región y el tamaño** que permite la suscripción (lee la política de Azure, prefiere la región
  más cercana con un tamaño disponible) y los guarda en `secrets/`;
- reintenta solo ante falta de capacidad o errores temporales de Azure.

`destruir.ps1` destruye el portal (simulacro) o todo, respaldos incluidos (`-Todo`, cierre del proyecto).

### C.5.6 Prueba de carga
k6 en un contenedor dentro de `hua-mon01`, por escalones de tasa de llegada, con resumen por escalón,
métricas de CPU de la VM y de Zabbix en la misma ventana. Informe completo:
[`docs/informe-carga-portal.md`](../informe-carga-portal.md).

## C.6 Código y automatización

| Archivo | Función |
| --- | --- |
| `nexo.ps1` (+ `1-crear.bat` … `9-destruir.bat`) | Punto de entrada único; con la Parte C agrega la nube a `up`/`destroy`, valida todas las VM encendidas, `carga` y `simulacro` |
| `6-carga.bat`, `7-simulacro-nube.bat`, `tools/simulacro/*.bat` | Prueba de carga y ensayos del simulacro con medición de RTO |
| `Vagrantfile` (bloque Windows) | WinRM, `boot_timeout`, aprovisionador `windows` con `sedes/cordoba/configurar.ps1` |
| `sedes/cordoba/configurar.ps1` | Configuración idempotente de Windows Server 2025 y su agente |
| `ansible/huatusco.yml` | Playbook de Huatusco (roles `comun`, `docker`, `zabbix_server`, `zabbix_agent`, `portal`, `tunel_nube`) |
| `ansible/roles/zabbix_server/` | Contenedores de Zabbix y `files/configurar-zabbix.py` (API) |
| `ansible/roles/zabbix_agent/` | Agente 2 en Linux con `HostMetadata` |
| `ansible/roles/portal/` | Construye y levanta el portal en el laboratorio |
| `ansible/roles/tunel_nube/` · `ruta_nube/` | Túnel WireGuard en Huatusco · ruta a la nube para otras sedes |
| `sedes/nube/portal/` | Código, Dockerfile, compose y pruebas del portal |
| `sedes/nube/respaldos/main.tf` · `infra/main.tf` | Terraform de la nube |
| `sedes/nube/infra/cloud-init.yaml.tftpl` | Configuración de la VM al arrancar |
| `sedes/nube/crear.ps1` · `destruir.ps1` · `sesion-azure.ps1` | Crear, destruir, sesión de Azure, región y tamaño |
| `tests/validar-cordoba.ps1` · `tests/validar-huatusco.sh` | Pruebas de aceptación (9 y 28) |
| `tests/carga/` | k6, resumen, métricas de Zabbix y gráficas |
| `tests/unitarias/test_configurar_zabbix.py` | 5 pruebas del configurador de Zabbix |

## C.7 Decisiones de arquitectura (ADR)

| ADR | Capa | Decisión | Alternativas descartadas | Por qué | Consecuencia aceptada |
| --- | --- | --- | --- | --- | --- |
| [ADR-005](../adr/ADR-005-nube.md) | Nube pública | Azure for Students + Terraform + VM con cloud-init + WireGuard | AWS Academy, App Service/contenedor administrado, VPN Gateway de Azure | Cuenta educativa propia, VM con IP fija para el túnel, WireGuard sin costo y en minutos | Región y tamaño los decide la política de la suscripción; certificados limitados a 5 por semana |
| [ADR-006](../adr/ADR-006-monitoreo.md) | Monitoreo | Zabbix 7.0 LTS en contenedores con autorregistro | Prometheus + Grafana, Nagios | Autorregistro nativo, agente oficial para Windows, alertas integradas, plantilla de la Parte B | `hua-mon01` es punto único del monitoreo; se reconstruye con el código |
| ADR-001 (equipo) | Aprovisionamiento | Vagrant + VirtualBox para el laboratorio; Terraform para la nube | Hyper-V, scripts de VBoxManage | Windows 11 Home sin Hyper-V; mismo flujo para Linux y Windows | Estado de Terraform local y fuera de git (`*.tfstate` ignorado) |

## C.8 Validación y evidencias

| Grupo | Pruebas | Qué comprueba |
| --- | --- | --- |
| Córdoba — Sistema | 3 | Windows Server 2025, nombre `cor-win01`, zona horaria |
| Córdoba — Red | 3 | IP 10.10.30.10/16 en `NEXO-Sede`, DNS de Xalapa, resolución interna |
| Córdoba — Monitoreo | 3 | Servicio del agente, metadata, conexión a 10.10.40.10:10051 |
| Huatusco — Red y contenedores | 6 | IP de la sede y los 5 contenedores |
| Huatusco — Zabbix | 8 | API, contraseña de fábrica inválida, Admin con secreto, puerto 10051, agente, correo, autorregistro, alta de `hua-mon01` |
| Huatusco — Portal | 6 | `/salud`, consulta pública, páginas protegidas, `respaldo_ro` lee y no escribe, **SSO con `zeta`** |
| Huatusco — Nube | 6 | Túnel activo, nube alcanzable, saludo WireGuard, base de la nube por el túnel, **SSO del portal de Azure por el túnel**, alta de `nube-portal01` en Zabbix |
| Huatusco — Integración | 2 + info | Keycloak alcanzable, redirección del portal a Keycloak, SMTP de Coatepec |

Evidencias (bitácoras sin editar): [`evidencias/cordoba/`](../../evidencias/cordoba/),
[`evidencias/huatusco/`](../../evidencias/huatusco/), [`evidencias/nube/`](../../evidencias/nube/) y
[`evidencias/carga/`](../../evidencias/carga/).

## C.9 Tiempos medidos y ficha as-built

### C.9.1 Ficha *as-built*

| Campo | Valor |
| --- | --- |
| Hipervisor | VirtualBox 7.2.22 + Vagrant 2.4.9 sobre Windows 11 Home (Ryzen 7 260, 16 GB, sin Hyper-V) |
| `cor-win01` | Windows Server 2025 Standard Evaluation Core (10.0.26100), 2 vCPU, 2048 MB; agente 2 de Zabbix 7.0.22 |
| `hua-mon01` | Debian 13 (trixie), 2 vCPU, 3072 MB; Docker; Zabbix 7.0.32; ansible-core 2.19 |
| Portal | Python 3.13 (Flask, gunicorn, PyJWT), PostgreSQL 17-alpine |
| `nube-portal01` | Azure Chile Central, `Standard_B2als_v2` (2 vCPU, 4 GiB), Ubuntu 24.04 LTS; Caddy 2; agente 2 de Zabbix 7.0 |
| Respaldos | Cuenta de almacenamiento en Brazil South, contenedor `respaldos-trazabilidad`, TLS 1.2, sin acceso público |
| Túnel | WireGuard 10.10.250.1 (nube) ⇄ 10.10.250.2 (Huatusco), UDP 51820, keepalive 25 s |
| Herramientas | Terraform 1.17.3 (azurerm 4.81), Azure CLI 2.94.1, k6 (contenedor) |

### C.9.2 Tiempos

| Operación | Comando | Tiempo | Resultado |
| --- | --- | --- | --- |
| Construcción Xalapa + Huatusco desde cero | `1-crear.bat` | 10 min 41 s | OK, `failed=0` |
| Alta de Córdoba | `1-crear.bat` | 6 min 16 s | OK, `changed=9` |
| Crear la nube completa | `nexo.ps1 up -Sede nube` | 3 min 33 s + 30 s de cloud-init restante | OK |
| Ejecución repetida completa | `1-crear.bat` | 6 min 4 s | `changed=0` en Huatusco y Córdoba (Terraform solo reemplazó la VM porque cambió su cloud-init) |
| Validación de todas las sedes | `2-validar.bat` | 49 s | 25 + 9 + 28 en OK |
| Destruir el portal de la nube | `nexo.ps1 destroy -Sede nube` | 2 min 16 s | 13 recursos destruidos; queda solo `nexo-respaldos-rg` |
| Prueba de carga | `6-carga.bat` | 6 min | Capacidad 50 peticiones/s |

## C.10 Runbook de recuperación

| Componente | Cómo se detecta | Cómo se reconstruye | RTO |
| --- | --- | --- | --- |
| Portal en la nube | Zabbix: `nube-portal01` sin datos; `/salud` sin respuesta | `nexo.ps1 up -Sede nube` | **4 min 1 s** (objetivo 10 min) |
| VM `hua-mon01` | Tablero de Zabbix no abre | `nexo.ps1 up -Sede huatusco` | **5 min 38 s** (objetivo 10 min) |
| VM `cor-win01` | Zabbix: `cor-win01` sin datos | `nexo.ps1 up -Sede cordoba` | **5 min 29 s** (objetivo 10 min) |
| Contenedores de Zabbix o del portal | `validar -Sede huatusco` | `nexo.ps1 provision -Sede huatusco` | < 3 min |
| Túnel WireGuard | Pruebas del túnel fallan | `nexo.ps1 provision -Sede huatusco` | < 3 min |

Detalle completo, comprobaciones y guion del simulacro: [`docs/runbook-cordoba-huatusco-nube.md`](../runbook-cordoba-huatusco-nube.md).

## C.11 Problemas encontrados y lecciones

| Problema | Causa | Corrección en el código |
| --- | --- | --- |
| La caja de Windows 2607.0.0 daba error 404 | El proveedor publicó un archivo inexistente | `box_version: "2601.0.0"` fijo en `config/nexo.yml` |
| Terraform: "multi-factor authentication has expired" | La UV exige MFA reciente para el token de Microsoft Graph | `sesion-azure.ps1` lo detecta y muestra `az login --scope https://graph.microsoft.com/.default` |
| `RequestDisallowedByAzure` en South Central US | La política de Azure for Students solo permite 5 regiones | `crear.ps1` lee la política y elige la región |
| `SkuNotAvailable` para B1ms | Ese tamaño no se ofrece a la suscripción en esas regiones | Lista de tamaños preferidos + reintento con otra combinación |
| Recursos recién creados respondían 404 | Azure "recordaba" la ubicación vieja de un grupo recreado con el mismo nombre | La región va en el nombre del grupo (`nexo-nube-<región>-rg`) |
| La VM de la nube no aparecía en Zabbix | Ubuntu 24.04 ya no trae `zabbix-agent2` | cloud-init lo instala del repositorio oficial de Zabbix 7.0 (`HostInterface` = IP del túnel) |
| "No se pudo completar el inicio de sesión con Keycloak" en la nube | Sin nombre fijo, Keycloak firma el token con la dirección que usó el navegador (`localhost:8080`), no con la interna | El portal acepta los dos nombres del mismo Keycloak y rechaza cualquier otro emisor (2 pruebas nuevas) |
| La primera validación tras recrear la nube fallaba | cloud-init aún no levantaba el túnel | `nexo.ps1` espera a que el portal responda por HTTPS; la prueba del túnel reintenta 2 min |
| `up -Sede nube` no activaba el túnel en Huatusco | La función de VM encendidas devolvía la sede pedida | Función `Encendidas()` separada |
| Tiempos con un minuto de más | `[int]` redondea los minutos | `[math]::Floor` en `Duracion()` |
| Mensajes de Terraform tratados como errores | PowerShell 5.1 convierte stderr en errores con `Stop` | Los scripts de la nube corren en otro proceso de PowerShell |

## C.12 Integración con otras sedes

| Sede | Integrante | Qué toma de esta sede | Qué debe hacer |
| --- | --- | --- | --- |
| Xalapa | A (Mario) | Keycloak acepta la URL de retorno del portal en la nube (`nube_region` en `ansible/vars/identidad.yml`); DNS 10.10.10.10 para Córdoba | Mantener el cliente `portal-trazabilidad` y el grupo `grp-trazabilidad`; agregar el rol `zabbix_agent` a `xalapa.yml` para que `xal-idm01` aparezca en Zabbix |
| Coatepec | B (Roberto) | Correo de alertas (10.10.20.10:25); plantilla «NEXO Sede»; base de la nube por el túnel con `respaldo_ro`; SAS del contenedor `respaldos-trazabilidad` (entregado por privado) | Subir `plantilla-nexo-sede.yaml` a `ansible/roles/zabbix_server/files/plantillas/`; agregar el rol `ruta_nube` a su VM; nombrar los respaldos `.dump`/`.sql.gz` para que la nube restaure el último |

## C.13 Declaración de uso de IA y fuentes

| Aspecto | Detalle |
| --- | --- |
| Herramienta | Claude (Anthropic), asistente de IA, usado en la laptop del integrante con su permiso |
| Qué generó | Primera versión del portal y sus pruebas, roles de Ansible de Huatusco, `configurar-zabbix.py`, `configurar.ps1` de Córdoba, Terraform y cloud-init de la nube, scripts de carga y simulacro, cambios en `nexo.ps1`/`Vagrantfile`, ADR-005, ADR-006 y esta documentación |
| Cómo se verificó | Ejecución real en la laptop y en Azure: construcción desde cero, pruebas de aceptación (9/9 y 28/28), segunda ejecución con `changed=0`, simulacro de destrucción y recuperación, prueba de carga contrastada con Zabbix, 16 + 5 pruebas unitarias. Cada error encontrado se corrigió en el código (sección C.11) |
| Responsabilidad | El integrante revisó el código, ejecutó todas las pruebas y responde por cada archivo entregado; los commits llevan "Asistido por: Claude" |

### C.13.1 Fuentes consultadas

- Documentación de Vagrant (proveedor VirtualBox, comunicador WinRM) y caja `gusztavvargadr/windows-server-2025-standard-core`.
- Documentación de Zabbix 7.0: autorregistro de agentes activos, API JSON-RPC, agente 2 para Windows y paquetes oficiales para Ubuntu 24.04.
- Documentación de Terraform y del proveedor `hashicorp/azurerm` 4.x; proveedor `OJFord/wireguard`.
- Microsoft Learn: Azure for Students, Azure Policy (regiones permitidas), tamaños Basv2, NSG.
- Documentación de Caddy (HTTPS automático), WireGuard (`wg-quick`), cloud-init.
- Keycloak 26 (configuración de *hostname* y emisor), RFC 9207 (parámetro `iss` en la respuesta de autorización), PyJWT.
- k6 (ejecutor `ramping-arrival-rate`, umbrales, salida CSV).
