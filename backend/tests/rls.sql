-- Van Chess — Row Level Security (RLS) & Privilege Verification Suite
-- Run against a local Supabase Postgres instance after applying migrations:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f backend/tests/rls.sql
--
-- Everything runs inside a transaction that ROLLS BACK at the end so the database stays clean.

begin;

-- Seed 3 auth users (triggers auto-create rows in public.profiles).
insert into auth.users (id, aud, role, email, is_anonymous)
values
    ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'alice@example.com', false),
    ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'bob@example.com', false),
    ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', null, true)
on conflict (id) do nothing;

-- Seed an active game between Alice (white) and Bob (black) as service_role.
set local role service_role;

insert into public.games (
    id, room_code, is_private, status, white_id, black_id,
    initial_seconds, increment_seconds, white_ms_left, black_ms_left,
    turn_started_at, result
) values (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'ABC234',
    true,
    'active',
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222222',
    300, 0, 300000, 300000,
    now(), '*'
);

-- =============================================================================
-- 1. Verify anon role has zero access to tables or authenticated RPCs
-- =============================================================================
reset role;
set local role anon;

do $$
begin
    begin
        perform * from public.profiles;
        raise exception 'FAIL: anon should not select profiles';
    exception when insufficient_privilege then null;
    end;

    begin
        perform * from public.games;
        raise exception 'FAIL: anon should not select games';
    exception when insufficient_privilege then null;
    end;

    begin
        perform public.set_username('Hacker');
        raise exception 'FAIL: anon should not call set_username';
    exception when insufficient_privilege then null;
    end;
end $$;

-- =============================================================================
-- 2. Verify authenticated user Alice (participant)
-- =============================================================================
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

do $$
declare
    v_count integer;
    v_prof public.profiles;
begin
    -- Can read profiles
    select count(*) into v_count from public.profiles;
    if v_count < 3 then
        raise exception 'FAIL: authenticated user should read profiles (got %)', v_count;
    end if;

    -- Can update own username via RPC set_username
    select * into v_prof from public.set_username('Alice_Chess');
    if v_prof.username::text <> 'Alice_Chess' then
        raise exception 'FAIL: set_username did not update username';
    end if;

    -- Can call heartbeat()
    perform public.heartbeat();

    -- Can call get_leaderboard()
    select count(*) into v_count from public.get_leaderboard(10);
    if v_count < 3 then
        raise exception 'FAIL: get_leaderboard failed';
    end if;

    -- Cannot directly UPDATE rating or stats on profiles
    begin
        update public.profiles set rating = 9999 where id = auth.uid();
        raise exception 'FAIL: authenticated user must NOT directly update profiles';
    exception when insufficient_privilege then null;
    end;

    -- Can SELECT own game
    select count(*) into v_count
      from public.games
     where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    if v_count <> 1 then
        raise exception 'FAIL: participant Alice should see her own game';
    end if;

    -- Cannot directly INSERT/UPDATE/DELETE games, game_moves, matchmaking_queue
    begin
        update public.games set status = 'finished', result = '1-0'
         where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
        raise exception 'FAIL: authenticated user must NOT update games directly';
    exception when insufficient_privilege then null;
    end;

    begin
        insert into public.matchmaking_queue (user_id, initial_seconds, increment_seconds, rating)
        values (auth.uid(), 300, 0, 1200);
        raise exception 'FAIL: authenticated user must NOT insert into matchmaking_queue';
    exception when insufficient_privilege then null;
    end;

    -- Cannot call service_role functions (finish_game, apply_move, try_match)
    begin
        perform public.finish_game('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '1-0', 'resignation');
        raise exception 'FAIL: authenticated user must NOT call finish_game';
    exception when insufficient_privilege then null;
    end;

    begin
        perform public.try_match(auth.uid(), 300, 0);
        raise exception 'FAIL: authenticated user must NOT call try_match';
    exception when insufficient_privilege then null;
    end;
end $$;

-- =============================================================================
-- 3. Verify authenticated user Charlie (non-participant) cannot see Alice/Bob's game
-- =============================================================================
select set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);

do $$
declare
    v_count integer;
begin
    select count(*) into v_count
      from public.games
     where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    if v_count <> 0 then
        raise exception 'FAIL: non-participant Charlie must NOT see Alice/Bob private game';
    end if;

    select count(*) into v_count
      from public.game_moves
     where game_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    if v_count <> 0 then
        raise exception 'FAIL: non-participant Charlie must NOT see Alice/Bob game moves';
    end if;
end $$;

-- =============================================================================
-- 4. Verify service_role can apply moves & finish_game idempotently once
-- =============================================================================
reset role;
set local role service_role;

do $$
declare
    v_game public.games;
    v_alice_rating integer;
    v_bob_rating integer;
begin
    select * into v_game
      from public.apply_move(
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          1,
          0,
          'e2e4',
          'e4',
          'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1',
          '11111111-1111-4111-8111-111111111111',
          299000,
          300000,
          299000,
          now()
      );
    if v_game.ply <> 1 or v_game.version <> 2 then
        raise exception 'FAIL: apply_move did not increment ply/version';
    end if;

    select * into v_game
      from public.finish_game('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '1-0', 'resignation');
    if v_game.status <> 'finished' or v_game.white_rating_delta <> 16 or v_game.black_rating_delta <> -16 then
        raise exception 'FAIL: finish_game Elo delta unexpected (w=%, b=%)',
            v_game.white_rating_delta, v_game.black_rating_delta;
    end if;

    -- Calling finish_game a second time must be a no-op (ratings updated only once).
    perform public.finish_game('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '0-1', 'resignation');

    select rating into v_alice_rating from public.profiles where id = '11111111-1111-4111-8111-111111111111';
    select rating into v_bob_rating from public.profiles where id = '22222222-2222-4222-8222-222222222222';
    if v_alice_rating <> 1216 or v_bob_rating <> 1184 then
        raise exception 'FAIL: finish_game was not idempotent (alice=%, bob=%)', v_alice_rating, v_bob_rating;
    end if;
end $$;

rollback;
