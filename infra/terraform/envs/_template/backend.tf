terraform {
  # Partial backend: the state bucket is <state_bucket_prefix>-<account id>
  # and the key is envs/<env>/terraform.tfstate, so neither can be written
  # here. make init ENV=<env> passes the bucket, key and region with
  # -backend-config.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}
