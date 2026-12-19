# Capture test mail with Mailpit

Use [Mailpit](https://mailpit.axllent.org/) to inspect messages from a staging
application without sending them to real recipients. This catalog entry installs
one shared inbox per cluster. Use synthetic test data only. SMTP and the web
interface have no authentication or TLS.

## Connect a test application

Choose a trusted non-production cluster that enforces Kubernetes NetworkPolicy.
Use a dedicated `mailpit` namespace and check for other policies that grant
access. NetworkPolicy rules are additive. Without enforcement, other workloads
can read and delete the messages.

Once the deployment is ready, label the client namespace. Replace `staging`
with your application's namespace. This allows every pod there to submit mail.

```sh
kubectl -n mailpit rollout status deployment/mailpit
kubectl label namespace staging mailpit-smtp-client=true
```

Point the application's SMTP transport at `mailpit-smtp.mailpit.svc` on port
`25` (plain SMTP, no credentials). The service maps port 25 to TCP 1025 on
the pod. The policy allows only this port from opted-in namespaces and
blocks outbound connections. No SMTP relay is configured.

## Verify delivery

Run this in a Python 3 shell in the client namespace, or trigger a test email
from your application.

```python
import smtplib
from email.message import EmailMessage

msg = EmailMessage()
msg["From"] = "sender@example.test"
msg["To"] = "inbox@example.test"
msg["Subject"] = "Staging mail check"
msg.set_content("Captured by Mailpit")
with smtplib.SMTP("mailpit-smtp.mailpit.svc", 25, timeout=10) as smtp:
    smtp.send_message(msg)
```

With permission to port-forward to the Mailpit pod, run the following command
on your workstation. Open <http://127.0.0.1:8025> and look for **Staging mail
check** addressed to `inbox@example.test`. Stop the forward with Ctrl+C.

```sh
kubectl -n mailpit port-forward service/mailpit-http 8025:80
```

If SMTP times out, check the namespace label and the client's own egress
policy. To revoke a namespace's access, remove its opt-in label with
`kubectl label namespace staging mailpit-smtp-client-`.

## Retention

Messages are limited to 5 MB each. Mailpit prunes the inbox to 100 messages
and expires messages after 24 hours. The database lives on an emptyDir volume.
Replacing the pod clears the inbox and briefly interrupts SMTP during upgrades.
