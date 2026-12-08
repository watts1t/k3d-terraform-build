# ---------------------------------------------------------------------------
# Ingress: ingress-nginx, fronted by k3d's built-in load balancer container
# (ports 80/443 on the load balancer are already mapped to host ports in
# cluster.tf via `--port`).
# ---------------------------------------------------------------------------

resource "kubernetes_namespace" "ingress_nginx" {
  depends_on = [data.local_file.kubeconfig]

  metadata {
    name = var.ingress_namespace
  }
}

resource "helm_release" "ingress_nginx" {
  name       = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  namespace  = kubernetes_namespace.ingress_nginx.metadata[0].name
  version    = "4.11.2"

  # Service type LoadBalancer is satisfied by k3d's serverlb container,
  # which forwards to the host ports configured in cluster.tf.
  set {
    name  = "controller.service.type"
    value = "LoadBalancer"
  }

  set {
    name  = "controller.ingressClassResource.default"
    value = "true"
  }

  set {
    name  = "controller.publishService.enabled"
    value = "true"
  }

  wait    = true
  timeout = 300
}
