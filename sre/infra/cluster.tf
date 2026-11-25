locals {
  # NodePorts inside the cluster, paired with the host ports in var.host_ports.
  # This map is the only place they are defined: it feeds the kind port mappings, the chart values and the outputs.
  node_ports = {
    grafana          = 30000
    prometheus       = 30090
    document_service = 30080
  }
}

resource "kind_cluster" "this" {
  name           = var.cluster_name
  node_image     = var.node_image
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      dynamic "extra_port_mappings" {
        for_each = local.node_ports
        content {
          container_port = extra_port_mappings.value
          host_port      = var.host_ports[extra_port_mappings.key]
          listen_address = "127.0.0.1"
        }
      }
    }
  }
}

resource "kubernetes_namespace" "this" {
  for_each = toset([var.app_namespace, var.monitoring_namespace])

  metadata {
    name = each.key
  }
}
