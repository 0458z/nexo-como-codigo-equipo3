# Runbook de recuperación — Córdoba, Huatusco y nube (Integrante C)

Regla: **no se configura nada a mano**. Toda recuperación usa `nexo.ps1` (o sus `.bat`).
Ventana: **Símbolo del sistema** en la carpeta del repositorio. En cmd se escribe
`powershell -NoProfile -ExecutionPolicy Bypass -File nexo.ps1 <acción> [-Sede <sede>]`
(abajo se abrevia como `nexo.ps1 …`).
Equipo de referencia: laptop Ryzen 7 260, 16 GB RAM, Windows 11 Home, VirtualBox 7.2.22, Vagrant 2.4.9,
Terraform 1.17.3, Azure for Students (Chile Central). Los RTO se midieron el 2026-12-12.

## Antes de empezar (la nube)
1. `az account show --query name -o tsv` → debe decir `Azure for Students`.
2. Si `crear.ps1` o `destruir.ps1` dicen *"Tu sesión de Azure necesita renovar la verificación en dos
   pasos"*, ejecutar los 3 comandos que muestran (`az logout`, `az login --tenant … --scope
   https://graph.microsoft.com/.default`, `az account set …`). La UV exige MFA reciente para Terraform.

## Tabla de recuperación

| # | Componente | Cómo se detecta | Cómo se reconstruye | RTO medido |
|---|---|---|---|---|
| 1 | **Portal en la nube** (VM `nube-portal01`, red, IP pública, NSG) | Zabbix: `nube-portal01` deja de reportar (agente activo no disponible); `https://sierraverde-portal-eq3.chilecentral.cloudapp.azure.com/salud` no responde | `nexo.ps1 up -Sede nube` (Terraform recrea los 13 recursos; cloud-init instala Docker, el portal, Caddy/HTTPS, WireGuard y el agente; restaura el último respaldo del almacenamiento; se reactiva el túnel en hua-mon01) · ensayo completo: `7-simulacro-nube.bat` | **4 min 1 s** hasta que el portal y el túnel volvieron a estar activos (simulacro 2026-12-12 21:57; destrucción previa: 2 min 16 s). Objetivo declarado: **10 min** |
| 2 | VM `hua-mon01` completa (Zabbix + portal local + túnel) | Tablero de Zabbix (http://localhost:8081) no abre; `vagrant status huatusco` ≠ running | `nexo.ps1 up -Sede huatusco` (Vagrant + Ansible; Zabbix se reconfigura por la API y los agentes se vuelven a registrar solos) · ensayo: `tools\simulacro\simulacro-huatusco.bat` | **5 min 38 s** con validación 28/28 (simulacro 2026-12-12 22:22: destruida en 6 s, reconstruida en 4 min 42 s; Córdoba y la nube se volvieron a registrar solas). Objetivo declarado: **10 min** |
| 3 | VM `cor-win01` (Windows Server 2025) | Zabbix: `cor-win01` con el agente no disponible; `vagrant status cordoba` ≠ running | `nexo.ps1 up -Sede cordoba` (Vagrant + WinRM + `configurar.ps1`; el agente se registra solo) · ensayo: `tools\simulacro\simulacro-cordoba.bat` | **5 min 29 s** con validación 9/9 (simulacro 2026-12-12 22:16: destruida en 8 s, reconstruida en 5 min 8 s). Objetivo declarado: **10 min** |
| 4 | Contenedores de Zabbix (`nexo-zabbix-server`, `-web`, `-db`) | Tablero no abre o "Zabbix server is not running"; `validar -Sede huatusco` falla en "Contenedores" | `nexo.ps1 provision -Sede huatusco` (Ansible los recrea; la base vive en un volumen; `configurar-zabbix.py` reaplica Admin, correo, plantillas y autorregistro) | < 3 min (Ansible solo recrea lo que falta; la reconstrucción completa de la VM tarda 4 min 42 s) |
| 5 | Contenedor del portal local (`nexo-portal`, `nexo-portal-db`) | http://localhost:8090/salud no responde; prueba "Portal responde en /salud" falla | `nexo.ps1 provision -Sede huatusco` | < 3 min (mismo mecanismo que #4) |
| 6 | Túnel WireGuard (laboratorio ⇄ nube) | Pruebas "La nube responde por el túnel" y "Saludo WireGuard reciente" fallan; `nube-portal01` deja de reportar a Zabbix | `nexo.ps1 provision -Sede huatusco` (reaplica `wg0.conf` desde `secrets/wireguard-huatusco.conf`); si cambió la nube: `nexo.ps1 up -Sede nube` | < 3 min |
| 7 | Agente de Zabbix en Córdoba | `cor-win01` sin datos en Zabbix; `validar -Sede cordoba` falla en "Monitoreo" | `nexo.ps1 provision -Sede cordoba` (`configurar.ps1` es idempotente: reinstala/configura el agente) | < 3 min |
| 8 | Almacenamiento de respaldos (Azure) | El script de respaldo de la Parte B falla al subir; `restaurar.sh` no lista blobs | `nexo.ps1 up -Sede nube` recrea la cuenta y el contenedor (los respaldos que existían se pierden: por eso `destroy -Sede nube` NO lo borra) | ≈ 1 min |
| 9 | Secreto expuesto (contraseña, SAS, llave) | Hallazgo de gitleaks o aviso | Cambiar el valor en `secrets/secretos.yml` y `nexo.ps1 provision`; SAS: cambiar `sas_caducidad` en `sedes/nube/respaldos/main.tf` y `nexo.ps1 up -Sede nube` (el anterior vale hasta su caducidad salvo que se rote la llave de la cuenta); la llave SSH y las de WireGuard se regeneran al recrear la nube | < 10 min |

## Comprobaciones rápidas
```bat
powershell -NoProfile -ExecutionPolicy Bypass -File nexo.ps1 validar                 & rem todas las VM encendidas
powershell -NoProfile -ExecutionPolicy Bypass -File nexo.ps1 validar -Sede huatusco  & rem incluye las 6 pruebas de la nube
az group list --query "[?starts_with(name,'nexo-')].name" -o tsv                     & rem qué existe en Azure
```
Dentro de hua-mon01 (`vagrant ssh huatusco`):
```bash
docker ps --format 'table {{.Names}}\t{{.Status}}'
sudo wg show wg0 latest-handshakes
curl -s http://127.0.0.1:8090/salud
```

## Simulacro del auditor: guion
1. El profesor destruye un componente (p. ej. `nexo.ps1 destroy -Sede nube`, `vagrant destroy -f huatusco`
   o `docker rm -f nexo-zabbix-server`).
2. **Detectar** en el tablero de Zabbix (Monitoreo → Equipos / Problemas) o con `nexo.ps1 validar`.
3. **Reconstruir** con la fila de la tabla (`nexo.ps1 up -Sede …` o `provision`). Si no se sabe qué falta,
   `1-crear.bat` reconstruye todo lo que no exista y no toca lo que ya está bien (idempotente).
4. **Comprobar** con `nexo.ps1 validar` y anotar el tiempo que imprime `nexo.ps1`.

## Resumen de los simulacros ensayados (2026-12-12)
| Componente destruido | Destrucción | Reconstrucción | Con validación (RTO) | Objetivo |
|---|---|---|---|---|
| Portal en la nube (13 recursos de Azure) | 2 min 16 s | 3 min 33 s + cloud-init | **4 min 1 s** (portal y túnel activos) | 10 min |
| VM `cor-win01` (Windows Server 2025) | 8 s | 5 min 8 s | **5 min 29 s** (9/9) | 10 min |
| VM `hua-mon01` (Zabbix, portal, túnel) | 6 s | 4 min 42 s | **5 min 38 s** (28/28) | 10 min |

Bitácoras: `evidencias/nube/02-…`, `evidencias/cordoba/03-…`, `evidencias/huatusco/05-…`.

## Lecciones de los ensayos (2026-12-12)
- Tras recrear la nube, cloud-init tarda ≈ 2.5 min en dejar el portal y el túnel arriba; por eso
  `nexo.ps1` ahora espera a que el portal responda por HTTPS antes de declarar la recuperación.
- **Certificados HTTPS:** cada VM nueva pide un certificado a Let's Encrypt para el mismo nombre; el
  límite es 5 por semana. No recrear la nube sin necesidad antes de la defensa.
- La primera validación tras recrear la nube debe esperar al túnel (la prueba reintenta 2 min).
- Las horas de `nexo.ps1` usaban `[int]` y sumaban un minuto cuando los segundos pasaban de 30
  (10 min 41 s se mostraba como "11 min 40 s"); corregido con `[math]::Floor`.
