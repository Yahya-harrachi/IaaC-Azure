# Azure cloud pentest lab: entry points.
#   make check                 verify roles + resource providers
#   make plan  MODE=vulnerable preview changes
#   make deploy MODE=hardened  apply (MODE defaults to vulnerable)
#   make seed                  create tables + fake data in appdb (after deploy)
#   make audit-prowler         Prowler scan of the lab RG -> reports/<mode>/prowler/
#   make dashboard             Prowler dashboard on http://127.0.0.1:11666 (last scan of MODE)
#   make destroy               remove everything Terraform created

MODE ?= vulnerable
RG   ?= Ethical-Hacking-Project
TF   := terraform -chdir=terraform
# Your public IPv4, used by the hardened firewalls. Evaluated only when needed.
ALLOWED_IP ?= $(shell curl -s https://api.ipify.org)
TF_VARS = -var security_mode=$(MODE) -var allowed_ip=$(ALLOWED_IP)

.PHONY: help check init fmt validate plan deploy seed audit-prowler dashboard destroy output diagrams

help:
	@grep -E '^#   make' Makefile | sed 's/^#   //'

check:
	@bash scripts/check-access.sh $(RG)

init:
	$(TF) init -upgrade

fmt:
	$(TF) fmt -recursive

validate: init
	$(TF) validate

plan:
	$(TF) plan $(TF_VARS)

deploy:
	$(TF) apply $(TF_VARS)

seed:
	@bash scripts/seed-db.sh

audit-prowler:
	@bash scripts/audit-prowler.sh

# The dashboard reads ./output (findings) and ./output/compliance from the folder it
# starts in. It runs from a pip install of Prowler: the Homebrew build crashes
# (segmentation fault in pandas) as soon as it parses the scan dates.
DASHBOARD_PROWLER ?= $(HOME)/.venvs/prowler-dashboard/bin/prowler
dashboard:
	@mkdir -p reports/dashboard && ln -sfn ../$(MODE)/prowler/latest reports/dashboard/output
	@cd reports/dashboard && $(DASHBOARD_PROWLER) dashboard

destroy:
	$(TF) destroy $(TF_VARS)

output:
	$(TF) output

diagrams:
	swift architecture/render.swift
