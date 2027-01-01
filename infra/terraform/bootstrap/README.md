# Terraform state bootstrap

Creates the S3 bucket that holds every environment's Terraform state. Run it once per app AWS account, then leave it alone. Rod runs the plan and the apply.

## What it creates

One S3 bucket, `<state_bucket_prefix>-<account id>` (default prefix `rails-app-tfstate`), in `aws_region`. The account id is read at run time, so each app account gets its own bucket and no name is written in the repo. Each environment keeps its state at `envs/<env>/terraform.tfstate` in this bucket.

- Versioning on, so every state write can be rolled back. Old versions expire after 90 days.
- SSE-S3 encryption, all public access blocked, ACLs disabled (BucketOwnerEnforced).
- Bucket policy that denies any non-HTTPS request.
- `prevent_destroy`, so `terraform destroy` refuses to delete it.

There is no DynamoDB lock table: the environments lock in S3 with `use_lockfile = true`.

## Settings

Copy `bootstrap.tfvars.example` to `bootstrap.tfvars` in this folder and fill it in (it is gitignored). The Makefile stops if it's missing. Use the same `state_bucket_prefix` in each `envs/<env>/env.tfvars`, because `make init` computes the bucket name from that file.

There is no `allowed_account_ids` pin. `AWS_PROFILE` picks the account, so check the `AWS_PROFILE=` line `make` prints before you apply.

## Run it

From the repo root, inside the dev container:

```bash
make aws_login AWS_PROFILE=<profile>
make bootstrap_plan     # review: 7 resources to add
make bootstrap_apply    # Rod only
make bootstrap_output   # prints the bucket name
```

## Local state

This module's own state is local (`terraform.tfstate` in this folder, gitignored). It manages one bucket, so that's fine. Keep the file. If it's lost, recover with:

```bash
terraform -chdir=infra/terraform/bootstrap import -var-file="$PWD/infra/terraform/bootstrap/bootstrap.tfvars" \
  aws_s3_bucket.state <state_bucket_prefix>-<account id>
```

then import the other `aws_s3_bucket_*` resources the same way, or run `make bootstrap_plan` and let it re-apply the settings.

## Lock file

`.terraform.lock.hcl` is committed, with hashes for linux and macOS on amd64 and arm64.
