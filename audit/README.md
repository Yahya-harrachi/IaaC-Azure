# Security audit of the lab

This folder documents the audit of the Azure lab: what was run, on what scope, what each tool found, and how its results compare with the weaknesses built into the lab. Each audit step has its own document.

| Phase | What | Who | Document |
|---|---|---|---|
| 1 | Automated audit of vulnerabilities and misconfigurations with **Prowler** | Prowler (script) | [01-prowler-vulnerable.md](01-prowler-vulnerable.md) |
| 2 | **Manual pentest**: website source, public container, SSH key, VM, secrets, database | the student | [02-manual-pentest.md](02-manual-pentest.md) |
| 3 | **Hardening** (`MODE=hardened`) and Prowler re-scan: 75 → 0 failed, CIS 45 → 0 | Terraform + Prowler | [03-hardening.md](03-hardening.md) |

Prowler is the only automated tool used in this project.

## Method

1. **Baseline:** [NORMAL-USAGE.md](../architecture/NORMAL-USAGE.md) says what each component legitimately needs.
2. **Prowler** reads the configuration (read-only) and lists insecure settings.
3. **Manual pentest** tests what Prowler can't see (file contents, web page, chained permissions) and proves the impact.

Every finding is classified with the same four labels across tools:

| Label | Meaning |
|---|---|
| **Planted** | A weakness built into the vulnerable mode on purpose (see [architecture/README.md](../architecture/README.md), sections 3 and 4) |
| **Subscription** | A subscription-wide setting outside the lab resource group (managed by the subscription owner) |
| **Cost** | A control that needs a paid service (customer-managed keys, private endpoints, Defender plans, Bastion…). The lab is limited to the free tier, so these are documented as accepted risks |
| **Context** | Expected for this workload or not relevant (e.g. HTTP open on a public web server) |

In Prowler, the **Subscription** and **Cost** findings are muted with [scripts/prowler-mutelist.yaml](../scripts/prowler-mutelist.yaml) (each entry has its reason). They stay in the raw results and show as "Muted" in the dashboard.

## Scope and rules of engagement

| Item | Rule |
|---|---|
| In scope | Resource group `Ethical-Hacking-Project` and the resources Terraform created in it; subscription-level settings that tools read with the student's Reader role |
| Out of scope | The school's Microsoft Entra ID directory (users, groups, app registrations), other resource groups, other subscriptions, denial of service |
| Accounts used | The student's own account (Owner on the resource group, Reader on the subscription). No other person's credentials |
| Data | All lab data is fictional (`example.com` addresses) |
| Tool scoping | Every tool is limited to the resource group **and** has its directory-level modules disabled (see the scope incident in the Prowler document) |

## Where the raw results are

Raw outputs are written to `reports/<mode>/<tool>/<timestamp>/` (git-ignored, they can be large). `reports/<mode>/<tool>/latest` points to the last run. The documents in this folder quote the numbers and tables needed for the report.

| Command | Output |
|---|---|
| `make audit-prowler` | `reports/<mode>/prowler/<timestamp>/` (CSV, JSON-OCSF, HTML, CIS 4.0 and MITRE ATT&CK compliance CSVs, `summary.md`) |
