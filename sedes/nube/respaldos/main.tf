# =====================================================================
#  NUBE - Almacenamiento de objetos para los respaldos (Integrante C)
#  Va SEPARADO del despliegue del portal (../infra) para que, si en el
#  simulacro se destruye el portal, los respaldos sigan existiendo y se
#  pueda restaurar la base de datos desde aquí.
#  Crear:     terraform -chdir=sedes/nube/respaldos apply
#  Destruir:  lo hace sedes/nube/destruir.ps1 -Todo (al cierre del proyecto)
# =====================================================================
terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.60" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
    local   = { source = "hashicorp/local", version = "~> 2.5" }
  }
}

provider "azurerm" {
  # Registra solo los servicios básicos de Azure (cómputo, red, almacenamiento)
  resource_provider_registrations = "core"
  features {}
  # La suscripción se toma de "az login" (Azure for Students).
}

variable "region" {
  description = "Región de Azure (cercana a México y con servicios para estudiantes)"
  type        = string
  default     = "southcentralus"
}

variable "sas_caducidad" {
  description = "Fecha de caducidad del token SAS de la Parte B (ISO 8601)"
  type        = string
  default     = "2026-12-31T23:59:00Z"
}

locals {
  etiquetas = {
    proyecto    = "nexo-como-codigo"
    equipo      = "equipo3"
    responsable = "integrante-c"
    costo       = "azure-for-students"
    componente  = "respaldos"
  }
}

resource "random_string" "sufijo" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "respaldos" {
  name     = "nexo-respaldos-rg"
  location = var.region
  tags     = local.etiquetas
  # Los respaldos se quedan donde se crearon aunque el portal cambie de región
  # (cambiar la región de un grupo obliga a borrarlo y se perderían los respaldos).
  lifecycle { ignore_changes = [location] }
}

resource "azurerm_storage_account" "respaldos" {
  name                            = "nexorespaldos${random_string.sufijo.result}"
  resource_group_name             = azurerm_resource_group.respaldos.name
  location                        = azurerm_resource_group.respaldos.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS" # la copia más barata (laboratorio)
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false # nada público
  tags                            = local.etiquetas
}

resource "azurerm_storage_container" "trazabilidad" {
  name                  = "respaldos-trazabilidad"
  storage_account_id    = azurerm_storage_account.respaldos.id
  container_access_type = "private"
}

# Token SAS para la Parte B (Coatepec): solo leer, crear, escribir y listar en
# ESTE contenedor (su respaldo nunca borra). Caduca en var.sas_caducidad.
data "azurerm_storage_account_blob_container_sas" "coatepec" {
  connection_string = azurerm_storage_account.respaldos.primary_connection_string
  container_name    = azurerm_storage_container.trazabilidad.name
  https_only        = true
  start             = "2026-12-01T00:00:00Z"
  expiry            = var.sas_caducidad
  permissions {
    read   = true
    add    = true
    create = true
    write  = true
    delete = false
    list   = true
  }
}

# Token SAS de solo lectura para que la VM del portal restaure el último respaldo.
data "azurerm_storage_account_blob_container_sas" "restauracion" {
  connection_string = azurerm_storage_account.respaldos.primary_connection_string
  container_name    = azurerm_storage_container.trazabilidad.name
  https_only        = true
  start             = "2026-12-01T00:00:00Z"
  expiry            = var.sas_caducidad
  permissions {
    read   = true
    add    = false
    create = false
    write  = false
    delete = false
    list   = true
  }
}

locals {
  url_contenedor = "${azurerm_storage_account.respaldos.primary_blob_endpoint}${azurerm_storage_container.trazabilidad.name}"
}

# El SAS de la Parte B se guarda en secrets/ (ignorado por git) para pasarlo por privado.
resource "local_sensitive_file" "sas_coatepec" {
  filename        = "${path.module}/../../../secrets/sas-coatepec.txt"
  file_permission = "0600"
  content         = <<-EOT
    # Token SAS para los respaldos de Coatepec (Parte B). NO subir a git ni pegar en el grupo.
    contenedor: ${azurerm_storage_container.trazabilidad.name}
    cuenta: ${azurerm_storage_account.respaldos.name}
    caducidad: ${var.sas_caducidad}
    url_sas: ${local.url_contenedor}${data.azurerm_storage_account_blob_container_sas.coatepec.sas}
  EOT
}

output "cuenta" { value = azurerm_storage_account.respaldos.name }
output "contenedor" { value = azurerm_storage_container.trazabilidad.name }
output "url_contenedor" { value = local.url_contenedor }
output "sas_restauracion" {
  value     = data.azurerm_storage_account_blob_container_sas.restauracion.sas
  sensitive = true
}
