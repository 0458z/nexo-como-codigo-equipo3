# Cómo trabajamos en el repositorio — Equipo 3

La rúbrica multiplica la calificación de cada integrante por un **factor individual (0.6–1.0)** que sale, entre otras cosas, del **historial de commits**. Por eso cada quien sube **su propio trabajo con su propia cuenta**: nadie hace commits por otro.

| Integrante | Rol | Sede | Rama de trabajo |
| --- | --- | --- | --- |
| Mario Gabriel Ocaña | A | Xalapa | `sede/xalapa` |
| Roberto Pérez de la Garza | B | Coatepec | `sede/coatepec` |
| Cristóbal Pérez Sánchez | C | Córdoba / Huatusco / Nube | `sede/cordoba`, `sede/huatusco`, `sede/nube` |

## 1. Preparar tu equipo (una sola vez)

Requisitos: Git, VirtualBox 7.2, Vagrant 2.4 y una cuenta de GitHub con acceso al repositorio (Mario te invita como colaborador).

```powershell
git clone https://github.com/0458z/nexo-como-codigo-equipo3.git
cd nexo-como-codigo-equipo3
git config user.name  "Tu Nombre Completo"
git config user.email "el-correo-de-tu-cuenta-de-github@ejemplo.com"
copy secrets\secretos.example.yml secrets\secretos.yml   # y pide a Mario los valores por un canal privado
```

- Usa el **correo de tu cuenta de GitHub**; si no, tus commits no cuentan como tuyos.
- `secrets/secretos.yml` **nunca** se sube (está en `.gitignore`). Los valores se comparten por mensaje privado, no por el repositorio ni por el chat del grupo.
- En `config/nexo.yml`, `red.adaptador_puente` depende de **tu** PC (`VBoxManage list bridgedifs`). Si lo cambias para probar, no lo incluyas en tu commit (o acuérdalo con el equipo).

## 2. Flujo de trabajo

1. Antes de empezar: `git checkout main` y `git pull`.
2. Trabaja en tu rama: `git checkout -b sede/coatepec` (la primera vez) o `git checkout sede/coatepec`, y luego `git merge main` para traer lo último.
3. Haz **commits pequeños y frecuentes** (uno por cambio lógico, no uno gigante al final).
4. Antes de subir, prueba (sección 4).
5. `git push -u origin sede/coatepec` y abre un **Pull Request** hacia `main` en GitHub.
6. Otro integrante revisa el PR (la rúbrica pide que todos puedan explicar cualquier parte del código) y lo une.

Nunca uses `git push --force` sobre `main`.

## 3. Mensajes de commit

Formato: `[Letra] área: qué cambió`, en español, en presente.

```
[B] correo: Postfix y Dovecot con buzones desde LDAP
[B] dns: registro DKIM de sierraverde.test en dns_txt_extra
[C] monitoreo: Zabbix registra xal-idm01 y cot-mail01 por autorregistro
[C] nube: OpenTofu crea el portal con HTTPS y la VPN sitio-a-nube
[A] identidad: cliente OIDC webmail con redirect de Roundcube
[Equipo] docs: diagrama global de las cuatro sedes
```

Si en un commit ayudó una herramienta de IA, agrégalo al final del mensaje (`Asistido por: …`) y decláralo en la sección 13 de tu documentación.

## 4. Antes de cada push / Pull Request

| Comprobación | Comando | Resultado esperado |
| --- | --- | --- |
| Tu sede se construye desde cero | `.\nexo.ps1 up -Sede <tu-sede>` | `OK` |
| Pruebas de tu sede | `.\nexo.ps1 validar -Sede <tu-sede>` | Todas en OK |
| Idempotencia | `.\nexo.ps1 idempotencia -Sede <tu-sede>` | `changed=0` |
| No subes secretos | `git status` y `git diff --cached` | Ningún archivo de `secrets/`, `.vagrant/` ni `logs/`; ninguna contraseña en el código |
| Búsqueda de secretos en el historial | `tools\buscar-secretos.bat` (requiere Docker Desktop) | `codigo_salida=0` en `logs/gitleaks.txt` |

`nexo.ps1 validar` ejecuta `tests/validar-<sede>.sh` dentro de la VM: cada sede debe tener su propio script de pruebas.

## 5. Dónde va cada cosa

| Qué | Dónde |
| --- | --- |
| Playbook de tu sede | `ansible/<sede>.yml` (como `ansible/xalapa.yml`) |
| Roles de Ansible | `ansible/roles/<rol>/` |
| Variables no secretas | `config/nexo.yml` (tu sede) o `ansible/vars/<tema>.yml` |
| Secretos nuevos | Agregar la clave en `secrets/secretos.example.yml` con valor `CAMBIAR` y el valor real en tu `secretos.yml` |
| Código de la nube (Integrante C) | `sedes/nube/` (OpenTofu) + `sedes/nube/destruir.ps1` |
| Pruebas de aceptación | `tests/validar-<sede>.sh` |
| ADR | `docs/adr/ADR-0NN-<tema>.md` |
| Tu documentación | `docs/documentacion/0N-integrante-<letra>-<sede>.md` (ver `UNIR-DOCUMENTACIONES.md`) |
| Imágenes de la documentación | `docs/documentacion/img/<sede>-*.png` |

## 6. Cambios en partes de otro integrante

Si necesitas algo en el código de otra sede (un registro DNS, un cliente de Keycloak, un agente de monitoreo), **abre un Issue o avísale** al responsable y que él haga el commit, o hazlo en tu rama y pídele que revise el PR. Así cada quien responde por su código en la defensa.
