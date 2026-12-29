-- Accounts, cloud saves and friends. Clients never write tables directly except their own
-- profile's editable columns; everything else goes through the checked functions below.
create extension if not exists citext with schema extensions;

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  username extensions.citext unique check (username::text ~ '^[A-Za-z0-9_]{3,16}$'),
  display_name text not null default '' check (char_length(display_name) <= 16),
  avatar text not null default 'mascot' check (avatar ~ '^[a-z0-9_]{1,32}$'),
  country char(2) check (country ~ '^[A-Z]{2}$'),
  friend_code text not null unique default upper(substr(md5(gen_random_uuid()::text), 1, 8)),
  created_at timestamptz not null default now()
);
create table public.saves (
  user_id uuid primary key references public.profiles on delete cascade,
  rev integer not null default 1,
  data jsonb not null check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 200000),
  updated_at timestamptz not null default now()
);
create table public.friendships (
  requester uuid not null references public.profiles on delete cascade,
  addressee uuid not null references public.profiles on delete cascade,
  accepted boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (requester, addressee), check (requester <> addressee)
);
create unique index friendships_pair on public.friendships (least(requester, addressee), greatest(requester, addressee));
create index friendships_addressee on public.friendships (addressee);

alter table public.profiles enable row level security;
alter table public.saves enable row level security;
alter table public.friendships enable row level security;
revoke all on public.profiles, public.saves, public.friendships from anon, authenticated;
grant select on public.profiles, public.saves, public.friendships to authenticated;
grant update (username, display_name, avatar, country) on public.profiles to authenticated;
create policy "own profile" on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy "edit own profile" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy "own save" on public.saves for select to authenticated using (user_id = (select auth.uid()));
create policy "own friendships" on public.friendships for select to authenticated using ((select auth.uid()) in (requester, addressee));

create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into public.profiles (id) values (new.id); return new; end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- Optimistic save: succeeds only on top of the revision the device last saw. On conflict nothing
-- is written and the stored save comes back, so the game can merge and try again.
create function public.push_save(base_rev integer, new_data jsonb) returns table (ok boolean, rev integer, data jsonb)
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); r integer;
begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  if base_rev = 0 then
    insert into public.saves as s (user_id, data) values (me, new_data) on conflict (user_id) do nothing returning s.rev into r;
  else
    update public.saves s set data = new_data, rev = s.rev + 1, updated_at = now() where s.user_id = me and s.rev = base_rev returning s.rev into r;
  end if;
  if r is not null then return query select true, r, null::jsonb;
  else return query select false, s.rev, s.data from public.saves s where s.user_id = me; end if;
end $$;

create function public.add_friend(code text) returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); other uuid;
begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  select id into other from public.profiles where friend_code = upper(trim(code));
  if other is null then return 'not_found'; end if;
  if other = me then return 'self'; end if;
  update public.friendships set accepted = true where requester = other and addressee = me; -- both asked: friends
  if found then return 'accepted'; end if;
  if (select count(*) from public.friendships where requester = me and not accepted) >= 50 then return 'too_many'; end if;
  insert into public.friendships (requester, addressee) values (me, other) on conflict do nothing;
  return 'sent';
end $$;
create function public.remove_friend(other uuid) returns void language sql security definer set search_path = '' as $$
  delete from public.friendships where (requester = auth.uid() and addressee = other) or (requester = other and addressee = auth.uid());
$$;
create function public.accept_friend(other uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin update public.friendships set accepted = true where requester = other and addressee = auth.uid(); return found; end $$;
create function public.my_friends() returns table (id uuid, name text, avatar text, accepted boolean, incoming boolean, xp bigint, stars bigint)
language sql stable security definer set search_path = '' as $$
  select p.id, coalesce(nullif(p.display_name, ''), p.username::text, p.friend_code), p.avatar, f.accepted, f.addressee = auth.uid(),
    case when f.accepted then coalesce((s.data->>'xp')::numeric::bigint, 0) end,
    case when f.accepted then (select coalesce(sum((v->>'stars')::numeric), 0)::bigint from jsonb_each(coalesce(s.data->'levels', '{}')) as l(k, v)) end
  from public.friendships f join public.profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end
  left join public.saves s on s.user_id = p.id
  where auth.uid() in (f.requester, f.addressee) order by f.accepted, p.display_name;
$$;
-- Google Play requires that players can delete their account from inside the app.
create function public.delete_my_account() returns void language plpgsql security definer set search_path = '' as $$
begin if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if; delete from auth.users where id = auth.uid(); end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.push_save, public.add_friend, public.remove_friend, public.accept_friend, public.my_friends, public.delete_my_account to authenticated;
