############################################
# Public storage: "backups" (attack step 1)
############################################

resource "azurerm_storage_account" "public" {
  name                     = "st${var.prefix}pub${local.suffix}"
  location                 = local.location
  resource_group_name      = local.rg_name
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  min_tls_version          = "TLS1_2"
  tags                     = local.tags

  https_traffic_only_enabled = true

  depends_on = [time_sleep.cmk_rbac]

  # VULNERABLE: anonymous access allowed + shared keys enabled.
  # HARDENED:   no anonymous access, Entra ID only, firewall.
  allow_nested_items_to_be_public = local.vulnerable
  shared_access_key_enabled       = local.vulnerable
  default_to_oauth_authentication = local.hardened

  # HARDENED: nothing in this account needs the internet any more (no blobs).
  public_network_access_enabled = local.vulnerable

  # HARDENED: encrypted with our own Key Vault key (encryption.tf) + a second
  # layer of encryption at the infrastructure level (set at creation).
  infrastructure_encryption_enabled = local.hardened

  dynamic "identity" {
    for_each = local.hardened ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = [azurerm_user_assigned_identity.encryption[0].id]
    }
  }

  dynamic "customer_managed_key" {
    for_each = local.hardened ? [1] : []
    content {
      key_vault_key_id          = azurerm_key_vault_key.cmk[0].versionless_id
      user_assigned_identity_id = azurerm_user_assigned_identity.encryption[0].id
    }
  }

  # HARDENED: SMB (file shares) only with the strongest channel encryption.
  dynamic "share_properties" {
    for_each = local.hardened ? [1] : []
    content {
      smb {
        channel_encryption_type = ["AES-256-GCM"]
      }
      # Deleted file shares can be restored for 7 days.
      retention_policy {
        days = 7
      }
    }
  }

  # Only sent in hardened mode: an "Allow" rule set with no rules is stored by
  # Azure as "no rules", which would show as a change on every plan.
  # Switch modes with destroy + deploy (make destroy, make deploy MODE=...).
  dynamic "network_rules" {
    for_each = local.hardened ? [1] : []
    content {
      default_action = "Deny"
      ip_rules       = [var.allowed_ip]
      bypass         = ["AzureServices"]
    }
  }

  blob_properties {
    versioning_enabled = local.hardened

    dynamic "delete_retention_policy" {
      for_each = local.hardened ? [1] : []
      content {
        days = 7
      }
    }
    dynamic "container_delete_retention_policy" {
      for_each = local.hardened ? [1] : []
      content {
        days = 7
      }
    }
  }
}

resource "azurerm_storage_container" "backups" {
  name               = "backups"
  storage_account_id = azurerm_storage_account.public.id

  # "container" = anyone on the internet can list and read the blobs.
  container_access_type = local.vulnerable ? "container" : "private"
}

# Leaked files (vulnerable mode only).
resource "azurerm_storage_blob" "deploy_notes" {
  count                = local.vulnerable ? 1 : 0
  name                 = "deploy-notes.txt"
  storage_container_id = azurerm_storage_container.backups.id
  type                 = "Block"
  content_type         = "text/plain"
  source_content = templatefile("${path.module}/files/deploy-notes.txt.tftpl", {
    vm_ip          = azurerm_public_ip.web.ip_address
    admin_username = var.admin_username
  })

  depends_on = [time_sleep.rbac_propagation]
}

resource "azurerm_storage_blob" "leaked_key" {
  count                = local.vulnerable ? 1 : 0
  name                 = "keys/id_rsa_webadmin"
  storage_container_id = azurerm_storage_container.backups.id
  type                 = "Block"
  content_type         = "text/plain"
  source_content       = tls_private_key.webadmin.private_key_openssh

  depends_on = [time_sleep.rbac_propagation]
}

############################################
# Private storage: customer data (attack step 6 target)
############################################

resource "azurerm_storage_account" "data" {
  name                     = "st${var.prefix}data${local.suffix}"
  location                 = local.location
  resource_group_name      = local.rg_name
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  min_tls_version          = "TLS1_2"
  tags                     = local.tags

  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false

  depends_on = [time_sleep.cmk_rbac]

  # VULNERABLE: shared keys on (anyone with listKeys or the connection string reads everything).
  shared_access_key_enabled       = local.vulnerable
  default_to_oauth_authentication = local.hardened

  # HARDENED: encrypted with our own Key Vault key (encryption.tf) + a second
  # layer of encryption at the infrastructure level (set at creation).
  infrastructure_encryption_enabled = local.hardened

  dynamic "identity" {
    for_each = local.hardened ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = [azurerm_user_assigned_identity.encryption[0].id]
    }
  }

  dynamic "customer_managed_key" {
    for_each = local.hardened ? [1] : []
    content {
      key_vault_key_id          = azurerm_key_vault_key.cmk[0].versionless_id
      user_assigned_identity_id = azurerm_user_assigned_identity.encryption[0].id
    }
  }

  # HARDENED: SMB (file shares) only with the strongest channel encryption.
  dynamic "share_properties" {
    for_each = local.hardened ? [1] : []
    content {
      smb {
        channel_encryption_type = ["AES-256-GCM"]
      }
      # Deleted file shares can be restored for 7 days.
      retention_policy {
        days = 7
      }
    }
  }

  dynamic "network_rules" {
    for_each = local.hardened ? [1] : []
    content {
      default_action = "Deny"
      ip_rules       = [var.allowed_ip]
      bypass         = ["AzureServices"]
      # vm-web reaches this account through the subnet service endpoint.
      virtual_network_subnet_ids = [azurerm_subnet.web.id]
    }
  }

  blob_properties {
    versioning_enabled = local.hardened

    dynamic "delete_retention_policy" {
      for_each = local.hardened ? [1] : []
      content {
        days = 7
      }
    }
    dynamic "container_delete_retention_policy" {
      for_each = local.hardened ? [1] : []
      content {
        days = 7
      }
    }
  }
}

resource "azurerm_storage_container" "customers" {
  name                  = "customers"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

resource "azurerm_storage_blob" "customers_csv" {
  name                 = "customers.csv"
  storage_container_id = azurerm_storage_container.customers.id
  type                 = "Block"
  content_type         = "text/csv"
  source               = "${path.module}/files/customers.csv"
  content_md5          = filemd5("${path.module}/files/customers.csv")

  depends_on = [time_sleep.rbac_propagation]
}

############################################
# HARDENED: access keys must be rotated every 90 days (key policy).
# azurerm has no argument for it, so it is set with a PATCH through azapi.
############################################

resource "azapi_resource_action" "storage_key_policy" {
  for_each = local.hardened ? {
    public = azurerm_storage_account.public.id
    data   = azurerm_storage_account.data.id
  } : {}

  type        = "Microsoft.Storage/storageAccounts@2023-05-01"
  resource_id = each.value
  method      = "PATCH"
  body = {
    properties = {
      keyPolicy = { keyExpirationPeriodInDays = 90 }
    }
  }
}
