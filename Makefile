# Rails app Makefile. Run from the repo root, inside the dev container.
#
#   make check    specs, RuboCop, Brakeman, bundler-audit, gitleaks and a tfvars guard
#
# New app. Run make new_app once in a new repo created from the template,
# before the first commit: it asks for the app name, domain, AWS profile,
# region and one environment, shows every change and writes only on yes.
# It refuses to run again.
#
#   make new_app                            name the app and create its first environment
#   make refresh_aws_key                    refresh the dev container's AWS CLI signing key
#
# Infra (infra/terraform). Rod runs every plan and apply. Environment
# targets need ENV=<env>, a folder under infra/terraform/envs/ copied from
# _template; there is no default, and ENV=_template is refused.
#
#   make aws_login                          SSO login (AWS_PROFILE, no default)
#   make bootstrap_plan bootstrap_apply     state bucket, once per app account
#   make plan ENV=<env>                     plan the environment and save the plan
#   make apply ENV=<env>                    Rod only: apply the saved plan
#   make output ENV=<env> / make url ENV=<env>
#   make dns ENV=<env>                      print the Route 53 command (runs none)
#
# Deploy (Kamal, config/deploy.yml). Rod only. Each target opens port 22 to
# the operator's IP, runs one command and closes 22 again, even on failure
# or Ctrl-C (infra/scripts/with-ssh.sh). ssh_open leaves 22 open until
# ssh_close. Each needs ENV=<env>, an applied
# environment and config/deploy.<env>.yml (copied from config/deploy.example.yml).
#
#   make setup ENV=<env>                    Rod only: first boot (kamal setup)
#   make deploy ENV=<env>                   Rod only: build, push, migrate, swap on /up
#   make rollback ENV=<env> VERSION=<v>     Rod only: back to an earlier image
#   make accessory ENV=<env> CMD=<cmd>      Rod only: kamal accessory <cmd> db
#   make ssh ENV=<env>                      Rod only: SSH to admin@<host>
#   make ssh_open ENV=<env>                 Rod only: open port 22 to your IP and leave it open
#   make ssh_close ENV=<env>                Rod only: close port 22 (safe to rerun)
#
# Bootstrap settings come from infra/terraform/bootstrap/bootstrap.tfvars, and
# each environment's from infra/terraform/envs/<env>/env.tfvars (both copied
# from their .example files and gitignored).
#
# The Rails server and the Tailwind watcher start on their own with the
# container (.devcontainer/start-dev.sh); there is no serve target. Names are
# snake_case.

SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

# ---- Infra settings ---------------------------------------------------------

BOOTSTRAP_DIR       := infra/terraform/bootstrap
ENVS_DIR            := infra/terraform/envs
ENV_DIR             := $(ENVS_DIR)/$(ENV)
BOOTSTRAP_TFVARS    := $(CURDIR)/$(BOOTSTRAP_DIR)/bootstrap.tfvars
TFVARS              := $(CURDIR)/$(ENV_DIR)/env.tfvars
TF                  := terraform
TF_LOCK             := -lock-timeout=2m
BOOTSTRAP_PLAN_FILE := bootstrap.tfplan
PLAN_FILE           := env.tfplan

# Read a quoted string setting $(1) from tfvars file $(2) (empty if the file
# or the setting is missing).
tfvar = $(shell sed -nE 's/^[[:space:]]*$(1)[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p' "$(2)" 2>/dev/null | head -n 1)

# Regions come from the tfvars files, so Terraform, the backend and the AWS
# CLI agree. STATE_BUCKET overrides the computed state bucket name.
BOOTSTRAP_REGION    := $(call tfvar,aws_region,$(BOOTSTRAP_TFVARS))
ENV_REGION          := $(call tfvar,aws_region,$(TFVARS))
STATE_BUCKET_PREFIX := $(or $(call tfvar,state_bucket_prefix,$(TFVARS)),rails-app-tfstate)
DOMAIN              := $(call tfvar,domain,$(TFVARS))
# make new_app saves the app's AWS profile in the gitignored LOCAL_SETTINGS.
# An explicit AWS_PROFILE always wins; the saved one is used only when
# AWS_PROFILE is unset, and only if it passes the same character rule.
LOCAL_SETTINGS      := config/new_app.local.yml
ifeq ($(strip $(AWS_PROFILE)),)
AWS_PROFILE := $(shell sed -nE 's/^aws_profile:[[:space:]]*([A-Za-z0-9_.@-]+)[[:space:]]*$$/\1/p' "$(LOCAL_SETTINGS)" 2>/dev/null | head -n 1)
endif
export AWS_PROFILE
# make dns DNS_PROFILE=... or from the environment; see infra/scripts/dns-print.sh.
export DNS_PROFILE

