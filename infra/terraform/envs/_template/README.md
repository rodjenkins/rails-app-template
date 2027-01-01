# Environment template

This folder is a template, not an environment. The template ships no UAT or prod environment; each app adds its own by copying this folder. `make ... ENV=_template` is refused.

It is a Terraform root that calls `../../modules/app` (see that README for what it creates) with a partial S3 backend. `make init ENV=<env>` fills in the bucket (`<state_bucket_prefix>-<account id>`), the key (`envs/<env>/terraform.tfstate`) and the region.

## Add an environment

From the repo root, inside the dev container. Run the state bootstrap first if this AWS account doesn't have a state bucket yet (`infra/terraform/bootstrap/README.md`).

```bash
cp -r infra/terraform/envs/_template infra/terraform/envs/uat
rm -rf infra/terraform/envs/uat/.terraform            # if _template was ever initialised
cp infra/terraform/envs/uat/env.tfvars.example infra/terraform/envs/uat/env.tfvars
# fill in env.tfvars: app_name, domain, aws_region, state_bucket_prefix, ssh_public_key, dns_profile
make aws_login AWS_PROFILE=<profile>
make plan ENV=uat AWS_PROFILE=<profile>       # saves envs/uat/env.tfplan, prints the URL
make apply ENV=uat AWS_PROFILE=<profile>      # Rod only
make dns ENV=uat                              # prints the Route 53 command for Rod
```

The environment name is the folder name: 2-16 lowercase letters, digits or hyphens. `make` passes it as `-var env=<env>`, so `env.tfvars` doesn't set it. Commit the new folder (its `.tf` files and `.terraform.lock.hcl`); `env.tfvars` is gitignored and stays local.

After the first apply, set the three secret values (see the module README) and point DNS at the Elastic IP.

## Settings

`env.tfvars.example` lists them, with placeholders. Optional, with defaults: `availability_zone` (`<aws_region>a`; the data volume can't move zones, so pick once), `instance_type` (`t4g.small`, arm64 only), `root_volume_size_gb` (20), `data_volume_gb` (20) and `backup_retention_days` (30). `dns_profile` is read by `make dns` only.

## Lock file

`.terraform.lock.hcl` is committed, with hashes for linux and macOS on amd64 and arm64. Copies inherit it.
