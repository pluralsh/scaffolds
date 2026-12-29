# Kubeflow Spark Operator

Run batch jobs in `spark-jobs`. The [operator](https://spark.kubeflow.org/en/latest/getting-started/)
runs in `spark-control` and watches only the jobs namespace. No Spark
workload starts at install time. Each cluster has its own values file in
`helm/spark-operator/<cluster>/`.

## Prerequisites

Use a dedicated Linux cluster or a trusted jobs namespace. Workload authors
can request Pods, set images and run code. Limit submission to trusted users,
set quotas for Pods, CPU, memory and storage, and review network policies
for driver and executor traffic. Keep unrelated workloads and service
accounts out of this namespace.

1. Reserve `spark-control` for the controller and have an administrator
   provision `spark-jobs` before sync. Make sure no other controller watches
   these jobs or owns the release's cluster role.
2. Review the three CRDs shipped with the [2.6.1 chart](https://github.com/kubeflow/spark-operator/releases/tag/v2.6.1).
   Their lifecycle belongs to the administrator. To check a new installation,
   run these commands against the intended cluster.

   ```sh
   helm show crds spark-operator --version 2.6.1 \
     --repo https://kubeflow.github.io/spark-operator > spark-crds.yaml
   kubectl apply --server-side --dry-run=server -f spark-crds.yaml
   ```

   Install the reviewed definitions through the cluster's CRD management
   process. Wait for SparkApplication, ScheduledSparkApplication and
   SparkConnect definitions to become Established before deployment.
3. Review the generated permissions. The controller's cluster role allows
   `get` on CRDs. Its workload permissions are bound in `spark-jobs`.
   The driver account `spark-driver` can manage Pods, Services, ConfigMaps
   and persistent volume claims there. Namespace enforcement stays off so
   these roles and bindings land in the correct namespace.

## Controller sizing

The single profile runs one controller. The redundant profile runs two
with leader election and a disruption budget requiring one available Pod.
The scheduler prefers separate nodes. Verify placement on a multi-node
cluster before relying on failover. Each replica requests 250m CPU and
512Mi memory, with limits of 2 CPU and 2Gi. Adjust these values for large
submission bursts. Both profiles disable the admission webhook and Spark
UI Services and Ingresses. Jobs needing webhook-based Pod customization
require a separate review.

## Optional check after sync

The adjacent `example.yaml` runs a small [SparkPi example](https://github.com/kubeflow/spark-operator/blob/v2.6.1/examples/spark-pi.yaml)
with one executor. It is outside the synced manifests. Confirm that
`catalog-pi` is unused and run the following from this directory.

```sh
kubectl -n spark-control rollout status deployment/spark-operator-controller --timeout=3m
kubectl create --dry-run=server -f example.yaml
kubectl create -f example.yaml
kubectl -n spark-jobs wait --for=jsonpath='{.status.applicationState.state}'=COMPLETED \
  sparkapplication/catalog-pi --timeout=10m
kubectl -n spark-jobs logs catalog-pi-driver
```

Expect a line starting with `Pi is roughly`. If the job times out, inspect
the application status and driver events for quota, placement and image
errors. Remove only the example created above with `kubectl delete -f example.yaml`.

Before upgrading, reconcile CRDs with the new chart and review the rendered
roles. Before removal, stop schedules and finish or remove workloads while
the controller is running. Keep both namespaces and shared CRDs intact.
