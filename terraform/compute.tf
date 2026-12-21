# SSH key of the VM admin. In vulnerable mode this private key is also
# "leaked" in the public storage container (see storage.tf).
resource "tls_private_key" "webadmin" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Local copy for the lab owner (git-ignored folder).
resource "local_sensitive_file" "webadmin_key" {
  filename        = "${path.root}/../.secrets/webadmin_id_rsa"
  content         = tls_private_key.webadmin.private_key_openssh
  file_permission = "0600"
}

resource "azurerm_linux_virtual_machine" "web" {
  name                  = "vm-web"
  location              = local.location
  resource_group_name   = local.rg_name
  size                  = var.vm_size
  zone                  = var.vm_zone != "" ? var.vm_zone : null
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.web.id]
  tags                  = local.tags

  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = tls_private_key.webadmin.public_key_openssh
  }

  # HARDENED: trusted launch (secure boot + virtual TPM), free on Gen2 images.
  secure_boot_enabled = local.hardened
  vtpm_enabled        = local.hardened

  # id-web is the identity whose token is stolen through IMDS (attack step 3).
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.web.id]
  }

  os_disk {
    name    = "osdisk-vm-web"
    caching = "ReadWrite"
    # Free tier: 2 x 64 GB Premium SSD (P6) managed disks.
    storage_account_type = "Premium_LRS"
    disk_size_gb         = 64
    # HARDENED: disk encrypted with our own Key Vault key (encryption.tf).
    disk_encryption_set_id = local.hardened ? azurerm_disk_encryption_set.lab[0].id : null
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # leak_hint: the HTML comment that points to the backups container (vulnerable only).
  custom_data = base64encode(templatefile("${path.module}/files/cloud-init.yaml.tftpl", {
    subscription_id      = var.subscription_id
    resource_group       = local.rg_name
    client_id            = azurerm_user_assigned_identity.web.client_id
    public_storage       = azurerm_storage_account.public.name
    leak_hint            = local.vulnerable
    data_storage_account = azurerm_storage_account.data.name
    sql_server_fqdn      = azurerm_mssql_server.lab.fully_qualified_domain_name
  }))

  # The disk encryption set must be able to use the key before the disk is created.
  depends_on = [time_sleep.cmk_rbac]
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "web" {
  virtual_machine_id    = azurerm_linux_virtual_machine.web.id
  location              = local.location
  enabled               = true
  daily_recurrence_time = var.vm_shutdown_time
  timezone              = "Morocco Standard Time"
  tags                  = local.tags

  notification_settings {
    enabled = false
  }
}
