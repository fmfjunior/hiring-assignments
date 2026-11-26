#!/usr/bin/env bash
# Run Terraform for sre/infra against the shared state, so you and the pipeline's self-hosted runner
# (which works in its own checkout) manage the same cluster.
#
#   infra.sh plan [args]   save a plan to the state dir. Exit code 0 = no changes, 2 = changes, other = error
#   infra.sh show-plan     print the saved plan
#   infra.sh apply         apply the saved plan, exactly as reviewed, then delete it
#   infra.sh up            plan and apply interactively (shows the plan and asks for confirmation)
#   infra.sh <command>     any other terraform command, e.g. output, destroy, state list
#
#   SRE_STATE_DIR          where state and plans are kept (default: ~/.sre-infra)
#   SRE_PLAN_NAME          plan file name (default: tfplan). CI uses one per run, so a run waiting for
#                          approval can't have its reviewed plan overwritten by a later run.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

STATE_DIR="${SRE_STATE_DIR:-$HOME/.sre-infra}"
mkdir -p "$STATE_DIR"
STATE_DIR="$(native_path "$STATE_DIR")"
PLAN="$STATE_DIR/${SRE_PLAN_NAME:-tfplan}"

tf() { terraform -chdir="$(native_path "$SRE_DIR/infra")" "$@"; }

[[ $# -gt 0 ]] || { sed -n '2,13p' "${BASH_SOURCE[0]}"; exit 1; }

tf init -input=false -reconfigure -backend-config="path=$STATE_DIR/terraform.tfstate" >/dev/null

command="$1"; shift
# The cluster is Docker containers. Check Docker before plan/apply: a plan with nothing in the state
# never calls Docker, so it would succeed and only the approved apply would fail.
case "$command" in
  plan|apply|up|destroy) require_docker ;;
esac
case "$command" in
  plan)      tf plan -input=false -detailed-exitcode -out="$PLAN" "$@" ;;
  show-plan) tf show -no-color "$PLAN" ;;
  apply)     tf apply -input=false "$@" "$PLAN" && rm -f "$PLAN" ;;
  up)        tf apply "$@" ;;
  *)         tf "$command" "$@" ;;
esac
