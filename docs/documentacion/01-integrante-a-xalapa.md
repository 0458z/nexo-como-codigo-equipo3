<!-- PARTE: A | SEDE: Xalapa | RESPONSABLE: Mario Gabriel Ocaña | VERSION: 1.0 | FECHA: 2026-12-11 -->
# Parte A — Sede Xalapa (Integrante A)

> **Responsabilidad:** directorio, proveedor de identidad, DNS interno y estructura base del repositorio.
> **Interlocutora del caso:** Ing. Renata Solís, Directora de TI.

## A.1 Datos generales

La sede Xalapa (corporativo) de Grupo Sierra Verde Agroindustrial queda definida como código y se reconstruye desde cero con un solo comando.

| Campo | Detalle |
| --- | --- |
| Proyecto | NEXO como Código — Proyecto Integrador Final |
| Experiencia educativa | Administración Avanzada de Servicios · LICIC · FEI · Universidad Veracruzana |
| Profesor | Dr. Juan Carlos Jiménez Márquez |
| Rol | Integrante A — Mario Gabriel Ocaña |
| Sede del caso | Xalapa (corporativo) |
| Interlocutora | Ing. Renata Solís, Directora de TI |
| Responsabilidad | Directorio, proveedor de identidad, DNS interno y estructura base del repositorio |
| Unidades que cubre | U5 Directorios y autenticación, U6 Virtualización y contenedores (nodo Debian 13), U8 Automatización (estructura del repositorio) |
| Repositorio | `nexo-como-codigo/` (git, rama `main`) |

## A.2 Resumen ejecutivo

La sede Xalapa se construye completa desde un entorno vacío con `nexo.ps1 up` y pasa 25 de 25 pruebas de aceptación. Una VM Debian 13 en modo puente aloja seis contenedores: DNS interno, directorio OpenLDAP, Keycloak con su base de datos y una intranet protegida por inicio de sesión único (SSO).

El usuario de prueba `zeta`, creado por código en el directorio, inicia sesión con la misma cuenta en el portal de trazabilidad y en la intranet. Esa es la evidencia verificable que pide la U5.

| Indicador | Resultado medido (2026-12-10) |
| --- | --- |
| Construcción desde cero | 35 min 39 s (dominado por descargas; ≈ 10 min con caché) |
| Pruebas de aceptación | 25 / 25 correctas en 15 s |
| Idempotencia (2ª ejecución) | `changed=0` en 53–55 tareas |
| Simulacro: contenedor Keycloak destruido | Recuperado en 2 min 28 s, sin pérdida de datos |
| Destrucción completa | 14 s |
| Secretos en el historial de git | 0 hallazgos |

## A.3 Arquitectura y flujos

Una sola VM, `xal-idm01`, aloja los seis contenedores de la sede; Keycloak es el centro: lee identidades del directorio y las entrega a cada servicio por OIDC.

![Arquitectura de la sede Xalapa](img/arquitectura-xalapa.png)

*Figura A.1 — Arquitectura de la sede Xalapa: 6 contenedores en una VM Debian 13.*

```mermaid
flowchart LR
  subgraph XAL["xal-idm01 · Debian 13 · 10.10.10.10/16 (puente)"]
    SSO["nexo-intranet-sso<br/>oauth2-proxy :4180"] --> APP["nexo-intranet-app<br/>whoami :8081"]
    SSO -- OIDC --> KC["nexo-keycloak<br/>Keycloak 26 :8080<br/>realm sierraverde"]
    KC --> DB[("nexo-keycloak-db<br/>PostgreSQL 17")]
    KC -- "federación solo lectura" --> LDAP["nexo-ldap<br/>OpenLDAP :389"]
    DNS["nexo-dns<br/>BIND 9 :53"]
  end
  U(("Usuario zeta")) -- ":4180" --> SSO
  P["Portal trazabilidad<br/>(nube · C)"] -- OIDC --> KC
  W["Webmail Roundcube<br/>(Coatepec · B)"] -- OIDC --> KC
  O["Otras sedes"] -- ":53" --> DNS
```

El inicio de sesión sigue cuatro pasos:

1. El usuario abre la intranet (puerto 4180) o el portal; el servicio lo redirige a Keycloak.
2. Keycloak valida usuario y contraseña con un bind contra OpenLDAP.
3. Keycloak emite un token con `preferred_username`, `groups` (de `ou=Grupos`) y `sede` (atributo `l`).
4. Al abrir el segundo servicio, Keycloak reconoce la sesión y no vuelve a pedir la contraseña.

