# AGENTS.md

Rules for anyone, human or agent, working in this repo or in an app repo created from it.

## Stack

- **Rails 8.1** (`Gemfile`), Ruby from `.ruby-version`, **Postgres**.
- **Tailwind CSS v4** through `tailwindcss-rails`. Styles come from Tailwind classes in the views; no other CSS framework.
- **Hotwire** (Turbo and Stimulus) with **importmap**. No Node build step.
- **Mobile-first, responsive views.** Write the small-screen layout first, then add Tailwind breakpoint prefixes (`sm:`, `md:`, `lg:`) for wider screens.

## Authentication

- Authentication is the **Rails 8 authentication generator** (`app/models/user.rb`, `app/models/session.rb`, `app/controllers/concerns/authentication.rb`, `app/controllers/sessions_controller.rb`).
- **The first sign-up on an empty database becomes admin** and needs the one-time `SETUP_TOKEN` (`/setup/new`, `app/controllers/setups_controller.rb`). After that, sign-up is closed for good.
- **The admin adds users with one-time invite links** (`/invitations`, `app/controllers/invitations_controller.rb`). A link works once; its raw token is never stored.
- **No mailer and no password reset.**
- **No Clearance, no Cognito, no multi-tenancy** unless Rod decides otherwise.

## Background jobs

- **No background jobs and no Solid Queue.** A future job goes through SQS.

## Tests

- **RSpec** (`spec/`), **shoulda-matchers**, **Capybara** for system specs, and `sign_in_as(user)` (`spec/support/authentication_helper.rb`) to sign in from request and system specs.
- **Run `make check` before pushing.** There is no CI. It runs RSpec, RuboCop, Brakeman, bundler-audit, gitleaks on the working tree and the git history, and fails if any `*.tfvars` file is tracked.

## One app, one account, environments

- **One repo and one AWS account per app**, each created from this template.
- **A new app runs `make new_app` once**, in its new repo before the first commit (`bin/new-app`, `lib/new_app/`). It asks for the app name, domain, AWS profile, region and one environment, shows every value and file change, and writes only after an explicit yes. It renames the app, creates `infra/terraform/envs/<env>/` and `config/deploy.<env>.yml`, fills both tfvars files, generates `config/master.key` and `config/credentials.yml.enc`, and refreshes the AWS CLI key. It leaves `.template-initialized` and refuses to run again. It never commits, pushes, runs Docker or calls an AWS account.
- **The AWS profile is stored in `config/new_app.local.yml`**, gitignored (`/config/new_app.local.yml`). make uses it only when `AWS_PROFILE` is unset; an explicit `AWS_PROFILE` wins.
- **The template ships no environment.** `make new_app` creates the first one; each later environment is added by copying `infra/terraform/envs/_template` to `infra/terraform/envs/<env>`. Every environment target selects it with `ENV=<env>`. **`ENV` has no default**, and `ENV=_template` is refused.
- **`make refresh_aws_key`** replaces `.devcontainer/awscli-public-key.asc` with AWS's current copy of the pinned key, for when it nears its expiry. A different key needs a reviewed change to the pinned fingerprint in `.devcontainer/Dockerfile`.

## Public template

- `rodjenkins/rails-app-template` is **public**. Never commit AWS account IDs, actual domains, actual bucket or repository names, SSO profile names, secrets or any other app-specific value to it. Use variables or placeholders. `example.com` is the only domain placeholder.
- **Only `*.tfvars.example` files are committed.** `make new_app` copies them to `infra/terraform/bootstrap/bootstrap.tfvars` and `infra/terraform/envs/<env>/env.tfvars` with the domain and region; the rest is filled in by hand, as is every later environment. Filled `*.tfvars` files are gitignored and are **never committed**, in the template or in an app's own repo.
- Secret values live only in AWS Secrets Manager (`<app_name>/<env>/rails-master-key`, `.../postgres-password`, `.../setup-token`). `.kamal/secrets-common` reads them at deploy time; no value is written in the repo.

## Deployment method

Terraform builds one EC2 host per environment behind an Elastic IP (`infra/terraform/modules/app`). Kamal deploys the app image from ECR to it, with kamal-proxy terminating TLS with Let's Encrypt and a Postgres accessory on the `/data` volume (`config/deploy.yml`). Run `make help` for the full list.

- `make aws_login`: SSO login for `AWS_PROFILE` (no default).
- `make bootstrap_plan` and `make bootstrap_apply`: the Terraform state bucket, once per app account (`infra/terraform/bootstrap`).
- `make plan ENV=<env>`: plans the environment and saves the plan. `make apply ENV=<env>` applies the saved plan.
- `make output ENV=<env>` shows the outputs; `make url ENV=<env>` prints the app URL.
- `make dns ENV=<env>`: prints the Route 53 commands that point the domain at the Elastic IP (`infra/scripts/dns-print.sh`). It runs none of them. **Rod runs the DNS commands by hand** in the account that holds the DNS zone.
- `make setup ENV=<env>`: first boot (`kamal setup`): installs Docker, starts Postgres and ships the first release.
- `make deploy ENV=<env>`: builds the image, pushes it to ECR, migrates and swaps to the new container once `/up` answers 200.
- `make rollback ENV=<env> VERSION=<version>`: goes back to an earlier image.
- `make accessory ENV=<env> CMD=<cmd>`: `kamal accessory <cmd> db` for the Postgres accessory.
- `make ssh ENV=<env>`: SSH to the host as `admin`.
- **Port 22.** The security group has no SSH rule at rest. `setup`, `deploy`, `rollback`, `accessory` and `ssh` run through `infra/scripts/with-ssh.sh`: it opens port 22 to the operator's IPv4 address (`/32`), runs the one command and closes 22 again, even on failure or Ctrl-C. `make ssh_open ENV=<env>` opens 22 to your IP and leaves it open until `make ssh_close ENV=<env>`. `make ssh_close ENV=<env>` removes every temporary SSH rule and is safe to rerun.
- **Bots never run plan against AWS, never apply, never deploy, never roll back and never open SSH.** Bots run no make target or command that touches AWS: `make aws_login`, `bootstrap_init`, `bootstrap_plan`, `bootstrap_apply`, `bootstrap_output`, `init`, `plan`, `apply`, `output`, `url`, `dns`, `setup`, `deploy`, `rollback`, `accessory`, `ssh`, `ssh_open`, `ssh_close`, the commands `make dns` prints, and any `terraform`, `kamal` or `aws` command against an AWS account. Bots run `make help`, `make check` and local development only. **Rod runs every apply and deploy.**
<!-- BEGIN docker-outside-of-docker -->
- **Bots never run `docker` against the host's Docker socket.** The dev container mounts it (`.devcontainer/docker-compose.yml`) only so Rod can run Kamal builds; it controls the host's Docker. Bots run no `docker` or `docker buildx` command and no `bin/kamal build` in the dev container.
<!-- END docker-outside-of-docker -->

