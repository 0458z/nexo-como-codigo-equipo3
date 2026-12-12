# Para Roberto y Cristóbal — cómo seguimos con el proyecto (Equipo 3)

Hola equipo. Mi parte (**Integrante A — Xalapa**) ya está terminada, probada y en GitHub. Este documento les dice qué hay, qué le toca a cada uno y cómo subirlo **con su propia cuenta**, porque el profesor calcula el **factor individual (0.6–1.0)** con el historial de commits, la coevaluación y la defensa.

— Mario

## 1. Dónde está todo

| Qué | Dónde |
| --- | --- |
| Repositorio (privado) | https://github.com/0458z/nexo-como-codigo-equipo3 — les mando invitación como colaboradores; acéptenla desde su correo o en GitHub → *Notifications* |
| Índice de lo que pide el PDF y su estado | [`ENTREGABLES.md`](../../ENTREGABLES.md) |
| Cómo trabajar con git (ramas, commits, PR) | [`CONTRIBUTING.md`](../../CONTRIBUTING.md) |
| **Guía de Roberto (B)** | [`GUIA-INTEGRANTE-B-ROBERTO.md`](GUIA-INTEGRANTE-B-ROBERTO.md) |
| **Guía de Cristóbal (C)** | [`GUIA-INTEGRANTE-C-CRISTOBAL.md`](GUIA-INTEGRANTE-C-CRISTOBAL.md) |
| Cómo escribir y unir la documentación | [`docs/documentacion/UNIR-DOCUMENTACIONES.md`](../documentacion/UNIR-DOCUMENTACIONES.md) |
| Ejemplo de documentación terminada (mi parte) | [`docs/documentacion/01-integrante-a-xalapa.md`](../documentacion/01-integrante-a-xalapa.md) |
| Ejemplo de evidencias | [`evidencias/xalapa/`](../../evidencias/xalapa/) |

## 2. Lo que ya está hecho (lo pueden usar)

| Servicio de Xalapa | Dato para conectarse |
| --- | --- |
| VM `xal-idm01` (Debian 13, modo puente) | 10.10.10.10 · usuario `zeta` |
| DNS interno `sierraverde.test` | Servidor 10.10.10.10 · ya publica MX, SPF y DMARC; el DKIM lo agrega Roberto en `config/nexo.yml` |
| Directorio LDAP | `ldap://10.10.10.10:389` · base `dc=sierraverde,dc=test` · bind de lectura `cn=readonly` · OU por sede: Xalapa, Coatepec, Cordoba, Huatusco |
| Keycloak (inicio de sesión único) | `http://10.10.10.10:8080/realms/sierraverde` · clientes ya creados: `webmail` (Roberto) y `portal-trazabilidad` (Cristóbal) |
| Usuario de prueba | `zeta` (grupos: ti, trazabilidad, intranet, correo, monitoreo) |
| Punto de entrada | `.\nexo.ps1 up`, `validar`, `idempotencia`, `provision`, `reiniciar`, `destroy` (con `-Sede <sede>`) |
| Validación automática en GitHub | Cada push revisa secretos en todo el historial y la sintaxis del código (pestaña *Actions*) |

Las contraseñas **no** están en el repositorio: se las paso por mensaje privado para su `secrets/secretos.yml`.

## 3. Lo que le toca a cada uno

### Roberto — Integrante B (Coatepec)
Correo `sierraverde.test` con SPF/DKIM/DMARC por código · RAID por software · NAS accesible desde Linux y Windows con cuotas o permisos por área · respaldo automático de la BD de trazabilidad a NAS y a la nube · relay de correo para las alertas de Cristóbal.
➡ Paso a paso, datos y commits sugeridos: [`GUIA-INTEGRANTE-B-ROBERTO.md`](GUIA-INTEGRANTE-B-ROBERTO.md)

### Cristóbal — Integrante C (Córdoba / Huatusco / nube)
Nodo Windows Server 2025 por código · Zabbix que registra todos los nodos y alerta por correo · portal de trazabilidad (web + BD) en contenedor en la nube con HTTPS, VPN e inicio de sesión con Keycloak · prueba de carga con informe · **ADR de nube** · destrucción de la nube por código con evidencia de costos.
➡ Paso a paso, datos y commits sugeridos: [`GUIA-INTEGRANTE-C-CRISTOBAL.md`](GUIA-INTEGRANTE-C-CRISTOBAL.md)

## 4. Primeros pasos (los dos)

