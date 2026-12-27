# Register NVIDIA GPUs with Kubernetes

This catalog installs the [NVIDIA device plugin](https://github.com/NVIDIA/k8s-device-plugin/tree/v0.20.2)
on one cluster. The plugin registers whole GPUs with kubelet so a Pod can
request `nvidia.com/gpu`. The cluster and its GPU nodes must already exist.

## Before merging

- Use a fresh installation. Check for a cloud-managed plugin, an existing
  DaemonSet or a GPU Operator installation. Two plugins must never manage
  the same GPU. Check for existing labels with the commands below.
- Use dedicated Linux nodes with working drivers, NVIDIA Container Toolkit
  and the NVIDIA container runtime. Verify `nvidia-smi` on the host.
  Leave MIG, time sharing and MPS off. Discovery add-ons are disabled.
- Leave the runtime switch off if NVIDIA is the default runtime. Otherwise
  verify `kubectl get runtimeclass nvidia` and enable the switch. GPU workloads
  may also need `runtimeClassName: nvidia` in their own Pod specs.
- Review the chart's cluster-wide permission to get, list and watch nodes.
  The plugin uses system-node-critical priority and host paths for kubelet
  device sockets, CDI and MPS state. Check admission rules before installation.
  Chart 0.20.2 also emits a privileged MPS DaemonSet. Its required
  `nvidia.com/mps.capable=true` selector conflicts with the shared exclusion
  of such nodes, so its desired count must stay zero. The template still
  exists. Skip installation if cluster policy forbids it.

```sh
kubectl get daemonsets -A
kubectl get nodes -L plural.sh/nvidia-device-plugin,nvidia.com/mps.capable
```

Each generated service reads only `helm/nvidia-device-plugin/<cluster>/values.yaml`.
Review that file on upgrades. Keep the full node affinity term and the
component selectors intact. Changing a DaemonSet selector requires recreation.

## Verify a single node first

After the service syncs, both DaemonSets should have zero desired pods on a
cluster with no opted-in nodes. Set NODE to a prepared worker without MPS.
Use an administrator account authorized to manage the node label.

```sh
kubectl label node "$NODE" plural.sh/nvidia-device-plugin=enabled
kubectl -n nvidia-device-plugin rollout status daemonset/nvidia-device-plugin --timeout=2m
kubectl -n nvidia-device-plugin get daemonsets
kubectl -n nvidia-device-plugin get pods -o wide
kubectl get node "$NODE" -o jsonpath='{.status.allocatable.nvidia\.com/gpu}'
```

Confirm one ready plugin pod on that worker, zero desired MPS pods and the
expected positive GPU count. A successful rollout with zero plugin pods is
insufficient. Check labels, taints and runtime selection if pods are missing.
Inspect the plugin logs if initialization fails. The generated toleration
covers the `nvidia.com/gpu` NoSchedule taint. Custom taints need separate review.

Run a trusted workload that sets `resources.limits["nvidia.com/gpu"]` to 1 and
reports its visible devices. Verify one device before expanding the node set.
Request a GPU explicitly in each GPU workload.

## Remove

Stop new GPU scheduling and finish or move GPU workloads on the affected
nodes. Remove the opt-in label with
`kubectl label node "$NODE" plural.sh/nvidia-device-plugin-` on each one.
Wait for plugin pods to disappear. Remove the generated service through your
GitOps deletion process and verify removal of the DaemonSets, ClusterRole and
ClusterRoleBinding. Retire that cluster's values after reconciliation. Keep
the shared guide while other clusters use it. Confirm GPU capacity is no longer
allocatable through this plugin. Host drivers and toolkit remain.
