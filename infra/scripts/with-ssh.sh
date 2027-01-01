#!/usr/bin/env bash
# Open SSH (port 22) to the operator's IP only, run one command, and always
# close it again. Used by make setup, deploy, ssh, rollback and accessory;
# make ssh_open runs it with --open and make ssh_close with --close. Rod runs
# these; no bot does.
#
#   with-ssh.sh <command> [args...]   open 22, run the command, close 22
#   with-ssh.sh --open                open 22 and leave it open
#   with-ssh.sh --close               close 22 (remove every temporary rule)
#
# The host's security group has no SSH rule at rest. This script adds one
# ingress rule for <operator IPv4>/32 with the description
# temp-ssh-<local user>, and closing removes every port 22 ingress rule on
# the group whose description starts with temp-ssh. Closing runs from an
# EXIT trap, so it also runs when the command fails or on Ctrl-C, and the
# command's exit status is kept. --open sets no trap and leaves the rule in
# place until make ssh_close. Closing twice is safe: the second run finds
# nothing to remove. If the command succeeded but closing failed, the
# script exits 1.
#
# The command runs with these exported for it (Kamal's config/deploy.yml and
# .kamal/secrets-common read them):
#   KAMAL_HOST     ec2_public_ip output
#   ECR_REGISTRY   registry host of the ecr_repository_url output
#   BACKUP_BUCKET  backup_bucket output
#
# Inputs (from the Makefile):
#   ENV_DIR       Terraform root of the environment (already initialized)
#   AWS_REGION    region of the environment
#   APP_NAME      app_name from env.tfvars
#   KAMAL_DOMAIN  domain from env.tfvars
#   TF            terraform binary (default terraform)
#   AWS_PROFILE   the operator's profile, used by the AWS CLI

set -euo pipefail

TF="${TF:-terraform}"
TEMP_PREFIX=temp-ssh

die() { echo "with-ssh: $*" >&2; exit 1; }

for name in ENV_DIR AWS_REGION APP_NAME KAMAL_DOMAIN; do
  [ -n "${!name:-}" ] || die "$name is not set (run this through make)."
done
[ "$#" -gt 0 ] || die "usage: with-ssh.sh <command> [args...] | --open | --close"

# Terraform outputs for this environment.
outputs="$("$TF" -chdir="$ENV_DIR" output -json)" \
  || die "could not read terraform outputs in $ENV_DIR."
output() { jq -r --arg k "$1" '.[$k].value // empty' <<<"$outputs"; }

sg_id="$(output security_group_id)"
[ -n "$sg_id" ] || die "no security_group_id output in $ENV_DIR. Has this environment been applied?"

# Remove every temporary SSH rule on the group. Ctrl-C is ignored while
# closing (the AWS CLI inherits that), so a second Ctrl-C can't leave 22 open.
close_ssh() {
  trap '' INT TERM
  local ids
  ids="$(aws ec2 describe-security-group-rules --region "$AWS_REGION" \
    --filters "Name=group-id,Values=$sg_id" \
    --query "SecurityGroupRules[?IsEgress==\`false\` && FromPort==\`22\` && ToPort==\`22\` && starts_with(Description || '', '$TEMP_PREFIX')].SecurityGroupRuleId" \
    --output text)" || return 1
  if [ -z "$ids" ] || [ "$ids" = None ]; then
    echo "Port 22: no temporary SSH rules on $sg_id; closed."
    return 0
  fi
  # shellcheck disable=SC2086 # one word per rule id
  aws ec2 revoke-security-group-ingress --region "$AWS_REGION" \
    --group-id "$sg_id" --security-group-rule-ids $ids >/dev/null || return 1
  echo "Port 22: removed temporary SSH rules $ids from $sg_id; closed."
}

if [ "$1" = --close ]; then
  close_ssh || die "could not remove the temporary SSH rules from $sg_id. Check the security group in the console."
  exit 0
fi

operator_ip="$(curl -4 -sf --max-time 10 https://ifconfig.me || true)"
[ -n "$operator_ip" ] || die "could not get your public IPv4 address from ifconfig.me; not opening port 22."
[[ "$operator_ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] \
  || die "ifconfig.me returned '$operator_ip', not an IPv4 address; not opening port 22."

# Add the /32 rule for the operator. A duplicate is fine: it is left over
# from an earlier run or make ssh_open, and closing removes it too.
open_ssh() {
  local user_tag err
  user_tag="$(id -un)"
  user_tag="${user_tag//[^A-Za-z0-9._-]/-}"
  echo "Port 22: opening to $operator_ip/32 on $sg_id."
  if ! err="$(aws ec2 authorize-security-group-ingress --region "$AWS_REGION" --group-id "$sg_id" \
    --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$operator_ip/32,Description=$TEMP_PREFIX-$user_tag}]" \
    2>&1 >/dev/null)"; then
    [[ "$err" == *InvalidPermission.Duplicate* ]] || die "could not open port 22: $err"
    echo "Port 22: already open to $operator_ip/32."
  fi
}

if [ "$1" = --open ]; then
  open_ssh
  echo "Port 22 stays open to $operator_ip/32. Run make ssh_close ENV=<env> when done."
  exit 0
fi

host="$(output ec2_public_ip)"
repo_url="$(output ecr_repository_url)"
bucket="$(output backup_bucket)"
[ -n "$host" ] && [ -n "$repo_url" ] && [ -n "$bucket" ] \
  || die "missing ec2_public_ip, ecr_repository_url or backup_bucket output in $ENV_DIR."

on_exit() {
  local status=$?
  if ! close_ssh; then
    echo "with-ssh: WARNING: port 22 may still be open on $sg_id. Run: make ssh_close ENV=<env>" >&2
    [ "$status" -ne 0 ] || status=1
  fi
  exit "$status"
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

open_ssh

export KAMAL_HOST="$host"
export ECR_REGISTRY="${repo_url%%/*}"
export BACKUP_BUCKET="$bucket"

# Not exec: the EXIT trap must run after the command.
"$@"
