# Nube — Integrante C (Cristóbal Pérez Sánchez)

Portal de trazabilidad en **Azure for Students**, creado y destruido con **Terraform**.

| Carpeta | Qué crea | Se destruye |
| --- | --- | --- |
| `respaldos/` | Grupo `nexo-respaldos-rg`: cuenta de almacenamiento, contenedor `respaldos-trazabilidad` y token SAS de la Parte B (`secrets/sas-coatepec.txt`) | Solo al cierre (`.\nexo.ps1 destroy`) |
| `infra/` | Grupo `nexo-nube-<región>-rg`: red 10.10.100.0/24, reglas de red mínimas, IP pública con nombre DNS, VM `nube-portal01` (10.10.100.10) con el portal + PostgreSQL 17 + Caddy (HTTPS), túnel WireGuard y agente de Zabbix | En el simulacro (`.\nexo.ps1 destroy -Sede nube`) o al cierre |
| `portal/` | Código del portal (también corre en hua-mon01) | — |

**Reglas de red (NSG):** entrada solo 80/443 (portal) y UDP 51820 (WireGuard) desde internet, y 22
(SSH de emergencia) solo desde la IP pública de quien despliega. Todo lo demás, bloqueado.

**Túnel:** nube 10.10.250.1 ⇄ hua-mon01 10.10.250.2. La nube enruta 10.10.0.0/18 (laboratorio) por el
túnel; las sedes que inician conexiones hacia la nube usan el rol `ruta_nube` (10.10.100.0/24 vía 10.10.40.10).

**Región:** Azure for Students solo deja crear recursos en algunas regiones. `crear.ps1` las consulta
en Azure Policy, elige la permitida más cercana que ofrezca la VM B1ms y la guarda en
`secrets/nube-region.txt` (para cambiarla: borrar ese archivo o usar `set NEXO_REGION=<región>`).
Si la región cambia, `nexo.ps1` vuelve a aplicar Xalapa para que Keycloak acepte la nueva URL.

**Sesión de Azure:** Terraform necesita un token de Microsoft Graph con verificación en dos pasos
reciente (política de la UV). Si caducó, `crear.ps1`/`destruir.ps1` se detienen y muestran los comandos
`az logout` / `az login --tenant ... --scope https://graph.microsoft.com/.default`.

**Restauración:** al crearse, la VM descarga el respaldo más reciente del contenedor y lo restaura
(`/opt/nexo/restaurar.sh`, bitácora en `/var/log/nexo-restaurar.log`).

```powershell
az login                              # una vez (cuenta Azure for Students)
.\nexo.ps1 up -Sede nube              # crea respaldos + portal y activa el túnel en hua-mon01
.\nexo.ps1 destroy -Sede nube         # simulacro: destruye solo el portal
.\nexo.ps1 destroy                    # cierre: destruye TODO (VM y nube, respaldos incluidos)
```

Secretos: se leen de `secrets/secretos.yml`. Terraform guarda su estado en `*.tfstate` (ignorado por git).
