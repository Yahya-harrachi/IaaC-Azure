# Phase 1: Prowler audit of the vulnerable lab

## In one sentence

Prowler read the configuration of every resource in our resource group and listed the settings that are insecure. It found **75 problems** (2 critical, 30 high, 40 medium, 3 low).

## What Prowler is and how we ran it

- **Prowler** is a free, open-source tool that checks a cloud account against security rules (for example the CIS Azure benchmark). It **only reads** settings. It doesn't attack anything.
- We ran it with the student account, limited to the resource group `Ethical-Hacking-Project`:

```bash
make audit-prowler
```

- Results are in `reports/vulnerable/prowler/latest/`. Open **`prowler-vulnerable.html`** in a browser to see every finding (good for screenshots).

### See the results in Prowler's local dashboard

```bash
make dashboard          # then open http://127.0.0.1:11666 (Ctrl+C to stop)
```

- **Overview** page: findings by severity, service and status, with filters.
- **Compliance** page: CIS Azure 4.0 and MITRE ATT&CK results.
- The dashboard reads the folder `output/` in the folder it starts from. `make dashboard` points `reports/dashboard/output` to the last scan and starts it there.
- It uses a separate pip install of Prowler (`~/.venvs/prowler-dashboard`). The Homebrew one crashes when it opens a scan (a pandas bug in that build).

Setup (once):

```bash
/opt/homebrew/opt/python@3.13/bin/python3.13 -m venv ~/.venvs/prowler-dashboard
~/.venvs/prowler-dashboard/bin/pip install prowler==5.55.0
```

## Why the first run was 6 GB

Prowler has a module called **Entra ID** that checks user accounts (for example "does this user have MFA?"). Our resource group option doesn't limit that module. It checked **every account of the school directory**, about 39,000 people, and wrote one finding per person into about 30 compliance files. That's where the 6 GB and the user names in the first `summary.md` came from: Prowler read them from Microsoft Graph with our login. Any school account can read the directory by default.

The school directory is **not** part of our lab, so we ignore that run and re-ran Prowler with the Entra module turned off (`--excluded-service entra`). The real run is 2.4 MB and has no user data.

## What Prowler found, in plain words

### 🔴 Critical

| Problem | Why it's dangerous | Fix (hardened mode) |
|---|---|---|
| **SQL firewall is open to every IP** (0.0.0.0–255.255.255.255) | Anyone on the internet can try to log in to the database | Allow only the admin IP and the web subnet |
| SQL data encrypted with a Microsoft key, not our own key | Less control over the encryption key | Paid feature: accepted risk |

### 🟠 Storage (the most findings)

| Problem | Why it's dangerous | Fix |
|---|---|---|
| **Anonymous public access is allowed** on `stehppub…` | Anyone can list and download files without a password | Turn off public access |
| **Shared keys are enabled** | One leaked key gives full access to all data | Disable shared keys, use Entra ID only |
| **Open to all networks** | The account can be reached from anywhere | Firewall: deny by default |
| **No soft delete, no versioning** | Deleted or overwritten files can't be recovered | Turn both on |

### 🟠 Network and VM

| Problem | Why it's dangerous | Fix |
|---|---|---|
| **SSH (port 22) open to the whole internet** | Anyone can try to connect to the VM | Allow SSH only from the admin IP |
| HTTP (port 80) open to the internet | Normal: it's the public website | Nothing to fix |

### 🟠 Key Vault (secrets)

| Problem | Why it's dangerous | Fix |
|---|---|---|
| **Old access model (access policies)** | Hard to see who can read which secret; the web app can read all of them | Use RBAC, one secret per identity |
| **Secrets never expire** (4 secrets) | A stolen secret works forever | Set expiry dates |
| **No purge protection** | An attacker can delete secrets permanently | Turn purge protection on |
| **No audit logs** | Nobody can see who read the secrets | Send logs to Log Analytics |

### 🟡 Logging and alerts

| Problem | Why it's dangerous | Fix |
|---|---|---|
| No SQL auditing | Database access isn't recorded | Turn auditing on |
| No alerts on security changes (NSG, SQL firewall, policies) | Changes go unnoticed | Activity log alerts |

### Findings we don't fix (and why)

| Type | Examples | Reason |
|---|---|---|
| **Paid features** | own encryption keys, private endpoints, Defender, Bastion, backup, DDoS | The lab is free tier only: accepted risk |
| **Subscription settings** | alerts and logs for the whole subscription, number of owners | Outside our resource group (subscription owner's job) |
| **Not relevant** | approved image list, VM size, SMB encryption (no file shares) | No real risk for this lab |

## What Prowler did NOT see

Prowler checks settings **one by one**. It doesn't open files, read web pages or follow chains of permissions. It missed:

| Missed weakness | Why Prowler can't see it |
|---|---|
| The HTML comment on the website that names the storage account | It doesn't read web pages |
| The **SSH private key** and deploy notes inside the public container | It doesn't read file contents |
| Passwords and connection strings stored in Key Vault | It doesn't read secret values |
| `id-web` can attach `id-automation` (Owner) to the VM → privilege escalation | It doesn't combine permissions |
| `id-automation` is Owner of the resource group | It only counts subscription owners |
| SQL still accepts password logins | Its check passes as soon as an Entra admin exists |

**Score:** of the 19 weaknesses built into the lab, Prowler found 10, partly found 1 and missed 8.

These gaps are exactly what the **manual pentest (phase 2)** has to prove.

## Starting points Prowler gives the manual pentest

| Prowler finding | What to try manually |
|---|---|
| Anonymous access on `stehppub…` | Read the website source, list the `backups` container, download what's inside |
| SSH open to the internet | Connect with the key found in the container |
| SQL firewall open | Connect to `appdb` with credentials found later |
| Key Vault access policies | Once on the VM, see which secrets `id-web` can read |

## Compliance (for the report)

- **CIS Microsoft Azure Foundations Benchmark v4.0.0:** 45 of 96 requirements fail (`compliance/prowler-vulnerable_cis_4.0_azure.csv`).
- **MITRE ATT&CK:** 13 techniques have failing checks. Only one of them (T1530, data from cloud storage) is part of our attack chain.
