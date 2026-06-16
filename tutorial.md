# Neon Preview Branch Monorepo Tutorial

This tutorial documents how to reproduce the current monorepo scaffold, GitHub Actions workflows, Neon projects, Neon branches, GitHub repository secrets/variables, and verification steps.

It is written for both humans and agents. Commands assume macOS or Linux shell, `zsh`/`bash`, and repository root as the working directory.

## Current Result

Repository:

```text
git@github.com:ezhang7423/monorepo-example.git
```

Neon organization:

```text
Isara Laboratories
org-ancient-lake-70475783
```

Neon projects created:

```text
monorepo-example-api  lively-base-12529159
monorepo-example-web  aged-tree-38949795
```

Persistent Neon branches created so the dashboard visibly shows branch setup:

```text
monorepo-example-api  api-pr-setup
monorepo-example-web  web-pr-setup
```

GitHub repository config set:

```text
Secret:
  NEON_API_KEY

Variables:
  NEON_PROJECT_ID_API=lively-base-12529159
  NEON_PROJECT_ID_WEB=aged-tree-38949795
```

GitHub workflows created:

```text
.github/workflows/neon-api-preview.yml
.github/workflows/neon-web-preview.yml
.github/workflows/neon-smoke-test.yml
```

Smoke test run that proved the full loop:

```text
https://github.com/ezhang7423/monorepo-example/actions/runs/27654634985
```

That run created temporary Neon branches, ran migrations, and deleted the temporary branches.

## Tooling Prerequisites

Install or verify these tools:

```sh
command -v git
command -v gh
command -v neonctl
command -v jq
command -v psql
command -v npm
```

Optional but recommended:

```sh
command -v actionlint
```

Verify versions:

```sh
gh --version
neonctl --version
psql --version
npm --version
```

This setup used:

```text
neonctl 2.26.6
```

Authenticate GitHub CLI:

```sh
gh auth status
```

If needed:

```sh
gh auth login
```

## Secret Source

For this environment, check `~/.secrets` first.

The Neon API key was stored here:

```text
~/.secrets/neon-api-key
```

Do not print the key. Validate only shape or access:

```sh
wc -c < ~/.secrets/neon-api-key
neonctl me --api-key "$(tr -d '\n' < ~/.secrets/neon-api-key)" -o json
```

The local `.env` file can also contain:

```text
NEON_API_KEY=<secret>
```

Keep `.env` ignored by git.

## Repository Scaffold

Create these files from an empty repository.

```text
.env.example
.gitignore
README.md
package.json
package-lock.json
scripts/run-psql-migrations.sh
packages/db-api/package.json
packages/db-api/migrations/0001_init.sql
packages/db-web/package.json
packages/db-web/migrations/0001_init.sql
.github/workflows/neon-api-preview.yml
.github/workflows/neon-web-preview.yml
.github/workflows/neon-smoke-test.yml
```

Root `package.json`:

```json
{
  "name": "neon-psql-monorepo",
  "private": true,
  "workspaces": [
    "packages/*"
  ],
  "scripts": {
    "db:migrate:api": "npm --workspace @repo/db-api run migrate",
    "db:migrate:web": "npm --workspace @repo/db-web run migrate",
    "db:migrate:all": "npm run db:migrate:api && npm run db:migrate:web"
  }
}
```

Generate lockfile:

```sh
npm install --package-lock-only
```

Migration runner:

```sh
mkdir -p scripts
```

`scripts/run-psql-migrations.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <migrations-dir>" >&2
  exit 2
fi

if [[ -z "${DATABASE_URL:-}" ]]; then
  echo "DATABASE_URL is required" >&2
  exit 2
fi

migrations_dir="$1"

if [[ ! -d "$migrations_dir" ]]; then
  echo "Migrations directory not found: $migrations_dir" >&2
  exit 2
fi

shopt -s nullglob
migrations=("$migrations_dir"/*.sql)

if [[ ${#migrations[@]} -eq 0 ]]; then
  echo "No migrations found in $migrations_dir"
  exit 0
fi

for migration in "${migrations[@]}"; do
  echo "Applying $migration"
  psql "$DATABASE_URL" --set ON_ERROR_STOP=1 --file "$migration"
done
```

