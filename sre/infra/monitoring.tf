locals {
  monitoring_namespace = kubernetes_namespace.this[var.monitoring_namespace].metadata[0].name

  # All observability charts, installed by one helm_release.
  # Each chart's values are in values/<key>.yaml.tftpl and are rendered with local.chart_vars.
  charts = {
    kube-prometheus-stack = {
      repository = "https://prometheus-community.github.io/helm-charts"
      version    = "93.11.0"
    }
    loki = {
      repository = "https://grafana.github.io/helm-charts"
      version    = "7.7.0"
    }
    alloy = {
      repository = "https://grafana.github.io/helm-charts"
      version    = "1.16.0"
    }
  }

  chart_vars = {
    node_ports           = local.node_ports
    prometheus_retention = var.prometheus_retention
    grafana_admin_secret = kubernetes_secret.grafana_admin.metadata[0].name
    loki_url             = "http://loki.${local.monitoring_namespace}.svc.cluster.local:3100"
  }
}

resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

resource "kubernetes_secret" "grafana_admin" {
  metadata {
    name      = "grafana-admin"
    namespace = local.monitoring_namespace
  }
  data = {
    admin-user     = "admin"
    admin-password = random_password.grafana_admin.result
  }
}

resource "helm_release" "monitoring" {
  for_each = local.charts

  name       = each.key
  chart      = each.key
  repository = each.value.repository
  version    = each.value.version
  namespace  = local.monitoring_namespace
  values     = [templatefile("${path.module}/values/${each.key}.yaml.tftpl", local.chart_vars)]

  wait    = true
  timeout = 900
}

# The Grafana sidecar loads every ConfigMap labelled grafana_dashboard=1 as a dashboard.
resource "kubernetes_config_map" "dashboards" {
  for_each = fileset("${path.module}/dashboards", "*.json")

  metadata {
    name      = "dashboard-${trimsuffix(each.key, ".json")}"
    namespace = local.monitoring_namespace
    labels    = { grafana_dashboard = "1" }
  }
  data = {
    (each.key) = file("${path.module}/dashboards/${each.key}")
  }
}
