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
