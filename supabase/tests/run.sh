#!/usr/bin/env bash
# Runs the migrations and permission tests on a throwaway local PostgreSQL.
set -euo pipefail
cd "$(dirname "$0")/.."; BIN=$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1); D=$(mktemp -d); W="$(mktemp -d)"; cp -r . "$W/s"; RUN=""
if [ "$(id -u)" = 0 ]; then chown -R postgres "$D" "$W"; RUN="runuser -u postgres --"; fi
$RUN "$BIN/initdb" -D "$D" -A trust -U postgres -E UTF8 --locale=C >/dev/null
$RUN "$BIN/pg_ctl" -D "$D" -o "-k $D -c listen_addresses=''" -l "$D/log" -w start >/dev/null
trap '$RUN "$BIN/pg_ctl" -D "$D" -m immediate stop >/dev/null; rm -rf "$D" "$W"' EXIT
q() { $RUN psql -h "$D" -U postgres -qAt -v ON_ERROR_STOP=1 "$@"; }
cd "$W/s"; q -f tests/local_stub.sql; for m in migrations/*.sql; do q -f "$m"; done
q -f seed_charts.sql; q -f seed_charts.sql
{ q -f tests/tiles.sql; q -f tests/admin.sql; } 2>&1 | grep -vE '^$' ; echo "all permission tests passed"
