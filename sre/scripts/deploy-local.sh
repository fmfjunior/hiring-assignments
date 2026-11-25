#!/usr/bin/env bash
# Build, test and deploy every service to the local kind cluster from sre/infra, then smoke test it.
# This runs the same steps as the CI pipeline, on your machine.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

CLUSTER="${CLUSTER:-sre}"
NODE="$CLUSTER-control-plane"
TAG="dev-$(date +%Y%m%d%H%M%S)"  # unique per run, so every deploy rolls the pods

docker inspect "$NODE" >/dev/null 2>&1 || { echo "kind cluster '$CLUSTER' not found: run 'terraform apply' in sre/infra first." >&2; exit 1; }

for service in "${SERVICES[@]}"; do
  context="$SRE_DIR/$service"
  if grep -qiE '^FROM .+ AS test$' "$context/Dockerfile"; then
    log "Testing $service"
    docker build --target test "$context"
  fi

  log "Building $service:$TAG"
  docker build -t "$service:$TAG" "$context"

  log "Loading $service:$TAG into the cluster"
  # What `kind load docker-image` does, without needing the kind CLI.
  docker save "$service:$TAG" | docker exec -i "$NODE" ctr --namespace k8s.io images import - >/dev/null
done

IMAGE_TAG="$TAG" ENVIRONMENT=local KUBE_CONTEXT="kind-$CLUSTER" bash "$SRE_DIR/scripts/deploy.sh"

log "Smoke testing"
bash "$SRE_DIR/scripts/smoke-test.sh" "${BASE_URL:-http://localhost:8081}"