El orden de arranque es docker → DNS → LDAP → base de datos → Keycloak → configuración del realm → intranet; el rol de Ansible lo respeta con esperas explícitas.

## A.4 Red y direccionamiento de la sede

La sede Xalapa usa la red 10.10.10.0/24 del plan común 10.10.0.0/16 (ver sección 0.4 del documento general).

### A.4.1 Adaptadores de la VM

| Adaptador | Modo | Dirección | Uso |
| --- | --- | --- | --- |
| eth0 | NAT | 10.0.2.15/24 | Canal de gestión que Vagrant exige (SSH en 127.0.0.1:2222). Sin servicios. |
| eth1 | **Puente** sobre `Hyper-V Virtual Ethernet Adapter #2` | 192.168.1.252/24 (DHCP de la LAN) + **10.10.10.10/16** | Red de servicios |

La interfaz puente tiene MAC fija (08:00:27:A0:10:0A). Ansible la localiza por esa MAC y un servicio systemd (`nexo-ip-sede`) le asigna la IP del plan en cada arranque.

### A.4.2 Puertos publicados en el anfitrión (127.0.0.1)

| Anfitrión | VM | Servicio |
| --- | --- | --- |
| 8080 | 8080 | Keycloak (consola y OIDC) |
| 4180 | 4180 | Intranet con SSO |
| 1389 | 389 | LDAP |
| 1053 | 53/tcp | DNS |

## A.5 Servicios implementados

La sede Xalapa ofrece tres servicios al resto del grupo: DNS interno, directorio LDAP e inicio de sesión único con Keycloak.

### A.5.1 DNS interno (BIND 9)

BIND 9 es autoritativo para `sierraverde.test` y para la inversa `10.10.in-addr.arpa`; resuelve recursivamente solo para redes confiables (10.10.0.0/16, 192.168.0.0/16, 172.16.0.0/12). Las zonas se generan desde `config/nexo.yml` y su número de serie se deriva del contenido, por lo que una ejecución sin cambios no la modifica.

| Registro | Tipo | Valor |
| --- | --- | --- |
| xal-idm01, cot-mail01, cor-win01, hua-mon01 | A + PTR | IP de cada sede |
| ns1, nas, portal | A | 10.10.10.10, 10.10.20.20, 10.10.100.10 |
| ldap, sso, intranet | CNAME | xal-idm01 |
| mail / monitoreo | CNAME | cot-mail01 / hua-mon01 |
| @ | MX 10 | mail.sierraverde.test |
| @ | TXT (SPF) | `v=spf1 mx -all` |
| \_dmarc | TXT | `v=DMARC1; p=quarantine; adkim=s; aspf=s` |
| DKIM | TXT | Lo agrega el Integrante B en `dns_txt_extra` |

### A.5.2 Directorio LDAP (OpenLDAP)

OpenLDAP guarda el árbol `dc=sierraverde,dc=test` con una OU por sede, cada una con `Usuarios` y `Equipos`, más dos OU globales. Toda la estructura está en `ansible/vars/directorio.yml` y Ansible corrige cualquier deriva (atributos y membresías en modo `exact`).

- `dc=sierraverde,dc=test`
  - `ou=Xalapa` → `ou=Usuarios`, `ou=Equipos`
  - `ou=Coatepec` → `ou=Usuarios`, `ou=Equipos`
  - `ou=Cordoba` → `ou=Usuarios`, `ou=Equipos`
  - `ou=Huatusco` → `ou=Usuarios`, `ou=Equipos`
  - `ou=Grupos` → grupos `groupOfNames`
  - `ou=Servicios` → cuentas de servicio
  - `cn=readonly` → cuenta de solo lectura que usa Keycloak

#### Usuarios de prueba

Son `inetOrgPerson` + `posixAccount`; la contraseña inicial sale de `secrets/secretos.yml` y se fija con la operación LDAP de cambio de contraseña (hash del lado del servidor).

| uid | Nombre | Sede (`l`) | Puesto | Grupos |
| --- | --- | --- | --- | --- |
| zeta | Zeta Prueba | Xalapa | Usuario de prueba SSO | grp-ti, grp-trazabilidad, grp-intranet, grp-correo, grp-monitoreo |
| rsolis | Renata Solis | Xalapa | Directora de TI | grp-ti, grp-trazabilidad, grp-intranet, grp-monitoreo |
| imendoza | Ivan Mendoza | Coatepec | Encargado de sede | grp-trazabilidad, grp-correo |
| turibe | Tomas Uribe | Cordoba | Responsable de TI | grp-ti, grp-monitoreo |
| preyes | Paola Reyes | Huatusco | Responsable de calidad | grp-trazabilidad, grp-intranet |

