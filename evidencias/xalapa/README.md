# Evidencias — Sede Xalapa (Integrante A, Mario Gabriel Ocaña)

Todas las bitácoras son la salida sin editar de `nexo.ps1` en el equipo de referencia (Windows 11, VirtualBox 7.2.8, Vagrant 2.4.9) del 2026-12-10. Se revisaron antes de subirlas: no contienen contraseñas ni secretos.

| # | Evidencia que pide el PDF | Archivo | Resultado |
| --- | --- | --- | --- |
| 1 | U6/U8 — Tras ejecutar el punto de entrada, la VM y los contenedores existen sin intervención manual | [`01-construccion-desde-cero.log`](01-construccion-desde-cero.log) | `nexo.ps1 up` → OK en 35 min 39 s, 0 fallos |
| 2 | U5 — Un usuario de prueba creado por código inicia sesión con la misma cuenta en dos servicios | [`02-validacion-25-de-25.log`](02-validacion-25-de-25.log) y [`sso-navegador-intranet.md`](sso-navegador-intranet.md) | `zeta` obtiene token en `portal-trazabilidad` e `intranet-xalapa`; entra a la intranet en el navegador |
| 3 | U8 — Ejecutar dos veces seguidas no produce cambios | [`03-idempotencia-changed0.log`](03-idempotencia-changed0.log) | `changed=0` |
| 4 | Simulacro — Contenedor del proveedor de identidad destruido y recuperado solo con código | [`04-simulacro-recuperacion-keycloak.log`](04-simulacro-recuperacion-keycloak.log) | Recuperado en 2 min 28 s; usuarios intactos (`0 imported, 5 updated`) |
| 5 | Validación posterior al simulacro | [`05-validacion-despues-del-simulacro.log`](05-validacion-despues-del-simulacro.log) | Todas las pruebas en OK |
| 6 | U8 — Punto de entrada para destruir | [`06-destruccion.log`](06-destruccion.log) | `nexo.ps1 destroy` → OK en 14 s |
| 7 | Ficha as-built generada a partir del sistema real | `docs/as-built/xalapa-generado.md` (se crea con `.\nexo.ps1 asbuilt`) | Pendiente de ejecutar con la VM encendida |
| 8 | Diagrama de la sede | [`../../docs/documentacion/img/arquitectura-xalapa.png`](../../docs/documentacion/img/arquitectura-xalapa.png) | — |

**Simulacro del 2026-12-10 22:21:** se ejecutó `docker rm -f nexo-keycloak` dentro de la VM; la recuperación fue únicamente `nexo.ps1 provision` (bitácora 4), sin configuración manual.