Make it executable:

```sh
chmod +x scripts/run-psql-migrations.sh
```

API package:

```sh
mkdir -p packages/db-api/migrations
```

`packages/db-api/package.json`:

```json
{
  "name": "@repo/db-api",
  "private": true,
  "scripts": {
    "migrate": "../../scripts/run-psql-migrations.sh migrations"
  }
}
```

`packages/db-api/migrations/0001_init.sql`:

```sql
CREATE TABLE IF NOT EXISTS api_health_checks (
  id bigserial PRIMARY KEY,
  status text NOT NULL DEFAULT 'ok',
  checked_at timestamptz NOT NULL DEFAULT now()
);
```

Web package:

```sh
mkdir -p packages/db-web/migrations
```

`packages/db-web/package.json`:

```json
{
  "name": "@repo/db-web",
  "private": true,
  "scripts": {
    "migrate": "../../scripts/run-psql-migrations.sh migrations"
  }
}
```

`packages/db-web/migrations/0001_init.sql`:

```sql
CREATE TABLE IF NOT EXISTS web_health_checks (
  id bigserial PRIMARY KEY,
  status text NOT NULL DEFAULT 'ok',
  checked_at timestamptz NOT NULL DEFAULT now()
);
```

`.gitignore`:

```gitignore
.env
.env.*
!.env.example

node_modules/
dist/
coverage/
.DS_Store
```

`.env.example`:

```text
DATABASE_URL=postgresql://user:password@host/dbname?sslmode=require
```

## GitHub Actions Workflows

Create workflow directory:

```sh
mkdir -p .github/workflows
```

API preview workflow:

```yaml
name: Neon Preview DB - API

on:
  pull_request:
    types: [opened, reopened, synchronize, closed]
    paths:
      - "packages/db-api/**"
      - "package.json"
      - "package-lock.json"
      - "scripts/run-psql-migrations.sh"
      - ".github/workflows/neon-api-preview.yml"

concurrency:
  group: neon-api-${{ github.event.pull_request.number }}
  cancel-in-progress: true

permissions:
  contents: read

jobs:
  neon_api_preview:
    name: API Neon preview
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        if: github.event.action != 'closed'
        uses: actions/checkout@v4

      - name: Create Neon branch
        if: github.event.action != 'closed'
        id: create_branch
        uses: neondatabase/create-branch-action@v6
        with:
          project_id: ${{ vars.NEON_PROJECT_ID_API }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch_name: api-pr-${{ github.event.pull_request.number }}

      - name: Install psql
        if: github.event.action != 'closed'
        run: |
          sudo apt-get update
          sudo apt-get install --yes postgresql-client

      - name: Run API migrations
        if: github.event.action != 'closed'
        run: npm run db:migrate:api
        env:
          DATABASE_URL: ${{ steps.create_branch.outputs.db_url }}

      - name: Delete Neon branch
        if: github.event.action == 'closed'
        uses: neondatabase/delete-branch-action@v3
        with:
          project_id: ${{ vars.NEON_PROJECT_ID_API }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch: api-pr-${{ github.event.pull_request.number }}
```

Web preview workflow:

