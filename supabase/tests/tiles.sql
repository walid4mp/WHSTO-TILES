\set ON_ERROR_STOP on
create function pg_temp.ok(c boolean, what text) returns void language plpgsql as $$ begin if c is not true then raise exception 'FAIL %', what; end if; raise notice 'ok %', what; end $$;
create function pg_temp.denied(q text, what text) returns void language plpgsql as $$ begin
  begin execute q; exception when insufficient_privilege or check_violation or unique_violation or invalid_parameter_value or foreign_key_violation then raise notice 'ok %', what; return; end; raise exception 'FAIL %', what; end $$;
create function pg_temp.be(who text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claim.sub', case when who = '' then '' else '00000000-0000-0000-0000-00000000000' || who end, false); end $$;
-- Pretends that the open run began a while ago (as the owner of the tables).
create function pg_temp.wait(secs integer) returns void language sql security definer as $$ update public.tiles_runs set started_at = started_at - make_interval(secs => secs) $$;
insert into auth.users select ('00000000-0000-0000-0000-00000000000' || x)::uuid from unnest(array['a', 'b', 'c', 'd']) x;
insert into tiles_charts values ('t', 'beginner', 100, 60), ('t', 'medium', 200, 60), ('t', 'advanced', 300, 60), ('t', 'expert', 400, 60) on conflict do nothing;
set role authenticated; select pg_temp.be('b'); select tiles_me()->>'code' as code_b \gset
select pg_temp.be('a'); select tiles_me()->>'code' as code_a \gset
select tiles_set_profile(E'  Sa\u202emi\n ', 'av_crown', 'DZ');
select pg_temp.ok(tiles_me()->>'name' = 'Sami' and tiles_me()->>'country' = 'DZ', 'names are cleaned');
select pg_temp.denied($$select tiles_set_profile('x', '../x', 'DZ')$$, 'bad avatar refused');
select pg_temp.denied($$select tiles_set_profile('x', 'av_star', 'dz1')$$, 'bad country refused');
do $$ declare t text; begin foreach t in array array['config', 'profiles', 'saves', 'friends', 'charts', 'runs', 'scores', 'reports'] loop
  perform pg_temp.denied('select * from public.tiles_' || t, t || ' cannot be read directly'); perform pg_temp.denied('delete from public.tiles_' || t, t || ' cannot be changed directly'); end loop; end $$;
select pg_temp.denied('select tiles_uid()', 'helpers are closed'); select pg_temp.denied($$select tiles_rank('x', gen_random_uuid())$$, 'rank helper is closed');

select pg_temp.ok(tiles_push_save(0, '{"xp": 500}') = '{"ok": true, "rev": 1}', 'first save');
select pg_temp.ok(tiles_push_save(1, '{"xp": 600}') = '{"ok": true, "rev": 2}', 'next save');
select pg_temp.ok(tiles_push_save(1, '{"xp": 1}') = '{"ok": false, "rev": 2, "data": {"xp": 600}}', 'a stale device gets the stored save back');
select pg_temp.ok(not (tiles_push_save(0, '{"xp": 1}')->>'ok')::boolean, 'a new device cannot overwrite');
select pg_temp.denied($$select tiles_push_save(2, '[]')$$, 'a save must be an object');

select pg_temp.ok(tiles_add_friend('nope') = 'not_found' and tiles_add_friend(:'code_a') = 'self' and tiles_add_friend(lower(:'code_b')) = 'sent', 'friend requests');
select pg_temp.ok(tiles_friend_list()->0->>'points' is null and not (tiles_friend_list()->0->>'accepted')::boolean, 'a pending request shows no points');
select pg_temp.ok(not tiles_accept_friend('00000000-0000-0000-0000-00000000000b'), 'you cannot accept your own request');

select pg_temp.denied($$select tiles_start_run('nothing', 'medium')$$, 'unknown song');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.ok(tiles_finish_run(:'run', '{200,0,0,0}', 1000000, 200)->>'why' = 'impossible', 'a perfect lap in no time');
select pg_temp.ok(tiles_finish_run(:'run', '{200,0,0,0}', 1000000, 200)->>'why' = 'no_run', 'a run closes once');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(62); select pg_temp.ok(tiles_finish_run(:'run', '{210,0,0,1}', 1900000, 210)->>'why' = 'impossible', 'more points than tiles allow');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(62); select pg_temp.ok(tiles_finish_run(:'run', '{10,0,190,0}', 1000000, 200)->>'why' = 'impossible', 'full marks with poor timing');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(62); select pg_temp.ok(tiles_finish_run(:'run', '{200,0,0}', 1, 1)->>'why' = 'impossible' , 'malformed counts');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(62); select pg_temp.ok(tiles_finish_run(:'run', '{200,0,0,0}', 1000000, 200) @> '{"ok": true, "rank": 1, "record": true}', 'a fair lap counts');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(40); select pg_temp.ok(tiles_finish_run(:'run', '{90,0,0,1}', 300000, 90) @> '{"ok": true, "best": 1000000, "record": false}', 'a worse run keeps the best');
select tiles_start_run('t', 'medium') as run \gset
select pg_temp.wait(62 + 57); select pg_temp.ok(tiles_finish_run(:'run', '{500,0,0,1}', 2000000, 500) @> '{"ok": true, "best": 2000000}', 'laps get harder and shorter');
select pg_temp.ok((tiles_me()->>'points')::bigint = 2000000, 'points are the sum of best scores');

select pg_temp.be('b'); select tiles_set_profile('Lina', 'av_star', 'FR'); select tiles_start_run('t', 'medium') as run \gset
select pg_temp.ok(tiles_accept_friend('00000000-0000-0000-0000-00000000000a') and (tiles_friend_list()->0->>'points')::bigint = 2000000, 'accepted friends see points');
select pg_temp.be('c'); select pg_temp.ok(tiles_finish_run(:'run', '{200,0,0,0}', 1000000, 200)->>'why' = 'no_run', 'nobody closes another player''s run');
select pg_temp.be('b'); select pg_temp.wait(62); select pg_temp.ok(tiles_finish_run(:'run', '{190,10,0,0}', 980000, 200) @> '{"rank": 2}', 'second place');
select 'daily_' || (extract(epoch from now())::bigint / 86400) as today, 'daily:' || (extract(epoch from now())::bigint / 86400) || ':t:medium' as day_board \gset
select pg_temp.denied($$select tiles_start_run('t', 'medium', 'daily_1')$$, 'an old challenge is closed'); select pg_temp.denied($$select tiles_start_run('t', 'medium', 'x')$$, 'an unknown challenge');
select tiles_start_run('t', 'medium', :'today') as run \gset
select pg_temp.wait(62); select tiles_finish_run(:'run', '{200,0,0,0}', 990000, 200);
select pg_temp.ok(tiles_board(:'day_board') @> '{"players": 1, "rows": [{"rank": 1, "name": "Lina", "score": 990000, "me": true}]}', 'the daily board');
select pg_temp.ok(tiles_board('total')->'rows'->0->>'name' = 'Sami' and jsonb_array_length(tiles_board('total')->'rows') = 2, 'the world board');
select pg_temp.ok(jsonb_array_length(tiles_board('total', 'country')->'rows') = 1, 'the country board'); select pg_temp.ok(jsonb_array_length(tiles_board('total', 'friends')->'rows') = 2, 'the friends board');
select pg_temp.be('c'); select pg_temp.ok(tiles_board('total', 'friends') = '{"players": 0, "rows": []}' and jsonb_array_length(tiles_friend_list()) = 0, 'strangers are not friends');
select tiles_report('00000000-0000-0000-0000-00000000000a', 'cheating'); select pg_temp.denied($$select tiles_report('00000000-0000-0000-0000-00000000000a', 'x')$$, 'reports have fixed reasons');
reset role; select pg_temp.ok((select count(*) from tiles_reports) = 1, 'a report arrives'); update tiles_profiles set banned = true where name = 'Sami';
set role authenticated; select pg_temp.ok(jsonb_array_length(tiles_board('total')->'rows') = 1 and tiles_board('song:t:medium')->'rows'->0->>'name' = 'Lina', 'banned players leave every board');
select pg_temp.be('a'); select tiles_delete_me(); reset role;
select pg_temp.ok((select count(*) from auth.users) = 3 and (select count(*) from tiles_saves) = 0 and (select count(*) from tiles_friends) = 0 and (select count(*) from tiles_scores) = 2 and (select count(*) from tiles_reports) = 0, 'deleting an account removes everything');
update tiles_config set own_users = false; set role authenticated; select pg_temp.be('b'); select tiles_delete_me(); reset role;
select pg_temp.ok((select count(*) from auth.users) = 3 and not exists (select 1 from tiles_profiles where name = 'Lina'), 'beside another app the login stays');
set role anon; select pg_temp.be('');
select pg_temp.denied('select tiles_me()', 'signed-out visitors do nothing'); select pg_temp.denied($$select tiles_board('total')$$, 'signed-out visitors see nothing');
set role authenticated; select pg_temp.denied('select tiles_me()', 'a session without a player');
