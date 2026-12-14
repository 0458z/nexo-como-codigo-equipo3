# Sede Huatusco — Integrante C (Cristóbal Pérez Sánchez)

VM `hua-mon01` (Debian 13, 10.10.40.10). Contiene:

| Servicio | Contenedor(es) | Dónde se ve desde la laptop |
| --- | --- | --- |
| Servidor de monitoreo Zabbix 7.0 | `nexo-zabbix-db`, `nexo-zabbix-server`, `nexo-zabbix-web` | http://localhost:8081 (usuario `Admin`, contraseña `zabbix_admin_password`) |
| Portal de trazabilidad (copia local) | `nexo-portal-db`, `nexo-portal` | http://localhost:8090 |

Código: `ansible/huatusco.yml` y los roles `zabbix_server`, `zabbix_agent` y `portal`.
Valores no secretos: `ansible/vars/monitoreo.yml`. Pruebas: `tests/validar-huatusco.sh`.

- **Autorregistro:** todo agente con `sierraverde` en su `HostMetadata` se da de alta solo y entra al grupo
  «Sedes NEXO». Según las otras palabras de la metadata se enlaza la plantilla `linux`, `windows`
  o `coatepec` (plantilla «NEXO Sede» de Roberto; su `.yaml` va en `ansible/roles/zabbix_server/files/plantillas/`).
- **Agente para otras sedes:** agregar `- zabbix_agent` a los roles de su playbook.
- **Alertas:** por el SMTP de Coatepec (10.10.20.10:25) hacia `ana@sierraverde.test`.
- **Para la Parte B:** la base del portal escucha en `10.10.40.10:5432` (base `trazabilidad`,
  usuario de solo lectura `respaldo_ro`, PostgreSQL 17) para probar los respaldos en el laboratorio.

```powershell
.\nexo.ps1 up -Sede huatusco          # crear / encender
.\nexo.ps1 validar -Sede huatusco     # pruebas de aceptación
.\nexo.ps1 idempotencia -Sede huatusco
```
