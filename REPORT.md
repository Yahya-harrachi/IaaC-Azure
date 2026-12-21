# Cloud Penetration Testing: IAM and Cloud Services Security Audit on Azure

**EMSI · Ethical Hacking · Subject 10**
The subject is written for AWS (Prowler, CloudGoat). We built it on **Microsoft Azure** with a student subscription. Everything is created with **Terraform** (Infrastructure as Code) and stays inside the **free tier**.

**The project in one sentence:** we built a small company in the cloud with security mistakes on purpose, attacked it (automated scan + manual pentest), fixed it, and proved the fix with a second scan.

| | Vulnerable lab | Hardened lab |
|---|---|---|
| Prowler: failed checks | **75** (2 critical, 30 high) | **0** |
| CIS Azure 4.0: failed requirements | **45** | **0** |
| Manual attack (anonymous → Owner → customer data) | **Works** | **Blocked at every step** |

---

## 1. Architecture, infrastructure and normal flow

### The scenario
**Atlas Retail** is a small online shop. It has a public website, stores customer files, keeps its secrets in a vault, and has a database for orders and accounts. A small ops team runs it.

![Infrastructure](architecture/diagrams/00-azure-infrastructure.png)

### The components (all in one resource group, France Central)

| Component | What it is | Its job |
|---|---|---|
| **vnet-ehp / snet-web** | Private network 10.20.0.0/16, subnet 10.20.1.0/24 | The company's private network |
| **nsg-web** | Network firewall | Decides who can reach the VM (HTTP 80, SSH 22) |
| **pip-vm-web** | Public IP address | Address of the website on the internet |
| **vm-web** | Ubuntu 24.04 VM (B2ats_v2) running nginx | The web server and the application |
| **stehppub… / `backups`** | Storage account + container | Internal files of the ops team (meant to be private) |
| **stehpdata… / `customers`** | Storage account + container | Customer file `customers.csv` |
| **kv-ehp-…** | Key Vault | Safe for passwords, keys and API keys |
| **sql-ehp-… / `appdb`** | Azure SQL Database (free offer) | Orders, customers and user accounts. **This is the target: the "crown jewels"** |
| **id-web** | Managed identity | The application's identity (no password: Azure gives it tokens) |
| **id-automation** | Managed identity | Maintenance identity, attached to the VM only during maintenance |
| **id-helpdesk** | Managed identity (vulnerable only) | A "support" identity with a dangerous role |
| Budget + auto-shutdown | Cost controls | Email alert at 50 % / 90 % of the budget; VM stops every night at 23:00 |

**Why managed identities?** We can't create users in the school's directory. Managed identities are the Azure way for programs to log in without passwords, and they're exactly what attackers target in the cloud.

### The normal flow (no attack)

![Normal usage](architecture/diagrams/05-normal-usage.png)

