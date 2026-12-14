# ADR-006 · Monitoreo y alertas: Zabbix 7.0 LTS en contenedores con autorregistro

- **Estado:** Aceptado · **Responsable:** Cristóbal Pérez Sánchez, Integrante C (Huatusco) · **Fecha:** 2026-12-12

## Contexto
La plataforma de monitoreo debe registrar **automáticamente** todos los nodos (Debian, Windows
Server 2025 y la VM de la nube), mostrar un tablero con todos los hosts en verde y enviar alertas por
el correo de la Parte B (SMTP de Coatepec, 10.10.20.10:25). Debe crearse y configurarse por código,
sin clics, y ser idempotente.

## Opciones consideradas
| Criterio | Zabbix 7.0 LTS | Prometheus + Alertmanager + Grafana | Nagios Core |
|---|---|---|---|
| Alta automática de nodos | Autorregistro nativo por `HostMetadata` | Descubrimiento de servicios (requiere configurarlo) | Manual / plugins |
| Agente para Windows | Agente 2 oficial (MSI) | windows_exporter | NSClient++ |
| Alertas por correo | Integradas (tipo de medio Email) | Alertmanager (componente aparte) | Integradas |
| Configuración por código | API JSON-RPC + plantillas YAML | Archivos YAML | Archivos de texto |
| Plantilla ya hecha por la Parte B | Sí («NEXO Sede», Zabbix 7.0) | No | No |
| Sugerido en el PDF | Sí | — | — |
| Soporte | LTS hasta 2029 | Continuo | Continuo |

## Decisión
**Zabbix 7.0 LTS** en tres contenedores en `hua-mon01` (PostgreSQL 16, servidor, web en el puerto 8081),
desplegados con Ansible (rol `zabbix_server`). La configuración se hace por la API con
`configurar-zabbix.py` (idempotente): contraseña del Admin desde secretos, correo de alertas, plantillas
y acciones de autorregistro. Cada nodo lleva el **agente 2** con `HostMetadata="sierraverde <so> <sede>"`
(rol `zabbix_agent` en Linux, `sedes/cordoba/configurar.ps1` en Windows, cloud-init en la nube):

| Palabra en la metadata | Plantilla enlazada |
|---|---|
| `sierraverde` | (alta del equipo + grupo «Sedes NEXO») |
| `linux` | Linux by Zabbix agent active |
| `windows` | Windows by Zabbix agent active |
| `coatepec` | NEXO Sede (RAID, antigüedad del respaldo; Parte B) |

## Consecuencias aceptadas
- Checks **activos**: los agentes inician la conexión al puerto 10051 de hua-mon01 (la nube, por el túnel).
- hua-mon01 es punto único del monitoreo; su base vive en un volumen persistente y se reconstruye con
  `.\nexo.ps1 up -Sede huatusco` (la configuración se reaplica sola por la API).
- El equipo de fábrica «Zabbix server» se desactiva (buscaría un agente inexistente dentro de su contenedor).
- El SMTP de laboratorio es sin TLS ni autenticación, limitado por Postfix a 10.10.0.0/16.

## Fuentes
- Zabbix 7.0, autorregistro: https://www.zabbix.com/documentation/7.0/en/manual/discovery/auto_registration
- Imágenes Docker oficiales de Zabbix: https://hub.docker.com/u/zabbix
- Agente para Windows (MSI): https://www.zabbix.com/documentation/7.0/en/manual/installation/install_from_packages/win_msi
- Paquete zabbix-agent2 en Debian 13: https://packages.debian.org/source/zabbix

---
**Firmado:** Cristóbal Pérez Sánchez — Integrante C (Huatusco), responsable de la capa · Equipo 3 · 2026-12-12
