# KubeRay for a dedicated jobs namespace

This installs the [KubeRay operator](https://github.com/kuberay-project/kuberay/tree/v1.8.0/helm-chart/kuberay-operator) on one cluster. The operator runs in `kuberay-system` and watches only `ray-jobs`. A separate workload creates compute pods. The catalog does not create a Ray cluster, allocate GPUs or expose a dashboard.

## Before sync

1. Pick a cluster without another operator watching `ray-jobs`. Prepare the `ray-jobs` namespace first. Restrict it to one trusted team and isolate Ray traffic from untrusted clients. Review quotas and network policy. The operator needs to reach the head service on port 8265 for the HTTP example below.
2. Review `bootstrap/apps/kuberay/<cluster>/operator.yaml` and `helm/kuberay/<cluster>/values.yaml`. Plural creates the controller namespace. The chart binds the controller service account to a workload Role in `ray-jobs` and a leader election Role in `kuberay-system`. Allow the deployment identity to manage both. The workload Role can manage pods, secrets and role bindings. Keep unrelated credentials out of the jobs namespace.
3. Decide who owns the cluster-wide definitions. The default leaves them with the platform team. Confirm the four definitions from [the 1.8.0 release](https://github.com/kuberay-project/kuberay/tree/v1.8.0/helm-chart/kuberay-operator/crds) are installed before sync. Only select **installCrds** on a fresh cluster where this service should own them. Coordinate future upgrades and removal with all Ray users.

```sh
kubectl get ns ray-jobs
kubectl get crd rayclusters.ray.io rayjobs.ray.io rayservices.ray.io raycronjobs.ray.io
```

For a fresh install with bundled CRDs, check the definitions after sync. The operator itself uses Linux nodes. Admission webhooks and node event forwarding stay off.

## Verify the installation

```sh
kubectl -n kuberay-system rollout status deployment/kuberay-operator
kubectl -n ray-jobs get role,rolebinding kuberay-operator
kubectl -n ray-jobs get rayjobs,rayclusters
```

For a compute check, review this optional [RayJob](https://github.com/kuberay-project/kuberay/blob/v1.8.0/ray-operator/config/samples/ray-job.sample.yaml) in a separate change. It needs an available CPU and 2 GiB of memory. Save it as `ray-check.yaml` outside the synchronized operator folder.

```yaml
apiVersion: ray.io/v1
kind: RayJob
metadata:
  name: cpu-check
  namespace: ray-jobs
spec:
  submissionMode: HTTPMode
  entrypoint: |-
    python -c '
    import ray
    ray.init(address="auto")
    result = ray.get(ray.remote(lambda: 6 * 7).remote())
    if result != 42:
        raise SystemExit(f"unexpected result: {result}")
    print(result)
    '
  activeDeadlineSeconds: 600
  shutdownAfterJobFinishes: true
  ttlSecondsAfterFinished: 60
  rayClusterSpec:
    rayVersion: "2.52.0"
    headGroupSpec:
      rayStartParams: {}
      template:
        spec:
          containers:
          - name: ray-head
            image: rayproject/ray:2.52.0
            resources:
              requests:
                cpu: "1"
                memory: 2Gi
              limits:
                cpu: "1"
                memory: 2Gi
```

```sh
kubectl create -f ray-check.yaml
kubectl -n ray-jobs get rayjob cpu-check -w
```

Look for job status `SUCCEEDED`. The driver exits nonzero if the remote task returns anything other than 42. The job requests cleanup of its RayCluster after completion.

If the head stalls or job submission fails with `pthread_create` errors, check the Pod PID limit. Threads count toward it even with a one-CPU quota. In an isolated Docker test on a host with 24 logical CPUs, the head failed to start with a limit of 500. One successful run peaked at 1,013 tasks, and consecutive submissions reached a limit of 1,024. Leave headroom for variation across nodes.

Stop watching, check the events if needed and delete the example with `kubectl -n ray-jobs delete rayjob cpu-check`.

Drain workloads and wait for their cleanup before retiring the operator. Keep shared CRDs in place. Deleting a CRD deletes its resources across namespaces.
