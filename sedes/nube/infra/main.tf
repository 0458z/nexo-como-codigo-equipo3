# =====================================================================
#  NUBE - Portal de trazabilidad en Azure (Integrante C)
#  Crea: red 10.10.100.0/24, reglas de red mínimas, IP pública con nombre
#  DNS, y una VM Ubuntu con Docker que corre el portal + PostgreSQL 17 +
#  Caddy (HTTPS automático), el túnel WireGuard hacia hua-mon01 y el
#  agente de Zabbix. Al crearse, restaura el último respaldo (si existe).
#  Crear:     terraform -chdir=sedes/nube/infra apply   (o .\nexo.ps1 up -Sede nube)
#  Destruir:  terraform -chdir=sedes/nube/infra destroy (o .\nexo.ps1 destroy -Sede nube)
# =====================================================================
terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm   = { source = "hashicorp/azurerm", version = "~> 4.60" }
    tls       = { source = "hashicorp/tls", version = "~> 4.0" }
    local     = { source = "hashicorp/local", version = "~> 2.5" }
    http      = { source = "hashicorp/http", version = "~> 3.4" }
    archive   = { source = "hashicorp/archive", version = "~> 2.4" }
    wireguard = { source = "OJFord/wireguard", version = ">= 0.3.0" }
  }
}

provider "azurerm" {
  # Registra solo los servicios básicos de Azure (cómputo, red, almacenamiento)
  resource_provider_registrations = "core"
  features {
    resource_group { prevent_deletion_if_contains_resources = false }
  }
}

variable "region" {
  type    = string
  default = "southcentralus"
}
variable "etiqueta_dns" {
  description = "Nombre DNS público: <etiqueta>.<región>.cloudapp.azure.com"
  type        = string
  default     = "sierraverde-portal-eq3"
}
variable "tamano_vm" {
  description = "Tamaño de la VM; crear.ps1 elige uno disponible (preferido B1ms: 1 vCPU, 2 GiB)"
  type        = string
  default     = "Standard_B1ms"
}
variable "url_navegador_keycloak" {
  description = "Cómo llega el NAVEGADOR a Keycloak (en la laptop con Xalapa: localhost:8080)"
  type        = string
  default     = "http://localhost:8080"
}

locals {
  raiz      = "${path.module}/../../.."
  secretos  = yamldecode(file("${local.raiz}/secrets/secretos.yml"))
  config    = yamldecode(file("${local.raiz}/config/nexo.yml"))
  ip_vm     = "10.10.100.10"
  fqdn      = "${var.etiqueta_dns}.${var.region}.cloudapp.azure.com"
  zabbix_ip = local.config.sedes.huatusco.ip
  keycloak  = "http://${local.config.sedes.xalapa.ip}:8080/realms/sierraverde"
  etiquetas = {
    proyecto    = "nexo-como-codigo"
    equipo      = "equipo3"
    responsable = "integrante-c"
    costo       = "azure-for-students"
    componente  = "portal-trazabilidad"
  }
}

# Respaldos (raíz separada ../respaldos): cuenta, contenedor y SAS de lectura
data "terraform_remote_state" "respaldos" {
  backend = "local"
  config  = { path = "${path.module}/../respaldos/terraform.tfstate" }
}

# IP pública de la laptop que despliega: única autorizada para SSH de emergencia
data "http" "mi_ip" {
  url = "https://api.ipify.org"
}

resource "azurerm_resource_group" "nube" {
  # La región va en el nombre: si el portal cambia de región, Azure tarda en "olvidar" la ubicación
  # de un grupo borrado y recreado con el mismo nombre (responde 404 a recursos recién creados).
  name     = "nexo-nube-${var.region}-rg"
  location = var.region
  tags     = local.etiquetas
}

resource "azurerm_virtual_network" "nube" {
  name                = "nexo-nube-vnet"
  address_space       = ["10.10.100.0/24"] # lado nube del plan 10.10.0.0/16 (no choca con el laboratorio)
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.etiquetas
}

resource "azurerm_subnet" "portal" {
  name                 = "portal"
  resource_group_name  = azurerm_resource_group.nube.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.10.100.0/24"]
}

