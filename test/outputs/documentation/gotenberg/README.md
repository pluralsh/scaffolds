# Gotenberg for document pipelines

Use this service to convert a self-contained document to PDF before indexing
or reviewing it. The catalog installs [Gotenberg](https://gotenberg.dev/)
with the [community chart](https://artifacthub.io/packages/helm/maikumori/gotenberg)
in one selected cluster. The service has no public ingress.

## Before merging

1. Use Kubernetes 1.30 or later. In the `gotenberg` namespace, provision a Secret named
   `gotenberg-api` there with `username` and `password` keys. Manage credentials
   outside Git. Restart the workers after rotating the Secret.
2. Check that the cluster enforces NetworkPolicy and encrypts traffic between
   the clients and the service. The internal endpoint uses HTTP with Basic
   authentication. Provide transport encryption at the infrastructure layer.
3. Put `gotenberg-client: "true"` on both the calling namespace and the
   client pod template. Both labels must match. The chart's test pod can
   also reach the service from the local namespace. Check for other policies
   that grant additional access.

## Capacity

`single` runs one worker. `paired` requests two, prefers separate nodes and
sets a disruption budget of one available worker. Each pod requests 250m CPU,
512 MiB of memory and 512 MiB of temporary storage. Plan for a surge pod
during rolling updates. The generated files live under
`helm/gotenberg/<cluster>/` and `bootstrap/apps/gotenberg/<cluster>/`.

## Verify the conversion

From a permitted client, check `http://gotenberg.gotenberg.svc:3000/health`.
[Health probes](https://gotenberg.dev/docs/system/health) need no credentials.
Send an authenticated multipart POST to [`/forms/libreoffice/convert`](https://gotenberg.dev/docs/libreoffice/convert)
with a small synthetic DOCX in the `files` field. Check for a PDF with the
expected text. The same request without credentials should be rejected.

Requests have a 20 MB body limit and a 60 second deadline. Each worker accepts up to
four waiting conversions. Use local document content. The policy
allows no outbound connections from the workers. Remote downloads, macros,
webhooks, Chromium routes and separate PDF operations are disabled.
