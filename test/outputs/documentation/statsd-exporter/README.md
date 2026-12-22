# StatsD exporter

Use this bridge for applications that already emit StatsD but have no Prometheus
endpoint. Set the client's host to `statsd-exporter.statsd-exporter.svc` and
port to `9125` (UDP or TCP) on the selected cluster. No public endpoint is created.
Use a trusted cluster where other workloads may submit metrics and read them.
The protocol has no authentication.

The Plural Telemetry agent's annotation discovery scrapes the pod's `http`
port (9102). If you use a different collector, scrape `/metrics` on that port
instead. Enabling both paths can count the same sample twice.

## Check the data path

On the selected cluster, forward the two TCP ports in one terminal:

```sh
kubectl -n statsd-exporter port-forward svc/statsd-exporter 9125:9125 9102:9102
```

In another terminal, send a gauge and check its value:

```sh
printf 'catalog.smoke:42|g\n' | nc -w 1 127.0.0.1 9125
sleep 1
curl -fsS http://127.0.0.1:9102/metrics | grep '^catalog_smoke 42$'
```

Query `catalog_smoke` in the cluster's metrics backend after the next scrape.
If it appears locally but not in the backend, check the telemetry agent and
its annotation discovery settings. Port forwarding tests TCP only.

## Sizing and lifecycle

The single exporter keeps state in memory. Restarts reset counters and inactive
series expire after one hour. Avoid unbounded names or tags such as request IDs.
Edit this cluster's Helm values to tune the TTL, memory budget or
[metric mappings](https://github.com/prometheus/statsd_exporter#metric-mapping).
Redirect clients before removing the ServiceDeployment.
