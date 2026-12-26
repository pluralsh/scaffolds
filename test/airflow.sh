#!/usr/bin/env bash
# Run from the repository root with the same Plural CLI used by 'just test'.
# Generate real catalog outputs in a scratch directory, without provisioning AWS.
set -euo pipefail
tmp=$(mktemp -d "${TMPDIR:-/tmp}/airflow.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
cp setup/catalogs/data/airflow.yaml "$tmp/automation.yaml"
cp -R catalogs/data/airflow "$tmp/catalog"
cd "$tmp"
cat > contracts.yaml <<'EOF'
apiVersion: platform.plural.sh/v1alpha1
kind: PrContracts
metadata:
  name: airflow
spec:
  workdir: output
  templates:
    from: catalog
    to: output/catalog
  automations:
  - file: ../automation.yaml
    context: ../context.yaml
    externalDir: ../catalog
EOF

render() {
  cat > context.yaml <<EOF
cluster: $1
cloud: aws
bucket: airflow-test-logs
hostname: $1.example.invalid
EOF
  if [[ -n "$2" ]]; then
    echo "metadataDatabase: $2" >> context.yaml
  fi
  plural pr contracts --file contracts.yaml
}

render existing bundled
render fresh rds
bundled=output/helm/airflow/existing/airflow.yaml.liquid
managed=output/helm/airflow/fresh/airflow.yaml.liquid
grep -qx 'web:' "$bundled"
if grep -Eq 'externalDatabase:|postgresql:|postgres_password' "$bundled"; then
  echo "Unexpected database override in bundled mode" >&2
  exit 1
fi
grep -qx 'externalDatabase:' "$managed"
grep -A1 '^postgresql:$' "$managed" | grep -qx '  enabled: false'
grep -Fq 'host: {{ host | quote }}' "$managed"
grep -Fq 'password: {{ password | quote }}' "$managed"
cp "$managed" original
for invalid in '' typo; do
  if render fresh "$invalid" > log 2>&1; then
    echo "Accepted an invalid database choice" >&2
    exit 1
  fi
  grep -q metadataDatabase log
  cmp original "$managed"
done
