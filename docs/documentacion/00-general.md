<!-- PARTE: 0 | DOCUMENTO GENERAL DEL EQUIPO | RESPONSABLE: los tres integrantes | VERSION: 1.0 | FECHA: 2026-12-11 -->
# Documentación técnica — NEXO como Código

**Grupo Sierra Verde Agroindustrial S.A. de C.V.** · Proyecto Integrador Final
Administración Avanzada de Servicios · LICIC · FEI · Universidad Veracruzana
Profesor: Dr. Juan Carlos Jiménez Márquez · **Equipo 3** (08:00)

## 0.1 Equipo y responsabilidades

| Parte | Integrante | Sede | Responsabilidad principal | Interlocutor |
| --- | --- | --- | --- | --- |
| A | Mario Gabriel Ocaña | Xalapa (corporativo) | Directorio, proveedor de identidad, DNS interno y estructura base del repositorio | Ing. Renata Solís |
| B | Roberto Pérez de la Garza | Coatepec | Correo electrónico, almacenamiento RAID/NAS y política de respaldos | Sr. Iván Mendoza |
| C | Cristóbal Pérez Sánchez | Córdoba / Huatusco | Hipervisor, nodo Windows Server 2025, monitoreo, alertas, portal de trazabilidad en contenedor y despliegue en la nube | Ing. Tomás Uribe / Sra. Paola Reyes |

## 0.2 Resumen ejecutivo del equipo

*(Se escribe al final, entre los tres: un párrafo con el resultado global y la tabla de indicadores de la sección 0.7.)*

## 0.3 Arquitectura global

*(Diagrama con las cuatro sedes, la nube, los flujos de autenticación, respaldos, monitoreo y la VPN. Cada integrante aporta su bloque; el diagrama de Xalapa está en la Figura A.1.)*

```mermaid
flowchart LR
  XAL["Xalapa · xal-idm01<br/>DNS · LDAP · Keycloak"]
  COT["Coatepec · cot-mail01<br/>Correo · NAS · Respaldos"]
  COR["Córdoba · cor-win01<br/>Windows Server 2025"]
  HUA["Huatusco · hua-mon01<br/>Monitoreo"]
  NUBE["Nube · portal de trazabilidad"]
  COT & COR & HUA & NUBE -- "DNS / SSO" --> XAL
  HUA -. monitorea .-> XAL & COT & COR & NUBE
  HUA -- "alertas por correo" --> COT
  COT -- "respaldo BD" --> NUBE
  NUBE -- VPN --> XAL
```

## 0.4 Plan de direccionamiento (10.10.0.0/16)

Cada sede usa una /24 dentro de 10.10.0.0/16; todas las VM llevan máscara /16 en su interfaz puente, así que se alcanzan en capa 2 sin router. La fuente de verdad es `config/nexo.yml`.

| Red | Sede | Responsable | Host principal |
| --- | --- | --- | --- |
| 10.10.10.0/24 | Xalapa | Integrante A | xal-idm01 — 10.10.10.10 |
| 10.10.20.0/24 | Coatepec | Integrante B | cot-mail01 — 10.10.20.10 |
| 10.10.30.0/24 | Córdoba | Integrante C | cor-win01 — 10.10.30.10 |
| 10.10.40.0/24 | Huatusco | Integrante C | hua-mon01 — 10.10.40.10 |
| 10.10.100.0/24 | Nube (lado VPN) | Integrante C | portal — 10.10.100.10 |

Convención de nombres: `<sede3>-<función><nn>` (xal-idm01, cot-mail01, cor-win01, hua-mon01). Dominio: `sierraverde.test`. Fuente de verdad: `config/nexo.yml`.

## 0.5 Repositorio y punto de entrada único

Todo vive en un repositorio git con un único punto de entrada (`nexo.ps1` en Windows, `nexo.sh` en Linux/macOS) que crea, valida, reaplica y destruye la infraestructura. Las sedes de B y C ya tienen su lugar: se activan con `habilitada: true` en `config/nexo.yml`.

