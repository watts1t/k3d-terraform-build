# ---------------------------------------------------------------------------
# Local k3s cluster, provisioned via k3d (k3s-in-Docker).
#
# We disable k3d's bundled Traefik because we install ingress-nginx ourselves
# in ingress.tf, so there's a single, explicit ingress controller.
# ---------------------------------------------------------------------------

resource "null_resource" "preflight" {
  provisioner "local-exec" {
    command = <<-EOT
      set -e
      command -v docker >/dev/null 2>&1 || { echo "ERROR: docker is required but not installed."; exit 1; }
      command -v k3d    >/dev/null 2>&1 || { echo "ERROR: k3d is required but not installed. https://k3d.io/#installation"; exit 1; }
      command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl is required but not installed."; exit 1; }
    EOT
  }
}

resource "null_resource" "k3d_cluster" {
  depends_on = [null_resource.preflight]

  triggers = {
    cluster_name = var.cluster_name
    servers      = var.servers
    agents       = var.agents
    http_port    = var.http_port
    https_port   = var.https_port
    k3s_image    = var.k3s_image
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      if k3d cluster list | awk '{print $1}' | grep -qx "${var.cluster_name}"; then
        echo "Cluster ${var.cluster_name} already exists, skipping create."
      else
        k3d cluster create ${var.cluster_name} \
          --servers ${var.servers} \
          --agents ${var.agents} \
          --image ${var.k3s_image} \
          --port "${var.http_port}:80@loadbalancer" \
          --port "${var.https_port}:443@loadbalancer" \
          --k3s-arg "--disable=traefik@server:0" \
          --wait --timeout 120s
      fi

      k3d kubeconfig write ${var.cluster_name} --output "${var.kubeconfig_path}" --overwrite

      # Wait for all nodes to report Ready before handing off to kubernetes/helm providers
      export KUBECONFIG="${var.kubeconfig_path}"
      kubectl wait --for=condition=Ready nodes --all --timeout=120s
    EOT
  }

  provisioner "local-exec" {
    when    = destroy
    command = "k3d cluster delete ${self.triggers.cluster_name} || true"
  }
}

# Re-read the kubeconfig k3d wrote out so the kubernetes/helm providers can consume it.
data "local_file" "kubeconfig" {
  depends_on = [null_resource.k3d_cluster]
  filename   = var.kubeconfig_path
}
