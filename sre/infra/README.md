# infra

Terraform that provisions a local Kubernetes platform: a cluster to run the services, plus
the tools to view their metrics and logs. Everything runs in Docker on your machine, so you
need no cloud account and pay nothing.

```
Docker
└── kind cluster "sre" (single node)
    ├── namespace documents    ← application services (document-service, dummy-pdf-or-png)
    └── namespace monitoring
        ├── kube-prometheus-stack   Prometheus, Grafana, Alertmanager, Prometheus Operator
        ├── loki                    log storage (single binary, filesystem)
        └── alloy                   reads every pod's logs and sends them to Loki
```

## Usage

Requires Docker and Terraform >= 1.6. You don't need the kind CLI or Helm, because Terraform's providers handle both.

```bash
terraform init
terraform apply              # about 5 minutes on first run, mostly image pulls
terraform output             # URLs
terraform output -raw grafana_admin_password
terraform destroy            # removes the cluster and everything in it
```

| URL                     | What                                              |
|-------------------------|---------------------------------------------------|
| http://localhost:3000   | Grafana (user `admin`). Open the **Document Service** dashboard. |
| http://localhost:9090   | Prometheus                                        |
| http://localhost:8081   | document-service, once deployed with a NodePort Service on `30080` |

kubectl context: `kind-sre`.

## What the platform provides to services

* **Metrics**: Prometheus picks up a `ServiceMonitor` from **any** namespace. A service only needs to
  ship a ServiceMonitor that points at its `/metrics` port.
* **Logs**: Alloy collects stdout/stderr of every pod automatically. Labels: `namespace`, `pod`,
  `container`, and `app` (from the pod label `app.kubernetes.io/name`). For JSON logs it also adds a
  `level` label, so `{app="document-service", level="ERROR"}` works.
* **Dashboards**: every `dashboards/*.json` file is loaded into Grafana. Add a file there to add a dashboard.

## Layout

```
versions.tf        provider versions and cluster credentials
variables.tf       variables you can change (ports, namespaces, retention)
cluster.tf         kind cluster, its port mappings and the namespaces
monitoring.tf      the observability Helm charts (one helm_release with for_each), Grafana admin secret, dashboards
outputs.tf         URLs, kube context, Grafana password
values/            Helm values for each chart (Terraform templates)
dashboards/        Grafana dashboards as JSON
```

## Design notes

* **Defined once.** Each exposed port is declared once in `local.node_ports` and paired with `var.host_ports`.
  That one map feeds the kind port mappings, the chart values and the outputs.
* **Secrets.** The Grafana password is generated and stored in a Kubernetes Secret, which the chart
  references. The password never appears in Helm values.
* **Pinned versions.** Chart versions are pinned in `monitoring.tf` and provider versions in `.terraform.lock.hcl`.
* **Disabled on kind.** etcd, scheduler, controller-manager and kube-proxy scraping are off, because kind doesn't expose
  them and they would show as permanently-down targets.

## Production improvements

* Replace `kind_cluster` with a managed cluster (AKS/EKS/GKE module). The Helm and Kubernetes parts stay the same.
* Store Terraform state remotely with locking (e.g. Azure Storage or an S3 backend) instead of local state.
* Store Loki data in object storage in SimpleScalable mode, and add retention through the compactor.
* Give Prometheus persistent volumes, or use remote_write to long-term storage (Mimir/Thanos).
* Add alert rules (`PrometheusRule`), for example error ratio and p95 latency SLOs, and route Alertmanager to on-call.
* Add an ingress controller with TLS and SSO for Grafana instead of NodePorts.
