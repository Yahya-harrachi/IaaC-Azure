############################################
# Managed identities (no Entra ID users needed)
############################################

resource "azurerm_user_assigned_identity" "web" {
  name                = "id-web"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags
}

# Maintenance identity: the ops team attaches it to vm-web for a maintenance
# window (az CLI scripts: status, patching, restart) and detaches it afterwards.
resource "azurerm_user_assigned_identity" "automation" {
  name                = "id-automation"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags
}

# Exists only to carry the dangerous "Helpdesk" role (finding for the manual pentest).
resource "azurerm_user_assigned_identity" "helpdesk" {
  count               = local.vulnerable ? 1 : 0
  name                = "id-helpdesk"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags
}

############################################
# Custom roles (vulnerable mode only)
# Role names are unique per tenant, hence the suffix.
############################################

# "Operations" role for the web identity, "so the web team can manage its VM".
# VM write + identity assign lets id-web attach ANY identity of the resource
# group to vm-web, including id-automation (Owner), then ask IMDS for its
# token (attack steps 4-5).
resource "azurerm_role_definition" "webops" {
  count       = local.vulnerable ? 1 : 0
  name        = "EHP WebOps (${local.suffix})"
  scope       = local.rg_id
  description = "LAB - intentionally over-permissive operations role for id-web."

  permissions {
    actions = [
      "*/read",
      "Microsoft.Compute/virtualMachines/write",
      "Microsoft.ManagedIdentity/userAssignedIdentities/assign/action",
    ]
    not_actions = []
  }

  assignable_scopes = [local.rg_id]
}

# Can create role assignments = can make anyone Owner of the resource group.
resource "azurerm_role_definition" "helpdesk" {
  count       = local.vulnerable ? 1 : 0
  name        = "EHP Helpdesk (${local.suffix})"
  scope       = local.rg_id
  description = "LAB - intentionally dangerous role: can write role assignments."

  permissions {
    actions = [
      "Microsoft.Authorization/roleAssignments/read",
      "Microsoft.Authorization/roleAssignments/write",
      "Microsoft.Authorization/roleDefinitions/read",
      "Microsoft.Resources/subscriptions/resourceGroups/read",
    ]
    not_actions = []
  }

  assignable_scopes = [local.rg_id]
}

############################################
# Role assignments: VULNERABLE
############################################

resource "azurerm_role_assignment" "web_webops" {
  count              = local.vulnerable ? 1 : 0
  scope              = local.rg_id
  role_definition_id = azurerm_role_definition.webops[0].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.web.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "automation_owner" {
  count                = local.vulnerable ? 1 : 0
  scope                = local.rg_id
  role_definition_name = "Owner"
  principal_id         = azurerm_user_assigned_identity.automation.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "helpdesk" {
  count              = local.vulnerable ? 1 : 0
  scope              = local.rg_id
  role_definition_id = azurerm_role_definition.helpdesk[0].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.helpdesk[0].principal_id
  principal_type     = "ServicePrincipal"
}

############################################
# Role assignments: HARDENED (least privilege)
############################################

resource "azurerm_role_assignment" "web_blob_reader" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_storage_container.customers.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.web.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "automation_vm" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_linux_virtual_machine.web.id
  role_definition_name = "Virtual Machine Contributor"
  principal_id         = azurerm_user_assigned_identity.automation.principal_id
  principal_type       = "ServicePrincipal"
}

############################################
# Deployer (the Terraform user) data-plane access, both modes.
# Needed because data-plane calls use Entra ID tokens (storage_use_azuread).
############################################

resource "azurerm_role_assignment" "deployer_blob_public" {
  scope                = azurerm_storage_account.public.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.deployer_object_id
}

resource "azurerm_role_assignment" "deployer_blob_data" {
  scope                = azurerm_storage_account.data.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.deployer_object_id
}

resource "azurerm_role_assignment" "deployer_kv_secrets" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_key_vault.lab.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = local.deployer_object_id
}

# Hardened: creates the encryption key and its rotation policy.
resource "azurerm_role_assignment" "deployer_kv_crypto" {
  count                = local.hardened ? 1 : 0
  scope                = azurerm_key_vault.lab.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = local.deployer_object_id
}

# Key Vault RBAC is separate from the storage roles below: the encryption key
# must exist before the storage accounts are created.
resource "time_sleep" "kv_rbac" {
  create_duration = local.hardened ? "90s" : "0s"

  triggers = {
    kv = join(",", concat(azurerm_role_assignment.deployer_kv_secrets[*].id, azurerm_role_assignment.deployer_kv_crypto[*].id))
  }
}

# RBAC changes take a little while to apply; wait before touching the data plane.
resource "time_sleep" "rbac_propagation" {
  create_duration = "90s"

  triggers = {
    blob_public = azurerm_role_assignment.deployer_blob_public.id
    blob_data   = azurerm_role_assignment.deployer_blob_data.id
  }
}

############################################
# HARDENED: CIS asks for a custom role that administers resource locks,
# given to the administrators (here the deployer).
############################################

resource "azurerm_role_definition" "lock_admin" {
  count       = local.hardened ? 1 : 0
  name        = "EHP Lock Administrator (${local.suffix})"
  scope       = local.rg_id
  description = "Can create and remove resource locks, nothing else."

  permissions {
    actions = [
      "Microsoft.Authorization/locks/*",
      "Microsoft.Resources/subscriptions/resourceGroups/read",
    ]
    not_actions = []
  }

  assignable_scopes = [local.rg_id]
}

resource "azurerm_role_assignment" "deployer_lock_admin" {
  count              = local.hardened ? 1 : 0
  scope              = local.rg_id
  role_definition_id = azurerm_role_definition.lock_admin[0].role_definition_resource_id
  principal_id       = local.deployer_object_id
}
