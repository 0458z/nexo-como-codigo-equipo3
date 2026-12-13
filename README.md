# NEXO como Código — Grupo Sierra Verde Agroindustrial

[![validacion](https://github.com/0458z/nexo-como-codigo-equipo3/actions/workflows/validacion.yml/badge.svg)](https://github.com/0458z/nexo-como-codigo-equipo3/actions/workflows/validacion.yml)

> **Profesor:** el índice de entregables y evidencias está en [`ENTREGABLES.md`](ENTREGABLES.md).

Infraestructura de Grupo Sierra Verde definida como código: VM de las sedes (Vagrant + VirtualBox,
red en **modo puente**), configuración idempotente (Ansible), servicios en contenedores (Docker) y
nube (Integrante C). Universidad Veracruzana · FEI · LICIC · Administración Avanzada de Servicios · **Equipo 3**.

Antes de trabajar en el repositorio, lee [`CONTRIBUTING.md`](CONTRIBUTING.md) (cómo hacer commits y ramas) y la guía de tu parte en [`docs/equipo/`](docs/equipo/).

| Rol | Sede | Responsabilidad | Estado |
|---|---|---|---|
| Integrante A — Mario Gabriel Ocaña | Xalapa | Directorio (OpenLDAP), proveedor de identidad (Keycloak), DNS interno, estructura del repositorio | ✅ Implementado |
| Integrante B — Roberto Pérez de la Garza | Coatepec | Correo (SPF/DKIM/DMARC), RAID/NAS con cuotas, respaldos | ✅ Implementado ([`sedes/coatepec/`](sedes/coatepec/)); falta la parte que depende de la nube y del Zabbix de C |
| Integrante C — Cristóbal Pérez Sánchez | Córdoba / Huatusco | Hipervisor, Windows Server 2025, monitoreo, portal en nube | Pendiente (`sedes/cordoba/`, `sedes/huatusco/`, `sedes/nube/`) |

## 1. Requisitos del anfitrión
| Herramienta | Versión probada |
|---|---|
| Windows 11 (o Linux/macOS con `nexo.sh`) | 10.0.26300 |
| VirtualBox | 7.2.8 |
| Vagrant | 2.4.9 |
| RAM libre | 3 GB por la sede Xalapa + 2 GB por Coatepec |
| Internet | Para descargar `bento/debian-13` (~600 MB, solo la 1ª vez) e imágenes de contenedor |
| ISO de Debian 13 (solo Coatepec) | `debian-13.x.x-amd64-netinst.iso` en `<carpeta padre del repositorio>\iso\debian-13-amd64-netinst.iso` o en `NEXO_DEBIAN_ISO`; solo la 1ª vez |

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

## 4.1 Qué levanta la sede Coatepec (`cot-mail01`, Debian 13, 10.10.20.10)
- **Correo** de `sierraverde.test` (Postfix, Dovecot, OpenDKIM): buzones `ana`, `pedro` y `lucia`; firma DKIM con selector `lab` publicada en el DNS de Xalapa; relay SMTP para las alertas de Zabbix.
- **RAID 5** por software (mdadm, 3 discos de 1 GB) con **NAS** Samba y NFS por área (`administracion`, `produccion`, `calidad`), permisos por grupo y **cuotas** (900 / 450 / 450 MiB).
- **Respaldo diario** de la BD de trazabilidad al NAS y a Azure Blob (rclone), con restauración comprobada.
- La VM se crea con VBoxManage (`sedes/coatepec/crear.ps1`), no con Vagrant; el `Vagrantfile` la salta. Mientras `nexo.ps1` no la llame: `.\sedes\coatepec\crear.ps1`, `sede.ps1 validar`, `sede.ps1 idempotencia` y `destruir.ps1`. Detalle en [`sedes/coatepec/README.md`](sedes/coatepec/README.md).

## 5. Probar el inicio de sesión único (evidencia U5)
1. `.\nexo.ps1 validar` → obtiene token para `zeta` en **dos** clientes (portal e intranet).
2. Navegador: http://localhost:4180 → redirige a Keycloak → entrar como `zeta` → se ve la intranet.
3. Consola de Keycloak: http://localhost:8080 (usuario administrador en `secrets/secretos.yml`).

## 6. Tiempos esperados

Medidos en el equipo de referencia (i5-8350U, 16 GB de RAM, Windows 11 con Hyper-V, internet doméstico). Detalle en [`docs/as-built-xalapa.md`](docs/as-built-xalapa.md).

| Operación (sede Xalapa) | Comando | Tiempo |
| --- | --- | --- |
| Construcción desde cero, primera vez (descarga la caja de Debian 13, ~600 MB) | `.\nexo.ps1 up` | 35–60 min según el internet |
| Construcción desde cero con caja y paquetes ya descargados | `.\nexo.ps1 up` | ≈ 10 min |
| Pruebas de aceptación (25) | `.\nexo.ps1 validar` | 15 s |
| Segunda ejecución (idempotencia, `changed=0`) | `.\nexo.ps1 idempotencia` | ≈ 1 min 20 s |
| Recuperar el contenedor de Keycloak | `.\nexo.ps1 provision` | 2 min 28 s |
| Destruir todo | `.\nexo.ps1 destroy` | 14 s |

| Operación (sede Coatepec) | Comando | Tiempo |
| --- | --- | --- |
| Construcción desde cero con la imagen base ya creada | `.\sedes\coatepec\crear.ps1` | ≈ 3.5 min |
| Pruebas de aceptación (33) | `.\sedes\coatepec\sede.ps1 validar` | ≈ 6 s |
| Segunda ejecución (idempotencia, `changed=0`) | `.\sedes\coatepec\sede.ps1 idempotencia` | ≈ 34 s |
| Falla y reemplazo de un disco del RAID | `.\sedes\coatepec\sede.ps1 raid-falla` | 1.8 min |
| VM destruida y reconstruida (RTO) | `.\sedes\coatepec\sede.ps1 simulacro` | 3.0 min |

Con menos de 1 GB de RAM libre en el anfitrión la VM puede congelarse: cerrar Docker Desktop, navegadores y VM ajenas antes de construir.

## 7. Estructura

```
nexo-como-codigo/
├── ENTREGABLES.md            # índice de entregables y evidencias para el profesor
├── CONTRIBUTING.md           # cómo trabaja el equipo (ramas, commits, PR)
├── nexo.ps1 / nexo.sh        # punto de entrada único (up, validar, idempotencia, provision, reiniciar, destroy)
├── 1-crear.bat … 9-destruir.bat
├── Vagrantfile               # VM de todas las sedes (lee config/nexo.yml)
├── config/nexo.yml           # configuración NO secreta: dominio, red, sedes, DNS
├── secrets/                  # secretos.yml (ignorado) + plantilla
├── scripts/bootstrap-debian.sh
├── ansible/                  # xalapa.yml + roles comun, docker, dns, ldap, keycloak, intranet
├── tests/                    # pruebas de aceptación y generador de as-built por sede
├── sedes/                    # coatepec/ (crear.ps1, destruir.ps1, Ansible de la sede); Córdoba, Huatusco y nube
├── evidencias/               # bitácoras reales por sede
├── docs/                     # ADR, arquitectura, as-built, runbook, documentación por partes, guías del equipo
├── tools/                    # diagnóstico del anfitrión y de la VM, búsqueda de secretos
└── .github/                  # validación automática (gitleaks + sintaxis) y plantilla de PR
```

## 8. Seguridad
- Ningún secreto en el repositorio ni en su historial: comprobar con `tools/buscar-secretos.bat`.
- Tareas con secretos marcadas `no_log`. Realm sin TLS **solo** en el laboratorio.
