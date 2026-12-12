# ADR-002 · Capa de configuración: Ansible (modo `ansible_local`)

- **Estado:** Aceptado · **Responsable:** Mario Gabriel Ocaña, Integrante A · **Fecha:** 2026-12-10

## Contexto
La configuración debe ser idempotente (dos ejecuciones seguidas sin cambios), servir para Linux y
Windows y no guardar secretos en el repositorio. Los anfitriones del equipo son Windows, donde
Ansible no corre como controlador.

## Opciones consideradas
| Criterio | Ansible | Salt | Puppet | cloud-init + scripts |
|---|---|---|---|---|
| Agente | No (SSH/WinRM) | Sí (minion) | Sí | No |
| Linux y Windows | Sí (módulos `ansible.windows`) | Sí | Sí | Solo arranque |
| Idempotencia | Por módulo (declarativo) | Sí | Sí | Débil |
| Módulos LDAP/Keycloak/Docker | `community.general`, `community.docker` | Limitados | Limitados | No |
| Curva de aprendizaje | Baja (YAML) | Media | Alta (DSL) | Baja |

## Decisión
**Ansible**, ejecutado por Vagrant con `ansible_local` (Ansible se instala dentro de la VM desde
los repositorios de Debian), de modo que funciona igual en Windows, Linux y macOS.
- Idempotencia: solo módulos declarativos; los `command` llevan `changed_when: false`; el número de
  serie DNS se deriva del contenido (no de la fecha).
- Secretos: `secrets/secretos.yml` (ignorado por git) se carga con `vars_files`; las tareas con
  secretos usan `no_log: true`.

## Consecuencias aceptadas
- La VM necesita salida a internet para instalar Ansible (bootstrap).
- El nodo Windows (Integrante C) se configurará desde un nodo Linux vía WinRM.

## Fuentes
- https://docs.ansible.com/ansible/latest/collections/community/general/
- https://docs.ansible.com/ansible/latest/collections/community/docker/

---
**Firmado:** Mario Gabriel Ocaña — Integrante A (Sede Xalapa), responsable de la capa · Equipo 3 · 2026-12-10
