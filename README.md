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

## Action `image` : construire, contrôler et publier une image

Une seule suite pour toutes les apps : buildah, étape de test facultative, Trivy bloquant, essai dans l'image, publication avec reprises. Détail des entrées : [`image/action.yml`](image/action.yml).

```yaml
  image:
    runs-on: [self-hosted, veridian-jit-build]
    permissions: { contents: read, packages: write }
    steps:
      - uses: actions/checkout@v7
      - uses: Christ-Roy/fusion-dependabot/image@main
        with:
          image: ghcr.io/compte/app
          tag: v1.2.3
          mot_de_passe: ${{ secrets.GITHUB_TOKEN }}
```
