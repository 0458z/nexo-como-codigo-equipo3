# Runbook de recuperación — sede Xalapa (Integrante A)

Regla: **no se configura nada a mano**. Toda recuperación usa `nexo.ps1` (o `nexo.sh`).
Los RTO se midieron en el equipo de referencia (i5-8350U, 16 GB RAM, Windows 11, VirtualBox 7.2).

| # | Componente | Cómo se detecta | Cómo se reconstruye | RTO medido |
|---|---|---|---|---|
| 1 | VM `xal-idm01` completa | Monitoreo: host inalcanzable; `vagrant status` = not created | `.\nexo.ps1 destroy -Sede xalapa` (si queda rastro) y `.\nexo.ps1 up -Sede xalapa`; después `.\nexo.ps1 validar` | 14 s destruir + 35 min 39 s crear (≈10 min con caché de paquetes/imágenes) |
| 2 | Contenedor `nexo-keycloak` | Monitoreo: puerto 8080 cerrado; portal/intranet no inician sesión | `.\nexo.ps1 provision -Sede xalapa` (Ansible lo recrea; datos en volumen) | **2 min 28 s** (simulacro 2026-12-10) |
| 3 | Contenedor `nexo-ldap` | Login falla con "invalid credentials"; `ldapsearch` sin respuesta | `.\nexo.ps1 provision -Sede xalapa` (recrea el contenedor y vuelve a aplicar OU/usuarios/grupos) | < 3 min (mismo mecanismo que #2) |
| 4 | Contenedor `nexo-dns` o deriva en zonas | `dig @10.10.10.10 xal-idm01.sierraverde.test` sin respuesta o con dato erróneo | `.\nexo.ps1 provision -Sede xalapa` (regenera zonas desde `config/nexo.yml`) | < 3 min (mismo mecanismo que #2) |
| 5 | Volumen de datos de Keycloak perdido | Realm `sierraverde` no existe | `.\nexo.ps1 provision`: el realm, la federación y los clientes se recrean desde código; usuarios vienen de LDAP | < 3 min (mismo mecanismo que #2) |
| 6 | Secreto expuesto | Hallazgo de `tools/buscar-secretos.ps1` o aviso | Cambiar valor en `secrets/secretos.yml` y `.\nexo.ps1 provision` | < 10 min |

## Comprobaciones rápidas (dentro de la VM: `vagrant ssh xalapa`)
```bash
docker ps --format 'table {{.Names}}\t{{.Status}}'
dig +short @127.0.0.1 xal-idm01.sierraverde.test
ldapwhoami -x -H ldap://127.0.0.1 -D uid=zeta,ou=Usuarios,ou=Xalapa,dc=sierraverde,dc=test -W
curl -s http://127.0.0.1:9000/health/ready
sudo bash /vagrant/tests/validar-xalapa.sh
```

## Lecciones del ensayo (2026-12-10)
- Con poca RAM libre en el anfitrión (< 1 GB) la VM sufrió *soft lockups* y errores de E/S en el
  disco virtual. Solución aplicada en código: VM a 2560 MB, heap de Keycloak a 512 MB y caché de E/S
  del anfitrión (`--hostiocache on`). Antes de la defensa: cerrar Docker Desktop, Edge y VM ajenas.
- Si la VM queda dañada, **no se repara a mano**: `nexo.ps1 destroy` + `nexo.ps1 up`.
- Tras reiniciar el anfitrión la VM perdía 10.10.10.10 (Vagrant reinicia la interfaz puente): corregido con un hook de ifupdown y una tarea de Ansible que reaplica la IP.
- La descarga de la caja puede cortarse; `nexo.ps1 up` reintenta y Vagrant reanuda la descarga.