1. Acepten la invitación al repositorio.
2. Instalen Git, VirtualBox 7.2 y Vagrant 2.4.
3. Clonen y configuren **su** identidad (el correo de su cuenta de GitHub; si no, sus commits no cuentan como suyos):
   ```powershell
   git clone https://github.com/0458z/nexo-como-codigo-equipo3.git
   cd nexo-como-codigo-equipo3
   git config user.name  "Su Nombre Completo"
   git config user.email "correo-de-su-github@ejemplo.com"
   copy secrets\secretos.example.yml secrets\secretos.yml
   ```
4. En `config/nexo.yml`, pongan en `red.adaptador_puente` un adaptador de **su** PC (`VBoxManage list bridgedifs`).
5. Prueben que Xalapa les levanta: `.\nexo.ps1 up -Sede xalapa` y `.\nexo.ps1 validar -Sede xalapa` (25/25). Así ya pueden integrarse con DNS, LDAP y Keycloak.
6. Creen su rama (`sede/coatepec` o `sede/cordoba`) y empiecen con el paso 1 de su guía.

## 5. Reglas del equipo (resumen de CONTRIBUTING.md)

- **Cada quien hace sus propios commits con su cuenta.** Nadie sube trabajo a nombre de otro.
- Commits pequeños y frecuentes, con su letra: `[B] correo: …`, `[C] nube: …`.
- Todo cambio entra a `main` por **Pull Request**, y otro integrante lo revisa (en la defensa nos preguntan por partes que no son nuestras).
- Antes de cada PR: su sede construye desde cero, pasa sus pruebas y la segunda ejecución da `changed=0`.
- **Nunca** suban `secrets/secretos.yml`, contraseñas, tokens, llaves privadas, el estado de OpenTofu/Terraform (`*.tfstate`) ni capturas con la línea `Cookie:`. Un secreto expuesto anula el criterio (PDF §9.1).
- Si usan IA, decláralo en la sección 13 de su documentación (uso no declarado también anula el criterio).
- Si necesitan algo en mi parte (un registro DNS, una URI de retorno en Keycloak, el agente de Zabbix en Xalapa), avísenme y lo agrego yo en mi rama.

## 6. Lo que tenemos que acordar juntos

| Tema | Quiénes | Por qué |
| --- | --- | --- |
| Cómo llega el navegador a Keycloak cuando el portal está en la nube (proxy HTTPS en la nube o pruebas desde la VPN) | Cristóbal + Mario | Sin eso el inicio de sesión del portal no funciona desde internet |
| Cadena de conexión de la BD del portal y bucket de respaldos | Roberto + Cristóbal | Roberto programa el respaldo; Cristóbal crea la BD y el almacenamiento de objetos |
| Servidor SMTP y buzón para las alertas | Roberto + Cristóbal | Las alertas de Zabbix salen por el correo de Roberto |
| Agente de Zabbix en cada sede (rol `zabbix_agent` de Cristóbal) | Los tres | El monitoreo debe registrar **todos** los nodos automáticamente |
| Diagrama global, resumen del equipo y video completo | Los tres | Entregables del equipo (`00-general.md`) |

## 7. Fechas (hitos del PDF)

| Hito | Qué tiene que funcionar | Responsables |
| --- | --- | --- |
| **H1** — Revisión de arquitectura (15 min) | Diagrama, ADR por capa y repositorio inicial. **Cristóbal:** nodo Windows probado desde la primera semana | Todos |
| **H2** — Despliegue parcial | `nexo.ps1 up` levanta **al menos dos sedes y el portal en la nube**; enlace al repo y video corto | Roberto (2ª sede) + Cristóbal (portal) |
| **H3** — Entrega final y defensa (35 min) | Todo funcionando, documentación unida (`unir.bat`), video completo, nube destruida con evidencia; cada quien explica partes que no son suyas | Todos |

## 8. Checklist personal antes de la entrega

- [ ] Mi sede se construye desde cero con `nexo.ps1 up` y pasa sus pruebas.
- [ ] La segunda ejecución da `changed=0`.
- [ ] Mis ADR están en `docs/adr/` y llevan mi firma.
- [ ] Mi documentación (`docs/documentacion/0N-…md`) tiene las 13 secciones y `unir.bat` termina en OK.
- [ ] Mis evidencias están en `evidencias/<sede>/`, sin contraseñas ni cookies.
- [ ] Mis commits aparecen con mi nombre en GitHub (pestaña *Insights → Contributors*).
- [ ] Puedo explicar la parte de Xalapa (DNS, LDAP, Keycloak) y la del otro compañero.
