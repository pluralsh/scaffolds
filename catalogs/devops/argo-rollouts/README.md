# Plural Argo Rollouts

Deploys [Argo Rollouts](https://argoproj.github.io/argo-rollouts/) as a Plural `GlobalService` for progressive delivery (canary, blue-green, experiments, and automated metric-driven analysis) across your Kubernetes clusters.

## What This Installs

- **GlobalService (`bootstrap/apps/argo-rollouts/argo-rollouts.yaml`)**: Deploys the official `argo-rollouts` Helm chart (`2.44.x`) from `https://argoproj.github.io/argo-helm` into the configured namespace (`{{ context.namespace }}`).
- **Helm Values (`helm/argo-rollouts/argo-rollouts.yaml.liquid`)**: Configures CRDs, HA controller replicas, optional Prometheus `ServiceMonitor` metrics, and optional web dashboard settings.

## Configuration

| Parameter | Default | Description |
|---|---|---|
| `namespace` | `argo-rollouts` | Target Kubernetes namespace for Argo Rollouts. |
| `replicas` | `2` | Number of controller replicas. |
| `metricsEnabled` | `true` | Enables the controller metrics service (`:8090`) and Prometheus `ServiceMonitor`. |
| `dashboardEnabled` | `false` | Deploys the Argo Rollouts web dashboard. |
| `dashboardReadonly` | `true` | Restricts the dashboard ClusterRole to read-only permissions (when dashboard is enabled). |
| `tags` | *(empty)* | Optional `key=value,key2=value2` selector restricting which clusters receive the `GlobalService`. |

## Post-Deployment Verification

```bash
kubectl -n {{ context.namespace }} get pods
kubectl get crd rollouts.argoproj.io analysistemplates.argoproj.io
```

If the dashboard is enabled, access it via port-forward:

```bash
kubectl -n {{ context.namespace }} port-forward svc/argo-rollouts-dashboard 3100:3100
```