```yaml
name: Neon Preview DB - Web

on:
  pull_request:
    types: [opened, reopened, synchronize, closed]
    paths:
      - "packages/db-web/**"
      - "package.json"
      - "package-lock.json"
      - "scripts/run-psql-migrations.sh"
      - ".github/workflows/neon-web-preview.yml"

concurrency:
  group: neon-web-${{ github.event.pull_request.number }}
  cancel-in-progress: true

permissions:
  contents: read

jobs:
  neon_web_preview:
    name: Web Neon preview
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        if: github.event.action != 'closed'
        uses: actions/checkout@v4

      - name: Create Neon branch
        if: github.event.action != 'closed'
        id: create_branch
        uses: neondatabase/create-branch-action@v6
        with:
          project_id: ${{ vars.NEON_PROJECT_ID_WEB }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch_name: web-pr-${{ github.event.pull_request.number }}

      - name: Install psql
        if: github.event.action != 'closed'
        run: |
          sudo apt-get update
          sudo apt-get install --yes postgresql-client

      - name: Run Web migrations
        if: github.event.action != 'closed'
        run: npm run db:migrate:web
        env:
          DATABASE_URL: ${{ steps.create_branch.outputs.db_url }}

      - name: Delete Neon branch
        if: github.event.action == 'closed'
        uses: neondatabase/delete-branch-action@v3
        with:
          project_id: ${{ vars.NEON_PROJECT_ID_WEB }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch: web-pr-${{ github.event.pull_request.number }}
```

Smoke test workflow:

```yaml
name: Neon Smoke Test

on:
  workflow_dispatch:

concurrency:
  group: neon-smoke-test
  cancel-in-progress: false

permissions:
  contents: read

jobs:
  smoke_api:
    name: API Neon smoke test
    runs-on: ubuntu-latest
    env:
      NEON_PROJECT_ID: ${{ vars.NEON_PROJECT_ID_API }}
      BRANCH_NAME: smoke-api-${{ github.run_id }}

    steps:
      - name: Check config
        run: |
          test -n "$NEON_PROJECT_ID" || {
            echo "Missing repository variable: NEON_PROJECT_ID_API" >&2
            exit 1
          }

      - name: Checkout
        uses: actions/checkout@v4

      - name: Create Neon branch
        id: create_branch
        uses: neondatabase/create-branch-action@v6
        with:
          project_id: ${{ env.NEON_PROJECT_ID }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch_name: ${{ env.BRANCH_NAME }}

      - name: Install psql
        run: |
          sudo apt-get update
          sudo apt-get install --yes postgresql-client

      - name: Run API migrations
        run: npm run db:migrate:api
        env:
          DATABASE_URL: ${{ steps.create_branch.outputs.db_url }}

      - name: Delete Neon branch
        if: always() && steps.create_branch.outputs.branch_id != ''
        uses: neondatabase/delete-branch-action@v3
        with:
          project_id: ${{ env.NEON_PROJECT_ID }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch: ${{ env.BRANCH_NAME }}

  smoke_web:
    name: Web Neon smoke test
    runs-on: ubuntu-latest
    env:
      NEON_PROJECT_ID: ${{ vars.NEON_PROJECT_ID_WEB }}
      BRANCH_NAME: smoke-web-${{ github.run_id }}

    steps:
      - name: Check config
        run: |
          test -n "$NEON_PROJECT_ID" || {
            echo "Missing repository variable: NEON_PROJECT_ID_WEB" >&2
            exit 1
          }

      - name: Checkout
        uses: actions/checkout@v4

      - name: Create Neon branch
        id: create_branch
        uses: neondatabase/create-branch-action@v6
        with:
          project_id: ${{ env.NEON_PROJECT_ID }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch_name: ${{ env.BRANCH_NAME }}

      - name: Install psql
        run: |
          sudo apt-get update
          sudo apt-get install --yes postgresql-client

      - name: Run Web migrations
        run: npm run db:migrate:web
        env:
          DATABASE_URL: ${{ steps.create_branch.outputs.db_url }}

      - name: Delete Neon branch
        if: always() && steps.create_branch.outputs.branch_id != ''
        uses: neondatabase/delete-branch-action@v3
        with:
          project_id: ${{ env.NEON_PROJECT_ID }}
          api_key: ${{ secrets.NEON_API_KEY }}
          branch: ${{ env.BRANCH_NAME }}
```

## Create Neon Projects With `neonctl`

Set helper variables:

```sh
export NEON_API_KEY="$(tr -d '\n' < ~/.secrets/neon-api-key)"
export NEON_ORG_ID="org-ancient-lake-70475783"
```

Verify account:

```sh
neonctl me --api-key "$NEON_API_KEY" -o json
```

