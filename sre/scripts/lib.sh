# shellcheck shell=bash disable=SC2034  # sourced: variables are used by the scripts that source it
# Shared settings for the deploy scripts. Source this file; don't execute it.

SRE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHART_DIR="$SRE_DIR/charts/microservice"
VALUES_DIR="$SRE_DIR/deploy/values"

# Deployed in this order (upstream first). Each name is also the service's source directory
# (sre/<name>), its image name, its Helm release name and its values file (deploy/values/<name>.yaml).
SERVICES=(dummy-pdf-or-png document-service)

NAMESPACE="${NAMESPACE:-documents}"

log() { printf '\n==> %s\n' "$*"; }

# Path in the form native Windows tools (terraform.exe, helm.exe) expect when running under Git Bash;
# unchanged on Linux/macOS.
native_path() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }

# Fail with a clear message if the Docker engine isn't answering.
require_docker() {
  docker info >/dev/null 2>&1 && return 0
  echo "ERROR: the Docker engine is not responding ('docker info' failed). Start or restart Docker Desktop." >&2
  return 1
}

# Fail with a clear message if the kind cluster's node container doesn't exist.   usage: require_kind_cluster <cluster>
require_kind_cluster() {
  require_docker || return 1
  docker inspect "$1-control-plane" >/dev/null 2>&1 && return 0
  echo "ERROR: kind cluster '$1' not found (no container '$1-control-plane' in Docker)." >&2
  echo "       For the local cluster, recreate it with 'terraform apply' in sre/infra." >&2
  return 1
}

# Import an image archive (docker save format) from stdin into a kind cluster's node.
# Same as `kind load`, without needing the kind CLI.   usage: kind_import <cluster> < image.tar
kind_import() {
  require_kind_cluster "$1" || return 1
  docker exec -i "$1-control-plane" ctr --namespace k8s.io images import - >/dev/null
}
