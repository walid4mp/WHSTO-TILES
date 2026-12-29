\set ON_ERROR_STOP on
create function pg_temp.ok(c boolean, what text) returns void language plpgsql as $$ begin if c is not true then raise exception 'FAIL %', what; end if; raise notice 'ok %', what; end $$;
create function pg_temp.denied(q text, what text) returns void language plpgsql as $$ begin
  begin execute q; exception when insufficient_privilege or check_violation or unique_violation then raise notice 'ok %', what; return; end; raise exception 'FAIL %', what; end $$;
insert into auth.users values ('00000000-0000-0000-0000-00000000000a'), ('00000000-0000-0000-0000-00000000000b'), ('00000000-0000-0000-0000-00000000000c');
select friend_code as code_b from profiles where id::text like '%b' \gset
select friend_code as code_a from profiles where id::text like '%a' \gset
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select pg_temp.ok((select count(*) from profiles) = 1, 'a player sees only their own profile');
update profiles set username = 'Sami_1', display_name = 'سامي';
update profiles set display_name = 'x' where id::text like '%b';
select pg_temp.denied($$update profiles set friend_code = 'AAAAAAAA'$$, 'friend code is read-only');
select pg_temp.denied($$update profiles set username = 'a b'$$, 'bad username refused');
select pg_temp.denied($$insert into saves values (auth.uid(), 9, '{}')$$, 'saves cannot be written directly');
select pg_temp.ok((select ok and rev = 1 from push_save(0, '{"xp": 500, "levels": {"l1": {"stars": 3}, "l2": {"stars": 5}}}')), 'first save');
select pg_temp.ok((select ok and rev = 2 from push_save(1, '{"xp": 600, "levels": {"l1": {"stars": 3}, "l2": {"stars": 5}}}')), 'next save');
select pg_temp.ok((select not ok and rev = 2 and data->>'xp' = '600' from push_save(1, '{"xp": 1}')), 'stale device gets the stored save back');
select pg_temp.ok((select not ok from push_save(0, '{"xp": 1}')), 'a new device cannot overwrite');
select pg_temp.denied($$select push_save(2, '[]')$$, 'a save must be an object');
select pg_temp.ok(add_friend('nope') = 'not_found' and add_friend(:'code_a') = 'self' and add_friend(lower(:'code_b')) = 'sent', 'friend requests');
select pg_temp.ok((select not accepted and not incoming and xp is null from my_friends()), 'pending request shows no stats');
select pg_temp.ok(not accept_friend('00000000-0000-0000-0000-00000000000b'), 'you cannot accept your own request');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok((select display_name from profiles) = '', 'nobody edits another profile');
select pg_temp.denied($$update profiles set username = 'SAMI_1'$$, 'usernames are unique in any case');
select pg_temp.ok((select count(*) from saves) = 0, 'saves are private');
select pg_temp.ok(accept_friend('00000000-0000-0000-0000-00000000000a'), 'accept a request');
select pg_temp.ok((select accepted and xp = 600 and stars = 8 and name = 'سامي' from my_friends()), 'accepted friends see xp and stars');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select remove_friend('00000000-0000-0000-0000-00000000000a');
select pg_temp.ok((select count(*) from my_friends()) = 0 and (select count(*) from friendships) = 0, 'strangers see and change nothing');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a'; select delete_my_account();
reset role; select pg_temp.ok((select count(*) from profiles) = 2 and (select count(*) from saves) = 0 and (select count(*) from friendships) = 0, 'deleting an account removes everything');
set role anon; set request.jwt.claim.sub = '';
select pg_temp.denied('select * from profiles', 'signed-out visitors read nothing');
select pg_temp.denied($$select push_save(0, '{}')$$, 'signed-out visitors save nothing');
select pg_temp.denied('select handle_new_user()', 'internal function is closed');
