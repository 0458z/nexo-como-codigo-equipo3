# Cómo unir las documentaciones del equipo — NEXO como Código

Cada integrante escribe **su parte** con la misma estructura; al final, un script las une en `DOCUMENTACION-FINAL.md` (y en Word si está instalado pandoc). Si los tres seguimos estas reglas, el documento final queda con una sola numeración, un solo estilo y sin datos que se contradigan.

## 1. Archivos y orden

Todo vive en `docs/documentacion/` del repositorio:

| Archivo | Quién lo escribe | Contenido |
| --- | --- | --- |
| `00-general.md` | Los tres (lo inició A) | Portada, equipo, arquitectura global, plan de red, repositorio, índice de ADR, indicadores, condiciones de aprobación |
| `01-integrante-a-xalapa.md` | Integrante A — Mario Gabriel Ocaña | Parte A — Sede Xalapa (**ya terminada**) |
| `02-integrante-b-coatepec.md` | Integrante B — Roberto Pérez de la Garza | Parte B — Sede Coatepec |
| `03-integrante-c-cordoba-huatusco.md` | Integrante C — Cristóbal Pérez Sánchez | Parte C — Córdoba / Huatusco y nube |
| `99-cierre.md` *(opcional)* | Los tres | Evidencia de costos y destrucción de la nube, conclusiones |
| `PLANTILLA-parte.md` | — | Plantilla que copian B y C |
| `img/` | Cada quien | Imágenes con prefijo de su sede |
| `unir.ps1` / `unir.sh` | — | Une todo y revisa errores |

El script une los archivos **en orden por número** (`00`, `01`, `02`, `03`, `99`). No cambien los prefijos.

## 2. Cómo empezar tu parte (B y C)

Cada quien escribe y sube **su** parte con **su** cuenta de GitHub (ver `CONTRIBUTING.md`): el historial de commits cuenta para el factor individual.

1. Copia `PLANTILLA-parte.md` como `02-integrante-b-coatepec.md` (B) o `03-integrante-c-cordoba-huatusco.md` (C).
2. Reemplaza **todas** las `X` de los títulos por tu letra: `## B.1 Datos generales`, `## C.5.2 …`.
3. Llena la primera línea (comentario `<!-- PARTE: … -->`) con tu letra, sede, nombre, versión y fecha.
4. Usa `01-integrante-a-xalapa.md` como ejemplo de cuánto detalle poner en cada sección.

## 3. Estructura obligatoria de cada parte

Las 13 secciones van **con estos nombres y en este orden**. Si una no aplica, se deja con la frase «No aplica a esta sede» y una línea de por qué. Así el lector encuentra lo mismo en el mismo lugar de cada parte.

| N.º | Sección | Qué va ahí |
| --- | --- | --- |
| 1 | Datos generales | Tabla: rol, sede, interlocutor, responsabilidad, unidades que cubre |
| 2 | Resumen ejecutivo | Primera frase = resultado; tabla de indicadores medidos |
| 3 | Arquitectura y flujos | Diagrama de la sede (`img/arquitectura-<sede>.png` + bloque mermaid opcional) y flujos |
| 4 | Red y direccionamiento de la sede | Adaptadores de la VM (puente) y puertos publicados |
| 5 | Servicios implementados | Una subsección por servicio (`X.5.1`, `X.5.2`…) |
| 6 | Código y automatización | Tabla de archivos del repositorio de tu sede |
| 7 | Decisiones de arquitectura (ADR) | Tabla resumen de tus ADR (los completos en `docs/adr/`) |
| 8 | Validación y evidencias | Tabla de pruebas y qué comprueban |
| 9 | Tiempos medidos y ficha as-built | Ficha de la VM y tabla de tiempos |
| 10 | Runbook de recuperación | Tabla: componente, detección, reconstrucción, RTO |
| 11 | Problemas encontrados y lecciones | Tabla: problema, causa, corrección en el código |
| 12 | Integración con otras sedes | Qué ofreces a las demás sedes y qué tomas de ellas |
| 13 | Declaración de uso de IA y fuentes | Tabla de uso de IA + lista de fuentes con enlace |

## 4. Reglas de formato (para que todo cuadre)

### 4.1 Títulos y numeración

| Nivel | Formato | Ejemplo |
| --- | --- | --- |
| Título de la parte | `# Parte X — Sede … (Integrante X)` | `# Parte B — Sede Coatepec (Integrante B)` |
| Sección | `## X.n Nombre` | `## B.5 Servicios implementados` |
| Subsección | `### X.n.m Nombre` | `### B.5.1 Correo (Postfix + Dovecot)` |
| Detalle | `#### Nombre` (sin número) | `#### Buzones de prueba` |

- Solo **un** `#` por archivo (el título de la parte).
- Figuras: `*Figura X.n — descripción.*` debajo de la imagen. Tablas sin numerar.

### 4.2 Tablas que deben tener las mismas columnas

Usen exactamente estos encabezados; el script de unión y el lector final dependen de ellos.

