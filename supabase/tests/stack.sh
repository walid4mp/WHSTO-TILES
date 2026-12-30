#!/usr/bin/env bash
# Runs a command against a throwaway server that answers like a Supabase project, on this machine only:
#   AUTH_BIN=... AUTH_MIGRATIONS=... [POSTGREST_BIN=...] supabase/tests/stack.sh <command>     ($SERVER_URL is its address)
# AUTH_BIN is the real Supabase auth server. Every key here is made up for the test.
set -euo pipefail
: "${AUTH_BIN:?}" "${AUTH_MIGRATIONS:?}"; HERE="$(cd "$(dirname "$0")/.." && pwd)"; BIN=$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1); D=$(mktemp -d); W=$(mktemp -d); RUN=""; PIDS=()
P=${STACK_PORT:-24610}; export JWT_SECRET=test-only-secret-with-more-than-32-characters PORT=$P SMTP_PORT=$((P+1)) PGURL="postgres://postgres@127.0.0.1:$((P+2))/postgres?sslmode=disable" AUTH_URL="http://127.0.0.1:$((P+3))"
if [ "$(id -u)" = 0 ]; then chown postgres "$D"; RUN="runuser -u postgres --"; fi
trap 'for x in "${PIDS[@]}"; do kill "$x" 2>/dev/null || true; done; $RUN "$BIN/pg_ctl" -D "$D" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$D" "$W"' EXIT
cd /; $RUN "$BIN/initdb" -D "$D" -A trust -U postgres -E UTF8 --locale=C >/dev/null
$RUN "$BIN/pg_ctl" -D "$D" -o "-k $D -c listen_addresses=127.0.0.1 -p $((P+2)) -c fsync=off" -l "$D/log" -w start >/dev/null || { tail -n 3 "$D/log"; exit 1; }
q() { psql "$PGURL" -qAt -v ON_ERROR_STOP=1 "$@" >/dev/null; }
q -c "create role anon; create role authenticated; create role service_role; create role authenticator login noinherit; grant anon, authenticated to authenticator; create schema auth;
  alter default privileges in schema public grant all on tables to anon, authenticated; alter default privileges in schema public grant execute on functions to anon, authenticated"
export GOTRUE_DB_DRIVER=postgres DATABASE_URL="$PGURL&search_path=auth" GOTRUE_DB_MIGRATIONS_PATH="$AUTH_MIGRATIONS" GOTRUE_API_HOST=127.0.0.1 GOTRUE_API_PORT=$((P+3)) API_EXTERNAL_URL="http://127.0.0.1:$P/auth/v1" GOTRUE_SITE_URL=http://127.0.0.1 \
  GOTRUE_JWT_SECRET=$JWT_SECRET GOTRUE_JWT_EXP=3600 GOTRUE_JWT_AUD=authenticated GOTRUE_JWT_DEFAULT_GROUP_NAME=authenticated GOTRUE_DISABLE_SIGNUP=false GOTRUE_EXTERNAL_EMAIL_ENABLED=true GOTRUE_EXTERNAL_ANONYMOUS_USERS_ENABLED=true \
  GOTRUE_MAILER_AUTOCONFIRM=${AUTOCONFIRM:-true} GOTRUE_SMTP_HOST=127.0.0.1 GOTRUE_SMTP_PORT=$SMTP_PORT GOTRUE_SMTP_ADMIN_EMAIL=test@example.com GOTRUE_SMTP_MAX_FREQUENCY=1s GOTRUE_LOG_LEVEL=warn GOTRUE_MAILER_TEMPLATES_RECOVERY="http://127.0.0.1:$P/test/recovery.html" GOTRUE_MAILER_TEMPLATES_CONFIRMATION="http://127.0.0.1:$P/test/confirmation.html" GOTRUE_MAILER_TEMPLATES_EMAIL_CHANGE="http://127.0.0.1:$P/test/confirmation.html" GOTRUE_PASSWORD_MIN_LENGTH=8 GOTRUE_REFRESH_TOKEN_ROTATION_ENABLED=true GOTRUE_SECURITY_REFRESH_TOKEN_REUSE_INTERVAL=10
"$AUTH_BIN" migrate >"$W/migrate.log" 2>&1 || { tail -5 "$W/migrate.log"; exit 1; }
q -c "grant usage on schema auth, public to anon, authenticated; grant execute on function auth.uid() to anon, authenticated"; for m in "$HERE"/migrations/*.sql "$HERE/seed_charts.sql"; do q -f "$m"; done
"$AUTH_BIN" serve >"$W/auth.log" 2>&1 & PIDS+=($!)
if [ -n "${POSTGREST_BIN:-}" ]; then
  export POSTGREST_URL="http://127.0.0.1:$((P+4))"; PGRST_DB_URI="postgres://authenticator@127.0.0.1:$((P+2))/postgres" PGRST_DB_SCHEMAS=public PGRST_DB_ANON_ROLE=anon PGRST_JWT_SECRET=$JWT_SECRET PGRST_SERVER_HOST=127.0.0.1 PGRST_SERVER_PORT=$((P+4)) "$POSTGREST_BIN" >"$W/rest.log" 2>&1 & PIDS+=($!)
fi
node "$HERE/tests/server.mjs" & PIDS+=($!)
export SERVER_URL="http://127.0.0.1:$P"
for i in $(seq 50); do curl -sf "$SERVER_URL/auth/v1/health" >/dev/null && { [ -z "${POSTGREST_URL:-}" ] || curl -s -o /dev/null "$POSTGREST_URL/"; } && break; sleep 0.2; done
cd "$HERE/.."; "$@" || { R=$?; tail -n 5 "$W/auth.log"; exit $R; }
