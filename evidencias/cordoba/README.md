# Evidencias — Sede Córdoba (Integrante C, Cristóbal Pérez Sánchez)

Bitácoras de `nexo.ps1` en la laptop del integrante (Windows 11, VirtualBox 7.2.22, Vagrant 2.4.9) del
2026-12-12 y 2026-12-14. Sin editar salvo los códigos de color de la terminal. Revisadas: no contienen contraseñas ni secretos.

| # | Evidencia que pide el PDF | Archivo | Resultado |
| --- | --- | --- | --- |
| 1 | U6 — El nodo Windows Server 2025 se crea y configura por código | [`01-alta-windows-server-2025.log`](01-alta-windows-server-2025.log) | `vagrant up` + `configurar.ps1` → `changed=9`; `nexo.ps1 up` OK |
| 2 | Pruebas de aceptación de la sede | [`02-validacion-9-de-9.log`](02-validacion-9-de-9.log) | 9 correctas, 0 fallidas |
| 3 | U1 — El nodo Windows aparece solo en el monitoreo | `../huatusco/02-validacion-28-de-28.log` ("Equipos registrados") y la captura del tablero | `cor-win01` registrado por autorregistro (plantilla Windows by Zabbix agent active) |
| 4 | U8 — Ejecutar dos veces no produce cambios | [`../huatusco/03-idempotencia-changed0.log`](../huatusco/03-idempotencia-changed0.log) | `cordoba : changed=0` |
| 5 | Simulacro — VM destruida y reconstruida solo con el código | [`03-simulacro-recuperacion-cordoba.log`](03-simulacro-recuperacion-cordoba.log) | Destruida en 8 s; reconstruida en 5 min 8 s; 9/9 → **RTO 5 min 29 s** |
| 6 | U4 — El NAS se monta desde un cliente Windows (con la Parte B) | [`04-montaje-nas-coatepec.log`](04-montaje-nas-coatepec.log) | `Z:` → `\\10.10.20.10\administracion` como `SIERRAVERDE\ana`, montado por `configurar.ps1` |
| 7 | Pruebas de aceptación con Coatepec encendida | [`05-validacion-11-de-11-con-nas.log`](05-validacion-11-de-11-con-nas.log) | 11 correctas, 0 fallidas (incluye escribir, leer y borrar en el NAS) |
