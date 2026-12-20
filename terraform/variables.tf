variable "subscription_id" {
  description = "Azure subscription that contains the lab resource group."
  type        = string
}

variable "resource_group_name" {
  description = "Existing resource group the lab is deployed into (we cannot create resource groups)."
  type        = string
  default     = "Ethical-Hacking-Project"
}

variable "security_mode" {
  description = "\"vulnerable\" deploys the intentional misconfigurations; \"hardened\" deploys the remediated version."
  type        = string
  default     = "vulnerable"

  validation {
    condition     = contains(["vulnerable", "hardened"], var.security_mode)
    error_message = "security_mode must be \"vulnerable\" or \"hardened\"."
  }
}

variable "allowed_ip" {
  description = "Public IPv4 of the admin/auditor machine. Required in hardened mode (NSG, storage and Key Vault firewalls)."
  type        = string
  default     = ""

  validation {
    condition     = var.security_mode == "vulnerable" || can(cidrhost("${var.allowed_ip}/32", 0))
    error_message = "allowed_ip must be your public IPv4 address (e.g. 203.0.113.10) when security_mode is \"hardened\"."
  }
}

variable "prefix" {
  description = "Short prefix used in resource names (lowercase letters only, used in storage account names)."
  type        = string
  default     = "ehp"

  validation {
    condition     = can(regex("^[a-z]{2,6}$", var.prefix))
    error_message = "prefix must be 2-6 lowercase letters."
  }
}

variable "vm_size" {
  description = "Size of the lab VM. Free tier sizes: Standard_B1s, Standard_B2ats_v2, Standard_B2pts_v2 (750 h/month). B1s is not offered to this subscription in France Central."
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "vm_zone" {
  description = "Availability zone of the VM (B2ats_v2 is only allowed in zone 2 for this subscription in France Central). Empty = no zone."
  type        = string
  default     = "2"
}

variable "admin_username" {
  description = "Admin user created on the lab VM."
  type        = string
  default     = "webadmin"
}

variable "vm_shutdown_time" {
  description = "Daily auto-shutdown time of the VM (HHMM, Morocco time) to save credit."
  type        = string
  default     = "2300"
}

variable "sql_location" {
  description = "Region of the SQL server. Empty = resource group region. Student subscriptions sometimes block SQL in a region; set another one if needed."
  type        = string
  default     = ""
}

variable "sql_entra_admin_name" {
  description = "Display name used for the Entra ID admin of the SQL server (the Terraform user)."
  type        = string
  default     = "lab-terraform-admin"
}

variable "enable_budget" {
  description = "Create a monthly budget alert on the resource group."
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Monthly budget for the resource group, in the billing currency."
  type        = number
  default     = 20
}

variable "alert_email" {
  description = "Optional email that receives the role-assignment alert (hardened mode). Leave empty for no email."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Extra tags added to every resource."
  type        = map(string)
  default     = {}
}
