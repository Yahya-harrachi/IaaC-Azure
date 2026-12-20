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

  # VULNERABLE: anonymous access allowed + shared keys enabled.
  # HARDENED:   no anonymous access, Entra ID only, firewall.
  allow_nested_items_to_be_public = local.vulnerable
  shared_access_key_enabled       = local.vulnerable
  default_to_oauth_authentication = local.hardened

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

  # VULNERABLE: shared keys on (anyone with listKeys or the connection string reads everything).
  shared_access_key_enabled       = local.vulnerable
  default_to_oauth_authentication = local.hardened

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
