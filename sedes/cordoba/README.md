# Sede Córdoba — Integrante C (Cristóbal Pérez Sánchez)

Nodo **Windows Server 2025 Core** `cor-win01` (10.10.30.10), creado con Vagrant desde la caja
`gusztavvargadr/windows-server-2025-standard-core` y configurado por WinRM con PowerShell idempotente:

| Qué configura `configurar.ps1` | Valor |
| --- | --- |
| Nombre del equipo | `cor-win01` (lo pone Vagrant con un reinicio la primera vez) |
| Zona horaria | Central Standard Time (Mexico) |
| Interfaz de la sede (puente, MAC `08-00-27-A0-30-0A`) | Renombrada a `NEXO-Sede`, IP fija 10.10.30.10/16 sin puerta de enlace |
| DNS | 10.10.10.10 (Xalapa), sufijo `sierraverde.test` |
| Firewall | Ping y puerto 10050 permitidos solo desde 10.10.0.0/16 |
| Monitoreo | Agente 2 de Zabbix 7.0.22 con `HostMetadata=sierraverde windows cordoba` (autorregistro en hua-mon01) |
| Pendiente | Cliente del NAS de Coatepec (cuando la sede B esté lista) |

El script imprime `changed=N`; en la segunda ejecución debe ser `changed=0`.

```powershell
.\nexo.ps1 up -Sede cordoba           # crear / encender (la primera vez descarga la caja, varios GB)
.\nexo.ps1 validar -Sede cordoba      # pruebas: tests/validar-cordoba.ps1 (por WinRM)
.\nexo.ps1 idempotencia -Sede cordoba # debe reportar changed=0
vagrant winrm cordoba -c "hostname"   # ejecutar un comando dentro de la VM
```
