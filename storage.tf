# ---------------------------------------------------------------------------
# Persistent storage
#
# k3s ships with the "local-path" provisioner enabled out of the box, which
# is sufficient for a single-machine local cluster. We just make sure it's
# the default StorageClass. For something closer to production behavior
# (replicated volumes, snapshots, volume expansion), optionally deploy
# Longhorn as well.
# ---------------------------------------------------------------------------

resource "kubernetes_annotations" "local_path_default" {
  depends_on  = [data.local_file.kubeconfig]
  api_version = "storage.k8s.io/v1"
  kind        = "StorageClass"
  metadata {
    name = "local-path"
  }
  annotations = {
    "storageclass.kubernetes.io/is-default-class" = tostring(var.storage_class_size_default)
  }
  force = true
}

# --- Optional: Longhorn for replicated persistent storage -------------------

resource "kubernetes_namespace" "longhorn" {
  count = var.enable_longhorn ? 1 : 0

  depends_on = [data.local_file.kubeconfig]

  metadata {
    name = "longhorn-system"
  }
}

resource "helm_release" "longhorn" {
  count = var.enable_longhorn ? 1 : 0

  name       = "longhorn"
  repository = "https://charts.longhorn.io"
  chart      = "longhorn"
  namespace  = kubernetes_namespace.longhorn[0].metadata[0].name
  version    = "1.7.1"

  set {
    name  = "defaultSettings.defaultDataPath"
    value = "/var/lib/longhorn"
  }

  # Keep local-path as the cluster default; Longhorn is available as an
  # additional, explicitly-selected StorageClass ("longhorn").
  set {
    name  = "persistence.defaultClass"
    value = "false"
  }

  wait    = true
  timeout = 600
}