#### Grupos

| Grupo | Para qué sirve |
| --- | --- |
| grp-ti | Personal de TI (administración) |
| grp-trazabilidad | Acceso al portal de trazabilidad de lotes |
| grp-intranet | Acceso a la intranet corporativa (lo exige oauth2-proxy) |
| grp-correo | Usuarios de webmail |
| grp-monitoreo | Consulta del tablero de monitoreo |

### A.5.3 Proveedor de identidad (Keycloak)

Keycloak 26.4 con PostgreSQL 17 publica el realm `sierraverde`, federado en solo lectura con OpenLDAP; usuarios y grupos vienen del directorio y nunca se crean a mano en Keycloak. Realm, federación, mapeos y clientes se configuran con los módulos `community.general.keycloak_*`.

| Elemento | Configuración |
| --- | --- |
| Realm | `sierraverde`, idioma por defecto español, protección contra fuerza bruta, sin auto-registro, `sslRequired: none` (solo laboratorio) |
| Federación | `ldap-sierraverde` → `ldap://openldap:389`, bind `cn=readonly`, búsqueda en subárbol, modo READ\_ONLY, importación activada |
| Mapeos LDAP | username ← `uid`, email ← `mail`, nombre ← `givenName`, apellido ← `sn`, sede ← `l`, grupos ← `ou=Grupos` (`member`) |
| Ámbito `groups` | Ámbito de cliente con el mapeo de membresía de grupos; por defecto en los tres clientes |
| Administrador | Usuario de arranque definido en `secrets/secretos.yml` (`KC_BOOTSTRAP_ADMIN_*`) |
| Salud | `http://127.0.0.1:9000/health/ready` (solo dentro de la VM) |

#### Clientes OIDC

Cada servicio con inicio de sesión único es un cliente confidencial con PKCE S256; su secreto vive en `secrets/secretos.yml`. Los tokens incluyen `preferred_username`, `email`, `groups` y `sede`.

| Cliente | Servicio | Dueño | URI de retorno |
| --- | --- | --- | --- |
| `portal-trazabilidad` | Portal de trazabilidad de lotes (nube) | Integrante C | `https://portal.sierraverde.test/*`, `https://*.azurewebsites.net/*`, `http://localhost:*` |
| `intranet-xalapa` | Intranet corporativa (oauth2-proxy + app) | Integrante A | `http://localhost:4180/oauth2/callback` y variantes por nombre e IP |
| `webmail` | Roundcube | Integrante B | `https://mail.sierraverde.test/*` |

#### Segundo servicio con SSO: intranet de Xalapa

oauth2-proxy (proveedor `keycloak-oidc`) protege una aplicación web y solo deja pasar a miembros de `grp-intranet`. Al entrar, el servicio recibe la identidad en cabeceras: `X-Forwarded-Preferred-Username: zeta`, `X-Forwarded-Email: zeta@sierraverde.test` y `X-Forwarded-Groups` con los cinco grupos LDAP de zeta. Se probó en el navegador el 2026-12-10.

## A.6 Código y automatización

El código de la sede está en el repositorio común (estructura descrita en la sección 0.5 del documento general).

| Archivo | Función |
| --- | --- |
| `ansible/xalapa.yml` | Playbook de la sede: roles `comun`, `docker`, `dns`, `ldap`, `keycloak`, `intranet` |
| `ansible/vars/directorio.yml` | OU, usuarios y grupos del directorio |
| `ansible/vars/identidad.yml` | Imágenes, realm y clientes OIDC de Keycloak |
| `ansible/roles/dns/templates/` | `named.conf` y zonas generadas desde `config/nexo.yml` |
| `tests/validar-xalapa.sh` | 25 pruebas de aceptación |
| `config/nexo.yml` → `sedes.xalapa` | Hostname, IP, MAC del puente, RAM, CPU, puertos |

