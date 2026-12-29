# Devbox

Sets up the `{{ context.runnerName }}` DevboxRunner on `{{ context.cluster }}`: a dedicated node pool for its Agent
Substrate workers, with `/var/lib/ate`, where atelet keeps actor bundles, the rootfs overlay, durable directories and
snapshots, on fast disk instead of the boot volume{% if context.substrate == true or context.substrate == "true" %},
and Agent Substrate itself{% endif %}.

Devboxes run as `microvm` sandboxes, so every node needs nested virtualization, and each devbox's home is its own
cloud disk attached as a raw block device. The cluster needs Kubernetes 1.37 or newer; the stack stops with an error
on an older one.

## What gets created

* An `InfrastructureStack` (`terraform/apps/devbox-nodes/{{ context.cluster }}/{{ context.pool }}`) with the node pool:
  * **AWS, Karpenter**: a node role with an access entry. The `NodePool`/`EC2NodeClass` are rendered into the
    pool's service, with nested virtualization on (`cpuOptions.nestedVirtualization: enabled`), which needs instance
    types that support it (`*7i`/`*8i`, `i7i`, `x8i`). EKS managed node groups drop that CPU option, so Karpenter is
    the only provisioner on AWS. Karpenter launches each node in the zone its pending worker asks for. microvm
    workers request `ate.dev/kvm`, which atelet only advertises once a node runs, so a `NodeOverlay` tells Karpenter
    the pool's nodes will have it; without it an empty pool never scales up for one. With `installKarpenter` the
    stack also creates the controller's IAM, pod identity and interruption queue, and the Karpenter chart is
    installed as its own service with the `NodeOverlay` feature gate on; do that once per cluster. A Karpenter you install yourself
    needs `settings.featureGates.nodeOverlay: true`. Karpenter's nodes join through an EKS access entry for the
    node role, so the cluster's authentication mode must be `API` (or `API_AND_CONFIG_MAP`); the stack stops with
    an error on a cluster that only uses the `aws-auth` ConfigMap.
  * **GCP**: a GKE node pool (Ubuntu, raw local NVMe SSDs, nested virtualization on), which needs an Intel machine
    type (`n2`, `c3`, `c4`, `n4`). A regional pool is one managed instance group per zone, and GKE's cluster
    autoscaler grows the zone a pending worker asks for, so one pool serves every zone.
  * **Azure, node auto-provisioning** (the default): AKS's [managed Karpenter](https://learn.microsoft.com/en-us/azure/aks/node-auto-provisioning).
    The `NodePool`/`AKSNodeClass` are rendered into the pool's service and capped by `maxCpu`; NAP launches each
    node in the zone its pending worker asks for. Azure has no nested virtualization switch: Dv5, Ev5 and Lsv3
    sizes support it, and the node class keeps Trusted Launch, which would take it away, off. With `enableNap` the
    stack turns NAP on for the cluster without AKS's default `NodePools` (they're untainted, so they'd scale for the
    same pods as the cluster autoscaler), grants
    the cluster identity `Network Contributor` on a custom VNet's subnet, and, if the cluster has autoscaled pools,
    registers the subscription feature `AllowClusterAutoscalerAndNAP` that lets NAP run beside them. Registering
    needs subscription rights the stack's identity usually lacks; if it fails, run
    `az feature register --namespace Microsoft.ContainerService --name AllowClusterAutoscalerAndNAP` once as a
    subscription owner. NAP needs Azure CNI without Calico and a managed cluster identity. Turn `enableNap` off on
    a cluster where NAP already runs, since it would remove the default `NodePools`.
  * **Azure, node pools**: one AKS node pool per availability zone (`zones`, named after the pool's first 11
    letters and digits and the zone). A pool spanning zones is one scale set that picks zones itself, and the
    cluster autoscaler isn't zone-aware, so a worker pinned to its devboxes' block homes could wait on a node in
    the wrong zone. Each zone's pool starts at zero and may grow to `maxNodes`. Nested virtualization comes from
    the VM size (Dv5, Ev5, Lsv3).

  On Azure use an L-series size (e.g. `Standard_L16s_v3`) for local NVMe.
