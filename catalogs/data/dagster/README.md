# Dagster

This is a baseline, prod-ready Dagster installation using Plural.

## User code image

The bundled example follows the Dagster chart version. To use your own image,
set both `image.repository` and `image.tag` on the deployment under
`dagster-user-deployments.deployments` in the generated
`helm/dagster/<cluster>/dagster.yaml.liquid`. Leaving the tag null makes Helm
use the chart version on each upgrade.

## Contributing

If there are any features or documentation you'd like to add to this setup, please feel free to contribute back at https://github.com/pluralsh/scaffolds.