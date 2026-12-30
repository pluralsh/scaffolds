# MLflow on AWS

This scaffold installs the MLflow 3 tracking server with the
[Community Charts chart](https://github.com/community-charts/helm-charts/tree/main/charts/mlflow).
Plural's OAuth proxy serves the configured hostname. The server uses the
stack's PostgreSQL database for metadata and proxies artifacts to the S3
bucket in the selected region. Clients do not need S3 credentials.

## Verify a new installation

After the stack and services reconcile, sign in at the configured hostname.
Log a run with a small artifact, then read the artifact back through the
tracking server. Existing in-cluster clients can still use
`http://mlflow-tracking:80`.

## Existing Bitnami installations

This template targets new installations. It does not migrate an existing
database or volume. Before changing charts, back up PostgreSQL and any files
on the old tracking PVC. Test the [MLflow database upgrade](https://mlflow.org/docs/latest/self-hosting/architecture/backend-store/)
on a copy and check that previous runs and artifacts are readable. The
new chart does not create the idle Bitnami run pod or its tracking PVC.
