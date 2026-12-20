# PostgreSQL exporter

Monitor an existing PostgreSQL server from a cluster that can reach it. Each target
gets one [Postgres Exporter](https://github.com/prometheus-community/postgres_exporter)
release and a ClusterIP service. The Alloy agent from the Plural Telemetry catalog
discovers the annotated pod on its `http` port. If you use a different collector,
configure it to scrape `/metrics` on port 9187.

## Connect a target

1. Choose the workload cluster and a target alias such as `orders`. Use 1–32 lowercase
   letters or digits, starting with a letter. Pick a different alias for each server
   on the same cluster. Rerunning the same cluster and alias updates that deployment.
2. Use a dedicated database login with `CONNECT` on the database and membership in
   [`pg_monitor`](https://www.postgresql.org/docs/current/predefined-roles.html).
   Keep the application and administrator credentials separate.
3. In the workload cluster, create the `postgres-exporter` namespace and use your
   secret manager to provision Secret `postgres-exporter-orders` there. Its `dsn`
   key holds the full PostgreSQL connection URI. Use `sslmode=verify-full` and
   URL-encode special characters in the credentials. For a private CA, put the
   PEM certificate bundle in the same Secret under `ca.crt` and append
   `&sslrootcert=/etc/postgres-exporter/tls/ca.crt` to the URI. Only that
   optional certificate key is mounted as a file.
4. Run the catalog entry with the cluster and alias. Only the Secret name and key
   go into Git. Review the generated values under
   `helm/postgres-exporter/<cluster>/<target>/` before merging. Restrict access
   to port 9187 to trusted collectors with your cluster's network policies.
   The metrics endpoint has no authentication and can expose database names.

## Verify and rotate

On the target cluster, forward the service port and run the second command in
another terminal. Replace `orders` with your alias.

```sh
kubectl -n postgres-exporter port-forward service/postgres-exporter-orders 9187:9187
curl -fsS http://127.0.0.1:9187/metrics | grep '^pg_up '
```

Expect `pg_up 1`. A ready pod only confirms the exporter is serving HTTP.
For `pg_up 0`, check connectivity, TLS and the database login. If the pod cannot
start, check the Secret name, namespace and key. Confirm that your metrics backend
also receives `pg_up` for this pod.

The exporter reads the URI from an environment variable at startup. After rotating
the Secret, restart the deployment and check the metric again.

```sh
kubectl -n postgres-exporter rollout restart deployment/postgres-exporter-orders
```
