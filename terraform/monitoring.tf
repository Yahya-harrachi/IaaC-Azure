############################################
# Logging (hardened mode only: "no logging" is one of the vulnerable findings)
############################################

resource "azurerm_log_analytics_workspace" "lab" {
  count               = local.hardened ? 1 : 0
  name                = "law-${var.prefix}"
  location            = local.location
  resource_group_name = local.rg_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  count                      = local.hardened ? 1 : 0
  name                       = "diag-kv"
  target_resource_id         = azurerm_key_vault.lab.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.lab[0].id

  enabled_log {
    category_group = "audit"
  }
}

resource "azurerm_monitor_diagnostic_setting" "blob_data" {
  count                      = local.hardened ? 1 : 0
  name                       = "diag-blob-data"
  target_resource_id         = "${azurerm_storage_account.data.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.lab[0].id

  enabled_log {
    category_group = "audit"
  }
}

resource "azurerm_monitor_diagnostic_setting" "blob_public" {
  count                      = local.hardened ? 1 : 0
  name                       = "diag-blob-public"
  target_resource_id         = "${azurerm_storage_account.public.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.lab[0].id

  enabled_log {
    category_group = "audit"
  }
}

############################################
# Detection: alert on any role assignment in the resource group (hardened)
############################################

resource "azurerm_monitor_action_group" "security" {
  count               = local.hardened && var.alert_email != "" ? 1 : 0
  name                = "ag-${var.prefix}-security"
  resource_group_name = local.rg_name
  short_name          = "ehpsec"
  tags                = local.tags

  email_receiver {
    name          = "security-team"
    email_address = var.alert_email
  }
}

resource "azurerm_monitor_activity_log_alert" "role_assignment" {
  count               = local.hardened ? 1 : 0
  name                = "alert-role-assignment"
  resource_group_name = local.rg_name
  location            = "global"
  scopes              = [local.rg_id]
  description         = "A role assignment was created or changed in the lab resource group."
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Authorization/roleAssignments/write"
  }

  dynamic "action" {
    for_each = azurerm_monitor_action_group.security
    content {
      action_group_id = action.value.id
    }
  }
}

############################################
# Cost guardrail (both modes)
############################################

resource "azurerm_consumption_budget_resource_group" "lab" {
  count             = var.enable_budget ? 1 : 0
  name              = "budget-${var.prefix}"
  resource_group_id = local.rg_id
  amount            = var.budget_amount
  time_grain        = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", plantimestamp())
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_roles  = ["Owner"]
  }

  notification {
    enabled        = true
    threshold      = 90
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_roles  = ["Owner"]
  }

  lifecycle {
    ignore_changes = [time_period]
  }
}
