# vLLM on one NVIDIA GPU

Serve [Qwen2.5-0.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct)
through the [vLLM production stack](https://docs.vllm.ai/projects/production-stack/en/latest/deployment/helm.html).
One engine serves the API directly. The router, cluster monitoring stack and LoRA
controller stay disabled. Plural skips the chart's bundled LoRA CRD.
Reserve the `vllm` namespace for one trusted team.

## Stage the deployment

Choose **paused** to start with zero replicas. Check the generated
`bootstrap/apps/vllm/<cluster>/service.yaml` and `helm/vllm/<cluster>/values.yaml`.
After sync, verify the Deployment has zero desired replicas.

```sh
kubectl -n vllm get deployment/vllm-qwen-deployment-vllm
kubectl -n vllm get service/vllm-qwen-engine-service networkpolicy/vllm-clients
```

Before starting the engine, complete these checks.

- Provision a Secret named `vllm-auth` with a nonempty `api-key` field using
  your secret manager. Keep the key out of Git and the catalog form. Restart
  the engine after rotating the key. The chart's empty `vllm-secrets` object is
  separate from this input.
- Use a cluster that enforces NetworkPolicy. Only trusted client Pods in this
  namespace should have `vllm-client: "true"`. Check for other policies granting
  additional access. The chart exposes ports 55555 and 9999 alongside the
  HTTP port. The policy allows ingress only to TCP 8000 on the engine.
  Check enforcement before enabling the engine. API key checks cover
  OpenAI-compatible requests, not every endpoint. Restrict access to the
  namespace, port forwarding and Pod labels. Use a trusted network or arrange
  transport encryption for the internal HTTP traffic.
- Provide a Linux amd64 node with one available `nvidia.com/gpu` device,
  compatible drivers and an NVIDIA runtime configured on the node. Check
  autoscaling costs. The Pod requests 2 CPUs, 6 GiB RAM and 3 GiB ephemeral
  storage. Allow space for the container image in addition to these requests.
  The engine targets 60% of GPU memory and a 4,096-token context.
- Permit image pulls from Docker Hub and model downloads from Hugging Face.
  The image digest and model revision are pinned. Model files are temporary
  and will download again after Pod replacement.

## Start and verify

Select **single-gpu** or set `replicaCount` to `1` in the generated model
specification through Git. The update strategy releases the GPU before
replacement, so upgrades interrupt requests.

```sh
kubectl -n vllm rollout status deployment/vllm-qwen-deployment-vllm --timeout=20m
```

From a labeled client Pod with the key injected into `VLLM_API_KEY`, check
the advertised model and run a short inference request.

```sh
base=http://vllm-qwen-engine-service/v1
curl -fsS -H "Authorization: Bearer $VLLM_API_KEY" "$base/models"
curl -fsS -H "Authorization: Bearer $VLLM_API_KEY" -H 'Content-Type: application/json' \
  -d '{"model":"Qwen/Qwen2.5-0.5B-Instruct","messages":[{"role":"user","content":"Say hello."}],"max_tokens":12}' \
  "$base/chat/completions"
```

Expect the pinned model ID and a nonempty assistant response. A request to
`/v1/models` without the header should return 401. An unlabeled Pod should
fail to connect at all. If either test unexpectedly succeeds, pause the engine
and review Secret injection, label access and network policy enforcement.

To stop GPU use, return the replica count to zero in Git and check that the
Pod terminates. The namespace and externally managed Secret remain.
