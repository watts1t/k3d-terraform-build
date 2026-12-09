# ---------------------------------------------------------------------------
# Metrics: kube-prometheus-stack, which bundles:
#   - Prometheus Operator + a Prometheus instance (scrapes cluster + node +
#     kube-state metrics, persisted via a PVC on the default StorageClass)
#   - Alertmanager (also persisted via a PVC)
#   - node-exporter (DaemonSet, host/node-level metrics)
#   - kube-state-metrics (Kubernetes object state metrics)
#   - Grafana, pre-wired with a Prometheus datasource, and an additional
#     Loki datasource pointed at the logging stack from logging.tf, so logs
#     and metrics are browsable from a single Grafana instance.
# ---------------------------------------------------------------------------

resource "kubernetes_namespace" "metrics" {
  depends_on = [data.local_file.kubeconfig]

  metadata {
    name = var.metrics_namespace
  }
}

resource "helm_release" "kube_prometheus_stack" {
  name       = "kube-prometheus"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  namespace  = kubernetes_namespace.metrics.metadata[0].name
  version    = "62.7.0"

  values = [
    yamlencode({
      prometheus = {
        prometheusSpec = {
          retention = var.metrics_retention
          storageSpec = {
            volumeClaimTemplate = {
              spec = {
                storageClassName = "local-path"
                accessModes      = ["ReadWriteOnce"]
                resources = {
                  requests = { storage = var.prometheus_storage_size }
                }
              }
            }
          }
          # Allow ServiceMonitors/PodMonitors from any namespace, not just
          # ones labeled for this release - simplest default for a local dev cluster.
          serviceMonitorSelectorNilUsesHelmValues = false
          podMonitorSelectorNilUsesHelmValues     = false
        }
      }

      alertmanager = {
        alertmanagerSpec = {
          storage = {
            volumeClaimTemplate = {
              spec = {
                storageClassName = "local-path"
                accessModes      = ["ReadWriteOnce"]
                resources = {
                  requests = { storage = "2Gi" }
                }
              }
            }
          }
        }
      }

      nodeExporter       = { enabled = true }
      kubeStateMetrics   = { enabled = true }
      prometheusOperator = { enabled = true }

      grafana = {
        enabled       = true
        adminPassword = var.grafana_admin_password
        persistence = {
          enabled          = true
          storageClassName = "local-path"
          size             = "2Gi"
        }
        additionalDataSources = [
          {
            name      = "Loki"
            type      = "loki"
            access    = "proxy"
            url       = "http://loki.${var.logging_namespace}.svc.cluster.local:3100"
            isDefault = false
          }
        ]
      }
    })
  ]

  wait    = true
  timeout = 600

  depends_on = [
    helm_release.traefik,
    helm_release.loki_stack,
    kubernetes_annotations.local_path_default
  ]
}

# Gateway API routes for Grafana (metrics + logs) and Prometheus.
resource "kubernetes_manifest" "grafana_route" {
  manifest = {
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "HTTPRoute"
    metadata = {
      name      = "grafana"
      namespace = var.metrics_namespace
    }
    spec = {
      parentRefs = [{
        name      = "traefik"
        namespace = var.gateway_namespace
      }]
      hostnames = ["grafana.local.test"]
      rules = [{
        matches = [{
          path = {
            type  = "PathPrefix"
            value = "/"
          }
        }]
        backendRefs = [{
          name = "kube-prometheus-grafana"
          port = 80
        }]
      }]
    }
  }

  depends_on = [helm_release.kube_prometheus_stack, helm_release.traefik]
}

resource "kubernetes_manifest" "prometheus_route" {
  manifest = {
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "HTTPRoute"
    metadata = {
      name      = "prometheus"
      namespace = var.metrics_namespace
    }
    spec = {
      parentRefs = [{
        name      = "traefik"
        namespace = var.gateway_namespace
      }]
      hostnames = ["prometheus.local.test"]
      rules = [{
        matches = [{
          path = {
            type  = "PathPrefix"
            value = "/"
          }
        }]
        backendRefs = [{
          name = "kube-prometheus-kube-prome-prometheus"
          port = 9090
        }]
      }]
    }
  }

  depends_on = [helm_release.kube_prometheus_stack, helm_release.traefik]
}
