# Rails app Makefile. Run from the repo root, inside the dev container.
#
#   make check    specs, RuboCop, Brakeman, bundler-audit, gitleaks and a tfvars guard
#
# The Rails server and the Tailwind watcher start on their own with the
# container (.devcontainer/start-dev.sh); there is no serve target. Names are
# snake_case.

SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

.PHONY: help check

help: ## List targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk -F':.*?## ' '{printf "  %-18s %s\n", $$1, $$2}'

check: ## Specs, RuboCop, Brakeman, bundler-audit, gitleaks (tree and history) and a tfvars guard
	bundle exec rspec
	bin/rubocop
	bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
	bin/bundler-audit check --update
	gitleaks dir --redact .
	gitleaks git --redact .
	@tracked="$$(git ls-files -- '*.tfvars' '*.tfvars.json')"; \
	if [ -n "$$tracked" ]; then echo "Filled tfvars files are tracked; remove them from git:"; echo "$$tracked"; exit 1; fi
	@echo "check passed"
