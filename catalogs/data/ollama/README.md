# Local inference with Ollama

The [Ollama chart](https://github.com/otwld/ollama-helm/tree/ollama-1.98.0) runs one replica in the `ollama` namespace. It starts with an empty model cache and [cloud features disabled](https://docs.ollama.com/faq#how-do-i-disable-ollamas-cloud-features). Models and local keys live in a temporary volume and disappear when the Pod is replaced.

## Before sync

- Reserve the namespace for one trusted team. Use a cluster that enforces [NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/). Review existing policies for additional ingress grants. The [local API](https://docs.ollama.com/api/authentication) has no authentication and includes model management. Restrict who can create or label Pods, edit policies and forward ports.
- Review `bootstrap/apps/ollama/<cluster>/service.yaml` and `helm/ollama/<cluster>/values.yaml`. The default CPU profile requests half a CPU, 1 GiB of memory and 1 GiB of ephemeral storage. Size the model for the 6 GiB memory and 8 GiB storage limits. The storage budget includes logs.
- Choose **nvidia** only on a cluster with a working NVIDIA runtime and a device plugin advertising `nvidia.com/gpu`. The Pod reserves one device and tolerates the matching NoSchedule taint. Check available nodes and autoscaling costs. The chart installs no drivers.

## Verify access without a model

```sh
kubectl -n ollama rollout status deployment/ollama
kubectl -n ollama get service/ollama networkpolicy/ollama-clients
kubectl -n ollama exec deployment/ollama -- ollama list
```

Expect an empty list on first start. To authorize a trusted client in the same namespace, add `ollama-client: "true"` to its Pod template labels. Inside that client run the following request.

```sh
curl --fail --max-time 5 http://ollama:11434/api/version
```

Expect a version response. Repeat from an unlabeled test Pod in the same namespace. If it succeeds, check network policy enforcement and other ingress grants before loading models. The policy controls ingress only. Apply your own egress rules for model sources.

## Optional inference check

After reviewing the [sample model](https://ollama.com/library/smollm2:135m) and allowing registry access, try this on a fresh installation. The first command downloads about 271 MB.

```sh
kubectl -n ollama exec deployment/ollama -- ollama pull smollm2:135m
kubectl -n ollama exec deployment/ollama -- ollama run smollm2:135m "Write one sentence about rain."
kubectl -n ollama exec deployment/ollama -- ollama ps
```

Look for a completion and check the processor column for CPU or GPU use. To remove the example, stop the model and delete its local copy.

```sh
kubectl -n ollama exec deployment/ollama -- ollama stop smollm2:135m
kubectl -n ollama exec deployment/ollama -- ollama rm smollm2:135m
```
