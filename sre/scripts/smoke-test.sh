#!/usr/bin/env bash
# Smoke test a running document-service. Used after every deploy, in CI and locally.
#
#   smoke-test.sh BASE_URL        e.g. smoke-test.sh http://localhost:8081
#   REQUESTS=50 smoke-test.sh …   number of document requests (default 20)
set -euo pipefail

BASE_URL="${1:?usage: smoke-test.sh BASE_URL}"
REQUESTS="${REQUESTS:-20}"

fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok    $*"; }

# The service may have just started, or a port-forward may still be connecting.
for _ in $(seq 1 30); do
  curl -sf -o /dev/null "$BASE_URL/health" && break
  sleep 1
done

expect_status() {
  local path=$1 expected=$2 actual
  actual=$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL$path")
  [[ $actual == "$expected" ]] || fail "GET $path returned $actual, expected $expected"
  ok "GET $path -> $actual"
}

expect_status /health 200
expect_status /ready 200
expect_status /not-a-number 404

# Every document request must either succeed with a supported mime type, or fail safe with 502
# corrupt_document (upstream sent its corrupt file on every attempt). That happens about once in
# 1000 requests and is correct behaviour.
served=0 failed_safe=0
for id in $(seq 1 "$REQUESTS"); do
  body=$(mktemp)
  # tr: curl on Windows (Git Bash) ends lines with \r
  read -r status mime < <(curl -s -o "$body" -w '%{http_code} %{content_type}\n' "$BASE_URL/$id" | tr -d '\r')
  if [[ $status == 200 && ($mime == application/pdf || $mime == image/png) ]]; then
    served=$((served + 1))
  elif [[ $status == 502 ]] && grep -q '"corrupt_document"' "$body"; then
    failed_safe=$((failed_safe + 1))
  else
    fail "GET /$id returned $status $mime: $(head -c 200 "$body")"
  fi
  rm -f "$body"
done
ok "GET /1../$REQUESTS -> $served served, $failed_safe failed safe"

curl -sf "$BASE_URL/metrics" | grep -q '^documents_served_total' || fail "/metrics has no documents_served_total"
ok "GET /metrics exposes service metrics"

echo "Smoke test passed."
