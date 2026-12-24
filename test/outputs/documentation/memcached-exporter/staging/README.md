# Memcached metrics on staging

The [Prometheus Memcached exporter](https://github.com/prometheus/memcached_exporter)
reads statistics from `cache-0.cache.data.svc:11211`. It runs as one replica in the
`memcached-exporter` namespace. The [upstream chart](https://github.com/prometheus-community/helm-charts/tree/prometheus-memcached-exporter-0.7.2/charts/prometheus-memcached-exporter)
requires Kubernetes 1.25 or later.

## Before syncing

Confirm the target accepts plain TCP stats requests from this namespace. Use
a stable address for one server, such as a StatefulSet pod behind a headless
Service. A load-balanced pool can return counters from different servers on
successive scrapes. The cache and the metrics collector must already exist.

This installation uses **Alloy pod annotations** for Plural Telemetry.
Check that annotation autodiscovery is enabled on this cluster. The default
configuration needs no Prometheus Operator CRDs.

## Verify the target

The ClusterIP endpoint is `http://memcached-exporter.memcached-exporter.svc:9150/metrics`.
Keep the service internal and restrict access to trusted collectors. To check
the response from a workstation with access to the selected cluster, run

```sh
kubectl -n memcached-exporter port-forward service/memcached-exporter 9150:9150
```

In another terminal, run

```sh
curl -fsS http://127.0.0.1:9150/metrics | grep '^memcached_up '
```

`memcached_up 1` confirms a successful read. A ready pod can still report
`memcached_up 0`. Check the target DNS name, port and connectivity first.
If the local value is 1 but the metric is absent in your backend, check
collector discovery. Query `memcached_current_connections` to see activity.

## Change or remove

Edit `helm/memcached-exporter/staging/values.yaml` to change
the target. Use only one discovery mechanism at a time to avoid duplicate
samples. To remove the exporter, revert this cluster's catalog PR and sync
through Plural. The existing Memcached server is managed separately.
