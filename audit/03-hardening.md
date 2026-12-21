# Phase 3: Hardening and Prowler re-scan

**Result in one sentence:** after hardening, Prowler finds **0 failed checks** in what the lab controls (was 75). CIS Azure 4.0 has **0 failed requirements** (was 45). The 25 findings left are subscription settings we are not allowed to change, or controls that need a paid service. Each one is muted in Prowler with its reason.

## 1. How it was done

The vulnerable and the hardened lab come from **the same Terraform code**. One variable switches between them:

```bash
make deploy MODE=hardened     # build the hardened lab (your public IP is detected automatically)
make seed                     # tables + fake data in appdb
make audit-prowler            # Prowler scan -> reports/hardened/prowler/latest/
make dashboard MODE=hardened  # browse it on http://127.0.0.1:11666
```

The firewalls allow **your public IP** only. If your IP changes (another Wi-Fi network), run `make deploy MODE=hardened` again to update it.

## 2. Before / after

| | Vulnerable | Hardened |
|---|---|---|
| Checks PASS | 25 | **69** |
| Checks FAIL (shown as "Failed" in the dashboard) | 75 | **0** |
| Muted (out of scope or paid, see section 5) | 0 | 28 |
| Critical FAIL | 2 | **0** |
| High FAIL | 30 | **0** |
| CIS Azure 4.0: requirements failed | 45 | **0** (14 muted) |
| MITRE ATT&CK: techniques failed | 13 | **0** (8 muted) |

Raw numbers, without the mutelist: 75 → 25 failures. All 25 are in section 5. Of the **50 failures that the lab can fix itself**, **none are left**.

## 3. What we changed

| Problem in the vulnerable lab | Hardened fix | Prowler check(s) now PASS |
|---|---|---|
| SQL firewall open to the whole internet | Only the admin IP + the VM subnet | `sqlserver_unrestricted_inbound_access` (critical) |
| SQL data encrypted with Microsoft's key | TDE with **our own Key Vault key** (rotated automatically) | `sqlserver_tde_encrypted_with_cmk` (critical) |
| SQL password login allowed, password stored in Key Vault | Entra ID login only, no password secret | (manual-pentest finding) |
| No SQL auditing | Auditing to Log Analytics, retention 120 days | `sqlserver_auditing_enabled`, `sqlserver_auditing_retention_90_days` |
| SSH (22) open to the internet | Only the admin IP | `network_ssh_internet_access_restricted` |
| Website (80) open to the internet | Only the admin IP (a public site would need a WAF, which is paid) | `network_http_internet_access_restricted` |
| `backups` container public, with the SSH key and the notes | Private, empty, and the account has **no public network access** | `storage_blob_public_access_level_is_disabled`, `storage_account_public_network_access_disabled` |
| Storage open to every network, shared keys on | Firewall "deny by default", Entra ID only, keys expire after 90 days | `storage_default_network_access_rule_is_denied`, `storage_account_key_access_disabled`, `storage_default_to_entra_authorization_enabled`, `storage_key_rotation_90_days` |
| Storage encrypted with Microsoft's key, one layer | Our own key + infrastructure (double) encryption | `storage_ensure_encryption_with_customer_managed_keys`, `storage_infrastructure_encryption_is_enabled` |
| Deleted data is lost | Soft delete (blobs, containers, file shares) + versioning | `storage_ensure_soft_delete_is_enabled`, `storage_ensure_file_shares_soft_delete_is_enabled`, `storage_blob_versioning_is_enabled` |
| SMB with weak encryption allowed | AES-256-GCM only | `storage_smb_channel_encryption_with_secure_algorithm` |
| Key Vault: old access policies, no purge protection, no logs, secrets never expire | RBAC, purge protection, firewall, `AuditEvent` logs, secrets and key expire, key rotates | `keyvault_rbac_enabled`, `keyvault_recoverable`, `keyvault_logging_enabled`, `keyvault_rbac_secret_expiration_set`, `keyvault_rbac_key_expiration_set`, `keyvault_key_rotation_enabled` |
| VM: no secure boot, disk encrypted with Microsoft's key | Trusted launch (secure boot + vTPM), disk encrypted with our key | `vm_trusted_launch_enabled`, `vm_ensure_attached_disks_encrypted_with_cmk` |
| No alert when someone changes security settings | 12 free activity-log alerts: role assignments, NSG, SQL firewall, public IP, policy, security solutions (create + delete), service health | `monitor_alert_*` (11 checks) |
| No monitoring | Log Analytics + Application Insights | `appinsights_ensure_is_configured` |
| `id-web` could modify the VM and attach any identity | `id-web` reads one container + one secret, nothing else | (manual-pentest finding) |
| `id-automation` was **Owner** of the resource group | VM Contributor on `vm-web` only | `iam_*` (manual-pentest finding) |
| `id-helpdesk` could give any role to anyone | Deleted | `iam_custom_role_*` |
| No role to manage resource locks | Custom role "EHP Lock Administrator" (CIS) | `iam_custom_role_has_permissions_to_administer_resource_locks` |
| HTML comment pointing to the backups | Removed from the page | (manual-pentest finding) |