| Acción | Comando | Qué hace |
| --- | --- | --- |
| Crear | `.\nexo.ps1 up` | Descarga la caja con reintentos, crea las VM y las configura |
| Validar | `.\nexo.ps1 validar` | Ejecuta las pruebas de aceptación dentro de la VM |
| Idempotencia | `.\nexo.ps1 idempotencia` | Reaplica Ansible y exige `changed=0` |
| Reaplicar | `.\nexo.ps1 provision` | Corrige deriva o recupera un componente |
| Reiniciar | `.\nexo.ps1 reiniciar` | Reinicia la VM y reaplica |
| Destruir | `.\nexo.ps1 destroy` | Destruye las VM (y la nube, si existe su script) |

Todas aceptan `-Sede xalapa` para actuar sobre una sola sede.

## A.7 Decisiones de arquitectura (ADR)

Cada capa se eligió comparando al menos dos alternativas; los ADR completos (contexto, opciones, criterios, decisión, consecuencias y fuentes) están en `docs/adr/`. El ADR de la capa de nube corresponde al Integrante C.

| ADR | Capa | Decisión | Alternativas descartadas | Por qué | Consecuencia aceptada |
| --- | --- | --- | --- | --- | --- |
| 001 | Aprovisionamiento | Vagrant 2.4 + VirtualBox 7.2 | OpenTofu con proveedor VirtualBox, scripts VBoxManage | Declarativo, proveedor oficial y maduro, integra Ansible sin pasos extra | Vagrant exige un adaptador NAT de gestión; los servicios van por el puente |
| 002 | Configuración | Ansible en modo `ansible_local` | Salt, Puppet, cloud-init | Sin agente, idempotente por módulo, módulos para LDAP, Keycloak y Docker; corre igual con anfitrión Windows | La VM necesita internet para instalar Ansible |
| 003 | Contenedores | Docker Engine de Debian gestionado con `community.docker` | Podman, k3s | Paquete oficial de Debian 13, bajo consumo, Ansible corrige la deriva contenedor por contenedor | `osixia/openldap` ya no se actualiza; versión fijada |
| 004 | Directorio, identidad y DNS | OpenLDAP + Keycloak 26 + BIND 9 | AD + AD FS, FreeIPA, Samba AD | Contenedorizable, automatizable desde Linux, OIDC/SAML listo, \~1.2 GB de RAM | El nodo Windows no se une a un dominio AD |

Si se cae el proveedor de identidad, las sesiones abiertas siguen hasta expirar pero nadie inicia sesiones nuevas en portal, intranet ni webmail; el acceso SSH administrativo a las VM no se pierde. Keycloak se recupera con `nexo.ps1 provision`.

## A.8 Validación y evidencias

Las 25 pruebas de `tests/validar-xalapa.sh` pasan tras una construcción desde cero y tras el simulacro de desastre. Se ejecutan con `.\nexo.ps1 validar` y dejan bitácora en `logs/`.

| Grupo | Pruebas | Qué comprueba |
| --- | --- | --- |
| Red | 1 | 10.10.10.10/16 asignada a la interfaz puente |
| Contenedores | 6 | Los seis contenedores en ejecución |
| DNS | 6 | A, CNAME, MX, SPF + DMARC, PTR y recursión a internet |
| LDAP | 6 | Cuatro OU con Usuarios y Equipos, cinco usuarios, bind de zeta |
| Keycloak | 2 | Salud y publicación OIDC del realm |
| Inicio de sesión único | 4 | zeta obtiene token en `portal-trazabilidad` y en `intranet-xalapa`; el flujo del navegador con PKCE y ámbito `groups` es aceptado; la intranet sin sesión redirige a Keycloak |

**Evidencia de SSO en navegador:** al entrar a http://localhost:4180 como `zeta`, la intranet muestra `X-Forwarded-Preferred-Username: zeta` y `X-Forwarded-Groups` con los cinco grupos LDAP (captura sin la línea `Cookie`).

## A.9 Tiempos medidos y ficha as-built

### A.9.1 Ficha *as-built*

| Campo | Valor |
| --- | --- |
| VM | `NEXO-XAL-IDM01` (grupo `/NEXO` en VirtualBox) |
| Sistema | Debian GNU/Linux 13 (trixie), caja `bento/debian-13` v202510.26.0 |
| Recursos | 2 vCPU, 2560 MB de RAM, disco dinámico de 64 GB con caché de E/S del anfitrión |
| Usuario administrativo | `zeta` (sudo), contraseña en `secrets/secretos.yml` |
| Contenedores | nexo-dns (bind9 9.20), nexo-ldap (openldap 1.5.0), nexo-keycloak (26.4), nexo-keycloak-db (postgres 17), nexo-intranet-sso (oauth2-proxy 7.7.1), nexo-intranet-app (whoami 1.10.3) |
| Volúmenes | nexo-ldap-datos, nexo-ldap-config, nexo-keycloak-db |
| Equipo de referencia | Intel i5-8350U, 16 GB de RAM, Windows 11 Pro con Hyper-V, VirtualBox 7.2.8, Vagrant 2.4.9 |

