# rails-app-template

<!-- BEGIN template-only -->
Template for a Rails app that runs on one EC2 host in its own AWS account. Each app is a new repo created from this one and set up once with `make new_app` ([Start a new app](#start-a-new-app)).
<!-- END template-only -->

<!-- BEGIN app-only
A Rails app that runs on one EC2 host in its own AWS account, created from rodjenkins/rails-app-template with `make new_app`.
END app-only -->
Rules for humans and agents are in [AGENTS.md](AGENTS.md).

- Rails 8.1, Postgres, Tailwind CSS v4 (`tailwindcss-rails`), Hotwire with importmap, mobile-first views.
- Invite-only sign-in: the first sign-up on an empty database becomes admin with the one-time setup token, then the admin invites everyone else with one-time links. No mailer, no password reset.
- RSpec, shoulda-matchers and Capybara. `make check` before every push; there is no CI.
- Terraform (`infra/terraform`) for one host behind an Elastic IP per environment, and Kamal (`config/deploy.yml`) to deploy from ECR, with kamal-proxy for TLS and Postgres as a Kamal accessory.

<!-- BEGIN template-only -->
This repo is public. It holds no account IDs, domains, bucket names, profile names or secrets: only placeholders and `*.tfvars.example` files.
<!-- END template-only -->

## Layout

```
app/, config/, db/, spec/        the Rails app
.devcontainer/                   dev container: Ruby, Postgres, Terraform, AWS CLI, gitleaks
config/deploy.yml                Kamal settings shared by every environment
config/deploy.example.yml        copied to config/deploy.<env>.yml per environment
.kamal/secrets-common            reads the secrets from Secrets Manager at deploy time
infra/terraform/bootstrap/       Terraform state bucket, once per AWS account
infra/terraform/envs/_template/  copied to infra/terraform/envs/<env> per environment
infra/terraform/modules/app/     the environment: EC2, Elastic IP, data volume, ECR, backups, secrets
infra/scripts/                   with-ssh.sh (port 22), dns-print.sh (make dns), pg-backup.sh
bin/new-app, lib/new_app/        make new_app (once per app) and make refresh_aws_key
Makefile                         make help lists every target
```

## Local workflow

1. Open the repo in the dev container (VS Code: "Reopen in Container"). It mounts your `~/.aws`, `~/.ssh` and `~/.gitconfig`, and starts Postgres.
2. On start, `.devcontainer/start-dev.sh` installs gems, runs `bin/rails db:prepare`, and starts the Rails server on http://localhost:3000 and the Tailwind watcher. Logs are in `/tmp/rails-server.log` and `/tmp/tailwind-watch.log`. There is no serve target.
3. On an empty database, open http://localhost:3000/setup/new and create the first admin. In the dev container the setup token is `dev-setup-token` (set `SETUP_TOKEN` on your machine before the container starts to change it).
4. Run `make check` before every push: RSpec, RuboCop, Brakeman, bundler-audit, gitleaks (tree and history) and a guard that fails if any `*.tfvars` file is tracked.

<!-- BEGIN template-only -->
## Start a new app

Steps marked **Rod** touch AWS and are run by Rod. Bots never run them (AGENTS.md).

- [ ] Create a new repo from this template on GitHub ("Use this template") and clone it.
- [ ] **Rod:** create the app's AWS account and an SSO profile for it.
- [ ] Open the new repo in the dev container and run `make new_app` before the first commit. It asks for the app name (snake_case, for example `my_shop`), the domain, the AWS profile, the region (default `us-east-2`) and one environment (default `production`). It shows every value and every file change, and writes nothing unless you answer `y`. Then it:
  - renames the app: Rails module, databases, Kamal service and image, Terraform names, systemd units and Secrets Manager paths, and rewrites this README for the app;
  - creates `infra/terraform/envs/<env>/` and `config/deploy.<env>.yml`, plus the gitignored `infra/terraform/bootstrap/bootstrap.tfvars`, `infra/terraform/envs/<env>/env.tfvars` (domain and region) and `config/new_app.local.yml` (the AWS profile, which make uses when `AWS_PROFILE` is unset);
  - generates a fresh `config/master.key` and `config/credentials.yml.enc`, both gitignored;
  - refreshes `.devcontainer/awscli-public-key.asc` from AWS's install guide, only if it is still the pinned key;
  - leaves `.template-initialized`, so it never runs again, and prints the next steps.
- [ ] Commit the files it lists, and back up the local ones along with `config/master.key`. Then follow the printed next steps; the app's README has them too.

If a write fails, `make new_app` puts every file back. It never commits, pushes, runs Docker or calls an AWS account.
<!-- END template-only -->

<!-- BEGIN app-only
## Environment

`make new_app` created the `<env>` environment: `infra/terraform/envs/<env>/` and `config/deploy.<env>.yml`, both committed. These stay local and gitignored; back them up along with `config/master.key`:

- `infra/terraform/envs/<env>/env.tfvars`: domain and region. Fill in `ssh_public_key` and `dns_profile` before the first plan.
- `infra/terraform/bootstrap/bootstrap.tfvars`: region.
- `config/new_app.local.yml`: the AWS profile. make uses it when `AWS_PROFILE` is unset; an explicit `AWS_PROFILE` wins.
- `config/master.key` and `config/credentials.yml.enc`.

To add another environment, copy `infra/terraform/envs/_template` as its README shows, and copy `config/deploy.example.yml` to `config/deploy.<new_env>.yml`.

END app-only -->
## Deployment

Rod runs every command in this section. Every environment target needs `ENV=` set to the environment's folder name, for example `ENV=<env>`; there is no default.

> **If anything goes wrong, close port 22: `make ssh_close ENV=<env>`.** It removes every temporary SSH rule and is safe to rerun.

### Prerequisites

- The app's AWS account and its SSO profile, with `AWS_PROFILE` set or saved by `make new_app` in `config/new_app.local.yml`.
- The dev container (Make, Terraform, AWS CLI, Ruby and Kamal through `bin/kamal`).
- Docker with buildx on the machine that runs `make setup` and `make deploy`: Kamal builds the arm64 image there (`config/deploy.yml`).
- Your SSH key: its public half is `ssh_public_key` in `env.tfvars`.
- The filled `infra/terraform/bootstrap/bootstrap.tfvars`, `infra/terraform/envs/<env>/env.tfvars` and `config/deploy.<env>.yml`.

<!-- BEGIN docker-outside-of-docker -->
### Docker in the dev container

Kamal builds the image and pushes it to ECR from wherever `make setup`, `make deploy` and `make rollback` run. So they can run inside the dev container, it uses the host's Docker (docker-outside-of-docker): `.devcontainer/docker-compose.yml` mounts the host's Docker socket, `/var/run/docker.sock`, into the container, and the dev image has the Docker CLI and buildx but no Docker daemon. `.devcontainer/start-dev.sh` adds `dev` to a group matching the socket's group ID, so `docker` works without sudo. The socket's permissions are never changed.

**This gives the container full control of the host's Docker, effectively root on the host's Docker.** Anything running in the container, including a gem's install script or an AI agent, can start, stop or delete any container, image or volume on the host, and can mount any host directory Docker can reach.

On Docker Desktop for Mac, "Allow the default Docker socket to be used" (Settings, Advanced) must be on. It is on by default.

To remove it, delete every block marked `docker-outside-of-docker`, from its BEGIN line to its END line (`grep -rn docker-outside-of-docker .devcontainer README.md AGENTS.md` lists them), then rebuild the dev container.

<!-- END docker-outside-of-docker -->
### First time setup

1. `make aws_login`
2. `make bootstrap_plan`, then `make bootstrap_apply` (once per AWS account)
3. `make plan ENV=<env> && make apply ENV=<env>`
4. Set the three secret values in Secrets Manager ([Secrets](#secrets))
5. `make dns ENV=<env>`, then run the printed DNS commands in the account that holds the DNS zone. kamal-proxy gets its certificate once the A record resolves.
6. `make setup ENV=<env>`: installs Docker, starts Postgres and ships the first release.
7. Open `https://<domain>/setup/new` and create the first admin, using the setup token from `<app_name>/<env>/setup-token`. The admin then adds other users from the invite screen (`/invitations`).
8. Check `https://<domain>/up` answers 200.

### Secrets

Terraform creates the entries with no value. Set them after the first apply:

- `<app_name>/<env>/rails-master-key`: the app's `config/master.key`. `make new_app` creates it; the template ships none.
- `<app_name>/<env>/postgres-password`: a random password.
- `<app_name>/<env>/setup-token`: a random value, for example `aws secretsmanager put-secret-value --secret-id <app_name>/<env>/setup-token --secret-string "$(openssl rand -hex 32)"`.

### Deploy

```bash
make deploy ENV=<env>
```

Builds the image, pushes it to ECR, runs migrations and moves traffic to the new container once `/up` answers 200.

### Get the URL

```bash
make url ENV=<env>
```

### SSH access

```bash
make ssh ENV=<env>          # SSH to the host as admin; opens 22 and closes it after
make ssh_open ENV=<env>     # open 22 to your IP and leave it open
make ssh_close ENV=<env>    # close 22
```

The security group has no SSH rule at rest. `setup`, `deploy`, `rollback`, `accessory` and `ssh` open port 22 to your IPv4 address (`/32`) only for their one command, and close it again even on failure or Ctrl-C (`infra/scripts/with-ssh.sh`). After `make ssh_open`, port 22 stays open until you run `make ssh_close`.

### If something goes wrong

```bash
make ssh_close ENV=<env>                       # first: close port 22
make rollback ENV=<env> VERSION=<version>      # back to an earlier image (bin/kamal app details -d <env> lists them)
make accessory ENV=<env> CMD=logs              # Postgres logs; CMD is boot, start, stop, restart, reboot, details or logs
```

The database is dumped nightly at 03:00 UTC to the environment's backup bucket (`infra/scripts/pg-backup.sh`). Replacing the host is in `infra/terraform/modules/app/README.md`.