## How we code

Rod's coding rules for this template and every app created from it. Where another source differs, these rules win.

### Outside-in first (non-negotiable)

**Every change starts with a failing feature or system spec, then drills down** to request, model or unit specs as needed. No exceptions: no application code before a failing spec that describes the behavior from the outside.

**Every user-facing feature has a system spec covering its workflow.** A PR that adds or changes a user-facing feature without a system spec covering its workflow is not ready for review.

### Design

Good object-oriented design comes first: SOLID and POODR (Sandi Metz, *Practical Object-Oriented Design in Ruby*).

**Every class has a single responsibility.** If you cannot describe what a class does without using "and", it does too much.

**SOLID**

- Single Responsibility — every class does one thing. If you cannot describe what a class does without using "and", it does too much.
- Open/Closed — open for extension, closed for modification. Add behavior by adding code, not changing existing code.
- Liskov Substitution — subclasses must be substitutable for their parent. If it does not feel right, favor composition over inheritance.
- Interface Segregation — small, focused interfaces. Do not force objects to depend on methods they do not use.
- Dependency Inversion — depend on abstractions, not concretions. Inject dependencies rather than hardcoding them.

**POODR Principles**

- Design for the messages, not the objects
- Prefer composition over inheritance
- Depend on behavior, not data — use `attr_reader`, never touch instance variables directly inside a class
- Small objects, small methods, small classes
- If a method needs a comment to explain what it does, rename it
- Trust your objects — do not reach into another object's internals

### Tests first

- **A bug fix starts with a failing spec that reproduces the bug.**
- **Tests and code never change in the same step.** A test step changes only specs; an implementation step changes application code to satisfy them.

**Collaboration Handshake**

- When a human developer is working interactively with a coding agent, after the **test phase** the agent must stop and request explicit approval before changing application code. The checkpoint must list the changed test files, state whether they fail for the expected reasons, and ask for the go-ahead.
- When a bot is the developer on a card, the card being assigned to the bot and in Ready, together with the scrum master's go-ahead, is the approval. Write the failing specs first, then implement without stopping for another approval.

### Rails

- **Thin controllers.**
- **Only the 7 RESTful actions:** `index`, `show`, `new`, `create`, `edit`, `update` and `destroy`. A custom action gets its own resource controller (for example, accepting an invitation is `InvitationAcceptancesController#create`, not `InvitationsController#accept`).
- **Logic lives in small POROs with one public method, `call`.**
- **No clever metaprogramming.**

### Specs and coverage

- **100% line coverage on every `app/**/*.rb` file a PR touches**, the whole file, including lines the PR did not change. Untouched files, `lib/`, `config/` and `spec/` have no threshold, and there is no branch-coverage requirement.
- **`make check` enforces it.** SimpleCov starts from `spec/spec_helper.rb` before the app loads and writes `coverage/.resultset.json` (ignored by git and Docker). `make check` removes the old resultset, runs `bundle exec rspec`, then `bin/check_changed_coverage`, which fails and lists the uncovered lines of every touched app Ruby file below 100%. A touched file missing from the resultset counts as 0%.
- **Touched files** are the merge-base diff against `origin/master` (or local `master` if there is no `origin/master`, or `BASE_REF` when set), plus staged, unstaged and untracked files. Deleted files are skipped; a renamed file is checked at its new path. The script uses local refs only and never fetches; if it can't find the base, run `git fetch origin master`.
- **Don't game the gate.** Lines between paired `# :nocov:` comments are skipped, but never change behavior or add `# :nocov:` just to pass. Raise a genuinely unreachable line on the card.
- **Feature specs are named by actor plus interaction**, including system specs in `spec/system`: for example `user_interacts_with_membership_spec.rb` and `visitor_interacts_with_membership_spec.rb`.
- **Spec helper methods go in a `private` section at the bottom of the example group.**

### Diffs

- **Minimal diffs.** No drive-by refactors and no renaming unrelated things. If a refactor is needed, propose it separately.
- **Every new gem needs a justification** in the PR description.

### Style

- **Guard clauses** over nested conditionals.
- **Frozen string literals:** `# frozen_string_literal: true` at the top of every new Ruby file; don't add it in bulk to existing files.
- **Comment why, never what.** The code says what, the comment says why.
- **No commented-out code** in the repo. Delete it; git has history.
- **Single quotes** unless double quotes are required (interpolation, escape sequences, or an API that needs them). RuboCop enforces this with `Style/StringLiterals` in `.rubocop.yml`, including `spec/`.
