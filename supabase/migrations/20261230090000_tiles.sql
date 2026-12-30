-- WHSTO TILES: accounts, cloud saves, friends and rankings.
-- Every object starts with tiles_, so this can live in its own project or beside another app.
-- Clients have no access to the tables at all: everything goes through the checked functions below.

create table public.tiles_config (one boolean primary key default true check (one), own_users boolean not null default true);
comment on column public.tiles_config.own_users is 'false when auth.users is shared with another app: deleting a game account then keeps the login';
insert into public.tiles_config default values;

create table public.tiles_profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null default '' check (char_length(name) <= 16),
  avatar text not null default 'av_star' check (avatar ~ '^[a-z0-9_]{1,32}$'),
  country text check (country ~ '^[A-Z]{2}$'),
  friend_code text not null unique default upper(substr(md5(gen_random_uuid()::text), 1, 8)),
  points bigint not null default 0,
  points_at timestamptz not null default now(),
  banned boolean not null default false,
  created_at timestamptz not null default now()
);
create index tiles_profiles_points on public.tiles_profiles (points desc, points_at) where points > 0 and not banned;
create table public.tiles_saves (
  user_id uuid primary key references public.tiles_profiles on delete cascade,
  rev integer not null default 1,
  data jsonb not null check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 200000),
  updated_at timestamptz not null default now()
);
create table public.tiles_friends (
  requester uuid not null references public.tiles_profiles on delete cascade,
  addressee uuid not null references public.tiles_profiles on delete cascade,
  accepted boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (requester, addressee), check (requester <> addressee)
);
create unique index tiles_friends_pair on public.tiles_friends (least(requester, addressee), greatest(requester, addressee));
create index tiles_friends_addressee on public.tiles_friends (addressee);
create table public.tiles_charts (  -- filled by seed_charts.sql: what a lap of each song holds
  song text not null, difficulty text not null check (difficulty in ('beginner', 'medium', 'advanced', 'expert')),
  notes integer not null check (notes > 0), last_at real not null check (last_at > 0),
  holds real not null default 0 check (holds between 0 and 1),  -- share of the points that comes from holding, which timing does not touch
  primary key (song, difficulty)
);
create table public.tiles_runs (  -- one open run per player
  user_id uuid primary key references public.tiles_profiles on delete cascade,
  id uuid not null default gen_random_uuid(), song text not null, difficulty text not null, challenge text,
  started_at timestamptz not null default now(), foreign key (song, difficulty) references public.tiles_charts
);
create table public.tiles_scores (
  board text not null, user_id uuid not null references public.tiles_profiles on delete cascade,
  score integer not null, accuracy real not null, combo integer not null, at timestamptz not null default now(), primary key (board, user_id)
);
create index tiles_scores_top on public.tiles_scores (board, score desc, at);
create index tiles_scores_user on public.tiles_scores (user_id);
create table public.tiles_reports (
  reporter uuid not null references public.tiles_profiles on delete cascade, target uuid not null references public.tiles_profiles on delete cascade,
  reason text not null check (reason in ('name', 'cheating')), at timestamptz not null default now(), primary key (reporter, target, reason)
);
create index tiles_reports_target on public.tiles_reports (target);

do $$ declare t text; begin
  foreach t in array array['config', 'profiles', 'saves', 'friends', 'charts', 'runs', 'scores', 'reports'] loop
    execute format('alter table public.tiles_%s enable row level security', t); execute format('revoke all on public.tiles_%s from public, anon, authenticated', t);
  end loop;
end $$;

-- The signed-in player; their game profile appears the first time they are seen.
create function public.tiles_uid() returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  insert into public.tiles_profiles (id) values (me) on conflict do nothing; return me;
end $$;

create function public.tiles_me() returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid();
begin
  return (select jsonb_build_object('id', p.id, 'name', p.name, 'avatar', p.avatar, 'country', p.country, 'code', p.friend_code, 'points', p.points,
    'requests', (select count(*) from public.tiles_friends f where f.addressee = me and not f.accepted)) from public.tiles_profiles p where p.id = me);
end $$;
create function public.tiles_set_profile(p_name text, p_avatar text, p_country text) returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid();
begin
  update public.tiles_profiles set name = left(trim(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]\u200b-\u200f\u202a-\u202e\u2066-\u2069]', '', 'g')), 16), avatar = p_avatar, country = nullif(p_country, '') where id = me;
end $$;

-- Optimistic save: succeeds only on top of the revision the device last saw. On conflict nothing
-- is written and the stored save comes back, so the game can merge and try again.
create function public.tiles_push_save(p_rev integer, p_data jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); r integer;
begin
  if p_rev = 0 then insert into public.tiles_saves as s (user_id, data) values (me, p_data) on conflict (user_id) do nothing returning s.rev into r;
  else update public.tiles_saves s set data = p_data, rev = s.rev + 1, updated_at = now() where s.user_id = me and s.rev = p_rev returning s.rev into r; end if;
  if r is not null then return jsonb_build_object('ok', true, 'rev', r); end if;
  return coalesce((select jsonb_build_object('ok', false, 'rev', s.rev, 'data', s.data) from public.tiles_saves s where s.user_id = me), jsonb_build_object('ok', false, 'rev', 0));