List organizations:

```sh
neonctl orgs list --api-key "$NEON_API_KEY" -o json
```

List existing projects:

```sh
neonctl projects list \
  --org-id "$NEON_ORG_ID" \
  --api-key "$NEON_API_KEY" \
  -o json
```

Create API project:

```sh
neonctl projects create \
  --name monorepo-example-api \
  --org-id "$NEON_ORG_ID" \
  --region-id aws-us-east-1 \
  --api-key "$NEON_API_KEY" \
  -o json
```

Result from this setup:

```text
lively-base-12529159  monorepo-example-api
```

Create web project:

```sh
neonctl projects create \
  --name monorepo-example-web \
  --org-id "$NEON_ORG_ID" \
  --region-id aws-us-east-1 \
  --api-key "$NEON_API_KEY" \
  -o json
```

Result from this setup:

```text
aged-tree-38949795  monorepo-example-web
```

Persist IDs for later commands:

```sh
export NEON_PROJECT_ID_API="lively-base-12529159"
export NEON_PROJECT_ID_WEB="aged-tree-38949795"
```

## Create Visible Setup Branches

The PR workflows create/delete PR branches automatically. To prove dashboard visibility immediately, create one persistent branch per project.

API setup branch:

```sh
neonctl branches create \
  --project-id "$NEON_PROJECT_ID_API" \
  --name api-pr-setup \
  --api-key "$NEON_API_KEY" \
  -o json
```

Result from this setup:

```text
br-icy-band-athb2u86  api-pr-setup
```

Web setup branch:

```sh
neonctl branches create \
  --project-id "$NEON_PROJECT_ID_WEB" \
  --name web-pr-setup \
  --api-key "$NEON_API_KEY" \
  -o json
```

Result from this setup:

```text
br-royal-truth-ah1rjmat  web-pr-setup
```

Verify branches:

```sh
neonctl branches list \
  --project-id "$NEON_PROJECT_ID_API" \
  --api-key "$NEON_API_KEY" \
  -o json | jq -r '.[] | [.id, .name] | @tsv'

neonctl branches list \
  --project-id "$NEON_PROJECT_ID_WEB" \
  --api-key "$NEON_API_KEY" \
  -o json | jq -r '.[] | [.id, .name] | @tsv'
```

Expected current shape:

```text
API:
br-icy-band-athb2u86              api-pr-setup
br-withered-butterfly-atogyajr    main

Web:
br-royal-truth-ah1rjmat           web-pr-setup
br-noisy-wave-ah5bfejl            main
```

## Run Migrations Against Setup Branches

Get API branch connection string:

```sh
API_DATABASE_URL="$(
  neonctl connection-string api-pr-setup \
    --project-id "$NEON_PROJECT_ID_API" \
    --api-key "$NEON_API_KEY" \
    --ssl require
)"
```

Run API migration:

```sh
DATABASE_URL="$API_DATABASE_URL" npm run db:migrate:api
```

Verify table exists:

```sh
psql "$API_DATABASE_URL" \
  --set ON_ERROR_STOP=1 \
  --tuples-only \
  --no-align \
  -c "SELECT to_regclass('public.api_health_checks') IS NOT NULL;"
```

Expected output:

```text
t
```

Get web branch connection string:

```sh
WEB_DATABASE_URL="$(
  neonctl connection-string web-pr-setup \
    --project-id "$NEON_PROJECT_ID_WEB" \
    --api-key "$NEON_API_KEY" \
    --ssl require
)"
```

Run web migration:

```sh
DATABASE_URL="$WEB_DATABASE_URL" npm run db:migrate:web
```

Verify table exists:

```sh
psql "$WEB_DATABASE_URL" \
  --set ON_ERROR_STOP=1 \
  --tuples-only \
  --no-align \
  -c "SELECT to_regclass('public.web_health_checks') IS NOT NULL;"
```

Expected output:

```text
t
```

## Configure GitHub Repository

Set secret:

