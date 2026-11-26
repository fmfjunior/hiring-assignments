terraform {
  required_version = ">= 1.6"

  # The state path is supplied at init time by sre/scripts/infra.sh (default ~/.sre-infra), so a local
  # terminal and the pipeline's self-hosted runner share one state. In production this would be a
  # remote backend with locking (azurerm / s3).
  backend "local" {}

  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.8"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

locals {
  cluster_auth = {
    host                   = kind_cluster.this.endpoint
    client_certificate     = kind_cluster.this.client_certificate
    client_key             = kind_cluster.this.client_key
    cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  }
}

provider "kubernetes" {
  host                   = local.cluster_auth.host
  client_certificate     = local.cluster_auth.client_certificate
  client_key             = local.cluster_auth.client_key
  cluster_ca_certificate = local.cluster_auth.cluster_ca_certificate
}

provider "helm" {
  kubernetes = local.cluster_auth
}
