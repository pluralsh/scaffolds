# NVIDIA DCGM Exporter

This service exposes GPU metrics on port 9400 inside the selected cluster.
It installs the [NVIDIA chart](https://github.com/NVIDIA/dcgm-exporter) in
the `dcgm-exporter` namespace. It does not install drivers or Prometheus.

## Before merging

- Check `kubectl get nodes -l 'kubernetes.io/os=linux,nvidia.com/gpu.present=true'`.
  The DaemonSet only targets these nodes and tolerates the `nvidia.com/gpu`
  NoSchedule taint. Check for other taints if pods stay pending.
- Confirm [NVIDIA's prerequisites](https://docs.nvidia.com/datacenter/dcgm/latest/installation/install-dcgm-exporter.html).
  If GPU Operator already runs an exporter, use that instance instead.
- Leave `nvidiaRuntime` off when the default runtime exposes GPUs. Otherwise
  check `kubectl get runtimeclass nvidia` before switching it on.
- Review the chart's access to the host. It uses SYS_ADMIN for profiling
  and mounts the kubelet pod-resources directory read-only.

## Check collection

Run the following against the target cluster after the service syncs.

```sh
kubectl -n dcgm-exporter get daemonset dcgm-exporter
kubectl -n dcgm-exporter port-forward service/dcgm-exporter 9400:9400
```

In a second terminal, check for GPU samples with
`curl -fsS http://127.0.0.1:9400/metrics | grep -m1 '^DCGM_FI_'`.
A desired pod count of zero means the DaemonSet found no eligible nodes.

For Prometheus Operator, enable `serviceMonitor` only after installing its
CRD. Ensure Prometheus selects this namespace and the monitor's labels.
If your installation requires a release label, set it under
`spec.helm.values.serviceMonitor.additionalLabels` in the generated manifest.
Without the operator, configure your collector to scrape the service's
`metrics` port on each endpoint.
