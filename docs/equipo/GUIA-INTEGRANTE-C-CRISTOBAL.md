# Guía del Integrante C — Cristóbal Pérez Sánchez (Sedes Córdoba / Huatusco y nube)

**Responsabilidad (PDF, sección 5):** hipervisor, nodo Windows Server 2025, monitoreo, alertas, portal de trazabilidad en contenedor y despliegue en la nube.
**Interlocutores del caso:** Ing. Tomás Uribe (Córdoba) / Sra. Paola Reyes (Huatusco)
**VM:** `cor-win01` 10.10.30.10 (Windows Server 2025) y `hua-mon01` 10.10.40.10 (monitoreo) · **Nube:** 10.10.100.0/24 por VPN
**Ramas:** `sede/cordoba`, `sede/huatusco`, `sede/nube`

Lo que ya existe y puedes usar: el `Vagrantfile` multi-sede sobre VirtualBox (Mario), el punto de entrada `nexo.ps1`, el DNS interno, LDAP y Keycloak con el cliente `portal-trazabilidad` ya creado. Tus sedes están en `config/nexo.yml` con `habilitada: false`.

## 1. Lo que el PDF te pide (alcance obligatorio)

### U6 — Virtualización y contenedores
| Requisito | Evidencia |
| --- | --- |
| VM de las sedes creadas desde código sobre el hipervisor elegido | Tras `nexo.ps1 up`, las VM existen sin intervención manual |
| Nodo **Windows Server 2025** (sede Córdoba) | `cor-win01` creado y configurado por código |
| Al menos tres servicios en contenedores | Ya se cumple con Xalapa (6); el portal suma uno más |

### U1 — Monitoreo
| Requisito | Evidencia |
| --- | --- |
| Zabbix (u otra) registra **automáticamente** todos los nodos, incluidos Windows y la nube | Tablero con **todos los hosts en verde** |
| Alertas por el correo de Roberto (U3) | Alerta recibida por correo al detener un servicio |

### U7 — Servicios en la nube
| Requisito | Evidencia |
| --- | --- |
| Portal de trazabilidad de lotes (web sencilla + base de datos) desplegado en la nube elegida | URL pública con **HTTPS** |
| Conexión segura con el laboratorio (VPN sitio-a-nube u alternativa justificada) | Diagrama de la conexión y reglas de red mínimas |
| Inicio de sesión único con Keycloak (evidencia U5) | El usuario `zeta` entra al portal con la misma cuenta que en la intranet |

### U2 — Rendimiento
| Requisito | Evidencia |
| --- | --- |
| Prueba de carga automatizada contra el portal, con línea base de capacidad | Informe con gráficas, umbral de capacidad y relación con lo observado en el monitoreo |

### Condiciones de aprobación que dependen de ti
- Al cierre, **todos los recursos de nube se destruyen con el propio código** y se entrega la evidencia (y la de costos).
- El **ADR de la capa de nube** (costo mensual estimado, región y latencia, riesgo de dependencia del proveedor) — es uno de los cuatro ADR obligatorios.

## 2. Plan de trabajo sugerido (un commit por paso)

| # | Paso | Archivos | Commit sugerido |
| --- | --- | --- | --- |
| 1 | ADR de nube (Azure for Students, AWS Academy u otra) y de monitoreo | `docs/adr/ADR-005-nube.md`, `ADR-006-monitoreo.md` | `[C] docs: ADR de nube y monitoreo` |
| 2 | Caja de Windows Server 2025 y bloque `winrm` del `Vagrantfile`; activar Córdoba | `config/nexo.yml`, `Vagrantfile` | `[C] infra: nodo Windows Server 2025 desde código` |
| 3 | Configuración de Windows (PowerShell DSC o Ansible por WinRM): usuario `zeta`, IP 10.10.30.10, DNS 10.10.10.10, cliente del NAS de Roberto | `ansible/cordoba.yml` o `sedes/cordoba/` | `[C] windows: configuración base de cor-win01` |
| 4 | Huatusco: Zabbix (servidor + web, en contenedores) | `ansible/huatusco.yml`, `ansible/roles/zabbix_server/` | `[C] monitoreo: Zabbix en hua-mon01` |
| 5 | Rol `zabbix_agent` con **autorregistro** para que cada sede lo incluya (Linux y Windows) | `ansible/roles/zabbix_agent/` | `[C] monitoreo: agente con autorregistro` |
| 6 | Alertas por correo usando el SMTP de Roberto | `ansible/roles/zabbix_server/` | `[C] monitoreo: alertas por correo` |
| 7 | Portal de trazabilidad en contenedor (app + BD) con login OIDC | `sedes/nube/portal/` | `[C] portal: aplicación de trazabilidad con SSO` |
| 8 | Nube con OpenTofu/Terraform: red, contenedor del portal, HTTPS, almacenamiento de objetos para respaldos, VPN | `sedes/nube/*.tf`, `sedes/nube/destruir.ps1` | `[C] nube: despliegue del portal y VPN sitio-a-nube` |
| 9 | Prueba de carga (k6, Locust o JMeter) y línea base | `tests/carga/` | `[C] rendimiento: prueba de carga del portal` |
| 10 | Pruebas de aceptación de tus sedes | `tests/validar-cordoba.sh`, `tests/validar-huatusco.sh` | `[C] pruebas: validación de Córdoba y Huatusco` |
| 11 | Runbook, informe de rendimiento, evidencia de costos y destrucción, documentación | `docs/documentacion/03-integrante-c-cordoba-huatusco.md` | `[C] docs: documentación de la Parte C` |