* A `devbox-nodes-{{ context.pool }}` service in the `devbox-nodes` namespace with the
  `devbox-disk-prep-{{ context.pool }}` DaemonSet and the `{{ context.runnerName }}` DevboxRunner.
{% if context.substrate == true or context.substrate == "true" %}* Agent Substrate, see [Agent Substrate](#agent-substrate).
{% endif %}

Everything is named after the pool, so further pools on `{{ context.cluster }}` sit beside this one. Karpenter and
Agent Substrate run once per cluster, so turn off `installKarpenter` and `substrate` when adding a pool to a
cluster that already runs them.

Every node carries the label `plural.sh/devbox-pool={{ context.pool }}`, the taint
`ate.dev/sandboxClass=microvm:NoSchedule` (Substrate worker pods tolerate it automatically)
{%- assign azureProvisioner = context.azureProvisioner | default: 'nap' %}
{%- if context.cloud == 'azure' and azureProvisioner == 'node-pools' %}.
AKS refuses to remove a taint configured on a node pool, so these nodes carry no startup taint: atelet waits for the
`plural.sh/devbox-disk-ready=true` label instead.
{%- else %}
and the startup taint `plural.sh/devbox-disk=pending:NoSchedule`.
{%- endif %}
{% if context.cloud == 'aws' %}
### EBS CSI driver

The EBS CSI driver's node plugin mounts the devbox homes on the devbox nodes, so it has to tolerate their taints.
Plural's plural-up bootstrap sets the `aws-ebs-csi-driver` add-on's `node.tolerateAllTaints` to `true`; on a cluster
set up another way, set it in the add-on's configuration values:

```json
{"node": {"tolerateAllTaints": true}}
```

The stack warns when the add-on's configuration doesn't tolerate all taints.
{% endif %}
## Disk preparation

`devbox-disk-prep` runs on every devbox node. When a node first boots it:

1. finds unpartitioned, unformatted disks whose model matches the cloud's local NVMe (or, on AWS with
   `diskMode: network`, the extra EBS volume),
2. builds an mdadm RAID0 when there are several, formats it XFS (label `ate-data`, mounted with `prjquota` so
   per-actor project quotas are possible) and mounts it at `/var/lib/ate`,
3. removes the `plural.sh/devbox-disk` taint, if the node has it, and labels the node `plural.sh/devbox-disk-ready=true`.

It runs with `--block-slots=auto`, which also sets up the block volume slots devbox homes need on the node: homes are
attached as raw block devices (`volumeMode: Block`).

atelet only runs on nodes labelled `plural.sh/devbox-disk-ready=true`, so it never writes to the boot disk before the
data disk is mounted. Substrate workers tolerate the startup taint, so the cluster autoscaler can size the pool from
its template, and after a reboot the array is reassembled and remounted with the label already set, so atelet can race
the remount too. A pod that started first keeps writing to the boot disk directory the mount hides (a worker's socket
atelet can then never reach), so after each mount `devbox-disk-prep` deletes the node's pods that mount `/var/lib/ate`
from the host and started before it, and their controllers recreate them on the data disk. Disks are only claimed on
the node's first boot, so CSI volumes attached later are never touched.

With GCP/Azure `diskMode: network` there is nothing to format. `/var/lib/ate` stays on the boot disk, so size
`bootDiskSize` for the actors you expect per node.

The DaemonSet runs `/devbox-disk-prep` from the agent-harness base image (`{{ context.diskPrepImage }}`), which
already carries `mdadm`, `xfsprogs` and `util-linux`, so it needs no extra image. Keep it on the deployment
operator's version.

{% if context.substrate == true or context.substrate == "true" %}## Agent Substrate