All of these are free. The one Key Vault key costs about 0.03 USD per 10,000 operations, so a few cents a month at most. Log Analytics and Application Insights stay inside their free monthly data allowance.

## 4. The attack chain is now broken

| Attack step (02-manual-pentest.md) | Vulnerable | Hardened |
|---|---|---|
| 0. Read the page source | Comment gives the container name | No comment; the site only answers the admin IP |
| 1. List `backups` | Lists 2 files (HTTP 200) | **HTTP 403**: account has no public network access, container private and empty |
| 2. SSH with the leaked key | Works from anywhere | No leaked key; port 22 only open to the admin IP |
| 3. Steal `id-web`'s token on the VM | Token with the WebOps role | Token can only read 1 container + 1 secret |
| 4. Attach `id-automation` to the VM | Allowed (`virtualMachines/write` + `assign/action`) | **Denied**: `id-web` has no write right |
| 5. Become Owner with `id-automation` | `id-automation` is Owner | `id-automation` is only VM Contributor on one VM |
| 6. Read secrets, storage, SQL | Everything | Only the one app secret; storage key and SQL password don't exist |

You can show the 403 live:
```bash
curl -s -o /dev/null -w "%{http_code}\n" "https://stehppub201a6.blob.core.windows.net/backups?restype=container&comp=list"
```

## 5. The 25 findings left (muted, with the reason)

Prowler has a **mutelist** feature for accepted risks. Our file is [scripts/prowler-mutelist.yaml](../scripts/prowler-mutelist.yaml). Muted findings stay in the results with their FAIL status; the dashboard counts them as "Muted" instead of "Failed". We only muted two kinds of findings:

**A. Not ours: subscription settings** (we are Owner of the resource group, not of the subscription)

| Check | Why we can't fix it |
|---|---|
| `defender_*` (3) | Defender plans are set per subscription (and are paid) |
| `iam_subscription_owners_between_2_and_3`, `iam_role_user_access_admin_restricted` | School administrators' roles on the subscription / tenant |
| `monitor_diagnostic_settings_exists`, `monitor_diagnostic_setting_with_appropriate_categories` | Export of the subscription activity log |
| `network_watcher_enabled`, `network_flow_log_*` (2) | Network Watcher lives in the subscription's `NetworkWatcherRG` |

**B. Accepted risk: needs a paid service** (the lab must stay free)

| Check | Paid service | What we do instead |
|---|---|---|
| `keyvault_private_endpoints`, `storage_ensure_private_endpoints_in_storage_accounts` (2) | Private endpoint (~7 USD/month each) | Firewall "deny by default" + VNet service endpoint |
| `storage_account_public_network_access_disabled` (data account only) | Private endpoint | Same: only the VM subnet and the admin IP get in |
| `storage_geo_redundant_enabled` (2) | GRS storage | LRS (free tier); data is fake |
| `vm_backup_enabled` | Azure Backup | The VM is rebuilt from Terraform |
| `vm_jit_access_enabled`, `sqlserver_microsoft_defender_enabled`, `sqlserver_va_*` (3) | Microsoft Defender for Servers / SQL | SSH and SQL only from the admin IP |
| `network_bastion_host_exists`, `network_vnet_ddos_protection_enabled` | Azure Bastion, DDoS Protection | SSH only from the admin IP |
| `vm_ensure_using_approved_images` | Image gallery storage | Official Canonical image, configured by Terraform |

One check is configured instead of muted: `vm_desired_sku_size` compares the VM with the organisation's list of approved sizes. Prowler's default list is only an example. We set ours to the one size the student subscription allows (`Standard_B2ats_v2`) in [scripts/prowler-config.yaml](../scripts/prowler-config.yaml).

## 6. How we got there (two scans)

1. First hardened scan (`reports/hardened/prowler/20261220-204240`): **4 FAIL**.
   - Key Vault logs used the `audit` group, but Prowler wants the `AuditEvent` category.
   - The service-health alert was written in a form Prowler doesn't read.
   - File-share soft delete was missing on both storage accounts.
2. Fixed in Terraform, applied (1 added, 3 changed), scanned again (`20261220-204552`): **0 FAIL**.

This is the usual cycle: **scan → fix in code → re-scan**.

## 7. Things to say in the presentation

- Prowler checks **settings**. The attack chain (leaked key → token → identity attach → Owner) needed a **manual pentest** to find, and the hardening fixes both.
- "0 failed" does not mean "0 risk". The muted list is our **risk register**: each line is a decision, with its reason.
- Everything is **Infrastructure as Code**: the fix is a code change, reviewed in `terraform plan`, and the same command rebuilds either version.
