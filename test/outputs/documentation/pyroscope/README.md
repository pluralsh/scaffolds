# Grafana Pyroscope

This catalog deploys the [Pyroscope Helm chart](https://grafana.com/docs/pyroscope/latest/deploy-kubernetes/helm/)
as a single profiling backend in the `pyroscope` namespace. Use it for small workloads where downtime during restarts is acceptable.
Bring an existing collector or an application that sends profiles. The catalog leaves Alloy disabled.

## Before deploying

- Use a cluster with a default StorageClass that supports ReadWriteOnce, the `cluster.local` DNS suffix and a CNI that enforces NetworkPolicy.
- Choose the volume size and retention window when creating the service. The defaults are 10 GiB and 24 hours.
  Profiles and metastore data share one volume. Monitor free space since retention does not cap disk usage.
  Changing the StatefulSet's claim template cannot resize an existing volume.

## Connect a client

The service is internal. Pyroscope has no built-in authentication. The included ingress policy allows Pyroscope's own
pods to communicate and lets pods in namespaces labeled `pyroscope-client=true` access TCP port 4040.
Only label a namespace if **all its workloads** may read and write profiles. Check for other policies that allow access.

For example, to grant a trusted Grafana installation in the `monitoring` namespace access, run
`kubectl label namespace monitoring pyroscope-client=true`. Use `http://pyroscope.pyroscope.svc:4040`
as the URL for the Grafana Pyroscope data source. Use the same base URL for a Pyroscope SDK or collector in an opted-in namespace.
Remove the label with `kubectl label namespace monitoring pyroscope-client-` to revoke this grant.

## Verify the deployment

```sh
kubectl -n pyroscope rollout status statefulset/pyroscope
kubectl -n pyroscope get pvc
kubectl -n pyroscope port-forward service/pyroscope 4040:4040
```

In a second terminal, run `curl -fsS http://127.0.0.1:4040/ready`.
After a client sends its first profiles, select its service name in Grafana Explore.
