# Dask Kubernetes Operator

Run [Dask](https://kubernetes.dask.org/en/latest/operator.html) jobs in the
`dask` namespace. This service installs one controller, a ServiceAccount, a
Role and a RoleBinding. Compute starts only when you submit a workload.
The controller requests up to five workers per batch with a one-second
delay between batches. Use namespace quotas to bound total resource use.

## Before merging

Reserve the namespace for trusted workloads on a Linux cluster. Anyone who
can submit a Dask resource can specify Pods. Restrict access to the namespace
and its service accounts. Check that no other operator watches it, including
operators watching all namespaces. Keep the controller at one replica.

Have a cluster administrator manage the four cluster-wide CRDs separately.
The service sets `ignoreCrds: true` so removing it leaves those definitions
alone. For a first installation, review the pinned chart's definitions and
install them on the target cluster using server-side apply.

```sh
helm show crds dask-kubernetes-operator --repo https://helm.dask.org/ \
  --version 2026.3.0 > dask-crds.yaml
kubectl apply --server-side --dry-run=server -f dask-crds.yaml
kubectl apply --server-side -f dask-crds.yaml
kubectl wait --for=condition=Established --timeout=90s -f dask-crds.yaml
```

If definitions already exist, coordinate compatibility and upgrades with
their owner. Review the [upstream installation guide](https://kubernetes.dask.org/en/latest/operator_installation.html)
and update CRDs before changing the chart version. Deleting a CRD deletes
its resources across namespaces.

## Run a sample job

After sync, check the target context and controller. The optional
`smoke.yaml` beside this file is outside the service's sync path. It uses
`cluster.local` DNS, a ClusterIP scheduler and two CPU workers. Reserve
700m CPU and 1536Mi memory for the job in addition to the controller.
Use a CNI that enforces NetworkPolicy. Dask accepts code over plaintext TCP.
The example permits ingress between its own Pods. Check for other policies
granting additional access and allow DNS and peer traffic if egress is limited.

From this directory, use the following commands on a cluster with no
existing `dask-smoke` job, cluster or policy.

```sh
kubectl -n dask rollout status deployment/dask-operator --timeout=180s
kubectl create -f smoke.yaml
kubectl -n dask wait --for=jsonpath='{.status.jobStatus}'=Successful \
  daskjob/dask-smoke --timeout=420s
kubectl -n dask logs dask-smoke-runner
```

Expect `sum of squares = 285`. The job assigns five squares to each worker
and requires both sets of results. If the wait times out, inspect the job,
Pod events and operator logs for quota, image pull or DNS errors.

After checking the logs, remove the example. The operator requests cluster
deletion when the job finishes, but Pods may still be terminating. Keep
the policy until all example Pods are gone.

```sh
kubectl -n dask delete daskjob dask-smoke --cascade=foreground &&
  kubectl -n dask wait --for=delete pod -l dask.org/cluster-name=dask-smoke --timeout=120s &&
  kubectl -n dask delete networkpolicy dask-smoke
```

Before removing the service, finish and remove Dask workloads in this
namespace while the operator is still running. The namespace is retained.
