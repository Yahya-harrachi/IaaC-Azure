# Normal usage of the lab infrastructure

This document describes how the infrastructure is **meant to work for its legitimate users**, before any attack. It is the baseline the security audit is compared against. You need to know what normal looks like before you can say what is too much privilege or too much exposure.

![Normal usage](diagrams/05-normal-usage.png)

## 1. Scenario

The lab simulates a small fictional company, **Atlas Retail**, that runs a customer portal on Azure:

- customers visit the public website
- the web application reads customer data and its own secrets from Azure services, using a **managed identity** with no password on disk
- a small ops team deploys the platform with Terraform, maintains the VM over SSH and runs maintenance scripts
- monitoring and a budget alert keep watch over the environment

All names and data are fictional (`customers.csv` uses `example.com` addresses).

## 2. Actors

| Actor | Who / what | How it authenticates |
|---|---|---|
| Website visitor | Anonymous customer with a browser | Nobody: the website is public on port 80 |
| Admin / ops team | The student running the lab | Entra ID account (`az login`) for Azure; SSH key for the VM |
| Web application | Software on `vm-web` | Managed identity **id-web**, tokens from IMDS |
| Maintenance scripts | az CLI scripts run on `vm-web` during a maintenance window | Managed identity **id-automation**, attached to `vm-web` only for the window |
| Microsoft Entra ID | Identity provider of the (school) tenant | Issues every access token; **out of audit scope** |

## 3. Components and their role

