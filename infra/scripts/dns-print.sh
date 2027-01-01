#!/usr/bin/env bash
# Print the Route 53 commands that point an environment's domain at its
# Elastic IP: the hosted zone lookup and an A record UPSERT. Rod runs them
# by hand in the account that holds the DNS zone. This script only prints;
# it makes no Route 53 call. Called by make dns ENV=<env>.
#
# Inputs (all optional):
#   DNS_PROFILE  profile for the printed commands; else dns_profile from
#                env.tfvars; else the placeholder <DNS_PROFILE>
#   ENV_DIR      Terraform root for terraform output (default infra/terraform/envs/$ENV)
#   TFVARS       environment settings file (default $ENV_DIR/env.tfvars)
#   TF           terraform binary (default terraform)
#
# Missing values (no env.tfvars, nothing applied yet, no credentials)
# print as placeholders, and the script still exits 0.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENV_DIR="${ENV_DIR:-$root/infra/terraform/envs/${ENV:-<ENV>}}"
TFVARS="${TFVARS:-$ENV_DIR/env.tfvars}"
TF="${TF:-terraform}"

# A quoted string setting from env.tfvars (empty if the file or the
# setting is missing). Same parsing as the Makefile's tfvar.
tfvar() {
  [ -f "$TFVARS" ] || return 0
  sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"([^\"]*)\".*/\1/p" "$TFVARS" | head -n 1
}

domain="$(tfvar domain)"
domain="${domain:-<DOMAIN>}"
profile="${DNS_PROFILE:-}"
profile="${profile:-$(tfvar dns_profile)}"
profile="${profile:-<DNS_PROFILE>}"

# Terraform outputs, or {} when there are none or they can't be read.
outputs='{}'
if [ -d "$ENV_DIR" ] && command -v "$TF" >/dev/null 2>&1; then
  raw="$("$TF" -chdir="$ENV_DIR" output -json 2>/dev/null || true)"
  if jq -e 'type == "object"' >/dev/null 2>&1 <<<"$raw"; then
    outputs="$raw"
  fi
fi

ip="$(jq -r '.ec2_public_ip.value // empty' <<<"$outputs")"
ip="${ip:-<EC2_PUBLIC_IP>}"

a_batch="$(jq -c --arg domain "$domain" --arg ip "$ip" -n '{
  Comment: "A record to the Elastic IP",
  Changes: [{Action: "UPSERT", ResourceRecordSet: {
    Name: $domain, Type: "A", TTL: 300, ResourceRecords: [{Value: $ip}]}}]}')"

if [ "$ip" = "<EC2_PUBLIC_IP>" ]; then
  outputs_note="# No Terraform outputs (nothing applied yet, or no credentials): <...> values are placeholders."
else
  outputs_note="# Values from terraform output. Any <...> left is a placeholder."
fi

cat <<EOF
# DNS for ${domain}: run by Rod, by hand, in the account that holds the
# DNS zone. make dns printed these and ran none of them.
${outputs_note}

# 1. Look up the hosted zone id. Use the id after /hostedzone/ as <ZONE_ID> below.
aws route53 list-hosted-zones-by-name --profile ${profile} --dns-name ${domain}

# 2. A record (UPSERT) pointing ${domain} at the Elastic IP. kamal-proxy
#    gets its Let's Encrypt certificate once this resolves.
aws route53 change-resource-record-sets --profile ${profile} --hosted-zone-id <ZONE_ID> --change-batch '${a_batch}'
EOF
