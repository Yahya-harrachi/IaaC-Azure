output "security_mode" {
  value = var.security_mode
}

output "name_suffix" {
  value = local.suffix
}

output "vm_public_ip" {
  value = azurerm_public_ip.web.ip_address
}

output "ssh_command" {
  description = "Admin access with the local copy of the key."
  value       = "ssh -i .secrets/webadmin_id_rsa ${var.admin_username}@${azurerm_public_ip.web.ip_address}"
}

output "public_storage_account" {
  value = azurerm_storage_account.public.name
}

output "public_container_list_url" {
  description = "Anonymous listing URL (works only in vulnerable mode)."
  value       = "https://${azurerm_storage_account.public.name}.blob.core.windows.net/backups?restype=container&comp=list"
}

output "data_storage_account" {
  value = azurerm_storage_account.data.name
}

output "key_vault_name" {
  value = azurerm_key_vault.lab.name
}

output "maintenance_identity_id" {
  value = azurerm_user_assigned_identity.automation.id
}

output "identities" {
  value = {
    id_web        = { client_id = azurerm_user_assigned_identity.web.client_id, principal_id = azurerm_user_assigned_identity.web.principal_id }
    id_automation = { client_id = azurerm_user_assigned_identity.automation.client_id, principal_id = azurerm_user_assigned_identity.automation.principal_id }
    id_helpdesk   = local.vulnerable ? { client_id = azurerm_user_assigned_identity.helpdesk[0].client_id, principal_id = azurerm_user_assigned_identity.helpdesk[0].principal_id } : null
  }
}

output "custom_roles" {
  value = local.vulnerable ? [azurerm_role_definition.webops[0].name, azurerm_role_definition.helpdesk[0].name] : []
}

output "website_url" {
  value = "http://${azurerm_public_ip.web.ip_address}"
}

output "sql_server_fqdn" {
  value = azurerm_mssql_server.lab.fully_qualified_domain_name
}

output "sql_database_name" {
  value = azapi_resource.appdb.name
}
