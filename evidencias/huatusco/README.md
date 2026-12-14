# Evidencias — Sede Huatusco (Integrante C, Cristóbal Pérez Sánchez)

Bitácoras de `nexo.ps1` en la laptop del integrante (Windows 11, VirtualBox 7.2.22, Vagrant 2.4.9) del
2026-12-12 y 2026-12-14. Sin editar salvo los códigos de color de la terminal. Revisadas: no contienen contraseñas ni secretos.

| # | Evidencia que pide el PDF | Archivo | Resultado |
| --- | --- | --- | --- |
| 1 | U6/U8 — Tras el punto de entrada, las VM y los contenedores existen sin intervención manual | [`01-construccion-desde-cero.log`](01-construccion-desde-cero.log) | `nexo.ps1 up` OK (Xalapa + Huatusco), `failed=0`. Duración real 10 min 41 s (la bitácora dice "11 min 40 s" por un error de redondeo de `nexo.ps1`, ya corregido) |
| 2 | U1 — Monitoreo que registra solos a todos los nodos (Windows y nube incluidos) | [`02-validacion-28-de-28.log`](02-validacion-28-de-28.log) | 28/28; `cor-win01`, `hua-mon01` y `nube-portal01` dados de alta por autorregistro; captura del tablero en la documentación |
| 3 | U8 — Ejecutar dos veces seguidas no produce cambios | [`03-idempotencia-changed0.log`](03-idempotencia-changed0.log) | `huatusco : changed=0` y `cordoba : changed=0` |
| 4 | U5 (con la Parte A) — Diagnóstico y corrección del inicio de sesión del portal en la nube | [`04-diagnostico-sso-emisor.log`](04-diagnostico-sso-emisor.log) | Muestra el error real (`Invalid issuer`) que llevó a aceptar los dos nombres del mismo Keycloak |
| 5 | Simulacro — VM del monitoreo destruida y reconstruida solo con el código | [`05-simulacro-recuperacion-huatusco.log`](05-simulacro-recuperacion-huatusco.log) | Destruida en 6 s; reconstruida en 4 min 42 s; 28/28 → **RTO 5 min 38 s** |
| 6 | U1 — Alerta recibida por correo al detener un servicio | — | **Pendiente de la Parte B** (SMTP de Coatepec 10.10.20.10:25); Zabbix ya está configurado para enviarla |
| 7 | U6/U8 — Un solo comando levanta las 4 sedes y la nube | [`06-construccion-4-sedes-y-nube.log`](06-construccion-4-sedes-y-nube.log) | `1-crear.bat` OK en 14 min 54 s (Coatepec 9.2 min la primera vez, con su imagen base) |
| 8 | U1/U4 — Validación de las 4 sedes; Zabbix con los 4 equipos y la nube; respaldo de la BD de Azure al NAS y a la nube, restaurado | [`07-validacion-4-sedes.log`](07-validacion-4-sedes.log) | Xalapa 25/25, Córdoba 11/11, Huatusco 28/28, Coatepec 0 fallas; `cot-mail01` registrado solo |