# ---- Deploy settings --------------------------------------------------------

KAMAL             := bin/kamal
DEPLOY_CONFIG     := config/deploy.$(ENV).yml
APP_NAME          := $(call tfvar,app_name,$(TFVARS))
ACCESSORY_CMDS    := boot start stop restart reboot details logs
# Every SSH target runs its command through this: open 22, run, close 22.
WITH_SSH          := ENV_DIR="$(ENV_DIR)" TF="$(TF)" AWS_REGION="$(ENV_REGION)" \
                     APP_NAME="$(APP_NAME)" KAMAL_DOMAIN="$(DOMAIN)" infra/scripts/with-ssh.sh

.PHONY: help check new_app refresh_aws_key \
        check_env check_profile check_tfvars check_bootstrap_tfvars aws_login \
        bootstrap_init bootstrap_plan bootstrap_apply bootstrap_output \
        init plan apply output url dns \
        check_deploy check_version check_accessory_cmd \
        setup deploy rollback accessory ssh ssh_open ssh_close

help: ## List targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk -F':.*?## ' '{printf "  %-18s %s\n", $$1, $$2}'

check: ## Specs, 100% line coverage on changed app files, RuboCop, Brakeman, bundler-audit, gitleaks (tree and history) and a tfvars guard
	rm -f coverage/.resultset.json
	bundle exec rspec
	bin/check_changed_coverage
	bin/rubocop
	bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
	bin/bundler-audit check --update
	gitleaks dir --redact .
	gitleaks git --redact .
	@tracked="$$(git ls-files -- '*.tfvars' '*.tfvars.json')"; \
	if [ -n "$$tracked" ]; then echo "Filled tfvars files are tracked; remove them from git:"; echo "$$tracked"; exit 1; fi
	@echo "check passed"

# ---- New app (no AWS calls, no Docker, no commits) --------------------------

new_app: ## Once, in a new repo from the template: name the app and create its first environment (asks, shows every change, writes only on yes)
	@bin/new-app

refresh_aws_key: ## Replace .devcontainer/awscli-public-key.asc with AWS's current copy of the pinned key (fingerprint checked)
	@bin/refresh-aws-key

# ---- Infra guards (no AWS calls) --------------------------------------------