end $$;

create function public.tiles_add_friend(p_code text) returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); other uuid;
begin
  select id into other from public.tiles_profiles where friend_code = upper(trim(p_code)) and not banned;
  if other is null then return 'not_found'; end if;
  if other = me then return 'self'; end if;
  update public.tiles_friends set accepted = true where requester = other and addressee = me; -- both asked: friends
  if found then return 'accepted'; end if;
  if (select count(*) from public.tiles_friends where requester = me and not accepted) >= 50 then return 'too_many'; end if;
  insert into public.tiles_friends (requester, addressee) values (me, other) on conflict do nothing; return 'sent';
end $$;
create function public.tiles_accept_friend(p_other uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); begin update public.tiles_friends set accepted = true where requester = p_other and addressee = me; return found; end $$;
create function public.tiles_remove_friend(p_other uuid) returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); begin delete from public.tiles_friends where (requester = me and addressee = p_other) or (requester = p_other and addressee = me); end $$;
create function public.tiles_friend_list() returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', public.tiles_shown_name(p), 'avatar', p.avatar, 'country', p.country, 'accepted', f.accepted, 'incoming', f.addressee = me, 'points', case when f.accepted then p.points end) order by f.accepted, p.points desc), '[]')
    from public.tiles_friends f join public.tiles_profiles p on p.id = case when f.requester = me then f.addressee else f.requester end where me in (f.requester, f.addressee));
end $$;
create function public.tiles_shown_name(p public.tiles_profiles) returns text language sql immutable set search_path = '' as $$ select coalesce(nullif(p.name, ''), '#' || p.friend_code) $$;

-- Rankings. A run is opened when the song starts and closed once with its result. The server knows how
-- many tiles each lap holds and how long it lasts, and refuses results that could not have been played.
-- This stops made-up scores; it does not prove that a human, and not a program, touched the tiles.
create function public.tiles_start_run(p_song text, p_difficulty text, p_challenge text default null) returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); r uuid; span integer; shift integer; n integer;
begin
  if p_challenge is not null then
    if p_challenge !~ '^(daily|weekly)_[0-9]{1,6}$' then raise exception 'bad challenge' using errcode = '22023'; end if;
    span := case when p_challenge like 'weekly%' then 604800 else 86400 end; shift := case when p_challenge like 'weekly%' then 259200 else 0 end; n := split_part(p_challenge, '_', 2)::integer;
    if n <> floor((extract(epoch from now()) + shift) / span) then raise exception 'this challenge is over' using errcode = '22023'; end if;
  end if;
  insert into public.tiles_runs (user_id, song, difficulty, challenge) values (me, p_song, p_difficulty, p_challenge)
    on conflict (user_id) do update set id = gen_random_uuid(), song = excluded.song, difficulty = excluded.difficulty, challenge = excluded.challenge, started_at = now() returning id into r;
  return r;
end $$;

create function public.tiles_finish_run(p_run uuid, p_counts integer[], p_score integer, p_combo integer) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); run public.tiles_runs; ch public.tiles_charts; levels constant text[] := array['beginner', 'medium', 'advanced', 'expert'];
  base integer; hits integer; left_ integer; lap integer := 0; need double precision := 0; most double precision := 0; fair double precision := 0; part double precision; acc real; song_board text; old integer; best integer;
