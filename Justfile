test:
  # Contract contexts bypass the form. A prefilled version would mask the cloud defaults.
  yq -e '.spec.configuration[] | select(.name == "version") | (.optional == true and (has("default") | not))' setup/catalogs/infra/cluster-fleet-setup.yaml
  plural pr contracts --file test/contracts.yaml --validate
