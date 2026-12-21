# Azure cloud pentest lab: IAM and cloud services security audit

Subject 10 (Advanced Cloud Penetration Testing), built on Azure (Azure for Students).
The lab is an intentionally vulnerable Azure resource group, deployed with Terraform in two versions:

- `vulnerable`: IAM, storage and network misconfigurations that chain into a full resource group takeover
- `hardened`: the same resources with least privilege, private storage, firewalls and logging

The same audit runs against both versions and the results are compared.

> ⚠️ The vulnerable version is exposed to the internet on purpose. Deploy it only in the lab resource group, keep it up only while you work, and run `make destroy` afterwards. All data is fake.

Architecture, diagrams and design decisions: [architecture/README.md](architecture/README.md)

![Azure infrastructure](architecture/diagrams/00-azure-infrastructure.png)

## Prerequisites

| Tool | Used for |
|---|---|
| Azure CLI (`az login` done) | authentication, inventory |
| Terraform ≥ 1.9 | infrastructure |
| Homebrew | `prowler` (audit), `sqlcmd` (database seed) |

**One-time setup by the subscription owner.** A student account with only *Contributor on the RG* cannot do this itself:

```bash
./scripts/owner-prereqs.sh <student-upn> <subscription-id> Ethical-Hacking-Project
```

This registers the resource providers, grants **Owner on the resource group** and **Reader on the subscription**.

## Usage

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars   # then set subscription_id
make check                    # roles + providers OK?
make init
make plan   MODE=vulnerable
make deploy MODE=vulnerable   # build the vulnerable lab
make seed                     # tables + fake data in appdb (needs sqlcmd: brew install sqlcmd)
make audit-prowler            # Prowler scan -> reports/<mode>/prowler/ (needs: brew install prowler)
make dashboard                # browse the last scan on http://127.0.0.1:11666 (MODE=hardened for the hardened one)
make destroy && make deploy MODE=hardened && make seed   # remediated version (your public IP is auto-detected)
make destroy
```

## Repository layout

```
architecture/   diagrams (SVG + PNG), architecture document
audit/          audit method, scope rules and one document per audit step
terraform/      lab infrastructure (one root, security_mode switch)
  files/        cloud-init, leaked notes template, fake customer data
scripts/        owner prerequisites, access check, database seed, Prowler audit
reports/        raw tool outputs per mode (git-ignored)
Makefile        entry points
```