begin
  delete from public.tiles_runs where user_id = me and id = p_run returning * into run;
  if run.id is null then return jsonb_build_object('ok', false, 'why', 'no_run'); end if;
  if cardinality(p_counts) <> 4 or array_position(p_counts, null) is not null or 0 > any (p_counts) or p_counts[1]::bigint + p_counts[2] + p_counts[3] > 100000 or p_counts[4] > 8 or p_score < 0 or p_combo < 0 then return jsonb_build_object('ok', false, 'why', 'impossible'); end if;
  acc := (p_counts[1] + p_counts[2] * 0.75 + p_counts[3] * 0.4) / greatest(1, p_counts[1] + p_counts[2] + p_counts[3] + p_counts[4]);
  hits := p_counts[1] + p_counts[2] + p_counts[3]; left_ := hits; base := array_position(levels, run.difficulty);
  loop
    select * into ch from public.tiles_charts c where c.song = run.song and c.difficulty = levels[least(4, base + lap)];
    if left_ >= ch.notes then need := need + ch.last_at / power(2, least(lap, 8) / 12.0); part := 1000000; left_ := left_ - ch.notes; lap := lap + 1; most := most + part; fair := fair + part * (acc + (1 - acc) * ch.holds) + 200000;
    else need := need + 0.5 * ch.last_at * left_ / ch.notes / power(2, least(lap, 8) / 12.0); part := least(1000000, 8000000.0 * left_ / ch.notes); most := most + part; fair := fair + part * (acc + (1 - acc) * ch.holds) + 200000; exit; end if;
  end loop;
  if p_score > most + 1 or p_combo > hits or extract(epoch from now() - run.started_at) < need * 0.97 - 5 or now() - run.started_at > interval '3 hours' then return jsonb_build_object('ok', false, 'why', 'impossible'); end if;
  if p_score > fair then return jsonb_build_object('ok', false, 'why', 'impossible'); end if;
  song_board := 'song:' || run.song || ':' || run.difficulty;
  perform 1 from public.tiles_profiles where id = me for update;
  select score into old from public.tiles_scores where board = song_board and user_id = me;
  if lap > 0 and p_score > coalesce(old, 0) then
    insert into public.tiles_scores (board, user_id, score, accuracy, combo) values (song_board, me, p_score, acc, p_combo) on conflict (board, user_id) do update set score = excluded.score, accuracy = excluded.accuracy, combo = excluded.combo, at = now();
    update public.tiles_profiles set points = points + p_score - coalesce(old, 0), points_at = now() where id = me;
  end if;
  if run.challenge is not null and lap > 0 then
    insert into public.tiles_scores as s (board, user_id, score, accuracy, combo) values (replace(run.challenge, '_', ':') || ':' || run.song || ':' || run.difficulty, me, p_score, acc, p_combo)
      on conflict (board, user_id) do update set score = excluded.score, accuracy = excluded.accuracy, combo = excluded.combo, at = now() where s.score < excluded.score;
  end if;
  select score into best from public.tiles_scores where board = song_board and user_id = me;
  return jsonb_build_object('ok', true, 'best', best, 'record', lap > 0 and p_score > coalesce(old, 0), 'rank', public.tiles_rank(song_board, me));
end $$;

create function public.tiles_rank(p_board text, p_user uuid) returns bigint language sql stable security definer set search_path = '' as $$
  select 1 + (select count(*) from public.tiles_scores s join public.tiles_profiles p on p.id = s.user_id and not p.banned where s.board = p_board and (s.score > m.score or (s.score = m.score and s.at < m.at)))
  from public.tiles_scores m where m.board = p_board and m.user_id = p_user;
$$;

-- p_board: total, song:<song>:<difficulty>, daily:<n>:<song>:<difficulty> or weekly:... ; p_scope: world, country or friends.
create function public.tiles_board(p_board text, p_scope text default 'world') returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); home text := (select country from public.tiles_profiles where id = me);
begin
  return (with entries as materialized (
      select p.id, p.points as score, p.points_at as at from public.tiles_profiles p where p_board = 'total' and p.points > 0 and not p.banned
      union all select s.user_id, s.score, s.at from public.tiles_scores s join public.tiles_profiles p on p.id = s.user_id where p_board <> 'total' and s.board = p_board and not p.banned),
    seen as (select e.*, row_number() over (order by e.score desc, e.at, e.id) as rank from entries e join public.tiles_profiles p on p.id = e.id
      where p_scope = 'world' or (p_scope = 'country' and p.country = home) or (p_scope = 'friends' and (p.id = me or exists (select 1 from public.tiles_friends f where f.accepted and least(f.requester, f.addressee) = least(p.id, me) and greatest(f.requester, f.addressee) = greatest(p.id, me)))))
    select jsonb_build_object('players', (select count(*) from seen), 'rows', coalesce(jsonb_agg(jsonb_build_object('rank', x.rank, 'id', x.id, 'name', public.tiles_shown_name(p), 'avatar', p.avatar, 'country', p.country, 'score', x.score, 'me', x.id = me) order by x.rank), '[]'))
    from seen x join public.tiles_profiles p on p.id = x.id where x.rank <= 50 or x.id = me);
end $$;

create function public.tiles_report(p_target uuid, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid(); begin
  if p_target = me then return; end if;
  if (select count(*) from public.tiles_reports where reporter = me and at > now() - interval '1 day') >= 20 then return; end if;
  insert into public.tiles_reports (reporter, target, reason) values (me, p_target, p_reason) on conflict do nothing; end $$;
-- Google Play requires that players can delete their account from inside the app.
create function public.tiles_delete_me() returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  delete from public.tiles_profiles where id = me;
  if (select own_users from public.tiles_config) then delete from auth.users where id = me; end if; end $$;

do $$ declare f record; begin
  for f in select oid::regprocedure as sig, proname from pg_proc where pronamespace = 'public'::regnamespace and proname like 'tiles\_%' loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    if f.proname not in ('tiles_uid', 'tiles_rank', 'tiles_shown_name') then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;
