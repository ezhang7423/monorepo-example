# Neon PSQL Monorepo

Minimal npm workspace scaffold for multiple Neon PostgreSQL projects. Each database package owns its migrations, and each GitHub Actions workflow creates/deletes a Neon branch for matching pull requests.

## Layout

```text
packages/
  db-api/
    migrations/
  db-web/
    migrations/
scripts/
  run-psql-migrations.sh
.github/workflows/
  neon-api-preview.yml
  neon-web-preview.yml
```

## GitHub Configuration

Add these repository secrets/variables under **Settings > Secrets and variables > Actions**:

```text
Secret:
  NEON_API_KEY

Variables:
  NEON_PROJECT_ID_API
  NEON_PROJECT_ID_WEB
```

Use separate `NEON_API_KEY_API` / `NEON_API_KEY_WEB` secrets if you want project-scoped API keys instead of one shared organization key. Update the workflow `api_key` references to match.

## Smoke Test

After the workflows are committed to GitHub and the repository variables are set, run:

```sh
gh workflow run neon-smoke-test.yml --repo ezhang7423/monorepo-example
gh run watch --repo ezhang7423/monorepo-example
```

The smoke test creates temporary branches named `smoke-api-<run_id>` and `smoke-web-<run_id>`, runs the sample migrations against them, and deletes both branches.

## Pull Request Branching

Each workflow is path-scoped:

- `neon-api-preview.yml` runs when `packages/db-api/**`, root package metadata, the shared migration runner, or the workflow changes.
- `neon-web-preview.yml` runs when `packages/db-web/**`, root package metadata, the shared migration runner, or the workflow changes.

On PR open/reopen/synchronize, the workflow creates a Neon branch named:

```text
api-pr-<number>
web-pr-<number>
```

On PR close, the matching branch is deleted.

If these workflows become required GitHub checks, consider removing `paths:` and doing path detection inside the job instead. GitHub can leave path-skipped required workflows pending, which blocks merges.

## Local Migrations

Install `psql`, set `DATABASE_URL`, then run:

```sh
npm run db:migrate:api
npm run db:migrate:web
npm run db:migrate:all
```

To add another Neon project, copy one `packages/db-*` package and one `.github/workflows/neon-*-preview.yml` workflow, then add a new `NEON_PROJECT_ID_*` repository variable.
