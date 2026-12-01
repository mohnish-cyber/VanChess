-- Van Chess — Initial Database Schema, RLS Policies, Triggers, and RPCs
-- Designed for Supabase Free Tier (PostgreSQL 15+)

create extension if not exists citext;
create extension if not exists pgcrypto;

-- =============================================================================
-- 1. TABLES
-- =============================================================================

create table if not exists public.profiles (
    id uuid primary key references auth.users(id) on delete cascade,
    username citext not null unique
        constraint profiles_username_format check (
            char_length(username) between 3 and 20
            and username ~ '^[A-Za-z0-9_]+$'
        ),
    rating integer not null default 1200 constraint profiles_rating_min check (rating >= 100),
    games_played integer not null default 0 constraint profiles_games_played_nonneg check (games_played >= 0),
    wins integer not null default 0 constraint profiles_wins_nonneg check (wins >= 0),
    losses integer not null default 0 constraint profiles_losses_nonneg check (losses >= 0),
    draws integer not null default 0 constraint profiles_draws_nonneg check (draws >= 0),
    is_guest boolean not null default true,
    last_seen timestamptz not null default now(),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_profiles_leaderboard
    on public.profiles (rating desc, games_played desc, username asc);

create table if not exists public.games (
    id uuid primary key default gen_random_uuid(),
    room_code text unique
        constraint games_room_code_format check (
            room_code is null or room_code ~ '^[A-Z0-9]{6}$'
        ),
    is_private boolean not null default false,
    status text not null
        constraint games_status_valid check (status in ('waiting', 'active', 'finished', 'aborted')),
    white_id uuid references public.profiles(id) on delete set null,
    black_id uuid references public.profiles(id) on delete set null,
    initial_seconds integer not null constraint games_initial_seconds_nonneg check (initial_seconds >= 0),
    increment_seconds integer not null default 0 constraint games_increment_seconds_nonneg check (increment_seconds >= 0),
    fen text not null default 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
    moves text[] not null default '{}',
    ply integer not null default 0 constraint games_ply_nonneg check (ply >= 0),
    white_ms_left integer not null default 0 constraint games_white_ms_nonneg check (white_ms_left >= 0),
    black_ms_left integer not null default 0 constraint games_black_ms_nonneg check (black_ms_left >= 0),
    turn_started_at timestamptz,
    result text constraint games_result_valid check (
        result is null or result in ('1-0', '0-1', '1/2-1/2', '*')
    ),
    end_reason text constraint games_end_reason_valid check (
        end_reason is null or end_reason in (
            'checkmate',
            'stalemate',
            'insufficientMaterial',
            'threefoldRepetition',
            'fivefoldRepetition',
            'fiftyMoveRule',
            'seventyFiveMoveRule',
            'agreement',
            'resignation',
            'timeout',
            'timeoutVsInsufficientMaterial',
            'abandoned'
        )
    ),
    draw_offer_by uuid references public.profiles(id) on delete set null,
    rematch_offer_by uuid references public.profiles(id) on delete set null,
    rematch_game_id uuid references public.games(id) on delete set null,
    white_rating_delta integer,
    black_rating_delta integer,
    version integer not null default 1 constraint games_version_pos check (version >= 1),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_games_white_status on public.games (white_id, status);
create index if not exists idx_games_black_status on public.games (black_id, status);
create index if not exists idx_games_status_updated on public.games (status, updated_at desc);
create index if not exists idx_games_room_code on public.games (room_code) where room_code is not null;

create table if not exists public.game_moves (
    id bigserial primary key,
    game_id uuid not null references public.games(id) on delete cascade,
    ply integer not null constraint game_moves_ply_pos check (ply >= 1),
    uci text not null,
    san text not null,
    fen_after text not null,
    mover_id uuid not null references public.profiles(id) on delete set null,
    ms_left integer not null constraint game_moves_ms_nonneg check (ms_left >= 0),
    created_at timestamptz not null default now(),
    unique (game_id, ply)
);

create index if not exists idx_game_moves_game_ply on public.game_moves (game_id, ply);

create table if not exists public.matchmaking_queue (
    user_id uuid primary key references public.profiles(id) on delete cascade,
    initial_seconds integer not null constraint mm_initial_seconds_nonneg check (initial_seconds >= 0),
    increment_seconds integer not null default 0 constraint mm_increment_seconds_nonneg check (increment_seconds >= 0),
    rating integer not null default 1200,
    game_id uuid references public.games(id) on delete set null,
    created_at timestamptz not null default now()
);

create index if not exists idx_mm_queue_lookup
    on public.matchmaking_queue (initial_seconds, increment_seconds, rating, created_at);

-- =============================================================================
-- 2. AUTH TRIGGERS (AUTO-CREATE & SYNC PROFILES)
-- =============================================================================

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_base text;
    v_candidate text;
    v_suffix integer := 0;
    v_is_guest boolean;
begin
    v_is_guest := coalesce(new.is_anonymous, new.email is null);
    v_base := 'Guest_' || substr(replace(new.id::text, '-', ''), 1, 8);
    v_candidate := v_base;

    loop
        begin
            insert into public.profiles (id, username, is_guest)
            values (new.id, v_candidate, v_is_guest);
            exit;
        exception
            when unique_violation then
                v_suffix := v_suffix + 1;
                v_candidate := 'Guest_' || substr(encode(gen_random_bytes(5), 'hex'), 1, 10);
                if v_suffix > 10 then
                    raise;
                end if;
        end;
    end loop;

    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
    after insert on auth.users
    for each row execute function public.handle_new_user();

create or replace function public.handle_user_updated()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_is_guest boolean;
begin
    v_is_guest := coalesce(new.is_anonymous, new.email is null);
    update public.profiles
       set is_guest = v_is_guest,
           updated_at = now()
     where id = new.id
       and is_guest is distinct from v_is_guest;
    return new;
end;
$$;

drop trigger if exists on_auth_user_updated on auth.users;
create trigger on_auth_user_updated
    after update of email, is_anonymous on auth.users
    for each row execute function public.handle_user_updated();

-- =============================================================================
-- 3. ROW LEVEL SECURITY & PRIVILEGE HARDENING
-- =============================================================================

alter table public.profiles enable row level security;
alter table public.games enable row level security;
alter table public.game_moves enable row level security;
alter table public.matchmaking_queue enable row level security;

-- Revoke direct write permissions from client roles as defense-in-depth.
revoke all on public.profiles from anon, authenticated;
revoke all on public.games from anon, authenticated;
revoke all on public.game_moves from anon, authenticated;
revoke all on public.matchmaking_queue from anon, authenticated;

-- Grant read-only table permissions to authenticated (filtered by RLS policies below).
grant select on public.profiles to authenticated;
grant select on public.games to authenticated;
grant select on public.game_moves to authenticated;

-- Profiles: authenticated users can read profiles; no direct insert/update/delete.
drop policy if exists "profiles_select_authenticated" on public.profiles;
create policy "profiles_select_authenticated"
    on public.profiles
    for select
    to authenticated
    using (true);

-- Games: selectable only by participants; all mutations via Edge Function (service_role).
drop policy if exists "games_select_participants" on public.games;
create policy "games_select_participants"
    on public.games
    for select
    to authenticated
    using (auth.uid() = white_id or auth.uid() = black_id);

-- Game moves: selectable only by participants of the parent game.
drop policy if exists "game_moves_select_participants" on public.game_moves;
create policy "game_moves_select_participants"
    on public.game_moves
    for select
    to authenticated
    using (
        exists (
            select 1
              from public.games g
             where g.id = game_moves.game_id
               and (g.white_id = auth.uid() or g.black_id = auth.uid())
        )
    );

-- matchmaking_queue: no policies for anon or authenticated (service_role only).

-- =============================================================================
-- 4. SERVICE-ROLE FUNCTIONS (SECURITY DEFINER, REVOKED FROM CLIENTS)
-- =============================================================================

-- Transactionally finish an active game once, updating Elo (K=32 for <30 games else 16)
-- and W/L/D stats for both players. Idempotent if game is already finished/aborted.
create or replace function public.finish_game(
    p_game_id uuid,
    p_result text,
    p_reason text
)
returns public.games
language plpgsql
security definer
set search_path = public
as $$
declare
    v_game public.games;
    v_white public.profiles;
    v_black public.profiles;
    v_k_white double precision;
    v_k_black double precision;
    v_exp_white double precision;
    v_exp_black double precision;
    v_score_white double precision;
    v_score_black double precision;
    v_delta_white integer := 0;
    v_delta_black integer := 0;
    v_new_white_rating integer;
    v_new_black_rating integer;
    v_first_id uuid;
    v_second_id uuid;
begin
    if p_result not in ('1-0', '0-1', '1/2-1/2') then
        raise exception 'Invalid game result: %', p_result using errcode = '22023';
    end if;

    select *
      into v_game
      from public.games
     where id = p_game_id
       for update;

    if not found then
        raise exception 'Game not found: %', p_game_id using errcode = 'P0002';
    end if;

    -- Idempotency guard: if already finished or aborted, return without re-applying stats.
    if v_game.status in ('finished', 'aborted') then
        return v_game;
    end if;

    if v_game.status <> 'active' then
        raise exception 'Cannot finish game in status %', v_game.status using errcode = 'P0001';
    end if;

    if v_game.white_id is not null and v_game.black_id is not null and v_game.white_id <> v_game.black_id then
        -- Lock both profile rows in deterministic UUID order to prevent deadlocks.
        if v_game.white_id < v_game.black_id then
            v_first_id := v_game.white_id;
            v_second_id := v_game.black_id;
        else
            v_first_id := v_game.black_id;
            v_second_id := v_game.white_id;
        end if;

        perform 1 from public.profiles where id = v_first_id for update;
        perform 1 from public.profiles where id = v_second_id for update;

        select * into v_white from public.profiles where id = v_game.white_id;
        select * into v_black from public.profiles where id = v_game.black_id;

        if v_white.id is not null and v_black.id is not null then
            v_k_white := case when v_white.games_played < 30 then 32.0 else 16.0 end;
            v_k_black := case when v_black.games_played < 30 then 32.0 else 16.0 end;

            v_exp_white := 1.0 / (1.0 + power(10.0, (v_black.rating - v_white.rating)::double precision / 400.0));
            v_exp_black := 1.0 - v_exp_white;

            v_score_white := case p_result
                when '1-0' then 1.0
                when '0-1' then 0.0
                else 0.5
            end;
            v_score_black := 1.0 - v_score_white;

            v_delta_white := round(v_k_white * (v_score_white - v_exp_white))::integer;
            v_delta_black := round(v_k_black * (v_score_black - v_exp_black))::integer;

            v_new_white_rating := greatest(100, v_white.rating + v_delta_white);
            v_new_black_rating := greatest(100, v_black.rating + v_delta_black);

            v_delta_white := v_new_white_rating - v_white.rating;
            v_delta_black := v_new_black_rating - v_black.rating;

            update public.profiles
               set rating = v_new_white_rating,
                   games_played = games_played + 1,
                   wins = wins + case when p_result = '1-0' then 1 else 0 end,
                   losses = losses + case when p_result = '0-1' then 1 else 0 end,
                   draws = draws + case when p_result = '1/2-1/2' then 1 else 0 end,
                   updated_at = now()
             where id = v_white.id;

            update public.profiles
               set rating = v_new_black_rating,
                   games_played = games_played + 1,
                   wins = wins + case when p_result = '0-1' then 1 else 0 end,
                   losses = losses + case when p_result = '1-0' then 1 else 0 end,
                   draws = draws + case when p_result = '1/2-1/2' then 1 else 0 end,
                   updated_at = now()
             where id = v_black.id;
        end if;
    end if;

    update public.games
       set status = 'finished',
           result = p_result,
           end_reason = p_reason,
           draw_offer_by = null,
           white_rating_delta = v_delta_white,
           black_rating_delta = v_delta_black,
           version = version + 1,
           updated_at = now()
     where id = p_game_id
     returning * into v_game;

    return v_game;
end;
$$;

-- Atomically apply a validated move with optimistic concurrency on version and ply.
create or replace function public.apply_move(
    p_game_id uuid,
    p_expected_version integer,
    p_expected_ply integer,
    p_uci text,
    p_san text,
    p_fen_after text,
    p_mover_id uuid,
    p_white_ms_left integer,
    p_black_ms_left integer,
    p_mover_ms_left integer,
    p_turn_started_at timestamptz
)
returns public.games
language plpgsql
security definer
set search_path = public
as $$
declare
    v_game public.games;
begin
    update public.games
       set fen = p_fen_after,
           moves = array_append(moves, p_uci),
           ply = ply + 1,
           white_ms_left = p_white_ms_left,
           black_ms_left = p_black_ms_left,
           turn_started_at = p_turn_started_at,
           draw_offer_by = null,
           version = version + 1,
           updated_at = now()
     where id = p_game_id
       and status = 'active'
       and version = p_expected_version
       and ply = p_expected_ply
     returning * into v_game;

    if not found then
        raise exception 'CONFLICT: Game state changed concurrently or ply mismatch'
            using errcode = '40001';
    end if;

    insert into public.game_moves (
        game_id,
        ply,
        uci,
        san,
        fen_after,
        mover_id,
        ms_left
    ) values (
        p_game_id,
        v_game.ply,
        p_uci,
        p_san,
        p_fen_after,
        p_mover_id,
        p_mover_ms_left
    );

    return v_game;
end;
$$;

-- Atomic matchmaking using FOR UPDATE SKIP LOCKED.
-- If a compatible opponent is waiting in matchmaking_queue, pairs both players and activates
-- the waiting game (so the waiting player receives a Realtime update on the same game ID).
-- Otherwise queues the caller and creates/returns a waiting public game.
create or replace function public.try_match(
    p_user_id uuid,
    p_initial_seconds integer,
    p_increment_seconds integer
)
returns public.games
language plpgsql
security definer
set search_path = public
as $$
declare
    v_caller_rating integer;
    v_existing_queue public.matchmaking_queue;
    v_opponent public.matchmaking_queue;
    v_game public.games;
    v_white_id uuid;
    v_black_id uuid;
    v_initial_ms integer;
begin
    select rating into v_caller_rating
      from public.profiles
     where id = p_user_id;

    if not found then
        raise exception 'Profile not found for user %', p_user_id using errcode = 'P0002';
    end if;

    v_initial_ms := p_initial_seconds * 1000;

    -- Look for an opponent waiting in the same time control, closest in rating then oldest.
    select *
      into v_opponent
      from public.matchmaking_queue
     where initial_seconds = p_initial_seconds
       and increment_seconds = p_increment_seconds
       and user_id <> p_user_id
     order by abs(rating - v_caller_rating) asc, created_at asc
       for update skip locked
     limit 1;

    if found then
        -- Remove opponent and caller from queue.
        delete from public.matchmaking_queue where user_id in (v_opponent.user_id, p_user_id);

        -- Cancel any stale waiting public game owned by caller.
        update public.games
           set status = 'aborted',
               result = '*',
               end_reason = 'abandoned',
               version = version + 1,
               updated_at = now()
         where status = 'waiting'
           and is_private = false
           and (white_id = p_user_id or black_id = p_user_id)
           and id is distinct from v_opponent.game_id;

        if random() < 0.5 then
            v_white_id := p_user_id;
            v_black_id := v_opponent.user_id;
        else
            v_white_id := v_opponent.user_id;
            v_black_id := p_user_id;
        end if;

        if v_opponent.game_id is not null then
            update public.games
               set status = 'active',
                   white_id = v_white_id,
                   black_id = v_black_id,
                   white_ms_left = v_initial_ms,
                   black_ms_left = v_initial_ms,
                   turn_started_at = now(),
                   result = '*',
                   version = version + 1,
                   updated_at = now()
             where id = v_opponent.game_id
               and status = 'waiting'
             returning * into v_game;
        end if;

        if v_game.id is null then
            insert into public.games (
                is_private,
                status,
                white_id,
                black_id,
                initial_seconds,
                increment_seconds,
                white_ms_left,
                black_ms_left,
                turn_started_at,
                result
            ) values (
                false,
                'active',
                v_white_id,
                v_black_id,
                p_initial_seconds,
                p_increment_seconds,
                v_initial_ms,
                v_initial_ms,
                now(),
                '*'
            ) returning * into v_game;
        end if;

        return v_game;
    end if;

    -- No opponent available: reuse existing waiting entry for the same time control if present.
    select *
      into v_existing_queue
      from public.matchmaking_queue
     where user_id = p_user_id
       for update;

    if found
       and v_existing_queue.initial_seconds = p_initial_seconds
       and v_existing_queue.increment_seconds = p_increment_seconds
       and v_existing_queue.game_id is not null then
        select * into v_game
          from public.games
         where id = v_existing_queue.game_id
           and status = 'waiting';
        if found then
            return v_game;
        end if;
    end if;

    -- Abort any previous waiting public game owned by caller for a different time control.
    update public.games
       set status = 'aborted',
           result = '*',
           end_reason = 'abandoned',
           version = version + 1,
           updated_at = now()
     where status = 'waiting'
       and is_private = false
       and (white_id = p_user_id or black_id = p_user_id);

    insert into public.games (
        is_private,
        status,
        white_id,
        black_id,
        initial_seconds,
        increment_seconds,
        white_ms_left,
        black_ms_left,
        result
    ) values (
        false,
        'waiting',
        p_user_id,
        null,
        p_initial_seconds,
        p_increment_seconds,
        v_initial_ms,
        v_initial_ms,
        '*'
    ) returning * into v_game;

    insert into public.matchmaking_queue (
        user_id,
        initial_seconds,
        increment_seconds,
        rating,
        game_id,
        created_at
    ) values (
        p_user_id,
        p_initial_seconds,
        p_increment_seconds,
        v_caller_rating,
        v_game.id,
        now()
    )
    on conflict (user_id) do update
       set initial_seconds = excluded.initial_seconds,
           increment_seconds = excluded.increment_seconds,
           rating = excluded.rating,
           game_id = excluded.game_id,
           created_at = now();

    return v_game;
end;
$$;

revoke all on function public.finish_game(uuid, text, text) from public, anon, authenticated;
grant execute on function public.finish_game(uuid, text, text) to service_role;

revoke all on function public.apply_move(uuid, integer, integer, text, text, text, uuid, integer, integer, integer, timestamptz) from public, anon, authenticated;
grant execute on function public.apply_move(uuid, integer, integer, text, text, text, uuid, integer, integer, integer, timestamptz) to service_role;

revoke all on function public.try_match(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.try_match(uuid, integer, integer) to service_role;

-- =============================================================================
-- 5. AUTHENTICATED CLIENT RPCs (SECURITY DEFINER, SCOPED TO auth.uid())
-- =============================================================================

create or replace function public.set_username(p_username text)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
    v_clean text := btrim(coalesce(p_username, ''));
    v_profile public.profiles;
begin
    if v_uid is null then
        raise exception 'Authentication required' using errcode = '42501';
    end if;

    if char_length(v_clean) < 3 or char_length(v_clean) > 20 or v_clean !~ '^[A-Za-z0-9_]+$' then
        raise exception 'Username must be 3-20 characters (letters, numbers, underscores only)'
            using errcode = '22023';
    end if;

    update public.profiles
       set username = v_clean,
           updated_at = now()
     where id = v_uid
     returning * into v_profile;

    if not found then
        raise exception 'Profile not found' using errcode = 'P0002';
    end if;

    return v_profile;
end;
$$;

create or replace function public.heartbeat()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
begin
    if v_uid is null then
        raise exception 'Authentication required' using errcode = '42501';
    end if;

    update public.profiles
       set last_seen = now()
     where id = v_uid;
end;
$$;

create or replace function public.get_leaderboard(p_limit integer default 50)
returns setof public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
    v_limit integer := greatest(1, least(coalesce(p_limit, 50), 100));
begin
    if auth.uid() is null then
        raise exception 'Authentication required' using errcode = '42501';
    end if;

    return query
    select p.*
      from public.profiles p
     order by p.rating desc, p.games_played desc, p.username asc
     limit v_limit;
end;
$$;

create or replace function public.get_my_matches(p_limit integer default 30)
returns table (
    id uuid,
    room_code text,
    is_private boolean,
    status text,
    white_id uuid,
    black_id uuid,
    white_name text,
    black_name text,
    white_rating integer,
    black_rating integer,
    initial_seconds integer,
    increment_seconds integer,
    fen text,
    moves text[],
    ply integer,
    white_ms_left integer,
    black_ms_left integer,
    turn_started_at timestamptz,
    server_now timestamptz,
    result text,
    end_reason text,
    draw_offer_by uuid,
    rematch_offer_by uuid,
    rematch_game_id uuid,
    white_rating_delta integer,
    black_rating_delta integer,
    created_at timestamptz,
    updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
    v_uid uuid := auth.uid();
    v_limit integer := greatest(1, least(coalesce(p_limit, 30), 100));
begin
    if v_uid is null then
        raise exception 'Authentication required' using errcode = '42501';
    end if;

    return query
    select g.id,
           g.room_code,
           g.is_private,
           g.status,
           g.white_id,
           g.black_id,
           wp.username::text as white_name,
           bp.username::text as black_name,
           wp.rating as white_rating,
           bp.rating as black_rating,
           g.initial_seconds,
           g.increment_seconds,
           g.fen,
           g.moves,
           g.ply,
           g.white_ms_left,
           g.black_ms_left,
           g.turn_started_at,
           now() as server_now,
           g.result,
           g.end_reason,
           g.draw_offer_by,
           g.rematch_offer_by,
           g.rematch_game_id,
           g.white_rating_delta,
           g.black_rating_delta,
           g.created_at,
           g.updated_at
      from public.games g
      left join public.profiles wp on wp.id = g.white_id
      left join public.profiles bp on bp.id = g.black_id
     where (g.white_id = v_uid or g.black_id = v_uid)
       and g.status in ('finished', 'aborted')
     order by g.updated_at desc
     limit v_limit;
end;
$$;

revoke all on function public.set_username(text) from public, anon;
grant execute on function public.set_username(text) to authenticated;

revoke all on function public.heartbeat() from public, anon;
grant execute on function public.heartbeat() to authenticated;

revoke all on function public.get_leaderboard(integer) from public, anon;
grant execute on function public.get_leaderboard(integer) to authenticated;

revoke all on function public.get_my_matches(integer) from public, anon;
grant execute on function public.get_my_matches(integer) to authenticated;

-- =============================================================================
-- 6. REALTIME PUBLICATION
-- =============================================================================

do $$
begin
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
        if not exists (
            select 1
              from pg_publication_tables
             where pubname = 'supabase_realtime'
               and schemaname = 'public'
               and tablename = 'games'
        ) then
            alter publication supabase_realtime add table public.games;
        end if;
    end if;
end
$$;