```sh
gh secret set NEON_API_KEY \
  --repo ezhang7423/monorepo-example \
  < ~/.secrets/neon-api-key
```

Set variables:

```sh
gh variable set NEON_PROJECT_ID_API \
  --repo ezhang7423/monorepo-example \
  --body "$NEON_PROJECT_ID_API"

gh variable set NEON_PROJECT_ID_WEB \
  --repo ezhang7423/monorepo-example \
  --body "$NEON_PROJECT_ID_WEB"
```

Verify config exists:

```sh
gh secret list --repo ezhang7423/monorepo-example
gh variable list --repo ezhang7423/monorepo-example
```

Expected:

```text
NEON_API_KEY
NEON_PROJECT_ID_API  lively-base-12529159
NEON_PROJECT_ID_WEB  aged-tree-38949795
```

GitHub secrets cannot be read back. `gh secret list` only confirms name and update time.

## Commit And Push Workflows

Workflows cannot run from GitHub until committed and pushed.

```sh
git add .env.example .github .gitignore README.md tutorial.md package-lock.json package.json packages scripts
git commit -m "Add Neon monorepo preview workflows"
git push -u origin main
```

If commit already exists, commit only new doc changes:

```sh
git add tutorial.md
git commit -m "Document Neon monorepo setup"
git push
```

Verify workflows are registered:

```sh
gh workflow list --repo ezhang7423/monorepo-example
```

Expected:

```text
Neon Preview DB - API
Neon Smoke Test
Neon Preview DB - Web
```

## Run End-To-End Smoke Test In GitHub Actions

Dispatch workflow:

```sh
gh workflow run neon-smoke-test.yml \
  --repo ezhang7423/monorepo-example \
  --ref main
```

Watch run:

```sh
gh run watch --repo ezhang7423/monorepo-example --exit-status
```

Or watch specific run:

```sh
gh run watch <run_id> \
  --repo ezhang7423/monorepo-example \
  --exit-status
```

Inspect run:

```sh
gh run view <run_id> \
  --repo ezhang7423/monorepo-example \
  --json status,conclusion,url,workflowName,jobs
```

Successful smoke test must show:

```text
API Neon smoke test:
  Create Neon branch
  Install psql
  Run API migrations
  Delete Neon branch

Web Neon smoke test:
  Create Neon branch
  Install psql
  Run Web migrations
  Delete Neon branch
```

The smoke test uses temporary branch names:

```text
smoke-api-<github.run_id>
smoke-web-<github.run_id>
```

Those smoke branches should be deleted at the end. The persistent setup branches remain:

```text
api-pr-setup
web-pr-setup
```

## Test PR Branch Creation

Create a branch:

```sh
git checkout -b test-api-neon-preview
```

Modify an API migration file or add a new one under:

```text
packages/db-api/migrations/
```

Commit and push:

```sh
git add packages/db-api
git commit -m "Test API Neon preview"
git push -u origin test-api-neon-preview
```

Open PR:

```sh
gh pr create \
  --repo ezhang7423/monorepo-example \
  --base main \
  --head test-api-neon-preview \
  --title "Test API Neon preview" \
  --body "Tests Neon API preview branch workflow."
```

Expected API branch:

```text
api-pr-<PR number>
```

Close PR after test:

```sh
gh pr close <PR number> --repo ezhang7423/monorepo-example
```

The close event should delete:

```text
api-pr-<PR number>
```

Repeat equivalent flow for `packages/db-web/**` to create:

```text
web-pr-<PR number>
```

## Validation Commands

Run local validation before finalizing changes:

```sh
actionlint \
  .github/workflows/neon-api-preview.yml \
  .github/workflows/neon-web-preview.yml \
  .github/workflows/neon-smoke-test.yml
```

If `actionlint` is unavailable, at least parse YAML:

```sh
ruby -e 'require "yaml"; ARGV.each { |f| YAML.load_file(f); puts "#{f}: ok" }' \
  .github/workflows/neon-api-preview.yml \
  .github/workflows/neon-web-preview.yml \
  .github/workflows/neon-smoke-test.yml
```

