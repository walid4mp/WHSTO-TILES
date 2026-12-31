-- WHSTO TILES: the staff's side. Three roles: viewer reads, moderator acts on players, owner also manages staff.
-- As for players, no table can be reached directly; each function checks the role first and every change is logged.

alter table public.tiles_profiles add column name_locked boolean not null default false;
alter table public.tiles_reports add column handled_at timestamptz;
create index tiles_reports_open on public.tiles_reports (target) where handled_at is null;
create index tiles_profiles_created on public.tiles_profiles (created_at desc);
create table public.tiles_staff (
  user_id uuid primary key references auth.users on delete cascade,
  role text not null check (role in ('viewer', 'moderator', 'owner')), created_at timestamptz not null default now()
);
create table public.tiles_log (
  id bigint generated always as identity primary key, at timestamptz not null default now(),
  actor uuid not null, actor_email text not null, action text not null, target uuid, detail jsonb not null default '{}'
);
create index tiles_log_target on public.tiles_log (target, id desc);
alter table public.tiles_staff enable row level security; alter table public.tiles_log enable row level security;
revoke all on public.tiles_staff, public.tiles_log from public, anon, authenticated;

-- A name taken away by the staff stays away: the phone sends its own copy again at the next start.
create or replace function public.tiles_set_profile(p_name text, p_avatar text, p_country text) returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_uid();
begin
  update public.tiles_profiles set name = case when name_locked then '' else left(trim(regexp_replace(coalesce(p_name, ''), '[[:cntrl:]\u200b-\u200f\u202a-\u202e\u2066-\u2069]', '', 'g')), 16) end, avatar = p_avatar, country = nullif(p_country, '') where id = me;
end $$;
create or replace function public.tiles_delete_me() returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  delete from public.tiles_profiles where id = me; update public.tiles_log set detail = detail - 'name' where target = me;
  if (select own_users from public.tiles_config) and not exists (select 1 from public.tiles_staff where user_id = me) then delete from auth.users where id = me; end if; end $$;

create function public.tiles_admin_need(p_level integer) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from public.tiles_staff s where s.user_id = me and array_position(array['viewer', 'moderator', 'owner'], s.role) >= p_level) then raise exception 'not allowed' using errcode = '42501'; end if;
  return me;
end $$;
create function public.tiles_admin_note(p_action text, p_target uuid, p_detail jsonb) returns void language sql security definer set search_path = '' as $$
  insert into public.tiles_log (actor, actor_email, action, target, detail) select u.id, coalesce(u.email, ''), p_action, p_target, jsonb_strip_nulls(p_detail) from auth.users u where u.id = auth.uid();
$$;

create function public.tiles_admin_me() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('role', (select s.role from public.tiles_staff s where s.user_id = auth.uid()), 'reports', case when exists (select 1 from public.tiles_staff s where s.user_id = auth.uid()) then (select count(distinct target) from public.tiles_reports where handled_at is null) end);
$$;

create function public.tiles_admin_overview() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1); today timestamptz := date_trunc('day', now() at time zone 'utc') at time zone 'utc';
begin
  return jsonb_build_object(
    'players', (select count(*) from public.tiles_profiles), 'new_today', (select count(*) from public.tiles_profiles where created_at >= today),
    'active_day', (select count(*) from public.tiles_saves where updated_at > now() - interval '1 day'), 'active_week', (select count(*) from public.tiles_saves where updated_at > now() - interval '7 days'),
    'scores_today', (select count(*) from public.tiles_scores where at >= today and board like 'song:%'), 'banned', (select count(*) from public.tiles_profiles where banned),
    'reports', (select count(distinct target) from public.tiles_reports where handled_at is null),
    'days', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', (select count(*) from public.tiles_profiles p where p.created_at >= d and p.created_at < d + interval '1 day')) order by d) from generate_series(today - interval '13 days', today, interval '1 day') d),
    'songs', (select coalesce(jsonb_agg(x order by x.n desc, x.song), '[]') from (select split_part(board, ':', 2) as song, count(distinct user_id) as n from public.tiles_scores where board like 'song:%' group by 1 order by 2 desc, 1 limit 8) x),
    'countries', (select coalesce(jsonb_agg(x order by x.n desc, x.country), '[]') from (select country, count(*) as n from public.tiles_profiles where country is not null group by 1 order by 2 desc, 1 limit 8) x));
end $$;

create function public.tiles_admin_card(p public.tiles_profiles) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'code', p.friend_code, 'country', p.country, 'points', p.points, 'banned', p.banned, 'name_locked', p.name_locked, 'created_at', p.created_at,
    'seen_at', (select s.updated_at from public.tiles_saves s where s.user_id = p.id), 'reports', (select count(*) from public.tiles_reports r where r.target = p.id and r.handled_at is null));