Free-tier status follows the [Azure free services](https://azure.microsoft.com/pricing/free-services) list. "12 months" means the free amount for the first 12 months of the account. The project rule is **free tier only**. The one accepted exception is the public IP.

### Network

| Component | Azure resource | Role in the lab | Cost |
|---|---|---|---|
| Virtual network `vnet-ehp` | `azurerm_virtual_network` | Private network (10.20.0.0/16) that contains the VM | No charge |
| Subnet `snet-web` | `azurerm_subnet` | 10.20.1.0/24, where `vm-web` lives. Has **service endpoints** for Storage, Key Vault and SQL, so the VM can reach those services when their firewalls only allow this subnet (hardened mode) | No charge |
| NSG `nsg-web` | `azurerm_network_security_group` | Firewall of the subnet: allows HTTP 80 from the internet (website) and SSH 22 (from anywhere in vulnerable mode, from the admin IP only in hardened mode). Everything else inbound is denied | No charge |
| Public IP `pip-vm-web` | `azurerm_public_ip` (Standard, static) | Internet address of the website and of SSH | **Paid** (~$0.005/h, about $3.6 a month): accepted exception |
| NIC `nic-vm-web` | `azurerm_network_interface` | Connects the VM to the subnet and holds the public IP | No charge |

### Compute

| Component | Azure resource | Role in the lab | Cost |
|---|---|---|---|
| VM `vm-web` | `azurerm_linux_virtual_machine` (Ubuntu 24.04, B2ats_v2, zone 2) | Web server: runs **nginx** (the Atlas Retail portal) and is where the application runs. Bootstrapped by cloud-init (`/opt/webapp/app.env` holds the app settings, with no secrets) | Free, 750 h a month (12 months). B1s is not offered to this subscription in France Central; B2ats_v2 is also in the free list |
| OS disk | Managed disk, Premium SSD 64 GB (P6) | System disk of the VM | Free, 2 × P6 (12 months) |
| IMDS | Built into every Azure VM (`169.254.169.254`) | Local endpoint where the app asks for access tokens for `id-web`, with no password stored anywhere | Free |
| Auto-shutdown | `azurerm_dev_test_global_vm_shutdown_schedule` | Stops the VM every day at 23:00 to save free hours | No charge |

### Identities

| Component | Azure resource | Role in the lab | Cost |
|---|---|---|---|
| `id-web` | User-assigned managed identity | Identity of the web application on `vm-web`. Normal need: read the `customers` container, read its API key in Key Vault, query `appdb` | No charge |
| `id-automation` | User-assigned managed identity | **Maintenance identity.** The ops team attaches it to `vm-web` for a maintenance window, runs its scripts as that identity, then detaches it. Normal need: read and restart `vm-web` | No charge |
| `id-helpdesk` | User-assigned managed identity (vulnerable mode only) | A "support" identity that holds the over-privileged Helpdesk role. It exists to be found by the audit | No charge |

### Data and secrets

| Component | Azure resource | Role in the lab | Cost |
|---|---|---|---|
| Storage `stehppub*` · container `backups` | Storage account + blob container | Internal file share of the ops team (deployment notes, keys). **Meant to be private**; it is public in vulnerable mode | Free, 5 GB LRS (12 months) |
| Storage `stehpdata*` · container `customers` | Storage account + blob container | Application data: `customers.csv`, read by the web app | Same allowance |
| Key Vault `kv-ehp-*` | `azurerm_key_vault` (standard) | Stores the app secrets (API key; in vulnerable mode also the storage and SQL connection strings) | Free, 10,000 operations a month (12 months) |
| SQL server `sql-ehp-*` + database `appdb` | `azurerm_mssql_server` + Azure SQL Database **free offer** (serverless) | Application database (orders and accounts of the portal). Free offer with **AutoPause**: when the monthly allowance is used up, the database pauses instead of billing | Always free: 100,000 vCore-seconds + 32 GB a month |

### Monitoring and governance

| Component | Azure resource | Role in the lab | Cost |
|---|---|---|---|
| Log Analytics `law-ehp` (hardened) | `azurerm_log_analytics_workspace` | Central log store for security events | Free monthly ingestion allowance; the lab produces a few MB |
| Diagnostic settings (hardened) | `azurerm_monitor_diagnostic_setting` | Send Key Vault audit, blob access and SQL audit events to Log Analytics | No charge |
| Activity log alert (hardened) | `azurerm_monitor_activity_log_alert` | Fires whenever someone creates a role assignment in the resource group | No charge |
| Budget `budget-ehp` | `azurerm_consumption_budget_resource_group` | Emails the owner at 50 % (actual) and 90 % (forecast) of the monthly budget | No charge |

## 4. Normal flows

The numbers match the badges on the diagram.

### Flow 1: a visitor opens the website
1. The visitor browses to `http://<public-ip>` (Terraform output `website_url`).
2. The packet reaches `pip-vm-web`, then the NSG on `snet-web` checks it. Rule `allow-http` (port 80, source Internet) lets it through.
3. The NIC delivers it to `vm-web`, where **nginx** serves the portal page.

### Flow 2: the admin deploys and manages the platform
1. The admin signs in with `az login` (Entra ID).
2. `make deploy MODE=…` runs Terraform, which calls **Azure Resource Manager** to create or update every resource in the resource group.
3. Day-to-day checks (inventory, portal, `az` commands) go through the same Resource Manager API, with the admin's role on the resource group.

### Flow 3: the admin maintains the VM over SSH
1. `ssh -i .secrets/webadmin_id_rsa webadmin@<public-ip>` (Terraform output `ssh_command`).
2. The NSG rule `allow-ssh` lets port 22 through. In hardened mode only the admin's IP (`allowed_ip`) is allowed.
3. Password login is disabled on the VM. Only the SSH key works.

### Flow 4: the application gets an identity token (no secrets on disk)
1. The app on `vm-web` calls the local IMDS endpoint:
   `GET http://169.254.169.254/metadata/identity/oauth2/token?resource=…&client_id=<id-web>` with the header `Metadata: true`.
2. Azure returns a short-lived **Entra ID access token** for `id-web`.
3. No password, key or connection string is needed on the VM. `app.env` only holds names and the client ID.

### Flow 5: the application reads its data
With the token from flow 4, the app calls the data services. The traffic goes through the subnet's **service endpoints**:

| Target | What the app does | Permission it should need (least privilege) |
|---|---|---|
| Blob `stehpdata*/customers` | Reads `customers.csv` | **Storage Blob Data Reader** on that container only |
| Key Vault | Reads `app-api-key` | **Key Vault Secrets User** on that one secret |
| SQL `appdb` | Queries orders and accounts | Database user for `id-web` (Entra authentication), read/write on its tables |

```mermaid
sequenceDiagram
    participant App as Web app (vm-web)
    participant IMDS as IMDS 169.254.169.254
    participant Entra as Microsoft Entra ID
    participant Blob as Blob: customers
    participant KV as Key Vault
    participant SQL as SQL: appdb
    App->>IMDS: token request (client_id = id-web)
    IMDS->>Entra: on behalf of the VM identity
    Entra-->>App: access token (about 1 h lifetime)
    App->>Blob: GET customers.csv (Bearer token)
    App->>KV: GET secret app-api-key (Bearer token)
    App->>SQL: connect with Entra token, query appdb
```

> **Status:** Terraform configures these permissions, the network path and the firewalls. `make seed` (`scripts/seed-db.sh`) creates the `appdb` tables (customers, orders, staff accounts, all fictional) and the database user for `id-web` (`db_datareader` + `db_datawriter`). The application code that makes these calls is not part of the lab: the calls are shown with `curl` and `az` during the tests.

### Flow 6: maintenance window
1. The admin attaches the maintenance identity to the VM: `az vm identity assign -g Ethical-Hacking-Project -n vm-web --identities id-automation`.
2. On `vm-web`, the scripts sign in **as `id-automation`** (`az login --identity --client-id <id-automation client ID>`, token from IMDS as in flow 4) and check, patch or restart the VM.
3. The admin detaches it again: `az vm identity remove … --identities id-automation`. Normal need: **Virtual Machine Contributor on `vm-web` only**.

This is the weak spot of the design: while an identity can be attached to a VM, **anyone who can modify the VM can attach it**, and then every process on the VM can get its tokens.

### Flow 7: monitoring and cost control
- **Hardened mode:** Key Vault reads, blob access and SQL audit events go to `law-ehp`. Any new role assignment in the resource group triggers `alert-role-assignment`.
- **Both modes:** the budget emails the subscription owner at 50 % / 90 %, and the VM shuts down every night at 23:00.

### Flow 8: ops keep internal files
The ops team stores deployment notes in the `backups` container of `stehppub*`. This container is meant to be **private**: only the admin should read it.

## 5. Normal use vs what the vulnerable version allows

The vulnerable version keeps the same flows but grants much more than they need. The gap between the two is what the audit has to find.

| Flow | What normal use needs | What the vulnerable version allows |
|---|---|---|
| 1 Website | port 80 open | same, plus port 22 open to the whole internet |
| 3 SSH | admin IP only, key kept secret | SSH from anywhere, **private key published** in `backups` |
| 5 App → data | read 1 container, 1 secret, its own tables | `id-web` can read **every** secret (access policy) and has a custom role that can **modify the VM and attach any identity to it** |
| 5 App → SQL | Entra auth, VNet only | SQL password in Key Vault, **firewall open to 0.0.0.0–255.255.255.255** |
| 6 Maintenance | VM Contributor on one VM | `id-automation` is **Owner of the whole resource group** |
| 7 Monitoring | logs + alert | no logs, no alert |
| 8 Ops files | private container | **anonymous public listing** |

The attack chain built on these gaps is in [02-attack-chain.png](diagrams/02-attack-chain.png). The identity comparison is in [03-identity-rbac.png](diagrams/03-identity-rbac.png).