| Ruta | Contenido |
| --- | --- |
| `nexo.ps1`, `nexo.sh` | Punto de entrada único; deja bitácora y tiempo total en `logs/` |
| `1-crear.bat` … `9-destruir.bat` | Accesos de doble clic a cada acción |
| `Vagrantfile` | VM de todas las sedes, leídas de `config/nexo.yml` |
| `config/nexo.yml` | Configuración no secreta: dominio, plan de red, sedes, registros DNS |
| `secrets/` | `secretos.yml` (ignorado por git) + plantilla `secretos.example.yml` |
| `scripts/bootstrap-debian.sh` | Instala Ansible y dependencias dentro de la VM |
| `ansible/xalapa.yml` + `roles/` | Roles `comun`, `docker`, `dns`, `ldap`, `keycloak`, `intranet` |
| `tests/validar-xalapa.sh` | 25 pruebas de aceptación |
| `sedes/` | Punto de partida para Coatepec, Córdoba, Huatusco y nube |
| `docs/` | ADR, arquitectura, direccionamiento, runbook, as-built, declaración de IA |
| `tools/` | Diagnóstico del anfitrión y de la VM, búsqueda de secretos (gitleaks) |

### 0.5.1 Gestión de secretos

- Contraseñas, secretos de cliente OIDC y la llave de cookie viven solo en `secrets/secretos.yml`, excluido por `.gitignore`.
- Los scripts se niegan a ejecutar si falta ese archivo; la plantilla indica cómo generar valores (`openssl rand -hex 16`).
- Las tareas de Ansible que manejan secretos llevan `no_log: true`.
- Se revisó el historial completo de git: ningún valor de `secretos.yml` aparece en el repositorio.
- Rotación: cambiar el valor en `secretos.yml` y ejecutar `.\nexo.ps1 provision`.

## 0.6 Índice de decisiones de arquitectura (ADR)

| ADR | Capa | Decisión | Responsable | Detalle |
| --- | --- | --- | --- | --- |
| 001 | Aprovisionamiento | Vagrant + VirtualBox | A | Sección A.7 |
| 002 | Configuración | Ansible (`ansible_local`) | A | Sección A.7 |
| 003 | Contenedores | Docker Engine + `community.docker` | A | Sección A.7 |
| 004 | Directorio, identidad y DNS | OpenLDAP + Keycloak + BIND 9 | A | Sección A.7 |
| 005 | Nube pública | *(por definir)* | C | Sección C.7 |
| 006 | Correo | Postfix + Dovecot + OpenDKIM con Ansible | B | Sección B.7 · [`ADR-006`](../adr/ADR-006-correo.md) |
| 007 | Almacenamiento y respaldos | RAID 5 mdadm + ext4 con cuotas; Samba/NFS; pg_dump + rclone a Azure Blob | B | Sección B.7 · [`ADR-007`](../adr/ADR-007-almacenamiento-respaldos.md) |
| 008+ | *(monitoreo…)* | *(por definir)* | C | Sección C.7 |

## 0.7 Indicadores y tiempos de recuperación del equipo

| Sede / componente | Responsable | Construcción desde cero | Pruebas | Idempotencia | RTO medido |
| --- | --- | --- | --- | --- | --- |
| Xalapa — VM completa | A | 35 min 39 s | 25 / 25 | `changed=0` | 14 s + 35 min 39 s |
| Xalapa — contenedor Keycloak | A | — | 25 / 25 | `changed=0` | 2 min 28 s |
| Coatepec — VM completa | B | ≈ 3.5 min (imagen base creada) | 33 / 33 | `changed=0` | 3.0 min (destrucción → servicio verificado) |
| Coatepec — disco del RAID | B | — | 33 / 33 | `changed=0` | 1.8 min (alerta por correo en 27 s) |
| Córdoba / Huatusco — *(componente)* | C | | | | |
| Nube — portal de trazabilidad | C | | | | |

## 0.8 Condiciones de aprobación

- [ ] Existe un único punto de entrada documentado que construye todo desde un entorno vacío (`nexo.ps1 up`).
- [ ] Ninguna contraseña, token o llave privada está en el repositorio ni en su historial (`logs/gitleaks.txt`).
- [ ] Todos los recursos de nube se destruyeron con el propio código y hay evidencia (Parte C).

## 0.9 Pendientes del equipo

- [ ] Cambiar el correo provisional del autor en git y subir el repositorio al servidor del equipo.
- [ ] Ejecutar `tools/buscar-secretos.bat` (gitleaks, requiere Docker Desktop) y guardar `logs/gitleaks.txt` como evidencia.
- [ ] ADR de la capa de nube (Integrante C).
- [ ] Diagrama final con todas las sedes, informe de rendimiento y video completo de la construcción.
