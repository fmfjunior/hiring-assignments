output "kube_context" {
  description = "kubectl context for the cluster."
  value       = "kind-${kind_cluster.this.name}"
}

output "urls" {
  description = "Where each service can be reached on this machine."
  value       = { for name, port in var.host_ports : name => "http://localhost:${port}" }
}

output "document_service_node_port" {
  description = "The NodePort the document-service Service must use to be reachable at urls.document_service."
  value       = local.node_ports.document_service
}

output "grafana_admin_password" {
  description = "Grafana password for user 'admin'. Read it with: terraform output -raw grafana_admin_password"
  value       = random_password.grafana_admin.result
  sensitive   = true
}