`nexo.ps1 destroy` ya ejecuta `sedes/nube/destruir.ps1` si existe: ahí debe ir el `tofu destroy` (o `terraform destroy`) para que una sola orden destruya todo.

## 3. Datos de integración que debes usar

| Para qué | Valor |
| --- | --- |
| DNS de tus VM y de la nube | 10.10.10.10 (por la VPN desde la nube) |
| Registro del portal | `portal.sierraverde.test` → 10.10.100.10 (ajústalo en `config/nexo.yml` → `dns_servicios` si cambia) |
| Cliente OIDC del portal | `portal-trazabilidad`, secreto `cliente_portal_secret` en `secretos.yml` |
| Emisor OIDC | `http://10.10.10.10:8080/realms/sierraverde` (por la VPN) |
| Claims del token | `preferred_username`, `email`, `groups`, `sede`; acceso al portal = grupo `grp-trazabilidad` |
| URI de retorno ya permitidas en Keycloak | `https://portal.sierraverde.test/*`, `https://*.azurewebsites.net/*`, `http://localhost:*` — si tu URL es otra, pide a Mario que la agregue en `ansible/vars/identidad.yml` |
| Hosts a monitorear de Xalapa | `xal-idm01` 10.10.10.10: 53/udp (DNS), 389/tcp (LDAP), 8080/tcp (Keycloak), 4180/tcp (intranet) |
| Autenticación de Windows o Zabbix contra el directorio (opcional) | `ldap://10.10.10.10:389`, base `dc=sierraverde,dc=test`, bind `cn=readonly` |
| Correo para alertas | SMTP de `mail.sierraverde.test` (Roberto) |
| Respaldo de la BD del portal | Lo programa Roberto hacia el NAS y hacia tu almacenamiento de objetos: acuerden la cadena de conexión y el bucket |

**Punto a coordinar con Mario:** el navegador del usuario también debe llegar a Keycloak. Si el portal se abre desde internet, Keycloak no es alcanzable en 10.10.10.10. Opciones: probar desde un equipo del laboratorio conectado a la VPN, o publicar Keycloak detrás de un proxy HTTPS en la nube que llegue a 10.10.10.10 por la VPN. En el segundo caso Mario debe fijar `KC_HOSTNAME` a esa URL pública; avísale cuando decidas.

## 4. Tu documentación

Copia `docs/documentacion/PLANTILLA-parte.md` como `docs/documentacion/03-integrante-c-cordoba-huatusco.md`, cambia todas las `X` por `C` y sigue `UNIR-DOCUMENTACIONES.md`. Tu parte cubre Córdoba, Huatusco y la nube: usa subsecciones en `C.5` (`C.5.1 Windows Server 2025`, `C.5.2 Monitoreo`, `C.5.3 Portal en la nube`, `C.5.4 Prueba de carga`).

## 5. Entregables del equipo en los que participas

| Entregable (PDF, sección 7) | Tu aporte |
| --- | --- |
| README reproducible | Requisitos de la nube (cuenta educativa, variables) y tiempos |
| Diagrama final | Córdoba, Huatusco, nube, VPN y flujo de monitoreo |
| ADR por capa | **ADR de nube** (obligatorio) y de monitoreo |
| Informe de rendimiento | Completo (línea base, umbral, correlación con Zabbix) |
| Runbook con RTO medido | Windows, monitoreo y «despliegue en la nube del portal» |
| Video completo | Construcción hasta **el tablero de monitoreo con todos los hosts activos** (así termina el video) |
| Evidencia de costos y destrucción | Completa |
| Declaración de IA | Sección C.13 |
| Coevaluación | Individual y confidencial |

## 6. Hitos

| Hito | Qué debe estar listo de tu parte |
| --- | --- |
| H1 — Revisión de arquitectura | ADR de nube, diagrama, **nodo Windows probado desde la primera semana** (el PDF lo pide) |
| H2 — Despliegue parcial | `nexo.ps1 up` levanta al menos dos sedes **y el portal en la nube** |
| H3 — Entrega final y defensa | Monitoreo completo, alertas, portal con SSO y HTTPS, prueba de carga, destrucción de la nube con evidencia |
