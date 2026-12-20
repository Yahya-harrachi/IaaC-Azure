# Architecture: Azure cloud pentest lab

Subject 10, "Advanced Cloud Penetration Testing: IAM and cloud services security audit", built on **Azure** (Azure for Students) instead of AWS.

| Diagram | File |
|---|---|
| Azure infrastructure with internet exposure (resource icons) | [00-azure-infrastructure.png](diagrams/00-azure-infrastructure.png) |
| Lab overview | [01-architecture-overview.png](diagrams/01-architecture-overview.png) |
| Attack chain (vulnerable mode) | [02-attack-chain.png](diagrams/02-attack-chain.png) |
| Identities and RBAC, vulnerable vs hardened | [03-identity-rbac.png](diagrams/03-identity-rbac.png) |
| Audit pipeline | [04-audit-pipeline.png](diagrams/04-audit-pipeline.png) |
| **Normal usage, no attacker** (flows 1–8) | [05-normal-usage.png](diagrams/05-normal-usage.png), explained in **[NORMAL-USAGE.md](NORMAL-USAGE.md)** (role of each component) |

![Azure infrastructure](diagrams/00-azure-infrastructure.png)

The SVG files are the sources. To regenerate the PNGs (macOS, no dependencies), run from the project root:

```bash
swift architecture/render.swift
```

## 1. Tech stack (AWS terms in the subject → Azure)

| Layer | AWS term in the subject | Azure choice |
|---|---|---|
| Infrastructure as code | – | Terraform ≥ 1.9, providers `azurerm` v4, `azapi` v2 (SQL free offer only), `random`, `tls`, `time`, `local` |
| Identities | IAM users / roles | User-assigned **managed identities**. The school directory doesn't allow creating Entra ID users |
| Permissions | IAM policies | Azure RBAC: built-in roles, **custom roles**, role assignments at resource group / resource scope |
| Storage | S3 | Blob Storage + Key Vault |
| Database | RDS | Azure SQL Database, **free offer** (serverless, AutoPause) |
| Network | Security Groups / VPC endpoints | VNet + NSG + public IP + service endpoints |
| Compute | EC2 + instance profile | Linux VM + managed identity, reached through IMDS |
| Ops access | Lambda / SSM | Maintenance identity (`id-automation`) attached to the VM during maintenance windows |
| Logs | CloudTrail | Activity Log + diagnostic settings → Log Analytics |
| Inventory | AWS CLI | Azure CLI + Azure Resource Graph |
| Config audit | Prowler / ScoutSuite | Prowler v5 (Azure provider), the only automated tool |
| Attack paths | CloudGoat | Our own Terraform scenarios, exploited by hand (curl, ssh, az CLI, sqlcmd) |
| Frameworks | – | CIS Microsoft Azure Foundations Benchmark, MITRE ATT&CK Cloud |

## 2. Constraints of the environment

| Constraint | What it means for the design |
|---|---|
| Student account has **Contributor** on resource group `Ethical-Hacking-Project` only | Everything lives in this one resource group. Creating role assignments and custom roles needs **Owner** on the RG, which the subscription owner must grant (`scripts/owner-prereqs.sh`) |
| No Entra ID admin rights (school directory) | No users or app registrations. Every identity is a managed identity |
| Resource providers not registered | Registering them is a subscription-level action that only the owner can do (`scripts/owner-prereqs.sh`). Terraform runs with `resource_provider_registrations = "none"` |
| Region: `francecentral` | The resource group's region; every resource is deployed there. A subscription policy only allows francecentral, germanywestcentral, swedencentral, italynorth and switzerlandnorth |
| Standard_B1s not offered in France Central for this subscription | VM size is **Standard_B2ats_v2** in zone 2: also in the free list (750 h a month) |
| Student offers may only create Automation accounts in regions the policy above blocks | No Automation account or runbook. The privilege escalation uses VM identity attachment instead (see the attack chain) |
| **Free tier only** ($100 student credit) | Only free-tier services: B2ats_v2 VM, P6 64 GB SSD, 5 GB blob, Key Vault standard, SQL free offer. No Bastion, Firewall, gateways or paid Defender. **One accepted paid item: the Standard public IP** (~$3.6 a month). Auto-shutdown, budget alert, `make destroy` between sessions |
| Ethics / scope | Tests stay on Azure Resource Manager inside the lab resource group. The school's Entra ID directory is **out of scope** |

## 3. Resources and the `security_mode` switch