Check shell syntax:

```sh
bash -n scripts/run-psql-migrations.sh
```

Check npm workspace scripts:

```sh
npm run
npm run --workspace @repo/db-api
npm run --workspace @repo/db-web
```

Smoke empty migration directory handling:

```sh
tmpdir="$(mktemp -d)"
DATABASE_URL=postgresql://example ./scripts/run-psql-migrations.sh "$tmpdir"
rmdir "$tmpdir"
```

Expected:

```text
No migrations found in <tmpdir>
```

Verify GitHub config:

```sh
gh secret list --repo ezhang7423/monorepo-example
gh variable list --repo ezhang7423/monorepo-example
gh workflow list --repo ezhang7423/monorepo-example
```

Verify Neon state:

```sh
neonctl projects list \
  --org-id "$NEON_ORG_ID" \
  --api-key "$NEON_API_KEY" \
  -o json | jq -r '.[] | select(.name | startswith("monorepo-example")) | [.id, .name, .region_id] | @tsv'

neonctl branches list \
  --project-id "$NEON_PROJECT_ID_API" \
  --api-key "$NEON_API_KEY" \
  -o json | jq -r '.[] | [.id, .name] | @tsv'

neonctl branches list \
  --project-id "$NEON_PROJECT_ID_WEB" \
  --api-key "$NEON_API_KEY" \
  -o json | jq -r '.[] | [.id, .name] | @tsv'
```

## Add Another Neon Project

Copy package:

```sh
mkdir -p packages/db-admin/migrations
```

Add `packages/db-admin/package.json`:

```json
{
  "name": "@repo/db-admin",
  "private": true,
  "scripts": {
    "migrate": "../../scripts/run-psql-migrations.sh migrations"
  }
}
```

Add migration files under:

```text
packages/db-admin/migrations/
```

Add root script:

```json
"db:migrate:admin": "npm --workspace @repo/db-admin run migrate"
```

Create Neon project:

```sh
neonctl projects create \
  --name monorepo-example-admin \
  --org-id "$NEON_ORG_ID" \
  --region-id aws-us-east-1 \
  --api-key "$NEON_API_KEY" \
  -o json
```

Set GitHub variable:

```sh
gh variable set NEON_PROJECT_ID_ADMIN \
  --repo ezhang7423/monorepo-example \
  --body "<new_project_id>"
```

Copy one workflow and change:

```text
workflow filename
workflow name
paths
concurrency group
job id/name
project_id variable
branch_name prefix
migration command
delete branch name
```

Example branch prefix:

```text
admin-pr-${{ github.event.pull_request.number }}
```

## Cleanup Commands

Delete setup branches if they are no longer needed:

```sh
neonctl branches delete api-pr-setup \
  --project-id "$NEON_PROJECT_ID_API" \
  --api-key "$NEON_API_KEY"

neonctl branches delete web-pr-setup \
  --project-id "$NEON_PROJECT_ID_WEB" \
  --api-key "$NEON_API_KEY"
```

Delete projects only when you truly want to remove them:

```sh
neonctl projects delete "$NEON_PROJECT_ID_API" --api-key "$NEON_API_KEY"
neonctl projects delete "$NEON_PROJECT_ID_WEB" --api-key "$NEON_API_KEY"
```

Project deletion is destructive. Confirm dashboard state before deleting.

## Pitfalls