### A.9.2 Tiempos

| Operación | Comando | Tiempo | Resultado |
| --- | --- | --- | --- |
| Construcción desde cero (caja descargada) | `up` | 35 min 39 s | 56 tareas, 0 fallos |
| Pruebas de aceptación | `validar` | 15 s | 25 / 25 |
| Segunda ejecución | `idempotencia` | 1 min 15 s – 1 min 26 s | `changed=0` |
| Simulacro: contenedor Keycloak destruido | `provision` | 2 min 28 s | Solo se recreó Keycloak; 5 usuarios intactos |
| Destrucción completa | `destroy` | 14 s | Sin rastro en VirtualBox |

La construcción desde cero tarda sobre todo por descargar paquetes Debian e imágenes de contenedor con una conexión de 60 KB/s a 4 MB/s; con esas descargas ya hechas la configuración tarda alrededor de 10 minutos.

## A.10 Runbook de recuperación

Ningún componente se repara a mano: toda recuperación se hace con `nexo.ps1`, y después `nexo.ps1 validar` confirma el servicio.

| Componente | Cómo se detecta | Cómo se reconstruye | RTO |
| --- | --- | --- | --- |
| VM `xal-idm01` completa | Monitoreo: host inalcanzable; `vagrant status` = not created | `nexo.ps1 destroy -Sede xalapa` y `nexo.ps1 up -Sede xalapa` | 14 s + 35 min 39 s medidos (≈ 10 min con caché) |
| Contenedor `nexo-keycloak` | Puerto 8080 cerrado; portal e intranet no inician sesión | `nexo.ps1 provision -Sede xalapa` (datos en volumen) | 2 min 28 s medidos |
| Contenedor `nexo-ldap` | Login con «invalid credentials»; `ldapsearch` sin respuesta | `nexo.ps1 provision`: recrea el contenedor y reaplica OU, usuarios y grupos | < 3 min (mismo mecanismo) |
| Contenedor `nexo-dns` o deriva en zonas | `dig @10.10.10.10 xal-idm01.sierraverde.test` sin respuesta o erróneo | `nexo.ps1 provision` regenera las zonas | < 3 min (mismo mecanismo) |
| Volumen de Keycloak perdido | El realm `sierraverde` no existe | `nexo.ps1 provision`: realm, federación y clientes salen del código; usuarios de LDAP | < 3 min (mismo mecanismo) |
| Secreto expuesto | Hallazgo de `tools/buscar-secretos.bat` | Cambiar el valor en `secretos.yml` y `nexo.ps1 provision` | < 10 min |

## A.11 Problemas encontrados y lecciones

| Problema | Causa | Corrección en el código |
| --- | --- | --- |
| La caja `bento/debian-13` «no soporta el proveedor» | Vagrant no detectó la arquitectura (la caja publica amd64 y arm64) | `box_architecture = 'amd64'` |
| La descarga de la caja se cortó al 85 % | Conexión inestable | `nexo.ps1 up` reintenta hasta 8 veces; Vagrant reanuda la descarga |
| No se encontraba la interfaz puente | Ansible 2.19 cambió el acceso a los datos de interfaces | Búsqueda por MAC sobre `ansible_facts` + verificación con `assert` |
| Keycloak no importaba usuarios («null username») | El módulo no creó los mapeos LDAP por defecto | Mapeos username, email, nombre y apellido declarados en el código |
| La VM se congeló y su disco quedó de solo lectura | El anfitrión tenía ≈ 450 MB de RAM libres | VM a 2560 MB, heap de Keycloak a 512 MB, caché de E/S del anfitrión; VM destruida y reconstruida desde código |
| `vagrant reload` fallaba (`ifup@br-*`) | Vagrant reinicia las interfaces de Docker al fijar el hostname en Debian | El hostname lo asigna Ansible, no Vagrant |
| Segunda ejecución con `changed=2` | Keycloak agrega atributos por defecto que el código no declaraba | Atributos declarados explícitamente |
| Intranet con error 403 `invalid_scope` | oauth2-proxy pide el ámbito `groups`, que no existía | Ámbito `groups` creado y asignado; nueva prueba del flujo del navegador con PKCE |
| La VM perdía 10.10.10.10 al reiniciar | Vagrant reinicia la interfaz puente en cada arranque y borra la IP extra | Hook `/etc/network/if-up.d/nexo-ip-sede` + tarea de Ansible que la reaplica si falta |

