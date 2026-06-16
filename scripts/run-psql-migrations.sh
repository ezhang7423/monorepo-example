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
