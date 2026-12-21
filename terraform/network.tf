resource "azurerm_virtual_network" "lab" {
  name                = "vnet-${var.prefix}"
  location            = local.location
  resource_group_name = local.rg_name
  address_space       = ["10.20.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "web" {
  name                 = "snet-web"
  resource_group_name  = local.rg_name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.20.1.0/24"]

  # Free: lets vm-web reach Storage, Key Vault and SQL through the Azure
  # backbone, so their firewalls can allow only this subnet (hardened mode).
  service_endpoints = ["Microsoft.Storage", "Microsoft.KeyVault", "Microsoft.Sql"]
}

resource "azurerm_network_security_group" "web" {
  name                = "nsg-web"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags

  # VULNERABLE: SSH open to the whole internet.
  # HARDENED:   SSH only from the admin/auditor IP.
  security_rule {
    name                       = "allow-ssh"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = local.vulnerable ? "*" : local.allowed_cidr
    destination_address_prefix = "*"
  }

  # VULNERABLE: the website is open to the whole internet.
  # HARDENED:   only the admin/auditor IP (a public site would sit behind a WAF,
  #             which is not free).
  security_rule {
    name                       = "allow-http"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = local.vulnerable ? "Internet" : local.allowed_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "web" {
  subnet_id                 = azurerm_subnet.web.id
  network_security_group_id = azurerm_network_security_group.web.id
}

resource "azurerm_public_ip" "web" {
  name                = "pip-vm-web"
  location            = local.location
  resource_group_name = local.rg_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_network_interface" "web" {
  name                = "nic-vm-web"
  location            = local.location
  resource_group_name = local.rg_name
  tags                = local.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.web.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.web.id
  }
}
