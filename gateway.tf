# Gateway API CRDs, installed separately because Kubernetes provider planning
# needs the custom resource definitions to exist before it can plan HTTPRoutes.
resource "null_resource" "gateway_api_crds" {
  depends_on = [data.local_file.kubeconfig]

  triggers = {
    version         = "v1.7.0"
    kubeconfig_path = var.kubeconfig_path
  }

  provisioner "local-exec" {
    command = <<-EOT
      kubectl --kubeconfig="${self.triggers.kubeconfig_path}" apply --server-side \
        -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${self.triggers.version}/standard-install.yaml"
    EOT
  }

  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      kubectl --kubeconfig="${self.triggers.kubeconfig_path}" delete \
        -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${self.triggers.version}/standard-install.yaml" \
        --ignore-not-found=true
    EOT
  }
}

resource "kubernetes_namespace" "gateway" {
  depends_on = [data.local_file.kubeconfig]

  metadata {
    name = var.gateway_namespace
  }
}

resource "helm_release" "traefik" {
  name       = "traefik"
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  namespace  = kubernetes_namespace.gateway.metadata[0].name
  version    = "43.1.0"

  values = [
    yamlencode({
      ingressClass = { enabled = false }
      providers = {
        kubernetesCRD     = { enabled = false }
        kubernetesIngress = { enabled = false }
        kubernetesGateway = { enabled = true }
      }
      gateway = {
        enabled = true
        name    = "traefik"
        listeners = {
          web = {
            port            = 8000
            protocol        = "HTTP"
            namespacePolicy = { from = "All" }
          }
        }
      }
      gatewayClass = {
        enabled = true
        name    = "traefik"
      }
      service = {
        spec = { type = "LoadBalancer" }
      }
    })
  ]

  wait    = true
  timeout = 300

  depends_on = [null_resource.gateway_api_crds]
}
