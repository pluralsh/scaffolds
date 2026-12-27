# Kueue for batch Jobs

The catalog installs [Kueue](https://kueue.sigs.k8s.io/docs/) into `kueue-system` on one cluster. Kueue holds queued Jobs until quota is available. The scheduler still places the Pods. The chart does not provision worker nodes, GPUs or queues.

## Before merging

- Check the target cluster and [supported versions](https://kueue.sigs.k8s.io/docs/getting-started/installation/). Use Kubernetes 1.35 or newer for this chart. Check for an existing installation, including one managed by your cloud provider.
- Review the cluster-wide CRDs, roles, admission webhooks and aggregated visibility API. The default visibility RoleBinding requires write access in `kube-system`. The API server must reach the webhook service. Kueue manages its own certificates.
- Review `bootstrap/apps/kueue/<cluster>/kueue.yaml` and `helm/kueue/<cluster>/values.yaml`. The **standby** option adds a second replica with leader election, a disruption budget and a soft preference for separate nodes. A single replica has no standby during maintenance.

## Verify the controller

After sync, point kubectl at the target cluster. Wait for the controller to be ready before creating queues.

```sh
kubectl -n kueue-system rollout status deployment/kueue-controller-manager
kubectl get crd clusterqueues.kueue.x-k8s.io localqueues.kueue.x-k8s.io
kubectl get apiservice v1beta2.visibility.kueue.x-k8s.io
```

## Enroll a workload namespace

The controller enables the `batch/job` integration. Choose namespaces with the label `kueue-managed=true`. The integration webhooks require a nonempty `kueue.x-k8s.io/queue-name` label on a standalone Job. Use this as an opt-in workflow. Users who can submit unlabelled Jobs can bypass the queue, so enforce mandatory quotas separately.

For a small trial, review the following example in a separate change **after** Kueue is ready. Use a new namespace. The cluster queue only admits workloads from this namespace. Adjust the CPU and memory quotas to your capacity.

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: batch-trial
  labels:
    kueue-managed: "true"
---
apiVersion: kueue.x-k8s.io/v1beta2
kind: ResourceFlavor
metadata:
  name: batch-trial
spec: {}
---
apiVersion: kueue.x-k8s.io/v1beta2
kind: ClusterQueue
metadata:
  name: batch-trial
spec:
  namespaceSelector:
    matchLabels:
      kubernetes.io/metadata.name: batch-trial
  resourceGroups:
  - coveredResources: [cpu, memory]
    flavors:
    - name: batch-trial
      resources:
      - name: cpu
        nominalQuota: "2"
      - name: memory
        nominalQuota: 4Gi
---
apiVersion: kueue.x-k8s.io/v1beta2
kind: LocalQueue
metadata:
  namespace: batch-trial
  name: jobs
spec:
  clusterQueue: batch-trial
```

Check `kubectl get clusterqueue batch-trial` and `kubectl -n batch-trial get localqueue jobs`. Set `metadata.labels["kueue.x-k8s.io/queue-name"]` to `jobs` on a new Job in `batch-trial` with explicit resource requests. Inspect `kubectl -n batch-trial get workloads` for its admission status.

For GPU workloads, first verify the device plugin and allocatable resources on your nodes. Include the actual extended resource (for example `nvidia.com/gpu`) in the queue's covered resources and flavor quota, and request it in the Job. The CPU example alone does not budget GPUs.

Before removing Kueue, stop new submissions, drain queued workloads and remove the queues and flavors that depend on the controller. Review CRD ownership before pruning any resources.
