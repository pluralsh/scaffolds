# Trino SQL sandbox

Run ad hoc queries against generated TPC-H data without a database, cloud
credentials or persistent volumes. This installs the [Trino Helm chart](https://github.com/trinodb/charts/tree/trino-1.45.0/charts/trino)
1.45.0 in the `trino` namespace and pins the multi-architecture Trino 484
image by digest. Reserve this namespace for one release per cluster.

## Before merging

- Use trusted Linux amd64 or arm64 nodes and a CNI that enforces NetworkPolicy.
  Check quota, image pull access and autoscaling costs. The catalog creates the
  namespace if needed and schedules the selected topology immediately.
- The coordinator speaks **unauthenticated HTTP** on the internal
  `trino:8080` Service. The chart's ingress policy permits matching Trino peers
  in this namespace. Restrict who can create or label Pods, change policies,
  exec into Pods and forward ports. Other ingress policies are additive.
  Egress is unrestricted by this chart. Allow DNS and peer traffic if the
  namespace has default-deny egress.
- Use only sample data. Keep the Service internal. Before sharing the cluster
  with untrusted users or attaching real sources, configure TLS, authentication,
  access control and secret management separately.

## Select a topology

| Form value | Coordinator executes tasks | Workers | Total requests |
| --- | --- | ---: | --- |
| `single-node` (default) | Yes | 0 | 1 CPU, 3 GiB |
| `distributed` | No | 2 | 3 CPUs, 9 GiB |

Each Pod has a 2 GiB JVM heap and a 3 GiB memory limit. Query memory is
limited to 512 MB per node and 512 MB or 1 GB across the cluster respectively.
The chart always creates the headless `trino-worker` Service. It has no
endpoints in single-node mode. Only the distributed mode creates a worker
Deployment. Helm test hooks are excluded from reconciliation.

## Verify the deployment

Use the target cluster context. Wait for the coordinator and, in distributed
mode, also run `kubectl -n trino rollout status deployment/trino-worker`.
The image includes the Trino CLI.

```sh
kubectl -n trino rollout status deployment/trino-coordinator
kubectl -n trino exec deployment/trino-coordinator -- trino \
  --server http://localhost:8080 --user example \
  --execute "SELECT coordinator, count(*) FROM system.runtime.nodes WHERE state = 'active' GROUP BY 1 ORDER BY 1"
kubectl -n trino exec deployment/trino-coordinator -- trino \
  --server http://localhost:8080 --user example \
  --execute 'SELECT count(*) FROM tpch.tiny.orders'
```

Expect one active coordinator and either zero or two workers. The order
count is **15,000** in both modes. If registration stalls, check worker
readiness, DNS resolution for `trino` and traffic between Pods on TCP 8080.
The [TPC-H connector](https://trino.io/docs/current/connector/tpch.html)
generates rows on demand. Larger schemas consume more CPU.

## Change or remove

Rerun the catalog against the same cluster to change topology. Review the
generated `helm/trino/<cluster>/values.yaml` changes together. A coordinator
excluded from scheduling needs workers. The coordinator uses Recreate to
avoid overlapping discovery servers, so finish queries before applying
changes. Reverting the change interrupts running queries too.

To retire the sandbox, delete its ServiceDeployment through your Plural
GitOps workflow with resource cleanup enabled. Verify the workloads,
Services, NetworkPolicy and ServiceAccount are gone before removing unused
values. The namespace is retained.