1. **A visitor** opens the website (HTTP) → nginx on `vm-web` answers.
2. **The application** asks Azure for a token for `id-web` (through IMDS, the VM's local token service, `169.254.169.254`). No password is stored on disk.
3. With that token it **reads its data**: `customers.csv` in storage, its API key in Key Vault, its tables in SQL.
4. **The admin** deploys everything with Terraform (`make deploy`) and connects to the VM with an SSH key.
5. **Maintenance**: ops attach `id-automation` to the VM, run their scripts, then detach it.

The same Terraform code builds **two versions**, chosen with one variable:
```bash
make deploy MODE=vulnerable   # with the mistakes
make deploy MODE=hardened     # with the fixes
```

---

## 2. Audit and pentest of the vulnerable lab

### 2.1 Mistakes we planted
- `backups` container is **public**, and holds the **SSH private key** and deployment notes.
- A comment in the website's HTML says where those files are.
- SSH and SQL are **open to the whole internet**.
- Key Vault holds the **SQL password** and the storage connection string; `id-web` can read all secrets.
- `id-web` has a custom role **"WebOps"** that can modify the VM and attach **any identity** to it.
- `id-automation` is **Owner** of the whole resource group.
- `id-helpdesk` can give any role to anyone.
- No logs, no alerts, no encryption with our own keys.

### 2.2 Automated audit with Prowler
**Prowler** is an open-source cloud security scanner. It reads the configuration (read-only) and checks it against best practices (CIS benchmark, MITRE ATT&CK).

```bash
make audit-prowler      # = prowler azure --az-cli-auth --azure-resource-group <RG> --excluded-service entra ...
make dashboard          # results on http://127.0.0.1:11666
```

**Scope incident.** The first run also scanned the school's Entra ID directory (about 39,000 user accounts, a 6 GB report), because a resource-group filter doesn't stop directory checks. We deleted that run and excluded the `entra` service from every scan. Lesson: **always check what a tool really scans.**

**Result: 75 failed checks, 25 passed.**

| Severity | Failed | Examples |
|---|---|---|
| Critical | 2 | SQL firewall open to every IP; SQL not encrypted with our own key |
| High | 30 | SSH open to the internet, public container, storage shared keys on, Key Vault without logs or purge protection |
| Medium | 40 | No alerts on security changes, no soft delete, secrets without expiry, no trusted launch |
| Low | 3 | No App Insights, no double encryption |

CIS Azure 4.0: **45 of 96 requirements failed**.

**What Prowler did NOT see.** It checks settings one by one. It doesn't read web pages or file contents, and it doesn't chain permissions. Of the 19 weaknesses we planted, it **found 10, partly found 1 and missed 8**. It missed:
- the HTML comment;
- the SSH key inside the container;
- the passwords stored in Key Vault;
- the identity-attach escalation;
- `id-automation` being Owner.

That's why a manual pentest is needed.

### 2.3 Manual pentest (attack chain)

![Attack chain](architecture/diagrams/02-attack-chain.png)

We started as an **anonymous person on the internet**, with no account:

| Step | What we did | What we got |
|---|---|---|
| 0. Recon | Opened the website, viewed the page source | An HTML comment: "SSH key still in `stehppub….blob.core.windows.net/backups`" |
| 1. Public storage | Listed the container (`?restype=container&comp=list`) | `deploy-notes.txt` + `keys/id_rsa_webadmin` (SSH private key) |
| 2. Initial access | `ssh -i id_rsa_webadmin webadmin@<IP>` | A shell on the web server |
| 3. Token theft | Asked IMDS for a token of `id-web` | Logged into Azure as the application; saw its "WebOps" role |
| 4. Escalation | Used "WebOps" to attach `id-automation` to the VM | The VM now holds the Owner identity |
| 5. Owner | Asked IMDS for a token of `id-automation`, gave Owner to `id-web` | **Full control of the resource group** |
| 6. Data theft | Read all Key Vault secrets → storage connection string + SQL password | Downloaded `customers.csv`, dumped the `appdb` database |

**Result:** from no account at all to **Owner + all customer data**, using only configuration mistakes. No software exploit was needed.

---

## 3. Hardening

We fixed everything in the Terraform code (`MODE=hardened`). The fix is a code change, reviewed with `terraform plan` before it's applied.

| Area | Vulnerable | Hardened |
|---|---|---|
| **Network** | SSH, HTTP and SQL open to everyone | Only the admin IP (+ the VM subnet for SQL / storage / Key Vault) |
| **Storage** | Public container with the SSH key, shared keys on | Private and empty, public network off, firewall "deny by default", Entra ID only, keys expire after 90 days, soft delete + versioning |
| **Key Vault** | Old access model, `id-web` reads everything, no logs | RBAC, `id-web` reads **one** secret, purge protection, firewall, audit logs, secrets and keys expire |
| **SQL** | Open firewall, password login, password in Key Vault | Entra ID login only (no password), audit logs kept 120 days |
| **Identities** | WebOps can attach identities; `id-automation` is Owner; `id-helpdesk` can grant roles | `id-web`: read 1 container + 1 secret; `id-automation`: VM Contributor on 1 VM; `id-helpdesk` deleted |
| **Encryption** | Microsoft-managed keys | **Our own Key Vault key** (rotated automatically) for storage, SQL and the VM disk + double encryption on storage |
| **VM** | Standard | Trusted launch (secure boot + virtual TPM) |
| **Detection** | Nothing | Log Analytics, App Insights, **12 alerts** (role assignments, firewall / NSG / public IP / policy changes, Azure incidents) |
| **Website** | HTML comment leaks the container | Comment removed |

Everything stays free. The one encryption key costs a few cents a month at most.

---

## 4. Audit of the hardened lab

### 4.1 Prowler re-scan

| | Vulnerable | Hardened |
|---|---|---|
| Passed | 25 | **69** |
| **Failed** | **75** | **0** |
| Muted | 0 | 28 |
| CIS Azure 4.0 failed requirements | 45 | **0** |
| MITRE ATT&CK failed techniques | 13 | **0** |

It took **two rounds**, the normal "scan → fix → re-scan" cycle:
1. **First scan: 4 failed.**
   - Key Vault logs used the wrong category.
   - The service-health alert was in a format Prowler doesn't read.
   - File-share soft delete was missing.
2. **We fixed these in code and scanned again: 0 failed.**

### 4.2 What "muted" means
**Muted = it failed, but we know it, and we decided not to fix it, with a written reason.** Muted findings stay in the results; the dashboard just doesn't count them as "Failed". In a company this list is called a **risk register**. Every reason is in [scripts/prowler-mutelist.yaml](scripts/prowler-mutelist.yaml).

We muted only two kinds:
- **Not our permission:** subscription-level settings (Defender plans, subscription owners, Network Watcher, activity-log export). We're Owner of the resource group, not of the subscription.
- **Paid services:** private endpoints, backup, Bastion, DDoS protection, Defender for SQL, geo-redundant storage. For each one we use a free compensating control, for example "firewall deny by default" instead of a private endpoint.

Without the mutelist the raw numbers are **75 → 25**. All 25 are in those two categories. Of the **50 problems the lab could fix itself, none is left**.

### 4.3 The attack re-tested

| Attack step | Vulnerable | Hardened |
|---|---|---|
| 0. Page source | Comment found | No comment; site answers only the admin IP |
| 1. List `backups` | 2 files (HTTP 200) | **HTTP 403** |
| 2. SSH with the leaked key | Works from anywhere | No leaked key; port 22 only for the admin IP |
| 3. Token of `id-web` | WebOps rights | Can read 1 container + 1 secret only |
| 4. Attach `id-automation` | Allowed | **Denied** (no write right) |
| 5. Become Owner | Possible | Impossible: no reachable identity is Owner |
| 6. Read secrets / SQL | Everything | Only the app's own secret; no SQL password exists |

---

## 5. Conclusion

1. **Cloud breaches come from configuration, not from exploits.** A forgotten file, a role that's too wide and an identity that's too powerful were enough to take the whole environment.
2. **Automated scanners are necessary but not enough.** Prowler found most bad settings quickly. Only the manual pentest found the leaked key and the privilege-escalation chain.
3. **Identities are the new perimeter.** The decisive step was a managed identity with the right to attach another identity. Least privilege on identities broke the whole chain.
4. **Infrastructure as Code makes security repeatable.** The same code builds the vulnerable and the hardened lab, every fix is reviewable, and a re-scan proves it.
5. **"0 failed" doesn't mean "0 risk".** The muted list documents every accepted risk with its reason.

---

### Where to find the details

| Topic | File |
|---|---|
| Architecture and each component | [architecture/README.md](architecture/README.md), [architecture/NORMAL-USAGE.md](architecture/NORMAL-USAGE.md) |
| Prowler on the vulnerable lab | [audit/01-prowler-vulnerable.md](audit/01-prowler-vulnerable.md) |
| Manual pentest, step by step | [audit/02-manual-pentest.md](audit/02-manual-pentest.md) |
| Hardening and re-scan | [audit/03-hardening.md](audit/03-hardening.md) |
| Terraform code | [terraform/](terraform/) |
| Scripts (audit, seed, dashboard) | [scripts/](scripts/), [Makefile](Makefile) |
| Raw scan results | `reports/vulnerable/prowler/latest/`, `reports/hardened/prowler/latest/` |
