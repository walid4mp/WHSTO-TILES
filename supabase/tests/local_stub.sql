-- Just enough of Supabase to run the migration on a plain PostgreSQL.
create role anon; create role authenticated; create schema auth; create schema extensions; grant usage on schema auth, public, extensions to anon, authenticated;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant execute on functions to anon, authenticated;
