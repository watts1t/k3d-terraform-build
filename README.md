# Create a Local k3s Cluster (Terraform + k3d) with Promethius and Grafana

Provisions a local Kubernetes cluster using **k3s** (via **k3d**, k3s-in-Docker)
and deploys:

- **Gateway API** — Traefik implements Gateway API and is exposed on your host
  via k3d's built-in load balancer (default ports `8080`/`8443`).
- **Logging** — `loki-stack` (Loki + Promtail DaemonSet), with Promtail
  shipping every pod's logs to Loki.
- **Metrics** — `kube-prometheus-stack` (Prometheus Operator + Prometheus +
  Alertmanager + node-exporter + kube-state-metrics + Grafana), scraping
  cluster, node, and pod metrics.
- **Persistent storage** — k3s's built-in `local-path` provisioner as the
  default `StorageClass`, with an optional **Longhorn** deployment for
  replicated volumes (`enable_longhorn = true`). Prometheus, Alertmanager,
  and Grafana all persist their data on it.

Logs and metrics share a single **Grafana** (deployed as part of
`kube-prometheus-stack`), with both Prometheus and Loki pre-configured as
datasources.

## Prerequisites - IMPORTANT!

Install on the host machine (this cluster runs in Docker, not a VM):

- [Docker](https://docs.docker.com/get-docker/)
- [k3d](https://k3d.io/#installation) (`brew install k3d` / see docs)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- Terraform >= 1.5

## Why a staged apply

Terraform normally configures all providers before any resource runs. Here,
the `kubernetes`/`helm` providers need a kubeconfig file that doesn't exist
until the cluster itself has been created by `null_resource.k3d_cluster`.
The Kubernetes provider also needs the Gateway API CRDs installed before it
can plan `HTTPRoute` resources, so bootstrap in three steps:

```bash
# 1. Create the k3d/k3s cluster and write its kubeconfig
terraform apply -target=null_resource.k3d_cluster

# 2. Install Gateway API CRDs
terraform apply -target=null_resource.gateway_api_crds

# 3. Deploy the Gateway API controller, routes, logging, and storage
terraform apply
```

Subsequent `terraform apply` runs (e.g. after changing Helm values) only need
step 3, since the cluster, kubeconfig, and Gateway API CRDs already exist.

## Usage

```bash
terraform init
terraform apply -target=null_resource.k3d_cluster
terraform apply -target=null_resource.gateway_api_crds
terraform apply

export KUBECONFIG=$(terraform output -raw kubeconfig_path)
kubectl get nodes
kubectl get pods -A
```

Check the outputs for URLs:

```bash
terraform output
```

- Gateway API base URL: `http://localhost:8080`
- The cluster forwards host port `8443` to port 443, but no HTTPS Gateway
  listener or certificate is configured by default.
- Grafana: `http://grafana.local.test:8080` (add
  `127.0.0.1 grafana.local.test` to `/etc/hosts`), login `admin` /
  the value of `var.grafana_admin_password`.
- Prometheus UI: `http://prometheus.local.test:8080` (add
  `127.0.0.1 prometheus.local.test` to `/etc/hosts`).

In Grafana, both datasources are pre-configured:
- **Prometheus** (default) — import dashboard IDs `315` (node metrics) or
  `7249` (Kubernetes cluster) via Dashboards > Import, or browse the
  dashboards the chart ships automatically.
- **Loki** — use **Explore** and query e.g. `{namespace="logging"}` to see
  logs from any namespace.

You can also skip the ingress and port-forward directly:

```bash
kubectl -n metrics port-forward svc/kube-prometheus-grafana 3000:80
kubectl -n metrics port-forward svc/kube-prometheus-kube-prome-prometheus 9090:9090
```

## Exposing your app with Gateway API

```hcl
resource "kubernetes_manifest" "my_app_route" {
  manifest = {
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "HTTPRoute"
    metadata = {
      name      = "my-app"
      namespace = "default"
    }
    spec = {
      parentRefs = [{
        name      = "traefik"
        namespace = "gateway-system"
      }]
      hostnames = ["my-app.local.test"]
      rules = [{
        matches = [{
          path = {
            type  = "PathPrefix"
            value = "/"
          }
        }]
        backendRefs = [{
          name = "my-app-service"
          port = 80
        }]
      }]
    }
  }
}
```

Any `PersistentVolumeClaim` you create will automatically use `local-path`
unless you set `storageClassName: longhorn` (when Longhorn is enabled).

## Scraping metrics from your own app

Expose a `/metrics` endpoint on your app, then point Prometheus at it with
a `ServiceMonitor` (Prometheus is configured to pick these up from any
namespace):

```hcl
resource "kubernetes_manifest" "my_app_service_monitor" {
  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "ServiceMonitor"
    metadata = {
      name      = "my-app"
      namespace = "default"
    }
    spec = {
      selector = {
        matchLabels = { app = "my-app" }
      }
      endpoints = [
        { port = "metrics", path = "/metrics", interval = "30s" }
      ]
    }
  }
}
```

## Variables of note

| Variable | Default | Description |
|---|---|---|
| `cluster_name` | `local-k3s` | k3d cluster name |
| `servers` / `agents` | `1` / `2` | k3s control-plane / worker node count |
| `http_port` / `https_port` | `8080` / `8443` | Host ports mapped to Gateway API |
| `gateway_namespace` | `gateway-system` | Namespace for the Traefik Gateway API controller |
| `enable_longhorn` | `false` | Deploy Longhorn alongside local-path |
| `grafana_admin_password` | `admin` | Grafana login (change this!) |
| `metrics_retention` | `7d` | How long Prometheus retains metrics |
| `prometheus_storage_size` | `10Gi` | Prometheus TSDB PVC size |

See `variables.tf` for the full list.

## Teardown

```bash
terraform destroy
```

This deletes the Helm releases/namespaces first, then tears down the k3d
cluster itself (via the `destroy`-time provisioner in `cluster.tf`).
