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
    helm_release.ingress_nginx,
    helm_release.loki_stack,
    kubernetes_annotations.local_path_default
  ]
}

# Ingress for Grafana (metrics + logs dashboards) at
# http://grafana.local.test:<http_port>
# (add "127.0.0.1 grafana.local.test" to /etc/hosts to use the hostname).
resource "kubernetes_ingress_v1" "grafana" {
  depends_on = [helm_release.kube_prometheus_stack]

  metadata {
    name      = "grafana"
    namespace = kubernetes_namespace.metrics.metadata[0].name
    annotations = {
      "nginx.ingress.kubernetes.io/ssl-redirect" = "false"
    }
  }

  spec {
    ingress_class_name = "nginx"

    rule {
      host = "grafana.local.test"
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "kube-prometheus-grafana"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }
}

# Ingress for the Prometheus UI at http://prometheus.local.test:<http_port>
resource "kubernetes_ingress_v1" "prometheus" {
  depends_on = [helm_release.kube_prometheus_stack]

  metadata {
    name      = "prometheus"
    namespace = kubernetes_namespace.metrics.metadata[0].name
    annotations = {
      "nginx.ingress.kubernetes.io/ssl-redirect" = "false"
    }
  }

  spec {
    ingress_class_name = "nginx"

    rule {
      host = "prometheus.local.test"
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "kube-prometheus-kube-prome-prometheus"
              port {
                number = 9090
              }
            }
          }
        }
      }
    }
  }
}