# Reglas de red MÍNIMAS: solo HTTP/HTTPS del portal y el túnel WireGuard desde
# internet; SSH únicamente desde la IP pública de quien despliega. Todo lo
# demás entrante queda bloqueado (regla por defecto de Azure).
resource "azurerm_network_security_group" "portal" {
  name                = "nexo-portal-nsg"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.etiquetas

  security_rule {
    name                       = "http-https-portal"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "wireguard-laboratorio"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "ssh-solo-desde-mi-ip"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "${chomp(data.http.mi_ip.response_body)}/32"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "portal" {
  subnet_id                 = azurerm_subnet.portal.id
  network_security_group_id = azurerm_network_security_group.portal.id
}

resource "azurerm_public_ip" "portal" {
  name                = "nexo-portal-ip"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.etiqueta_dns
  tags                = local.etiquetas
}

resource "azurerm_network_interface" "portal" {
  name                = "nexo-portal-nic"
  location            = azurerm_resource_group.nube.location
  resource_group_name = azurerm_resource_group.nube.name
  tags                = local.etiquetas

  ip_configuration {
    name                          = "principal"
    subnet_id                     = azurerm_subnet.portal.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ip_vm
    public_ip_address_id          = azurerm_public_ip.portal.id
  }
}

# Llave SSH de emergencia (se guarda en secrets/, ignorado por git)
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "local_sensitive_file" "ssh" {
  filename        = "${local.raiz}/secrets/nube-ssh.pem"
  content         = tls_private_key.ssh.private_key_openssh
  file_permission = "0600"
}

# Llaves del túnel WireGuard (nube <-> hua-mon01)
resource "wireguard_asymmetric_key" "nube" {}
resource "wireguard_asymmetric_key" "huatusco" {}

# Configuración del extremo del laboratorio: la aplica Ansible en hua-mon01
resource "local_sensitive_file" "wireguard_huatusco" {
  filename        = "${local.raiz}/secrets/wireguard-huatusco.conf"
  file_permission = "0600"
  content = templatefile("${path.module}/wireguard-huatusco.conf.tftpl", {
    privada_huatusco = wireguard_asymmetric_key.huatusco.private_key
    publica_nube     = wireguard_asymmetric_key.nube.public_key
    endpoint         = azurerm_public_ip.portal.ip_address
  })
}

# Código del portal empaquetado para enviarlo a la VM dentro de cloud-init
data "archive_file" "portal" {
  type        = "zip"
  source_dir  = "${path.module}/../portal"
  output_path = "${path.module}/.terraform/portal.zip"
  excludes    = ["tests/test_portal.py", ".env", ".env.example", "LEEME.md"]
}

resource "azurerm_linux_virtual_machine" "portal" {
  name                            = "nube-portal01"
  computer_name                   = "nube-portal01"
  resource_group_name             = azurerm_resource_group.nube.name
  location                        = azurerm_resource_group.nube.location
  size                            = var.tamano_vm
  admin_username                  = "nexoadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.portal.id]
  tags                            = local.etiquetas

  admin_ssh_key {
    username   = "nexoadmin"
    public_key = tls_private_key.ssh.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # cloud-init (comprimido): instala y configura todo al primer arranque
  custom_data = base64gzip(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    fqdn              = local.fqdn
    ip_vm             = local.ip_vm
    zabbix_ip         = local.zabbix_ip
    keycloak          = local.keycloak
    url_navegador     = var.url_navegador_keycloak
    portal_zip_b64    = filebase64(data.archive_file.portal.output_path)
    db_password       = local.secretos.portal_db_password
    respaldo_password = local.secretos.respaldo_ro_password
    secret_key        = local.secretos.portal_secret_key
    cliente_secret    = local.secretos.cliente_portal_secret
    privada_nube      = wireguard_asymmetric_key.nube.private_key
    publica_huatusco  = wireguard_asymmetric_key.huatusco.public_key
    url_respaldos     = data.terraform_remote_state.respaldos.outputs.url_contenedor
    sas_restauracion  = data.terraform_remote_state.respaldos.outputs.sas_restauracion
  }))
}

output "url_portal" { value = "https://${local.fqdn}" }
output "uri_retorno_keycloak" { value = "https://${local.fqdn}/callback" }
output "ip_publica" { value = azurerm_public_ip.portal.ip_address }
output "ip_privada" { value = local.ip_vm }
output "ssh_emergencia" { value = "ssh -i secrets/nube-ssh.pem nexoadmin@${azurerm_public_ip.portal.ip_address}" }
