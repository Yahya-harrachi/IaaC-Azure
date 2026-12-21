############################################
# Azure SQL Database (free offer): application database "appdb"
############################################

resource "random_password" "sql_admin" {
  length           = 24
  special          = true
  override_special = "!#%*-_=+"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "azurerm_mssql_server" "lab" {
  name                = "sql-${var.prefix}-${local.suffix}"
  location            = local.sql_location
  resource_group_name = local.rg_name
  version             = "12.0"
  minimum_tls_version = "1.2"
  tags                = local.tags

  # SQL authentication exists in both modes so switching modes does not rebuild
  # the server; hardened mode turns it off with azuread_authentication_only.
  administrator_login          = "sqladmin"
  administrator_login_password = random_password.sql_admin.result

  public_network_access_enabled = true

  # HARDENED: the server identity unwraps the TDE key (encryption.tf).
  dynamic "identity" {
    for_each = local.hardened ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = [azurerm_user_assigned_identity.encryption[0].id]
    }
  }
  primary_user_assigned_identity_id = local.hardened ? azurerm_user_assigned_identity.encryption[0].id : null

  # The Terraform user is the Entra ID admin of the server (used later to seed
  # the database and to create the database user for id-web).
  azuread_administrator {
    login_username              = var.sql_entra_admin_name
    object_id                   = local.deployer_object_id
    tenant_id                   = local.tenant_id
    azuread_authentication_only = local.hardened
  }

  # The TDE key is managed by azurerm_mssql_server_transparent_data_encryption.
  lifecycle {
    ignore_changes = [transparent_data_encryption_key_vault_key_id]
  }
}

# Free offer (serverless, 32 GB, auto-pause when the monthly free limit is used).
# azurerm has no argument for the free offer yet, so the database uses azapi.
resource "azapi_resource" "appdb" {
  type      = "Microsoft.Sql/servers/databases@2023-08-01"
  name      = "appdb"
  parent_id = azurerm_mssql_server.lab.id
  location  = local.sql_location
  tags      = local.tags

  body = {
    sku = {
      name     = "GP_S_Gen5"
      tier     = "GeneralPurpose"
      family   = "Gen5"
      capacity = 2
    }
    properties = {
      useFreeLimit                     = true
      freeLimitExhaustionBehavior      = "AutoPause"
      autoPauseDelay                   = 60
      minCapacity                      = 0.5
      maxSizeBytes                     = 34359738368
      requestedBackupStorageRedundancy = "Local"
      zoneRedundant                    = false
    }
  }
}

############################################
# Network access
############################################

# VULNERABLE: the whole internet can reach port 1433.
resource "azurerm_mssql_firewall_rule" "allow_all" {
  count            = local.vulnerable ? 1 : 0
  name             = "AllowAll"
  server_id        = azurerm_mssql_server.lab.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}

# HARDENED: only the admin/auditor IP.
resource "azurerm_mssql_firewall_rule" "admin_ip" {
  count            = local.hardened ? 1 : 0
  name             = "AdminIP"
  server_id        = azurerm_mssql_server.lab.id
  start_ip_address = var.allowed_ip
  end_ip_address   = var.allowed_ip
}

# Both modes: the web subnet reaches SQL through its service endpoint.
resource "azurerm_mssql_virtual_network_rule" "web_subnet" {
  name      = "snet-web"
  server_id = azurerm_mssql_server.lab.id
  subnet_id = azurerm_subnet.web.id
}

############################################
# Secrets (vulnerable mode: SQL password stored for the app)
############################################

resource "azurerm_key_vault_secret" "sql_admin_password" {
  count        = local.vulnerable ? 1 : 0
  name         = "sql-admin-password"
  value        = random_password.sql_admin.result
  key_vault_id = azurerm_key_vault.lab.id
  content_type = "password"

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

resource "azurerm_key_vault_secret" "sql_connection_string" {
  count        = local.vulnerable ? 1 : 0
  name         = "sql-connection-string"
  value        = "Server=tcp:${azurerm_mssql_server.lab.fully_qualified_domain_name},1433;Database=appdb;User ID=sqladmin;Password=${random_password.sql_admin.result};Encrypt=True;"
  key_vault_id = azurerm_key_vault.lab.id
  content_type = "connection-string"

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

############################################
# Auditing (hardened mode): SQL audit events to Log Analytics
############################################

resource "azurerm_mssql_server_extended_auditing_policy" "lab" {
  count                  = local.hardened ? 1 : 0
  server_id              = azurerm_mssql_server.lab.id
  log_monitoring_enabled = true
  # CIS: keep audit records more than 90 days.
  retention_in_days = 120
}

resource "azurerm_monitor_diagnostic_setting" "sql_audit" {
  count                      = local.hardened ? 1 : 0
  name                       = "diag-sql-audit"
  target_resource_id         = "${azurerm_mssql_server.lab.id}/databases/master"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.lab[0].id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }

  depends_on = [azurerm_mssql_server_extended_auditing_policy.lab]
}

############################################
# HARDENED: Transparent Data Encryption with our own Key Vault key
############################################

resource "azurerm_mssql_server_transparent_data_encryption" "lab" {
  count                 = local.hardened ? 1 : 0
  server_id             = azurerm_mssql_server.lab.id
  key_vault_key_id      = azurerm_key_vault_key.cmk[0].id
  auto_rotation_enabled = true

  depends_on = [time_sleep.cmk_rbac]
}
