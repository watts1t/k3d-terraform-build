variable "cluster_name" {
  description = "Name of the local k3s (k3d) cluster"
  type        = string
  default     = "local-k3s"
}

variable "servers" {
  description = "Number of k3s server (control-plane) nodes"
  type        = number
  default     = 1
}

variable "agents" {
  description = "Number of k3s agent (worker) nodes"
  type        = number
  default     = 2
}

variable "http_port" {
  description = "Host port mapped to the cluster's Gateway API listener on port 80"
  type        = number
  default     = 8080
}

variable "https_port" {
  description = "Host port mapped to the cluster's Gateway API listener on port 443"
  type        = number
  default     = 8443
}

variable "k3s_image" {
  description = "k3s image/version used by k3d (leave empty for k3d default)"
  type        = string
  default     = "rancher/k3s:v1.37.0-k3s1"
}

variable "kubeconfig_path" {
  description = "Where to write the generated kubeconfig for this cluster"
  type        = string
  default     = "./kubeconfig-local-k3s.yaml"
}

variable "enable_longhorn" {
  description = "Deploy Longhorn for replicated persistent storage in addition to k3s's built-in local-path-provisioner"
  type        = bool
  default     = false
}

variable "storage_class_size_default" {
  description = "Whether the local-path storage class should be marked as the cluster default"
  type        = bool
  default     = true
}

variable "logging_namespace" {
  description = "Namespace to deploy the logging stack (Loki + Promtail + Grafana) into"
  type        = string
  default     = "logging"
}

variable "gateway_namespace" {
  description = "Namespace to deploy the Gateway API controller into"
  type        = string
  default     = "gateway-system"
}

variable "grafana_admin_password" {
  description = "Admin password for the Grafana UI (metrics + logs dashboards)"
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "metrics_namespace" {
  description = "Namespace to deploy the metrics stack (kube-prometheus-stack) into"
  type        = string
  default     = "metrics"
}

variable "metrics_retention" {
  description = "How long Prometheus retains metrics data"
  type        = string
  default     = "7d"
}

variable "prometheus_storage_size" {
  description = "Size of the PersistentVolumeClaim used for Prometheus's TSDB"
  type        = string
  default     = "10Gi"
}
