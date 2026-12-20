data "azurerm_client_config" "current" {}

data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

# Random suffix for globally unique names (storage accounts, Key Vault, custom roles).
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  vulnerable = var.security_mode == "vulnerable"
  hardened   = var.security_mode == "hardened"

  suffix   = random_string.suffix.result
  location = data.azurerm_resource_group.lab.location
  # SQL server region (can differ if the student offer blocks SQL in the RG region).
  sql_location = var.sql_location != "" ? var.sql_location : data.azurerm_resource_group.lab.location
  rg_name      = data.azurerm_resource_group.lab.name
  rg_id        = data.azurerm_resource_group.lab.id

  deployer_object_id = data.azurerm_client_config.current.object_id
  tenant_id          = data.azurerm_client_config.current.tenant_id

  allowed_cidr = "${var.allowed_ip}/32"

  tags = merge({
    project       = "ehp-cloud-pentest-lab"
    security_mode = var.security_mode
    managed_by    = "terraform"
    purpose       = "education-intentionally-vulnerable"
  }, var.tags)
}
