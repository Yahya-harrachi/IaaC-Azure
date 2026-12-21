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

  # AuditEvent = every access to the vault (who read which secret or key).
  enabled_log {
    category = "AuditEvent"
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

# CIS 5.2.x: alert on changes to the security-relevant resources. Activity log
# alerts are free. They watch this resource group (the only scope we manage).
locals {
  security_alerts = {
    "nsg-write"           = { op = "Microsoft.Network/networkSecurityGroups/write", text = "A network security group was created or changed." }
    "nsg-delete"          = { op = "Microsoft.Network/networkSecurityGroups/delete", text = "A network security group was deleted." }
    "sql-fw-write"        = { op = "Microsoft.Sql/servers/firewallRules/write", text = "A SQL server firewall rule was created or changed." }
    "sql-fw-delete"       = { op = "Microsoft.Sql/servers/firewallRules/delete", text = "A SQL server firewall rule was deleted." }
    "pip-write"           = { op = "Microsoft.Network/publicIPAddresses/write", text = "A public IP address was created or changed." }
    "pip-delete"          = { op = "Microsoft.Network/publicIPAddresses/delete", text = "A public IP address was deleted." }
    "policy-write"        = { op = "Microsoft.Authorization/policyAssignments/write", text = "A policy assignment was created." }
    "policy-delete"       = { op = "Microsoft.Authorization/policyAssignments/delete", text = "A policy assignment was deleted." }
    "sec-solution-write"  = { op = "Microsoft.Security/securitySolutions/write", text = "A security solution was created or changed." }
    "sec-solution-delete" = { op = "Microsoft.Security/securitySolutions/delete", text = "A security solution was deleted." }
  }
}

resource "azurerm_monitor_activity_log_alert" "security" {
  for_each            = local.hardened ? local.security_alerts : {}
  name                = "alert-${each.key}"
  resource_group_name = local.rg_name
  location            = "global"
  scopes              = [local.rg_id]
  description         = each.value.text
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = each.value.op
  }

  dynamic "action" {
    for_each = azurerm_monitor_action_group.security
    content {
      action_group_id = action.value.id
    }
  }
}

# CIS: be told about Azure incidents that affect our resources.
# Azure accepts only a subscription scope for the ServiceHealth category.
# Written with azapi: azurerm nests the incident condition in an "anyOf",
# Prowler (and the CIS audit) expect it directly in "allOf".
resource "azapi_resource" "service_health_alert" {
  count     = local.hardened ? 1 : 0
  type      = "Microsoft.Insights/activityLogAlerts@2020-10-01"
  name      = "alert-service-health"
  parent_id = local.rg_id
  location  = "global"
  tags      = local.tags

  body = {
    properties = {
      enabled     = true
      description = "An Azure service incident affects the lab."
      scopes      = ["/subscriptions/${var.subscription_id}"]
      condition = {
        allOf = [
          { field = "category", equals = "ServiceHealth" },
          { field = "properties.incidentType", equals = "Incident" },
        ]
      }
      actions = {
        actionGroups = [for ag in azurerm_monitor_action_group.security : { actionGroupId = ag.id }]
      }
    }
  }
}

# Application Insights on the same workspace (free up to 5 GB/month of data).
resource "azurerm_application_insights" "lab" {
  count               = local.hardened ? 1 : 0
  name                = "appi-${var.prefix}"
  location            = local.location
  resource_group_name = local.rg_name
  workspace_id        = azurerm_log_analytics_workspace.lab[0].id
  application_type    = "web"
  tags                = local.tags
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