The whole lab is one Terraform root with a variable `security_mode = "vulnerable" | "hardened"`.

| Resource | Name | Vulnerable | Hardened |
|---|---|---|---|
| Virtual network | `vnet-ehp` / `snet-web` | 10.20.0.0/16, one subnet | same |
| Subnet service endpoints | `snet-web` | Storage, Key Vault, SQL (both modes) | same; data firewalls allow only this subnet + `allowed_ip` |
| Network security group | `nsg-web` | HTTP 80 from Internet; SSH 22 from `*` | HTTP 80 from Internet; SSH 22 from `allowed_ip` only |
| VM | `vm-web` | Ubuntu 24.04, B2ats_v2 (zone 2), 64 GB P6 SSD, nginx, public IP, `id-web` attached | same VM, NSG-restricted, auto-shutdown |
| Public storage | `stehppub<suffix>` | Anonymous container listing, leaked SSH key + deploy notes, shared key on | No public access, shared key off, firewall deny + `allowed_ip`, soft delete, no leaked files |
| Private storage | `stehpdata<suffix>` | Shared key on, public network, no soft delete | Shared key off, firewall deny (subnet + `allowed_ip`), soft delete + versioning |
| Key Vault | `kv-ehp-<suffix>-v` / `-h` | Access-policy model, `id-web` can read every secret (storage + SQL connection strings, SQL password), public network, no purge protection, secrets never expire | RBAC model, network deny (subnet + `allowed_ip`), purge protection, secret expiry |
| SQL server + database | `sql-ehp-<suffix>` / `appdb` | Free offer; SQL auth with password in Key Vault; firewall rule **0.0.0.0–255.255.255.255** | Entra-only authentication, firewall = `allowed_ip` + subnet rule, auditing to Log Analytics |
| Identity `id-web` | user-assigned MI | Custom role **WebOps** (`*/read`, `virtualMachines/write`, `userAssignedIdentities/assign`) on the RG | Storage Blob Data Reader on container `customers` + Key Vault Secrets User on secret `app-api-key` |
| Identity `id-automation` | user-assigned MI | **Owner** on the RG | Virtual Machine Contributor on `vm-web` only |
| Identity `id-helpdesk` | user-assigned MI | Custom role **Helpdesk** (`roleAssignments/write`) on the RG | removed |
| Log Analytics | `law-ehp` | – | Diagnostic logs from Key Vault, storage, SQL audit |
| Activity log alert | `alert-role-assignment` | – | Fires on `Microsoft.Authorization/roleAssignments/write` |
| Budget | `budget-ehp` | Resource group budget alert (both modes) | same |

## 4. Attack chain (vulnerable mode)

| # | Step | Misconfiguration used | MITRE ATT&CK | Hardened control that blocks it |
|---|---|---|---|---|
| 0 | Read the website source: an HTML comment names the storage account and container | Information left in the page | T1594 | Clue leads to a private container |
| 1 | List and download the public `backups` container | Anonymous blob access | T1530 | `allow_nested_items_to_be_public = false`, private container |
| 2 | SSH into `vm-web` with the leaked key | NSG open to the internet + secret in storage | T1021.004 | NSG restricted to admin IP, no key in storage |
| 3 | Request a token from IMDS for `id-web` | VM identity with too many rights | T1552.005 | `id-web` only has blob read on one container |
| 4 | With `id-web`'s token, attach `id-automation` to `vm-web` | Custom role WebOps allows `virtualMachines/write` + `userAssignedIdentities/assign/action` | T1098.001 | WebOps role removed |
| 5 | Ask IMDS for an `id-automation` token (Owner), then assign Owner to `id-web` | `id-automation` is Owner on the RG | T1552.005, T1098.003 | `id-automation` scoped to VM; alert on role assignment |
| 6 | Read Key Vault (storage + SQL credentials), download `customers.csv`, dump `appdb` | Shared keys on, Key Vault access policies, SQL firewall open to all | TA0010 | Shared key off, RBAC Key Vault, Entra-only SQL, network deny |

## 5. Repository layout

```
architecture/     diagrams (SVG sources + PNG) and this document
terraform/        lab infrastructure (single root, security_mode switch)
scripts/          owner prerequisites, access check, database seed, Prowler audit
audit/            phase 1 Prowler findings, phase 2 manual pentest guide
reports/          audit results per mode (created by the scripts, git-ignored)
Makefile          entry points: init, plan, deploy, destroy, ...
```