- `neonctl projects list` can prompt for an organization if multiple contexts exist. Use `--org-id "$NEON_ORG_ID"` for noninteractive scripts and agents.
- Neon personal API keys may require `org_id` for project listing. `neonctl orgs list --api-key "$NEON_API_KEY" -o json` finds usable org IDs.
- Organization API keys and personal API keys do not behave identically. Personal keys may need explicit org IDs. Project-scoped organization keys may not list or manage unrelated projects.
- Do not print API keys or full connection strings in logs. Mask or avoid output. GitHub masks secrets, but local terminal does not.
- `gh secret list` confirms only secret names and update times. GitHub secrets cannot be read back.
- `neonctl connection-string -o json` may still output a plain PostgreSQL URI. Treat output as a string unless verified otherwise.
- Avoid using `path` as a zsh variable name. It can shadow command lookup behavior in zsh. Use names like `endpoint` instead.
- Workflows must be committed and pushed before `gh workflow run` can find them.
- `workflow_dispatch` smoke tests only appear after the workflow exists on the target branch.
- PR workflows are path-scoped. Touching unrelated files will not create Neon preview branches.
- If these workflows become required checks, `paths:` can cause skipped workflows to remain pending and block merges. Required checks are safer with always-running workflows that no-op internally when paths do not match.
- GitHub Actions secrets are not available to workflows from untrusted forks in the same way as same-repo branches. PRs from forks may fail or skip Neon work unless repo settings and workflow strategy account for that.
- Same repository connected through Neon GitHub integration to multiple Neon projects is not supported. For multiple projects in one repo, use manual GitHub variables/secrets like this tutorial.
- Branch name collisions matter. `api-pr-setup`, `web-pr-setup`, `api-pr-<number>`, and `web-pr-<number>` must be unique inside each Neon project. Prefix each app/project.
- `neondatabase/create-branch-action@v6` can reuse an existing branch if the name already exists. That can hide stale schema/data if you expected a fresh branch.
- Delete workflow uses branch name. If branch prefix changes in create workflow but not delete workflow, cleanup will miss old branches.
- `delete-branch-action@v3` needs `branch` or `branch_id`; `branch` accepts name or ID and is preferred.
- Smoke workflow intentionally deletes its temporary branches. If you want branches visible after smoke, remove or disable the delete step, or create persistent setup branches with `neonctl`.
- Persistent setup branches consume branch quota/storage/activity until deleted.
- Free Neon plan limits can block project or branch creation. Check plan/quota if project creation fails.
- `psql` must be installed locally for local migration tests. GitHub runner installs `postgresql-client`.
- Migration runner applies `*.sql` files in shell glob order. Use numeric prefixes such as `0001_`, `0002_`.
- Migration runner is not a migration history tool. `CREATE TABLE IF NOT EXISTS` is safe for this demo, but real migrations should use a migration framework or idempotent SQL strategy.
- `DATABASE_URL` is required. The runner exits with code `2` if missing.
- The workflow uses `steps.create_branch.outputs.db_url`, not `db_url_pooled`. Use pooled URLs only if app/test workload needs pooling and migration tool supports it.
- If you specify a custom Neon `role` in workflow, that role must already exist or branch creation/action output can fail.
- Default database is `neondb`; default role is normally `neondb_owner`. Keep workflow/database assumptions aligned with project defaults.
- Region is set to `aws-us-east-1` in this tutorial. Choose a different region intentionally; changing later means creating new projects or accepting latency differences.
- GitHub `permissions: contents: read` is enough for checkout and Neon actions here. Add permissions only when new steps require them.
- `concurrency.cancel-in-progress: true` on PR workflows cancels older runs for the same PR. This is usually correct, but long migrations can be interrupted by pushes.
- Smoke workflow uses `cancel-in-progress: false` so two manual smoke runs can overlap. Avoid dispatching many runs at once.
- If `actionlint` is unavailable, YAML parse still catches syntax but not all GitHub expression issues.
- Local `.env` is ignored. Do not force-add it.
- When adding another package, update both root `package.json` scripts and workflow path filters.
- If a PR touches both API and web packages, both workflows run and create two Neon branches, one in each project.
- Closing a PR triggers deletion only if GitHub receives the `closed` action and the workflow file still exists on the base branch.
- If a branch deletion fails after a failed migration, inspect Neon dashboard and delete stale `api-pr-*`, `web-pr-*`, or `smoke-*` branches manually.
- If `gh workflow run` succeeds but no run appears, verify `--ref main`, workflow filename, Actions enabled state, and `gh workflow list`.
- If Neon dashboard does not immediately show a branch, refresh after a few seconds and verify with `neonctl branches list`.
