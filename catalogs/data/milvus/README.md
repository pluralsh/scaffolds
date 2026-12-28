# Milvus Standalone

Use a single CPU Pod for application development and small vector searches.
This catalog runs [Milvus 3.0.8](https://github.com/milvus-io/milvus/releases/tag/v3.0.8)
with the [Milvus Helm chart](https://github.com/zilliztech/milvus-helm/releases/tag/milvus-5.0.38)
5.0.38. It uses [embedded etcd](https://github.com/milvus-io/milvus/blob/v3.0.8/scripts/standalone_embed.sh)
for metadata and local storage for vectors and the Woodpecker write-ahead log.
The release has one writer, no failover and no external object store.

## Before merging

- Reserve a dedicated `milvus` namespace on a trusted Linux cluster. Use an
  amd64 or arm64 node meeting the [Milvus hardware requirements](https://milvus.io/docs/prerequisite-helm.md).
  Reserve 4 CPUs, 8 GiB of memory and fast SSD storage. No GPU is required.
- Provision Secret `milvus-bootstrap` with key `password` in that namespace
  using your secret manager. Use a unique random password of 32 ASCII letters
  and digits with no trailing newline. Keep it out of Git. A missing Secret
  or key blocks startup. The password initializes `root` on an empty database.
  Use the Milvus credential API to rotate it on existing data. Changing the
  Secret alone only affects future initializations.
- Use a CNI that enforces NetworkPolicy. The `milvus` ClusterIP exposes only
  TCP 19530. The ingress rule admits Pods labeled `milvus-client=true` in the
  same namespace. Other policies can grant additional access. Restrict who
  can label Pods, run workloads, read Secrets or forward ports. Client and
  admin authentication are enabled, but traffic is plaintext. Use trusted
  clients and sample data only. Egress is unchanged.

## Choose storage

| Option | Data volume | Ephemeral storage request / limit |
| --- | --- | --- |
| `existing-claim` (default) | Existing `milvus-data` PVC | 1 GiB / 2 GiB |
| `ephemeral` | Disposable `emptyDir` | 10 GiB / 20 GiB |

Prepare a dedicated filesystem PVC in `milvus` for the default option. Use
ReadWriteOnce, allow the image's UID/GID 999 to write via fsGroup and start
with an empty volume or this instance's compatible data. The catalog creates
no PVC. Monitor free space on `/var/lib/milvus`, which holds metadata, vector
data and the log. The ephemeral limit includes container logs and writable
layers. Pod replacement destroys all ephemeral data.

The chart sets an explicit log directory that must already exist. This
catalog uses the [Milvus default](https://github.com/milvus-io/milvus/blob/v3.0.8/configs/milvus.yaml)
so Milvus creates `/var/lib/milvus/data/wp` on first use. Before reusing
a volume, verify that its log path matches. Do not switch a database with
an existing log at `/var/lib/milvus/wp` to this path without a migration.

## Verify

On the target cluster, wait for the `/healthz` readiness check. If the Pod
stays pending, check resource quotas, Secret keys and the claim's events.
Run the write check below even if the Pod is ready. If collection creation
times out, check the standalone logs for a missing Woodpecker directory
or a disk watermark warning and check free space on the data volume.

```sh
kubectl -n milvus rollout status deployment/milvus-standalone
kubectl -n milvus port-forward service/milvus 19530:19530
```

In another terminal, use an interactive Python session with a compatible
PyMilvus client to check login, insert two vectors and find the closer one.
This example drops only its own temporary collection.

```python
from getpass import getpass
from uuid import uuid4
from pymilvus import MilvusClient

db = MilvusClient(uri="http://127.0.0.1:19530", user="root", password=getpass())
name = "probe_" + uuid4().hex
db.create_collection(collection_name=name, dimension=2, metric_type="L2")
try:
    db.insert(collection_name=name, data=[
        {"id": 1, "vector": [1.0, 0.0]},
        {"id": 2, "vector": [0.0, 1.0]},
    ])
    hits = db.search(collection_name=name, data=[[0.9, 0.1]], limit=1,
                     consistency_level="Strong")
    assert hits[0][0]["id"] == 1
finally:
    db.drop_collection(collection_name=name)
    db.close()
```

## Upgrade or remove

Stop writes and back up persistent data before an upgrade. Review the
upstream upgrade path and change the chart version and image digest together.
The Recreate strategy interrupts service. Switching storage does not migrate
data. For rollback, restore compatible data and configuration together.

Remove the ServiceDeployment through Plural with resource cleanup enabled.
Verify removal of the Deployment, Service, ConfigMap, ServiceAccount and
NetworkPolicy. The namespace, Secret and any existing PVC remain under your
control. Retire them separately after checking backups and retention needs.
