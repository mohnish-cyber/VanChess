# Van Chess — Supabase Backend

Server-authoritative online chess backend designed for the **Supabase Free Tier** (PostgreSQL 15 + GoTrue Auth + PostgREST + Realtime + Deno Edge Functions).

## Architecture & Security Model

1. **Zero trust in client state**:
   - The iPadOS app (`VanChessOnline`) ships **only** `SUPABASE_URL` and `SUPABASE_ANON_KEY` (via `VanChess/Resources/SupabaseConfig.plist`, generated in CI from repository secrets).
   - **`SUPABASE_SERVICE_ROLE_KEY` must NEVER be included in the app bundle, plist, or client source code.** It lives exclusively in Supabase Edge Function secrets.

2. **Row Level Security (RLS) on every table**:
   - `public.profiles`: `SELECT` granted to `authenticated`; **no direct `INSERT`/`UPDATE`/`DELETE`** for clients. Profiles are auto-created by an `auth.users` trigger (`handle_new_user`) and usernames can only be updated by the owner through the `SECURITY DEFINER` RPC `set_username(p_username)`. Ratings and W/L/D stats cannot be altered by clients.
   - `public.games` & `public.game_moves`: `SELECT` restricted to participants (`auth.uid() = white_id OR auth.uid() = black_id`). **No client write policies.**
   - `public.matchmaking_queue`: **No client read or write policies** (exclusively accessed by `service_role`).
   - Direct `INSERT`/`UPDATE`/`DELETE` privileges on all four tables are revoked from `anon` and `authenticated` as defense-in-depth.

3. **Server-Authoritative Game Engine (`functions/game-action`)**:
   - Every game mutation (`create_room`, `join_room`, `find_match`, `cancel_match`, `move`, `resign`, `offer_draw`, `respond_draw`, `claim_timeout`, `claim_draw`, `abort`, `request_rematch`, `respond_rematch`, `sync`) goes through the `game-action` Edge Function.
   - The Edge Function verifies the caller's Bearer JWT via `admin.auth.getUser(jwt)`, enforces participant membership and turn order, validates move legality with a pure TypeScript chess engine (`_shared/chess.ts`), computes authoritative clocks (`elapsed = now - turn_started_at`, increment, and timeout vs insufficient material), and applies writes with optimistic concurrency (`expected_ply` + `version`).
   - Game completion (`finish_game`) runs transactionally in Postgres with `FOR UPDATE` locks in deterministic UUID order, updating Elo (`K = 32` for `< 30` games, `K = 16` thereafter) and W/L/D counters **at most once** (idempotent).
   - Matchmaking (`try_match`) pairs opponents atomically using `FOR UPDATE SKIP LOCKED`.

4. **Consistent JSON Error Format**:
   All error responses from `game-action` return:
   ```json
   {
     "error": {
       "code": "ILLEGAL_MOVE",
       "message": "Move 'e2e5' is not legal in the current position"
     }
   }
   ```

## Free-Tier Setup Guide

1. Create a free project at [supabase.com](https://supabase.com).
2. In **Authentication → Providers**:
   - Enable **Anonymous Sign-Ins** (allows instant Guest play, upgradable via `PUT /auth/v1/user`).
   - Enable **Email** provider (disable email confirmation if you want immediate in-app guest-to-account upgrades).
3. In **Database → Replication**, ensure `public.games` is in the `supabase_realtime` publication (handled automatically by the initial migration).
4. Add the following **GitHub Repository Secrets**:
   - `SUPABASE_ACCESS_TOKEN` — Supabase Personal Access Token (for backend deploy workflow)
   - `SUPABASE_PROJECT_REF` — Project Ref ID from Project Settings → General
   - `SUPABASE_DB_PASSWORD` — Database password set at project creation
   - `SUPABASE_URL` — `https://<project-ref>.supabase.co` (for iOS app CI to generate `SupabaseConfig.plist`)
   - `SUPABASE_ANON_KEY` — Public anon key from Project Settings → API (for iOS app CI to generate `SupabaseConfig.plist`)
5. Run the manual GitHub Actions workflow **Deploy Van Chess Backend (Supabase)** (`workflow_dispatch`), or deploy locally:
   ```bash
   export SUPABASE_PROJECT_REF="<your-ref>"
   export SUPABASE_ACCESS_TOKEN="<your-token>"
   export SUPABASE_DB_PASSWORD="<your-db-password>"
   ./backend/scripts/deploy.sh
   ```

## Local Testing

Run the chess engine (including all shared `docs/test-vectors/perft.json` quick vectors) and game-action authorization/clock/matchmaking tests with Node 22+:

```bash
node --experimental-strip-types --test backend/tests/chess.test.ts backend/tests/authz.test.ts
```

Verify RLS policies against a local Supabase Postgres instance (`supabase start --workdir backend`):

```bash
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f backend/tests/rls.sql
```