$$;
-- p_query: part of a name, a friend code or an id. p_sort: new, points or banned.
create function public.tiles_admin_players(p_query text default '', p_sort text default 'new', p_page integer default 0) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1); q text := trim(coalesce(p_query, '')); wild text := '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  return (with hit as (select p from public.tiles_profiles p where (q = '' or p.name ilike wild or p.friend_code = upper(q) or p.id::text = lower(q)) and (p_sort <> 'banned' or p.banned)
      order by case when p_sort = 'points' then p.points end desc nulls last, p.created_at desc, p.id limit 31 offset 30 * greatest(0, least(p_page, 1000))),
    numbered as (select p, row_number() over () as n from hit)
    select jsonb_build_object('rows', coalesce(jsonb_agg(public.tiles_admin_card(p) order by n) filter (where n <= 30), '[]'), 'more', count(*) > 30) from numbered);
end $$;
create function public.tiles_admin_player(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1); p public.tiles_profiles;
begin
  select * into p from public.tiles_profiles where id = p_id;
  if p.id is null then return null; end if;
  return public.tiles_admin_card(p) || jsonb_build_object(
    'guest', (select coalesce(u.email, '') = '' from auth.users u where u.id = p_id), 'friends', (select count(*) from public.tiles_friends f where f.accepted and p_id in (f.requester, f.addressee)),
    'scores', (select coalesce(jsonb_agg(jsonb_build_object('board', s.board, 'score', s.score, 'accuracy', s.accuracy, 'combo', s.combo, 'at', s.at) order by s.score desc), '[]') from (select * from public.tiles_scores where user_id = p_id order by score desc limit 200) s),
    'against', (select coalesce(jsonb_agg(jsonb_build_object('reason', r.reason, 'at', r.at, 'open', r.handled_at is null) order by r.at desc), '[]') from (select * from public.tiles_reports where target = p_id order by at desc limit 100) r),
    'log', (select coalesce(jsonb_agg(to_jsonb(l) - 'actor' order by l.id desc), '[]') from (select * from public.tiles_log where target = p_id order by id desc limit 50) l));
end $$;

create function public.tiles_admin_act(p_id uuid, p_action text, p_reason text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(case when p_action = 'delete' then 3 else 2 end); p public.tiles_profiles; why text := left(trim(coalesce(p_reason, '')), 200);
begin
  select * into p from public.tiles_profiles where id = p_id for update;
  if p.id is null then return jsonb_build_object('ok', false, 'why', 'gone'); end if;
  if p_action = 'ban' then update public.tiles_profiles set banned = true where id = p_id; update public.tiles_reports set handled_at = now() where target = p_id and handled_at is null;
  elsif p_action = 'unban' then update public.tiles_profiles set banned = false where id = p_id;
  elsif p_action = 'reset_name' then update public.tiles_profiles set name = '', name_locked = true where id = p_id; update public.tiles_reports set handled_at = now() where target = p_id and reason = 'name' and handled_at is null;
  elsif p_action = 'allow_name' then update public.tiles_profiles set name_locked = false where id = p_id;
  elsif p_action = 'clear_scores' then delete from public.tiles_scores where user_id = p_id; update public.tiles_profiles set points = 0, points_at = now() where id = p_id;
  elsif p_action = 'close_reports' then update public.tiles_reports set handled_at = now() where target = p_id and handled_at is null;
  elsif p_action = 'delete' then
    if exists (select 1 from public.tiles_staff where user_id = p_id) then return jsonb_build_object('ok', false, 'why', 'staff'); end if;
    delete from public.tiles_profiles where id = p_id; update public.tiles_log set detail = detail - 'name' where target = p_id;
    if (select own_users from public.tiles_config) then delete from auth.users where id = p_id; end if;
  else return jsonb_build_object('ok', false, 'why', 'unknown'); end if;
  perform public.tiles_admin_note(p_action, p_id, jsonb_build_object('reason', nullif(why, ''), 'code', p.friend_code, 'name', case when p_action = 'reset_name' then nullif(p.name, '') end, 'points', case when p_action = 'clear_scores' then p.points end));
  return jsonb_build_object('ok', true);
end $$;
create function public.tiles_admin_drop_score(p_id uuid, p_board text, p_reason text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(2); lost integer; code text;
begin
  select friend_code into code from public.tiles_profiles where id = p_id for update;
  delete from public.tiles_scores where user_id = p_id and board = p_board returning score into lost;
  if lost is null then return jsonb_build_object('ok', false, 'why', 'gone'); end if;
  if p_board like 'song:%' then update public.tiles_profiles set points = greatest(0, points - lost), points_at = now() where id = p_id; end if;
  perform public.tiles_admin_note('drop_score', p_id, jsonb_build_object('reason', nullif(left(trim(coalesce(p_reason, '')), 200), ''), 'code', code, 'board', p_board, 'score', lost));
  return jsonb_build_object('ok', true);
end $$;

create function public.tiles_admin_reports() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1);
begin
  return (select coalesce(jsonb_agg(public.tiles_admin_card(p) || jsonb_build_object('name_reports', x.names, 'cheat_reports', x.cheats, 'last_at', x.last_at) order by x.names + x.cheats desc, x.last_at desc), '[]')
    from (select target, count(*) filter (where reason = 'name') as names, count(*) filter (where reason = 'cheating') as cheats, max(at) as last_at from public.tiles_reports where handled_at is null group by target order by count(*) desc, max(at) desc limit 100) x join public.tiles_profiles p on p.id = x.target);
end $$;

-- The latest challenge boards, for the board picker.
create function public.tiles_admin_boards() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1);
begin
  return (select coalesce(jsonb_agg(x order by x.last_at desc), '[]') from (select board, count(*) as n, max(at) as last_at from public.tiles_scores where board like 'daily:%' or board like 'weekly:%' group by board order by max(at) desc limit 30) x);
