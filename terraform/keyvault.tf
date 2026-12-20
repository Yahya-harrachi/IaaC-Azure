# The mode is part of the name: switching modes creates a new vault instead of
# trying to turn purge protection off (Azure does not allow that).
resource "azurerm_key_vault" "lab" {
  name                = "kv-${var.prefix}-${local.suffix}-${local.vulnerable ? "v" : "h"}"
  location            = local.location
  resource_group_name = local.rg_name
  tenant_id           = local.tenant_id
  sku_name            = "standard"
  tags                = local.tags

  soft_delete_retention_days = 7

  # VULNERABLE: legacy access policies, no purge protection, open network.
  # HARDENED:   Azure RBAC, purge protection, firewall.
  rbac_authorization_enabled    = local.hardened
  purge_protection_enabled      = local.hardened
  public_network_access_enabled = true

  network_acls {
    default_action = local.hardened ? "Deny" : "Allow"
    bypass         = "AzureServices"
    ip_rules       = local.hardened ? [local.allowed_cidr] : []
    # vm-web reaches the vault through the subnet service endpoint.
    virtual_network_subnet_ids = local.hardened ? [azurerm_subnet.web.id] : []
  }
}

############################################
# Access policies (vulnerable mode only)
############################################

resource "azurerm_key_vault_access_policy" "deployer" {
  count        = local.vulnerable ? 1 : 0
  key_vault_id = azurerm_key_vault.lab.id
  tenant_id    = local.tenant_id
  object_id    = local.deployer_object_id

  secret_permissions = ["Get", "List", "Set", "Delete", "Recover", "Backup", "Restore", "Purge"]
}

# id-web can read every secret, including the storage connection string.
resource "azurerm_key_vault_access_policy" "web" {
  count        = local.vulnerable ? 1 : 0
  key_vault_id = azurerm_key_vault.lab.id
  tenant_id    = local.tenant_id
  object_id    = azurerm_user_assigned_identity.web.principal_id

  secret_permissions = ["Get", "List"]
}

############################################
# Secrets
############################################

resource "random_password" "app_api_key" {
  length  = 32
  special = false
}

# VULNERABLE only: full-access connection string of the private storage, no expiry.
resource "azurerm_key_vault_secret" "data_connection_string" {
  count        = local.vulnerable ? 1 : 0
  name         = "data-storage-connection-string"
  value        = azurerm_storage_account.data.primary_connection_string
  key_vault_id = azurerm_key_vault.lab.id
  content_type = "connection-string"

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

resource "azurerm_key_vault_secret" "app_api_key" {
  name         = "app-api-key"
  value        = random_password.app_api_key.result
  key_vault_id = azurerm_key_vault.lab.id
  content_type = "api-key"

  # HARDENED: secrets expire (90 days).
  expiration_date = local.hardened ? timeadd(plantimestamp(), "2160h") : null

  lifecycle {
    ignore_changes = [expiration_date]
  }

  depends_on = [
    azurerm_key_vault_access_policy.deployer,
    time_sleep.rbac_propagation,
  ]
}

# HARDENED: id-web can read only the one secret the app needs.
resource "azurerm_role_assignment" "web_kv_app_key" {
  count                = local.hardened ? 1 : 0
  scope                = "${azurerm_key_vault.lab.id}/secrets/${azurerm_key_vault_secret.app_api_key.name}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.web.principal_id
  principal_type       = "ServicePrincipal"
}
