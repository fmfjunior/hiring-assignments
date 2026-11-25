# SRE assignment: solution

```
sre/
├── document-service/        1. the microservice (Python/FastAPI), its tests and its Dockerfile
├── dummy-pdf-or-png/           the provided upstream service (unchanged)
├── infra/                   2. Terraform: local Kubernetes cluster plus Prometheus, Grafana, Loki and Alloy
├── charts/microservice/     3. one generic Helm chart, shared by every service
├── deploy/values/              per-service values (+ per-environment overrides, e.g. local/)
├── scripts/                    deploy.sh, smoke-test.sh (shared by CI and local), deploy-local.sh
└── docker-compose.yml          quickest way to run both services, without Kubernetes
.github/workflows/sre-services.yml   CI/CD pipeline
```

## Quick start

You need Docker, Terraform and Helm. Run the commands from `sre/`.

```bash
cd infra && terraform init && terraform apply && cd ..   # cluster + observability (~5 min)
bash scripts/deploy-local.sh                             # test, build, deploy, smoke test
```

| What                        | Where                                                                 |
|-----------------------------|-----------------------------------------------------------------------|
| document-service            | http://localhost:8081/1                                               |
| Grafana (dashboard **Document Service**) | http://localhost:3000. User `admin`; get the password with `terraform -chdir=infra output -raw grafana_admin_password` |
| Prometheus                  | http://localhost:9090                                                 |

Without Kubernetes: `docker compose up --build`, then http://localhost:8080/1.

## 1. The service

See [document-service/README.md](document-service/README.md). It returns documents with the mime type detected from their
content, and catches upstream's corrupt PDF with an integrity check. It retries failures, and fails
safe with JSON 502/503/504 errors instead of passing bad bytes through. It also provides health and
readiness endpoints, JSON logs with request IDs, Prometheus metrics and 32 tests.

## 2. Infrastructure

See [infra/README.md](infra/README.md). Terraform creates a kind cluster, the `documents` and `monitoring` namespaces,
kube-prometheus-stack, Loki and Alloy (pod logs → Loki), the Grafana data sources, and a dashboard that
is managed as code.

## 3. Package and deploy

**Containers.** document-service uses a multi-stage Dockerfile:
* a `test` stage that runs pytest, so the build fails if any test fails;
* a slim `runtime` stage that runs as non-root and has a healthcheck.

**Helm chart.** `charts/microservice` is one generic chart, and each service is just a values file.
That's how an SRE team can give product teams secure defaults without copying them into every repo:
* a rolling update that never drops below the desired replica count (`maxUnavailable: 0`);
* a PodDisruptionBudget;
* non-root, read-only root filesystem, all capabilities dropped, seccomp;
* resource requests and limits;
* liveness and readiness probes;
* a ServiceMonitor, rendered only when the Prometheus Operator CRDs exist.

**Pipeline** (`.github/workflows/sre-services.yml`):

| Job     | What it does |
|---------|--------------|
| test    | Builds the Dockerfile's `test` stage, so the tests run in the same image as production |
| lint    | `helm lint --strict` + render the chart for every service; shellcheck the scripts |
| build   | Builds both images (matrix) with layer caching; pushes `:<sha>` and `:latest` to GHCR on `master` |
| deploy  | Creates a throwaway kind cluster, deploys with the same `deploy.sh` used locally (Helm `--rollback-on-failure`), runs `smoke-test.sh`, and dumps pods, events and logs on failure |

The CI and local deploys run the same scripts (`deploy.sh` and `smoke-test.sh`), so they behave the same.

**Deploy target.** GitHub-hosted runners can't reach a cluster on a laptop, so CI proves the release in
an ephemeral cluster on every push. To deploy to a persistent cluster, you would either:
* add an `environment` with a kubeconfig secret (or OIDC to a cloud cluster) and run the same `deploy.sh`; or
* move to GitOps: CI bumps the image tag in Git, and Argo CD or Flux syncs it.

## Design decisions worth discussing

* **Readiness checks `/health`, not `/ready`.** If readiness depended on upstream, an upstream outage
  would remove every pod from the Service. Clients would then get connection errors instead of the
  service's deliberate 503 JSON response. `/ready` is still available for monitoring and alerting.
* **The metric route label is the route template** (`/{doc_id:int}`), so arbitrary IDs can't explode cardinality.
* **Retries are safe** because requests are idempotent GETs. In production I'd add backoff and a circuit breaker.

## What I'd add for production

* Managed cluster (AKS/EKS/GKE) and remote Terraform state.
* GitOps deployment, and progressive delivery (canary) driven by the error-ratio SLO.
* Alert rules (`PrometheusRule`) for the error ratio and p95 latency SLOs, routed through Alertmanager.
* Ingress with TLS, NetworkPolicies, HPA, image signing and vulnerability scanning in CI (e.g. Trivy).
* Object storage for Loki, and long-term metrics (Mimir/Thanos).
