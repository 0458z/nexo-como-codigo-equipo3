# ADR-001 · Capa de aprovisionamiento: Vagrant sobre VirtualBox

- **Estado:** Aceptado · **Responsable:** Mario Gabriel Ocaña, Integrante A (Xalapa) · **Fecha:** 2026-12-10

## Contexto
Las VM de las sedes (Xalapa, Coatepec, Córdoba, Huatusco) deben crearse desde código, sin
intervención manual, sobre el hipervisor del laboratorio (equipos Windows 11 con VirtualBox 7.2),
con adaptador de red en **modo puente**. Debe existir un nodo Debian 13 y uno Windows Server 2025.

## Opciones consideradas
| Criterio | Vagrant | OpenTofu/Terraform (proveedor VirtualBox) | Scripts VBoxManage |
|---|---|---|---|
| Declarativo | Sí (Vagrantfile) | Sí (HCL) | No (imperativo) |
| Estado | `.vagrant/` local, se regenera | Archivo `tfstate` que hay que custodiar | Ninguno |
| Madurez con VirtualBox | Alta (proveedor oficial) | Baja (proveedores comunitarios sin mantenimiento) | Alta |
| Integración con configuración | Nativa (`ansible_local`, `shell`) | Requiere `local-exec` | Manual |
| Sirve para la nube | No | Sí | No |
| Experiencia previa del equipo | Sí (actividades U6/U8) | Parcial | Sí |

## Decisión
Usar **Vagrant 2.4** con el proveedor VirtualBox para el laboratorio on-premise. Todas las sedes se
definen en un solo `Vagrantfile` que lee `config/nexo.yml`; cada sede se habilita con
`habilitada: true`. La nube se aprovisiona con OpenTofu (decisión del Integrante C, ADR-005).

## Consecuencias aceptadas
- Dos herramientas de aprovisionamiento (Vagrant on-premise, OpenTofu en nube).
- Vagrant exige un adaptador 1 en NAT como canal de gestión (SSH); **los servicios viajan por el
  adaptador 2 en modo puente**, con MAC fija definida en `config/nexo.yml`.
- `vagrant up` descarga la caja `bento/debian-13` la primera vez (~600 MB).

## Fuentes
- Documentación de Vagrant: https://developer.hashicorp.com/vagrant/docs
- Cajas Bento (Chef): https://github.com/chef/bento

---
**Firmado:** Mario Gabriel Ocaña — Integrante A (Sede Xalapa), responsable de la capa · Equipo 3 · 2026-12-10
