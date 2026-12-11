# fusion-dependabot

Workflow GitHub Actions réutilisable : fusionne automatiquement une PR Dependabot (patch ou minor) quand tous ses
contrôles sont verts, puis relance la CI de la branche par défaut. Règles détaillées en tête du workflow.

```yaml
# .github/workflows/fusion-dependances.yml du dépôt appelant
name: fusion-dependances
on:
  workflow_run:
    workflows: [CI]
    types: [completed]
permissions:
  contents: write
  pull-requests: write
  actions: write
  checks: read
  statuses: read
jobs:
  fusion:
    if: github.event.workflow_run.conclusion == 'success' && github.event.workflow_run.event == 'pull_request' && startsWith(github.event.workflow_run.head_branch, 'dependabot/')
    uses: Christ-Roy/fusion-dependabot/.github/workflows/fusion-dependances.yml@main
    with:
      ci_workflow: ci.yml
      runs_on: '["self-hosted"]'
```

Le runner doit avoir `gh`, `jq` et `python3`.
