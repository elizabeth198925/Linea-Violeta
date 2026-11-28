#!/usr/bin/env bash
# Prueba las migraciones de supabase/migrations en una base PostgreSQL
# temporal. Requiere psql y un servidor PostgreSQL 15+ accesible.
#   DATABASE_URL=postgres://usuario@localhost:5432/postgres scripts/test-db.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE_URL="${DATABASE_URL:-postgres://postgres@localhost:5432/postgres}"
DB="lv_test_$$"

psql "$BASE_URL" -qc "create database $DB" >/dev/null
trap 'psql "$BASE_URL" -qc "drop database if exists $DB" >/dev/null' EXIT

TEST_URL="${BASE_URL%/*}/$DB"
run() { psql "$TEST_URL" -v ON_ERROR_STOP=1 -q "$@"; }

run -f "$ROOT/supabase/tests/stub_supabase.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do
  echo "Migración: $(basename "$f")"
  run -f "$f"
done
for t in "$ROOT"/supabase/tests/test_*.sql; do
  echo "Pruebas: $(basename "$t")"
  run -o /dev/null -f "$t" 2>&1 | sed 's/^psql:[^ ]* NOTICE:  /  /'
done
