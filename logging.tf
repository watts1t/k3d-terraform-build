# ---------------------------------------------------------------------------
# Logging: Loki (log storage) + Promtail (log shipper, DaemonSet on every
# node) + Grafana (UI for querying/visualizing logs), using the persistent
# storage configured in storage.tf for Loki's data.
# ---------------------------------------------------------------------------

resource "kubernetes_namespace" "logging" {
  depends_on = [data.local_file.kubeconfig]

  metadata {
    name = var.logging_namespace
  }
}

resource "helm_release" "loki_stack" {
  name       = "loki"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "loki-stack"
  namespace  = kubernetes_namespace.logging.metadata[0].name
  version    = "2.10.2"

  # Promtail ships as a DaemonSet and tails container logs on every node.
  set {
    name  = "promtail.enabled"
    value = "true"
  }

  # Persist Loki's log storage using the cluster's default StorageClass
  # (local-path, or "longhorn" if you enabled it in storage.tf).
  set {
    name  = "loki.persistence.enabled"
    value = "true"
  }

  set {
    name  = "loki.persistence.size"
    value = "10Gi"
  }

  # Grafana for browsing logs lives in the kube-prometheus-stack release
  # (metrics.tf), pre-wired to this Loki instance as a datasource, so we
  # don't run two separate Grafanas.
  set {
    name  = "grafana.enabled"
    value = "false"
  }

  wait    = true
  timeout = 600

  depends_on = [
    helm_release.ingress_nginx,
    kubernetes_annotations.local_path_default
  ]
}
