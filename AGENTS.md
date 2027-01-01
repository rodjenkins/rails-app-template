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
- **The template ships no environment.** Each app adds its own by copying `infra/terraform/envs/_template` to `infra/terraform/envs/<env>`. Every environment target selects it with `ENV=<env>`. **`ENV` has no default**, and `ENV=_template` is refused.

## Public template

- `rodjenkins/rails-app-template` is **public**. Never commit AWS account IDs, actual domains, actual bucket or repository names, SSO profile names, secrets or any other app-specific value to it. Use variables or placeholders. `example.com` is the only domain placeholder.
- **Only `*.tfvars.example` files are committed.** Each app copies them to `infra/terraform/bootstrap/bootstrap.tfvars` and `infra/terraform/envs/<env>/env.tfvars` and fills them in. Filled `*.tfvars` files are gitignored and are **never committed**, in the template or in an app's own repo.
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