| Tabla | Columnas |
| --- | --- |
| Adaptadores | `Adaptador \| Modo \| Dirección \| Uso` |
| Puertos | `Anfitrión \| VM \| Servicio` |
| ADR | `ADR \| Capa \| Decisión \| Alternativas descartadas \| Por qué \| Consecuencia aceptada` |
| Pruebas | `Grupo \| Pruebas \| Qué comprueba` |
| Tiempos | `Operación \| Comando \| Tiempo \| Resultado` |
| Runbook | `Componente \| Cómo se detecta \| Cómo se reconstruye \| RTO` |
| Problemas | `Problema \| Causa \| Corrección en el código` |
| Integración | `Sede \| Integrante \| Qué toma de esta sede \| Qué debe hacer` |

### 4.3 Datos comunes (no inventar otros)

Estos valores salen de `config/nexo.yml`. Si alguno cambia, se cambia **ahí** y en `00-general.md`, nunca solo en una parte.

| Dato | Valor |
| --- | --- |
| Dominio | `sierraverde.test` |
| Plan de red | 10.10.0.0/16, una /24 por sede |
| Xalapa | 10.10.10.0/24 — `xal-idm01` 10.10.10.10 |
| Coatepec | 10.10.20.0/24 — `cot-mail01` 10.10.20.10, `nas` 10.10.20.20 |
| Córdoba | 10.10.30.0/24 — `cor-win01` 10.10.30.10 |
| Huatusco | 10.10.40.0/24 — `hua-mon01` 10.10.40.10 |
| Nube (VPN) | 10.10.100.0/24 — `portal` 10.10.100.10 |
| DNS interno | 10.10.10.10 |
| Directorio | `ldap://10.10.10.10:389`, base `dc=sierraverde,dc=test`, bind de lectura `cn=readonly` |
| Proveedor de identidad | `http://10.10.10.10:8080/realms/sierraverde` |
| Clientes OIDC | `portal-trazabilidad` (C), `intranet-xalapa` (A), `webmail` (B) |
| Usuario de prueba | `zeta` (contraseña en `secrets/secretos.yml`, nunca en el documento) |
| Usuario de las VM | `zeta` |
| Adaptador de servicios | Modo **puente**; el adaptador NAT es solo gestión de Vagrant |
| Punto de entrada | `nexo.ps1` / `nexo.sh` con `up`, `validar`, `idempotencia`, `provision`, `reiniciar`, `destroy` |

### 4.4 Escritura

- Español, impersonal o en tercera persona («La sede Xalapa…», no «yo hice…»).
- Primera frase de cada sección = el resultado, con número si lo hay.
- Comandos, archivos, hosts y variables entre comillas invertidas: `nexo.ps1 up`, `config/nexo.yml`.
- Tiempos como `2 min 28 s`; fechas como `2026-12-10`; tamaños con unidad (`2560 MB`).
- Términos fijos: «inicio de sesión único (SSO)», «modo puente», «idempotencia», «RTO», «as-built», «runbook».
- **Nunca** pegar contraseñas, secretos, tokens ni la línea `Cookie:` de una captura. Si una captura los muestra, tápalos.

### 4.5 Imágenes

- Guardar en `img/` con prefijo de sede: `img/arquitectura-coatepec.png`, `img/coatepec-raid.png`.
- Enlazar con ruta relativa: `![Texto](img/archivo.png)`.

## 5. Unir las partes

Cuando las tres partes estén listas, desde `docs/documentacion/`:

| Sistema | Comando | Doble clic |
| --- | --- | --- |
| Windows | `powershell -ExecutionPolicy Bypass -File unir.ps1` | `unir.bat` |
| Linux / macOS | `bash unir.sh` | — |

El script:

1. Revisa cada parte: que tenga las 13 secciones con su letra, que no queden `X.` sin reemplazar, que las imágenes existan y que no haya contraseñas ni secretos visibles.
2. Une `00`, `01`, `02`, `03` y `99` en ese orden, con salto de página entre partes, y genera un índice.
3. Escribe `DOCUMENTACION-FINAL.md` y, si está instalado [pandoc](https://pandoc.org), también `DOCUMENTACION-FINAL.docx`.
4. Muestra un resumen: `OK` o la lista de problemas que hay que corregir antes de entregar.

Si el script reporta problemas, se corrigen **en la parte de cada quien** y se vuelve a unir; `DOCUMENTACION-FINAL.md` nunca se edita a mano.

## 6. Lista de revisión antes de entregar

- [ ] Las tres partes tienen las 13 secciones con su letra.
- [ ] Los datos de red, dominio, clientes OIDC y comandos coinciden con la sección 4.3.
- [ ] `00-general.md`: nombres de B y C, diagrama global, índice de ADR (incluye el de nube) y tabla 0.7 completa.
- [ ] Cada parte tiene su declaración de uso de IA.
- [ ] Ninguna captura muestra contraseñas, tokens ni cookies.
- [ ] `unir.ps1` termina con `OK`.
- [ ] Se exportó a Word o PDF y se revisó que las imágenes y tablas se vean bien.
