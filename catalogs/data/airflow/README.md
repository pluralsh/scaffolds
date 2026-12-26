# Plural Airflow

This catalog configures Airflow on AWS with S3 task logs and Plural OIDC.

## Choose a metadata database

The AWS stack provisions RDS in both modes. Set `metadataDatabase` each
time you generate the catalog. A missing or unknown choice stops generation
so a rerun cannot silently switch databases. For scripts that used the
previous unmodified catalog, add `metadataDatabase: bundled` to the context.

- Select `bundled` to keep the PostgreSQL instance included with the chart.
- Select `rds` for a fresh installation to use the stack's PostgreSQL
  endpoint and password. This disables the bundled PostgreSQL instance.
  Rendering stops if either stack output is missing or blank.

Before regenerating an existing deployment, check the current database and
keep the same selection. Changing the selection can remove the bundled
PostgreSQL workload. It does not copy data. Back up the source, migrate and
verify the metadata, and review the generated values before switching.
Retain any custom database settings in your infrastructure repository.

## Managing DAGs

After a lot of experience with airflow server mangement, we believe the best way to manage dag code is to bake them into your own docker image and use a containerized release workflow. There's a number of reasons for it, but the truth is airflow's monolithic comingled user and server code is brittle and its the best way to avoid serious issues due to dag code releases.

To do this, you simply need to extend the the `airflow.image.*` yaml block of the helm values file we generate for you at `helm/airflow/**`, eg:

```yaml
airflow:
  image:
    repository: apache/airflow # extend and customize this image with your own airflow build to import dags
    tag: 2.8.4-python3.9 # your customized tag
```


All you need to do is define your own dockerfile, eg:

```docker
FROM apache/airflow:2.8.4-python3.9


RUN pip install ... # your dependencies
COPY ... # your dags code
```

## Contributing

If there are any features or documentation you'd like to add to this setup, please feel free to contribute back at https://github.com/pluralsh/scaffolds 
