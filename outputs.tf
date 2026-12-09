output "cluster_name" {
  description = "Name of the local k3s (k3d) cluster"
  value       = var.cluster_name
}

output "kubeconfig_path" {
  description = "Path to the kubeconfig for this cluster. Run: export KUBECONFIG=<this path>"
  value       = var.kubeconfig_path
}

output "gateway_http_url" {
  description = "Base URL for HTTP Gateway API traffic on the host machine"
  value       = "http://localhost:${var.http_port}"
}

output "gateway_https_url" {
  description = "HTTPS endpoint; requires an HTTPS Gateway listener and certificate"
  value       = "https://localhost:${var.https_port}"
}

output "grafana_url" {
  description = "Grafana UI URL - logs (Loki) + metrics (Prometheus) dashboards. Add '127.0.0.1 grafana.local.test' to /etc/hosts"
  value       = "http://grafana.local.test:${var.http_port}"
}

output "grafana_admin_user" {
  value = "admin"
}

output "prometheus_url" {
  description = "Prometheus UI URL (add '127.0.0.1 prometheus.local.test' to /etc/hosts)"
  value       = "http://prometheus.local.test:${var.http_port}"
}

output "default_storage_class" {
  description = "StorageClass PVCs will use by default"
  value       = "local-path"
}

output "longhorn_enabled" {
  value = var.enable_longhorn
}
