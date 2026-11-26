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

# Import an image archive (docker save format) from stdin into a kind cluster's node.
# Same as `kind load`, without needing the kind CLI.   usage: kind_import <cluster> < image.tar
kind_import() { docker exec -i "$1-control-plane" ctr --namespace k8s.io images import - >/dev/null; }