Antes de la defensa conviene cerrar Docker Desktop, navegadores y VM ajenas: con menos de 1 GB de RAM libre la VM sufre bloqueos de CPU.

## A.12 Integración con otras sedes

| Sede | Integrante | Qué toma de Xalapa | Qué debe hacer en el repositorio |
| --- | --- | --- | --- |
| Coatepec | B | Cliente OIDC `webmail`; registros MX, SPF y DMARC; usuarios de `grp-correo` | Crear `ansible/coatepec.yml`, activar la sede y publicar su DKIM en `dns_txt_extra` |
| Córdoba | C | DNS 10.10.10.10; posible autenticación LDAP (`ldap://10.10.10.10`, bind `cn=readonly`) | Definir la caja de Windows Server 2025 y completar el bloque `winrm` del `Vagrantfile` |
| Huatusco | C | Host `xal-idm01` a monitorear: 53/udp, 389/tcp, 8080/tcp, 4180/tcp | Registrar el nodo en el monitoreo y alertar por el correo de B |
| Nube | C | Cliente OIDC `portal-trazabilidad`, emisor `http://10.10.10.10:8080/realms/sierraverde` por la VPN | Configurar el portal con ese emisor; `sedes/nube/destruir.ps1` se ejecuta con `nexo.ps1 destroy` |

**Cómo levantar solo Xalapa:**

Cualquier integrante puede levantar Xalapa en su equipo con VirtualBox 7.2, Vagrant 2.4 y 3 GB de RAM libres; no hace falta instalar Ansible en el anfitrión.

1. Copiar `secrets/secretos.example.yml` a `secrets/secretos.yml` y llenar los valores.
2. Poner en `red.adaptador_puente` de `config/nexo.yml` un nombre que liste `VBoxManage list bridgedifs`.
3. Ejecutar `.\nexo.ps1 up` (o doble clic en `1-crear.bat`).
4. Ejecutar `.\nexo.ps1 validar` y comprobar 25 / 25.
5. Abrir http://localhost:4180 e iniciar sesión con `zeta`; la consola de Keycloak está en http://localhost:8080.

## A.13 Declaración de uso de IA y fuentes

El código y la documentación de la sede Xalapa se generaron con asistencia de Claude (Anthropic) y se verificaron ejecutándolos en el equipo de referencia.

| Aspecto | Detalle |
| --- | --- |
| Herramienta | Claude (Anthropic), asistente de IA |
| Qué generó | `Vagrantfile`, `nexo.ps1` / `nexo.sh`, roles de Ansible, `tests/validar-xalapa.sh`, herramientas de `tools/`, ADR y documentos de `docs/` |
| Cómo se verificó | Construcción completa desde cero, 25 / 25 pruebas, dos ejecuciones con `changed=0`, simulacro de recuperación medido, inicio de sesión real en el navegador y revisión del historial de git sin secretos |
| Correcciones | Los ocho errores detectados en las pruebas (tabla de problemas encontrados) se corrigieron en el código y quedan en el historial de commits |
| Responsabilidad | El Integrante A revisó cada archivo y puede explicar su funcionamiento en la defensa |

### A.13.1 Fuentes consultadas

- [Documentación de Vagrant](https://developer.hashicorp.com/vagrant/docs)
- [Cajas Bento (Chef)](https://github.com/chef/bento)
- [Colección community.general de Ansible](https://docs.ansible.com/ansible/latest/collections/community/general/)
- [Colección community.docker de Ansible](https://docs.ansible.com/ansible/latest/collections/community/docker/)
- [Keycloak en contenedores](https://www.keycloak.org/server/containers) y [federación LDAP de Keycloak](https://www.keycloak.org/docs/latest/server_admin/#_ldap)
- [Imagen osixia/openldap](https://github.com/osixia/docker-openldap) y [guía de administración de OpenLDAP 2.6](https://www.openldap.org/doc/admin26/)
- [Documentación de BIND 9](https://bind9.readthedocs.io/) e [imagen oficial de ISC](https://hub.docker.com/r/internetsystemsconsortium/bind9)
- Proyecto Integrador Final «NEXO como Código», Dr. Juan Carlos Jiménez Márquez
