terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }

  # State stays local on purpose: it contains the lab SSH key and storage
  # connection strings. It is git-ignored (see ../.gitignore).
}

provider "azurerm" {
  subscription_id = var.subscription_id

  # The student account is scoped to one resource group, so it cannot register
  # resource providers at subscription level. The subscription owner registers
  # them once with scripts/owner-prereqs.sh.
  resource_provider_registrations = "none"

  # Data-plane operations (blobs, Key Vault secrets) use Entra ID tokens, so
  # they keep working when shared keys are disabled in hardened mode.
  storage_use_azuread = true

  features {
    key_vault {
      # Purging needs subscription-level rights we do not have, and hardened
      # mode enables purge protection anyway. Names carry a random suffix.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    virtual_machine {
      delete_os_disk_on_deletion = true
    }
  }
}

# Used only for the Azure SQL free offer (no azurerm argument for it yet).
provider "azapi" {
  subscription_id            = var.subscription_id
  skip_provider_registration = true
}