The `agent-substrate` service installs the [agent-substrate chart](https://github.com/pluralsh/console/tree/master/charts/agent-substrate)
(`{{ context.substrateVersion | default: '0.2.8' }}`, release `ate`) in `ate-system`, with values in
`helm/agent-substrate/{{ context.cluster }}/agent-substrate.yaml.liquid`. Its devbox preset wires Substrate's egress
and router to the deployment operator's `devbox-gateway` and makes the operator's ServiceAccount
(`plrl-deploy-operator/deployment-operator`) a Substrate owner, so it can create atespaces. The operator mints its
Substrate token and reads the API's CA from the cluster, so nothing else needs configuring on its side. The
pool's service, which holds the DevboxRunner, waits for it.

The stack also creates Substrate's snapshot storage:
{% if context.cloud == 'aws' %}
* an S3 bucket, `s3://<bucket>/substrate/` the snapshot location,
* IAM roles for `ate-system/ate-api-server` and `ate-system/atelet` with read and write on it, through EKS Pod
  Identity associations (the cluster needs the `eks-pod-identity-agent` add-on, which Karpenter's controller uses too).
{% elsif context.cloud == 'gcp' %}
* a GCS bucket, `gs://<bucket>/substrate/` the snapshot location,
* an `ate-api-server` Google service account bound to `ate-system/ate-api-server` through Workload Identity,
* a snapshot transfer service account that ate-api-server impersonates for each transfer, scoped to one actor, so
  atelet needs no access to the bucket.
{% elsif context.cloud == 'azure' %}
* a storage account with a `snapshots` container, `azblob://snapshots/substrate/` the snapshot location,
* two user-assigned identities federated to `ate-system/atelet` and `ate-system/ate-api-server` on the AKS OIDC
  issuer (the cluster needs the OIDC issuer enabled), with Storage Blob Data Contributor on the account. They run the
  `objectstore-azure-blob` plugin at `{{ context.azureBlobPluginTag }}`.
{% endif %}
The values also turn on the block driver (`block`, on the cluster's own disk CSI driver), which every
DevboxRunner's homes run on (`spec.home: {storage: Block, volumeMode: Block}`): one cloud disk per home, attached
as a raw block device. A disk lives in one zone, so the operator
runs the runner's workers as one WorkerPool per zone its nodes are in and keeps each devbox in its disk's zone;
set `spec.workerPool.zones` on the runner to choose the zones instead. Homes also need the cluster to serve
VolumeSnapshots, which seed homes and move them between zones.
{% if context.cloud == 'aws' %}EKS doesn't by default, so the stack installs the `snapshot-controller` EKS add-on
(`install_snapshot_controller`); turn it off if the cluster already runs a snapshot controller. The disks come from
the EBS CSI driver, which the stack warns about if the `aws-ebs-csi-driver` add-on isn't installed.
{% elsif context.cloud == 'gcp' %}GKE does whenever the Compute Engine persistent disk CSI driver is on, as it is by
default; the stack warns if it's off.
{% elsif context.cloud == 'azure' %}AKS does with the Azure Disk CSI driver and snapshot controller its storage
profile turns on by default; the stack warns if either is off.
{% endif %}Postgres is a CloudNativePG `Cluster` in `ate-system`{% if context.existingCnpg == true or context.existingCnpg == "true" %}, run by the CloudNativePG operator already on the cluster{% else %}, with the operator bundled. Set `cloudnative-pg.enabled: false` in the values if the cluster already runs one{% endif %}.

Substrate's pod-certificate controller issues every workload certificate through pod certificates, which EKS, GKE and
AKS only serve from Kubernetes 1.37, so the cluster must run 1.37 or newer. The chart refuses to render otherwise.

The values install the `microvm` SandboxConfig and turn on asset staging: a post-install Job
(`agent-substrate-microvm-assets`, running as `ate-api-server`) downloads its pinned cloud-hypervisor, virtiofsd and
Kata releases from GitHub and stages them in the snapshot bucket under `microvm-assets/`, where atelet fetches them.
That's why `ate-api-server` gets write access to the bucket. Workers can't start until the Job succeeds.

{% endif %}## DevboxRunner

The `{{ context.runnerName }}` DevboxRunner is already set up on this pool, in
`services/devbox-nodes/{{ context.cluster }}/{{ context.pool }}/devbox-runner.yaml`. Edit it there to add agents, SCM
connections or egress rules, or add another runner beside it. The rest of this section explains its settings.

Run one worker per node by setting requests equal to limits at roughly the node's allocatable resources. The worker's
limits are the capacity Substrate places actors against.

Set `workerPool.diskSize` to the size of the node's `/var/lib/ate` disk: the NVMe capacity of the instance type
with `diskMode: local`, or the data or boot disk size with `diskMode: network`. The operator then sizes devboxes
against the worker. `spec.resources` is each devbox's minimum, and its disk need is `resources.disk` plus
`resources.memory` (for its snapshot), out of 80% of `diskSize` (`diskReservePercent` keeps the rest for the image
cache). The number of devboxes per worker is the most that fit its CPU, memory and disk, and each devbox gets an even
share of the worker's CPU and memory. Substrate places devboxes by those limits, so a worker never takes more devboxes
than its disk can hold. `status.capacity` on the DevboxRunner reports the result.

With `workerPool.autoscaling` the operator sizes the pool to demand. It keeps `spareInstances` free devbox slots, so
a resume doesn't wait for a node. Pending workers make Karpenter or the cluster autoscaler add nodes. To scale down,
it waits `scaleDownDelay` after the last scaling event, drains idle workers in Substrate, and removes only those.
`additionalPools` adds existing WorkerPools the runner may also use; their free slots count toward the spare.

```yaml
apiVersion: deployments.plural.sh/v1alpha1
kind: DevboxRunner
metadata:
  name: platform
spec:
  agents:
  - type: claude
    default: true
  # each home is its own cloud disk, attached as a raw block device
  home:
    storage: Block
    volumeMode: Block
  resources: {cpu: "2", memory: 4Gi, disk: 20Gi}
  workerPool:
    autoscaling:
      minReplicas: 1
      maxReplicas: 10
      spareInstances: 2
      scaleDownDelay: 10m
    diskSize: 1700Gi
    # Optional: existing microvm WorkerPools the runner's devboxes may also run on.
    # additionalPools:
    # - name: shared
    #   namespace: ate-system
    sandboxClass: microvm
    nodeSelector:
      plural.sh/devbox-pool: {{ context.pool }}
    tolerations:
    # Lets the cluster autoscaler size the pool from its template; atelet still waits for the disk.
    - key: plural.sh/devbox-disk
      operator: Exists
      effect: NoSchedule
    podAnnotations:
      karpenter.sh/do-not-disrupt: "true"
    resources:
      requests: {cpu: "14", memory: 56Gi}
      limits: {cpu: "14", memory: 56Gi}
    # Optional: pin workers to zones, e.g. to keep them next to zonal caches.
    # nodeAffinity:
    #   requiredDuringSchedulingIgnoredDuringExecution:
    #     nodeSelectorTerms:
    #     - matchExpressions:
    #       - {key: topology.kubernetes.io/zone, operator: In, values: [us-east-2a, us-east-2b]}
```

{% if context.substrate == true or context.substrate == "true" %}The Substrate values give atelet a node affinity for
`plural.sh/devbox-pool`, so it runs on every devbox pool and stays off other nodes.{% else %}To keep atelet off other
nodes, give it a node affinity for the `plural.sh/devbox-pool` label (operator `Exists`) in the `agent-substrate` chart
values, so it still runs on every devbox pool.{% endif %}

## Disruption

Running actors live on the node until they're snapshotted, so the Karpenter `NodePool` uses
`consolidationPolicy: WhenEmpty`, `expireAfter: Never` and a one-hour `terminationGracePeriod`, so atelet has time to
suspend actors when a node is drained. `karpenter.sh/do-not-disrupt` on the worker pods blocks voluntary
disruption (consolidation, drift) of nodes that run workers. Spot interruptions and the grace period still apply.
GKE and AKS node pools drain nodes during upgrades. Each pool surges one node at a time.