# ENV is read from the recipe's environment, not pasted into the shell line,
# so an odd value can't break the quoting. Make stops at the first failed
# prerequisite, so no later target runs with a bad ENV.
check_env:
	@env_name="$${ENV:-}"; \
	if [ -z "$$env_name" ]; then \
	  echo "ENV is required, for example: make $(or $(firstword $(MAKECMDGOALS)),plan) ENV=<env>"; \
	  envs=""; \
	  for d in $(ENVS_DIR)/*/; do \
	    name="$$(basename "$$d")"; \
	    [ "$$name" = _template ] || [ ! -d "$$d" ] || envs="$$envs  $$name"$$'\n'; \
	  done; \
	  if [ -n "$$envs" ]; then echo "Environments in $(ENVS_DIR):"; printf '%s' "$$envs"; \
	  else echo "No environments yet. Copy $(ENVS_DIR)/_template to $(ENVS_DIR)/<env> (see its README)."; fi; \
	  exit 1; \
	fi; \
	if [ "$$env_name" = _template ]; then \
	  echo "ENV=_template is the template, not an environment. Copy it to $(ENVS_DIR)/<env> and use ENV=<env>."; exit 1; \
	fi; \
	if ! [[ "$$env_name" =~ ^[a-z0-9][a-z0-9-]{0,14}[a-z0-9]$$ ]]; then \
	  echo "ENV=$$env_name is not a valid environment name: use 2-16 lowercase letters, digits or hyphens."; exit 1; \
	fi; \
	if [ ! -d "$(ENVS_DIR)/$$env_name" ]; then \
	  echo "No environment folder $(ENVS_DIR)/$$env_name. Copy $(ENVS_DIR)/_template there first (see its README)."; exit 1; \
	fi

check_profile:
	@if [ -z "$${AWS_PROFILE:-}" ]; then echo "AWS_PROFILE is empty. Set it to the SSO profile for this app's AWS account."; exit 1; fi
	@echo "AWS_PROFILE=$$AWS_PROFILE"

check_tfvars:
	@if [ ! -f "$(TFVARS)" ]; then echo "No $(ENV_DIR)/env.tfvars. Copy $(ENV_DIR)/env.tfvars.example to $(ENV_DIR)/env.tfvars and fill it in (it is gitignored)."; exit 1; fi
	@if [ -z "$(ENV_REGION)" ]; then echo "aws_region is not set in $(ENV_DIR)/env.tfvars."; exit 1; fi

check_bootstrap_tfvars:
	@if [ ! -f "$(BOOTSTRAP_TFVARS)" ]; then echo "No $(BOOTSTRAP_DIR)/bootstrap.tfvars. Copy $(BOOTSTRAP_DIR)/bootstrap.tfvars.example to $(BOOTSTRAP_DIR)/bootstrap.tfvars and fill it in (it is gitignored)."; exit 1; fi
	@if [ -z "$(BOOTSTRAP_REGION)" ]; then echo "aws_region is not set in $(BOOTSTRAP_DIR)/bootstrap.tfvars."; exit 1; fi

aws_login: check_profile ## SSO login for AWS_PROFILE
	aws sso login --profile "$$AWS_PROFILE"

# ---- State bootstrap (one time per app account) -----------------------------

bootstrap_init: check_profile check_bootstrap_tfvars ## terraform init for the state bootstrap (local state)
	$(TF) -chdir=$(BOOTSTRAP_DIR) init -input=false

bootstrap_plan: bootstrap_init ## Plan the state bucket and save the plan
	$(TF) -chdir=$(BOOTSTRAP_DIR) plan -input=false -var-file="$(BOOTSTRAP_TFVARS)" -out=$(BOOTSTRAP_PLAN_FILE)

bootstrap_apply: check_profile ## Rod only: apply the saved bootstrap plan (run bootstrap_plan first)
	@test -f $(BOOTSTRAP_DIR)/$(BOOTSTRAP_PLAN_FILE) || { echo "No saved plan. Run 'make bootstrap_plan' first."; exit 1; }
	$(TF) -chdir=$(BOOTSTRAP_DIR) apply -input=false $(BOOTSTRAP_PLAN_FILE)
	@rm -f $(BOOTSTRAP_DIR)/$(BOOTSTRAP_PLAN_FILE)

bootstrap_output: check_profile ## Show the state bucket name
	$(TF) -chdir=$(BOOTSTRAP_DIR) output

# ---- Environment (S3 backend in this account's state bucket) ----------------

# The state bucket is <state_bucket_prefix>-<account id>, so it can't be
# written into backend.tf. init computes it from the logged-in account
# unless STATE_BUCKET is set. Each environment's state is
# envs/<env>/terraform.tfstate.
init: check_env check_profile check_tfvars ## terraform init for ENV=<env>; finds this account's state bucket
	@bucket="$${STATE_BUCKET:-}"; \
	if [ -z "$$bucket" ]; then \
	  account="$$(aws sts get-caller-identity --region "$(ENV_REGION)" --query Account --output text)"; \
	  bucket="$(STATE_BUCKET_PREFIX)-$$account"; \
	fi; \
	echo "State bucket: $$bucket  key: envs/$(ENV)/terraform.tfstate"; \
	$(TF) -chdir=$(ENV_DIR) init -input=false -backend-config="bucket=$$bucket" \
	  -backend-config="key=envs/$(ENV)/terraform.tfstate" -backend-config="region=$(ENV_REGION)"

plan: init ## Plan ENV=<env>, save the plan and print the URL
	$(TF) -chdir=$(ENV_DIR) plan -input=false $(TF_LOCK) -var-file="$(TFVARS)" -var="env=$(ENV)" -out=$(PLAN_FILE)
	@echo "Plan saved to $(ENV_DIR)/$(PLAN_FILE). URL: https://$(DOMAIN)"

apply: check_env check_profile ## Rod only: apply the saved plan for ENV=<env> (run make plan first)
	@test -f $(ENV_DIR)/$(PLAN_FILE) || { echo "No saved plan for $(ENV). Run 'make plan ENV=$(ENV)' first."; exit 1; }
	$(TF) -chdir=$(ENV_DIR) apply -input=false $(TF_LOCK) $(PLAN_FILE)
	@rm -f $(ENV_DIR)/$(PLAN_FILE)

output: check_env check_profile ## Show the outputs for ENV=<env>
	$(TF) -chdir=$(ENV_DIR) output

url: check_env check_profile ## Print the app URL for ENV=<env>
	@$(TF) -chdir=$(ENV_DIR) output -raw url; echo

# ---- DNS --------------------------------------------------------------------

dns: check_env ## Print the Route 53 A record command for ENV=<env> (runs none)
	@TFVARS="$(TFVARS)" ENV_DIR="$(ENV_DIR)" TF="$(TF)" infra/scripts/dns-print.sh

# ---- Deploy (Kamal) ---------------------------------------------------------

# No AWS calls: these check the deploy settings before anything opens port 22.
check_deploy:
	@if [ ! -f "$(DEPLOY_CONFIG)" ]; then echo "No $(DEPLOY_CONFIG). Copy config/deploy.example.yml to $(DEPLOY_CONFIG) first."; exit 1; fi
	@if [ -z "$(APP_NAME)" ]; then echo "app_name is not set in $(ENV_DIR)/env.tfvars."; exit 1; fi
	@if [ -z "$(DOMAIN)" ]; then echo "domain is not set in $(ENV_DIR)/env.tfvars."; exit 1; fi

check_version:
	@version="$${VERSION:-}"; \
	if [ -z "$$version" ]; then echo "VERSION is required, for example: make rollback ENV=<env> VERSION=<version> (bin/kamal app details -d <env> lists them)."; exit 1; fi; \
	if ! [[ "$$version" =~ ^[A-Za-z0-9._-]+$$ ]]; then echo "VERSION=$$version is not a valid image version."; exit 1; fi

check_accessory_cmd:
	@cmd="$${CMD:-}"; \
	case " $(ACCESSORY_CMDS) " in \
	  *" $$cmd "*) [ -n "$$cmd" ] && exit 0 ;; \
	esac; \
	echo "CMD is required and must be one of: $(ACCESSORY_CMDS). For example: make accessory ENV=<env> CMD=details"; exit 1

setup: check_env check_profile check_tfvars check_deploy init ## Rod only: first boot for ENV=<env> (kamal setup: Docker, Postgres, first deploy)
	$(WITH_SSH) $(KAMAL) setup -d "$$ENV"

deploy: check_env check_profile check_tfvars check_deploy init ## Rod only: deploy ENV=<env> (build, push to ECR, migrate, swap on /up)
	$(WITH_SSH) $(KAMAL) deploy -d "$$ENV"

rollback: check_env check_version check_profile check_tfvars check_deploy init ## Rod only: roll ENV=<env> back to VERSION=<version>
	$(WITH_SSH) $(KAMAL) rollback "$$VERSION" -d "$$ENV"

accessory: check_env check_accessory_cmd check_profile check_tfvars check_deploy init ## Rod only: kamal accessory CMD=<cmd> for the db accessory of ENV=<env>
	$(WITH_SSH) $(KAMAL) accessory "$$CMD" db -d "$$ENV"

ssh: check_env check_profile check_tfvars check_deploy init ## Rod only: SSH to the host of ENV=<env> as admin
	$(WITH_SSH) bash -c 'ssh "admin@$$KAMAL_HOST"'

ssh_open: check_env check_profile check_tfvars init ## Rod only: open port 22 to your IP (/32) for ENV=<env> and leave it open; run make ssh_close ENV=<env> when done
	$(WITH_SSH) --open

ssh_close: check_env check_profile check_tfvars init ## Rod only: close port 22 for ENV=<env> (removes every temporary SSH rule; safe to rerun)
	$(WITH_SSH) --close
