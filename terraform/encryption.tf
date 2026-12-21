############################################
# HARDENED: customer-managed key (CMK) encryption
# One Key Vault key encrypts the storage accounts, the SQL database (TDE) and
# the VM disk. Software keys cost only per operation (a few cents a month).
############################################

resource "azurerm_key_vault_key" "cmk" {
  count        = local.hardened ? 1 : 0
  name         = "cmk-lab"
  key_vault_id = azurerm_key_vault.lab.id
  key_type     = "RSA"
  key_size     = 3072
  key_opts     = ["wrapKey", "unwrapKey", "encrypt", "decrypt"]

  # CIS: keys expire, and Azure rotates them automatically before that.
  expiration_date = timeadd(plantimestamp(), "8760h")

  rotation_policy {
    automatic {
      time_before_expiry = "P30D"
    }
    expire_after         = "P1Y"
    notify_before_expiry = "P29D"
  }

  lifecycle {
    ignore_changes = [expiration_date]
  }

  depends_on = [time_sleep.kv_rbac]
}

# Identity used by the storage accounts and the SQL server to unwrap the key.
resource "azurerm_user_assigned_identity" "encryption" {
  count               = local.hardened ? 1 : 0
  name                = "id-encryption"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags
}

resource "azurerm_role_assignment" "encryption_key_user" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_key_vault_key.cmk[0].resource_versionless_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.encryption[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Disk encryption set: lets the VM disk use the key (free resource).
resource "azurerm_disk_encryption_set" "lab" {
  count                     = local.hardened ? 1 : 0
  name                      = "des-${var.prefix}"
  location                  = local.location
  resource_group_name       = local.rg_name
  key_vault_key_id          = azurerm_key_vault_key.cmk[0].versionless_id
  auto_key_rotation_enabled = true
  tags                      = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_role_assignment" "des_key_user" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_key_vault_key.cmk[0].resource_versionless_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_disk_encryption_set.lab[0].identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# Wait for the key permissions before storage, SQL and the disk use the key.
# Exists in both modes (0 s in vulnerable) so other resources can depend on it.
resource "time_sleep" "cmk_rbac" {
  create_duration = local.hardened ? "60s" : "0s"

  triggers = {
    roles = join(",", concat(azurerm_role_assignment.encryption_key_user[*].id, azurerm_role_assignment.des_key_user[*].id))
  }
}
