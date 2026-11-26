#!/usr/bin/env bash
# Deploy every service with the shared Helm chart. Used by CI and by deploy-local.sh.
#
#   IMAGE_TAG     (required) image tag to deploy
#   IMAGE_PREFIX  prefix for image names, e.g. "ghcr.io/acme/" (default: none, i.e. images already on the node)
#   ENVIRONMENT   also apply deploy/values/<ENVIRONMENT>/<service>.yaml when it exists
#   KUBE_CONTEXT  kubectl context to use (default: current context)
#   NAMESPACE     target namespace (default: documents)
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${IMAGE_TAG:?IMAGE_TAG is required}"
IMAGE_PREFIX="${IMAGE_PREFIX:-}"
ENVIRONMENT="${ENVIRONMENT:-}"

helm_args=(--namespace "$NAMESPACE" --create-namespace --rollback-on-failure --wait --timeout 5m)
[[ -n "${KUBE_CONTEXT:-}" ]] && helm_args+=(--kube-context "$KUBE_CONTEXT")

for service in "${SERVICES[@]}"; do
  values=(-f "$VALUES_DIR/$service.yaml")
  env_values="$VALUES_DIR/$ENVIRONMENT/$service.yaml"
  [[ -n "$ENVIRONMENT" && -f "$env_values" ]] && values+=(-f "$env_values")

  log "Deploying $service:$IMAGE_TAG to namespace $NAMESPACE${ENVIRONMENT:+ ($ENVIRONMENT)}"
  helm upgrade --install "$service" "$CHART_DIR" "${helm_args[@]}" "${values[@]}" \
    --set image.repository="${IMAGE_PREFIX}${service}" \
    --set image.tag="$IMAGE_TAG"
done
