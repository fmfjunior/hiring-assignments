variable "cluster_name" {
  description = "Name of the local kind cluster."
  type        = string
  default     = "sre"
}

variable "node_image" {
  description = "kindest/node image (sets the Kubernetes version). null uses the provider's default."
  type        = string
  default     = null
}

variable "host_ports" {
  description = "Ports on localhost where each service is reachable. Changing these recreates the cluster."
  type = object({
    grafana          = number
    prometheus       = number
    document_service = number
  })
  default = {
    grafana          = 3000
    prometheus       = 9090
    document_service = 8081 # 8080 is used by docker compose
  }
}

variable "app_namespace" {
  description = "Namespace the application services are deployed into."
  type        = string
  default     = "documents"
}

variable "monitoring_namespace" {
  description = "Namespace for the observability stack."
  type        = string
  default     = "monitoring"
}

variable "prometheus_retention" {
  description = "How long Prometheus keeps metrics."
  type        = string
  default     = "7d"
}
