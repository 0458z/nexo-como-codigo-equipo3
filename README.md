# NEXO como Código — Grupo Sierra Verde Agroindustrial

Infraestructura de Grupo Sierra Verde definida como código: VM de las sedes (Vagrant + VirtualBox,
red en **modo puente**), configuración idempotente (Ansible), servicios en contenedores (Docker) y
nube (Integrante C). Universidad Veracruzana · FEI · LICIC · Administración Avanzada de Servicios · **Equipo 3**.

Antes de trabajar en el repositorio, lee [`CONTRIBUTING.md`](CONTRIBUTING.md) (cómo hacer commits y ramas) y la guía de tu parte en [`docs/equipo/`](docs/equipo/).

| Rol | Sede | Responsabilidad | Estado |
|---|---|---|---|
| Integrante A — Mario Gabriel Ocaña | Xalapa | Directorio (OpenLDAP), proveedor de identidad (Keycloak), DNS interno, estructura del repositorio | ✅ Implementado |
| Integrante B — Roberto Pérez de la Garza | Coatepec | Correo, RAID/NAS, respaldos | Pendiente (`sedes/coatepec/`) |
| Integrante C — Cristóbal Pérez Sánchez | Córdoba / Huatusco | Hipervisor, Windows Server 2025, monitoreo, portal en nube | Pendiente (`sedes/cordoba/`, `sedes/huatusco/`, `sedes/nube/`) |

## 1. Requisitos del anfitrión
| Herramienta | Versión probada |
|---|---|
| Windows 11 (o Linux/macOS con `nexo.sh`) | 10.0.26300 |
| VirtualBox | 7.2.8 |
| Vagrant | 2.4.9 |
| RAM libre | 3 GB por la sede Xalapa |
| Internet | Para descargar `bento/debian-13` (~600 MB, solo la 1ª vez) e imágenes de contenedor |

No hace falta instalar Ansible en el anfitrión: se ejecuta dentro de cada VM (`ansible_local`).

## 2. Variables a definir
1. **Secretos** — copiar `secrets/secretos.example.yml` a `secrets/secretos.yml` y llenar los
   valores (archivo ignorado por git). Usuario y contraseña de las VM: `usuario_vm` / `password_vm`.
2. **Adaptador puente** — en `config/nexo.yml`, `red.adaptador_puente` debe ser un nombre de
   `VBoxManage list bridgedifs` del anfitrión.
3. **Sedes** — activar cada sede con `habilitada: true` en `config/nexo.yml`.

## 3. Punto de entrada único
| Acción | Windows | Linux/macOS | Doble clic |
|---|---|---|---|
| Crear todo desde cero | `.\nexo.ps1 up` | `./nexo.sh up` | `1-crear.bat` |
| Pruebas de aceptación | `.\nexo.ps1 validar` | `./nexo.sh validar` | `2-validar.bat` |
| Comprobar idempotencia | `.\nexo.ps1 idempotencia` | `./nexo.sh idempotencia` | `3-idempotencia.bat` |
| Reaplicar configuración / corregir deriva | `.\nexo.ps1 provision` | `./nexo.sh provision` | `4-reaplicar.bat` |
| **Destruir todo** | `.\nexo.ps1 destroy` | `./nexo.sh destroy` | `9-destruir.bat` |

Opcional: `-Sede xalapa` para actuar sobre una sola sede. Cada ejecución deja su bitácora en
`logs/` y el tiempo total en `logs/ultimo-resultado.txt`.

## 4. Qué levanta la sede Xalapa (`xal-idm01`, Debian 13, 10.10.10.10)
- **DNS interno** (BIND 9): zona `sierraverde.test` (A, CNAME, MX, SPF, DMARC, hueco para DKIM) e inversa `10.10.in-addr.arpa`.
- **Directorio** (OpenLDAP): `dc=sierraverde,dc=test` con OU por sede (Xalapa, Coatepec, Cordoba, Huatusco) → `Usuarios` y `Equipos`; grupos en `ou=Grupos`.
- **Proveedor de identidad** (Keycloak 26): realm `sierraverde` federado con LDAP; clientes `portal-trazabilidad`, `intranet-xalapa`, `webmail`.
- **Intranet con SSO** (oauth2-proxy + app): segundo servicio con inicio de sesión único.
- Usuario de sistema **zeta** (sudo) en la VM; usuario de prueba **zeta** en el directorio.

## 5. Probar el inicio de sesión único (evidencia U5)
1. `.\nexo.ps1 validar` → obtiene token para `zeta` en **dos** clientes (portal e intranet).
2. Navegador: http://localhost:4180 → redirige a Keycloak → entrar como `zeta` → se ve la intranet.
3. Consola de Keycloak: http://localhost:8080 (usuario administrador en `secrets/secretos.yml`).

## 6. Tiempos esperados
Ver `docs/as-built-xalapa.md` (medidos en el equipo de referencia).

## 7. Estructura
```
nexo-como-codigo/
├── nexo.ps1 / nexo.sh        # punto de entrada único (crear, destruir, validar…)
├── Vagrantfile               # VM de todas las sedes (lee config/nexo.yml)
├── config/nexo.yml           # configuración NO secreta: dominio, red, sedes, DNS
├── secrets/                  # secretos.yml (ignorado) + plantilla
├── scripts/bootstrap-debian.sh
├── ansible/                  # xalapa.yml + roles comun, docker, dns, ldap, keycloak, intranet
├── tests/validar-xalapa.sh   # pruebas de aceptación
├── sedes/                    # punto de partida de B y C
├── docs/                     # ADR, arquitectura, direccionamiento, runbook, as-built, IA
└── tools/                    # diagnóstico del anfitrión, búsqueda de secretos (gitleaks)
```

## 8. Seguridad
- Ningún secreto en el repositorio ni en su historial: comprobar con `tools/buscar-secretos.bat`.
- Tareas con secretos marcadas `no_log`. Realm sin TLS **solo** en el laboratorio.