end $$;
-- Like the players' board, but banned players are shown, marked.
create function public.tiles_admin_board(p_board text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1);
begin
  if p_board = 'total' then return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'code', p.friend_code, 'country', p.country, 'banned', p.banned, 'score', p.points, 'at', p.points_at) order by p.points desc, p.points_at), '[]') from (select * from public.tiles_profiles where points > 0 order by points desc, points_at limit 100) p); end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'code', p.friend_code, 'country', p.country, 'banned', p.banned, 'score', s.score, 'accuracy', s.accuracy, 'combo', s.combo, 'at', s.at) order by s.score desc, s.at), '[]')
    from (select * from public.tiles_scores where board = p_board order by score desc, at limit 100) s join public.tiles_profiles p on p.id = s.user_id);
end $$;

create function public.tiles_admin_staff() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(3);
begin return (select coalesce(jsonb_agg(jsonb_build_object('email', u.email, 'role', s.role, 'at', s.created_at, 'me', s.user_id = me, 'last_at', u.last_sign_in_at) order by s.created_at), '[]') from public.tiles_staff s join auth.users u on u.id = s.user_id); end $$;
-- p_role null takes the access away. Somebody always stays owner.
create function public.tiles_admin_set_staff(p_email text, p_role text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(3); who uuid; old text;
begin
  lock table public.tiles_staff in share row exclusive mode; perform public.tiles_admin_need(3);
  if p_role is not null and p_role not in ('viewer', 'moderator', 'owner') then return jsonb_build_object('ok', false, 'why', 'unknown'); end if;
  select u.id into who from auth.users u where u.email = lower(trim(p_email)) and u.email_confirmed_at is not null;
  if who is null then return jsonb_build_object('ok', false, 'why', 'no_user'); end if;
  select role into old from public.tiles_staff where user_id = who;
  if old = 'owner' and p_role is distinct from 'owner' and (select count(*) from public.tiles_staff where role = 'owner') = 1 then return jsonb_build_object('ok', false, 'why', 'last_owner'); end if;
  if p_role is null then delete from public.tiles_staff where user_id = who; else insert into public.tiles_staff (user_id, role) values (who, p_role) on conflict (user_id) do update set role = excluded.role; end if;
  if old is distinct from p_role then perform public.tiles_admin_note('staff', null, jsonb_build_object('email', lower(trim(p_email)), 'from', old, 'to', p_role)); end if;
  return jsonb_build_object('ok', true);
end $$;
create function public.tiles_admin_log(p_before bigint default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.tiles_admin_need(1);
begin
  return (select coalesce(jsonb_agg((to_jsonb(l) - 'actor') || jsonb_build_object('target_name', p.name) order by l.id desc), '[]') from (select * from public.tiles_log where p_before is null or id < p_before order by id desc limit 50) l left join public.tiles_profiles p on p.id = l.target);
end $$;

do $$ declare f record; begin
  for f in select oid::regprocedure as sig, proname from pg_proc where pronamespace = 'public'::regnamespace and proname like 'tiles\_admin\_%' loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    if f.proname not in ('tiles_admin_need', 'tiles_admin_note', 'tiles_admin_card') then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;
