import assert from "node:assert/strict";
import crypto from "node:crypto";
import test from "node:test";

import { START_FEN } from "../supabase/functions/_shared/chess.ts";
import {
  ConflictError,
  handleGameAction,
  type ApplyMoveParams,
  type CreateRoomParams,
  type EndReason,
  type GameRecord,
  type GameStore,
} from "../supabase/functions/game-action/handler.ts";

interface Profile {
  id: string;
  username: string;
  rating: number;
  games_played: number;
  wins: number;
  losses: number;
  draws: number;
}

interface QueueEntry {
  user_id: string;
  initial_seconds: number;
  increment_seconds: number;
  rating: number;
  game_id: string;
  created_at: number;
}

class InMemoryGameStore implements GameStore {
  profiles = new Map<string, Profile>();
  games = new Map<string, GameRecord>();
  gameMoves = new Map<string, Array<{ ply: number; uci: string; san: string; fen_after: string; mover_id: string; ms_left: number }>>();
  queue = new Map<string, QueueEntry>();
  private clock: () => Date;

  constructor(clock: () => Date) {
    this.clock = clock;
  }

  addProfile(id: string, username: string, rating = 1200, games_played = 0): void {
    this.profiles.set(id, { id, username, rating, games_played, wins: 0, losses: 0, draws: 0 });
  }

  private enrich(game: GameRecord): GameRecord {
    const w = game.white_id ? this.profiles.get(game.white_id) : undefined;
    const b = game.black_id ? this.profiles.get(game.black_id) : undefined;
    return {
      ...game,
      moves: [...game.moves],
      white_name: w?.username ?? null,
      black_name: b?.username ?? null,
      white_rating: w?.rating ?? null,
      black_rating: b?.rating ?? null,
    };
  }

  async getGameById(id: string): Promise<GameRecord | null> {
    const g = this.games.get(id);
    return g ? this.enrich(g) : null;
  }

  async getGameByRoomCode(roomCode: string): Promise<GameRecord | null> {
    for (const g of this.games.values()) {
      if (g.room_code === roomCode) return this.enrich(g);
    }
    return null;
  }

  async createPrivateRoom(params: CreateRoomParams): Promise<GameRecord> {
    for (const existing of this.games.values()) {
      if (existing.room_code === params.room_code) {
        throw new ConflictError("Room code collision");
      }
    }
    const nowIso = this.clock().toISOString();
    const initialMs = params.initial_seconds * 1000;
    const game: GameRecord = {
      id: crypto.randomUUID(),
      room_code: params.room_code,
      is_private: true,
      status: "waiting",
      white_id: params.white_id,
      black_id: params.black_id,
      initial_seconds: params.initial_seconds,
      increment_seconds: params.increment_seconds,
      fen: START_FEN,
      moves: [],
      ply: 0,
      white_ms_left: initialMs,
      black_ms_left: initialMs,
      turn_started_at: null,
      result: "*",
      end_reason: null,
      draw_offer_by: null,
      rematch_offer_by: null,
      rematch_game_id: null,
      white_rating_delta: null,
      black_rating_delta: null,
      version: 1,
      created_at: nowIso,
      updated_at: nowIso,
    };
    this.games.set(game.id, game);
    return this.enrich(game);
  }

  async joinPrivateRoom(
    gameId: string,
    expectedVersion: number,
    whiteId: string,
    blackId: string,
    turnStartedAt: string,
  ): Promise<GameRecord> {
    const g = this.games.get(gameId);
    if (!g || g.status !== "waiting" || g.version !== expectedVersion) {
      throw new ConflictError("Room state changed concurrently");
    }
    g.status = "active";
    g.white_id = whiteId;
    g.black_id = blackId;
    g.turn_started_at = turnStartedAt;
    g.result = "*";
    g.version += 1;
    g.updated_at = turnStartedAt;
    return this.enrich(g);
  }

  async tryMatch(userId: string, initialSeconds: number, incrementSeconds: number): Promise<GameRecord> {
    const caller = this.profiles.get(userId);
    if (!caller) throw new Error("Profile not found");

    // Find compatible opponent in queue
    const candidates = [...this.queue.values()]
      .filter(
        (e) =>
          e.user_id !== userId &&
          e.initial_seconds === initialSeconds &&
          e.increment_seconds === incrementSeconds,
      )
      .sort((a, b) => {
        const rd = Math.abs(a.rating - caller.rating) - Math.abs(b.rating - caller.rating);
        return rd !== 0 ? rd : a.created_at - b.created_at;
      });

    const nowIso = this.clock().toISOString();
    const initialMs = initialSeconds * 1000;

    if (candidates.length > 0) {
      const opp = candidates[0];
      this.queue.delete(opp.user_id);
      this.queue.delete(userId);

      const waitingGame = this.games.get(opp.game_id)!;
      waitingGame.status = "active";
      waitingGame.white_id = opp.user_id;
      waitingGame.black_id = userId;
      waitingGame.white_ms_left = initialMs;
      waitingGame.black_ms_left = initialMs;
      waitingGame.turn_started_at = nowIso;
      waitingGame.result = "*";
      waitingGame.version += 1;
      waitingGame.updated_at = nowIso;
      return this.enrich(waitingGame);
    }

    const existing = this.queue.get(userId);
    if (
      existing &&
      existing.initial_seconds === initialSeconds &&
      existing.increment_seconds === incrementSeconds
    ) {
      const g = this.games.get(existing.game_id);
      if (g && g.status === "waiting") return this.enrich(g);
    }

    const game: GameRecord = {
      id: crypto.randomUUID(),
      room_code: null,
      is_private: false,
      status: "waiting",
      white_id: userId,
      black_id: null,
      initial_seconds: initialSeconds,
      increment_seconds: incrementSeconds,
      fen: START_FEN,
      moves: [],
      ply: 0,
      white_ms_left: initialMs,
      black_ms_left: initialMs,
      turn_started_at: null,
      result: "*",
      end_reason: null,
      draw_offer_by: null,
      rematch_offer_by: null,
      rematch_game_id: null,
      white_rating_delta: null,
      black_rating_delta: null,
      version: 1,
      created_at: nowIso,
      updated_at: nowIso,
    };
    this.games.set(game.id, game);
    this.queue.set(userId, {
      user_id: userId,
      initial_seconds: initialSeconds,
      increment_seconds: incrementSeconds,
      rating: caller.rating,
      game_id: game.id,
      created_at: this.clock().getTime(),
    });
    return this.enrich(game);
  }

  async cancelMatch(userId: string): Promise<void> {
    this.queue.delete(userId);
    const nowIso = this.clock().toISOString();
    for (const g of this.games.values()) {
      if (g.status === "waiting" && !g.is_private && (g.white_id === userId || g.black_id === userId)) {
        g.status = "aborted";
        g.result = "*";
        g.end_reason = "abandoned";
        g.version += 1;
        g.updated_at = nowIso;
      }
    }
  }

  async applyMove(params: ApplyMoveParams): Promise<GameRecord> {
    const g = this.games.get(params.game_id);
    if (
      !g ||
      g.status !== "active" ||
      g.version !== params.expected_version ||
      g.ply !== params.expected_ply
    ) {
      throw new ConflictError("Game state changed concurrently or ply mismatch");
    }
    g.fen = params.fen_after;
    g.moves = [...g.moves, params.uci];
    g.ply += 1;
    g.white_ms_left = params.white_ms_left;
    g.black_ms_left = params.black_ms_left;
    g.turn_started_at = params.turn_started_at;
    g.draw_offer_by = null;
    g.version += 1;
    g.updated_at = params.turn_started_at;

    const list = this.gameMoves.get(g.id) ?? [];
    list.push({
      ply: g.ply,
      uci: params.uci,
      san: params.san,
      fen_after: params.fen_after,
      mover_id: params.mover_id,
      ms_left: params.mover_ms_left,
    });
    this.gameMoves.set(g.id, list);
    return this.enrich(g);
  }

  async updateClocks(
    gameId: string,
    expectedVersion: number,
    whiteMsLeft: number,
    blackMsLeft: number,
  ): Promise<GameRecord> {
    const g = this.games.get(gameId);
    if (!g || g.version !== expectedVersion) throw new ConflictError("Concurrent clock update");
    g.white_ms_left = whiteMsLeft;
    g.black_ms_left = blackMsLeft;
    g.version += 1;
    g.updated_at = this.clock().toISOString();
    return this.enrich(g);
  }

  async finishGame(
    gameId: string,
    result: "1-0" | "0-1" | "1/2-1/2",
    reason: EndReason,
  ): Promise<GameRecord> {
    const g = this.games.get(gameId);
    if (!g) throw new Error("Game not found");
    if (g.status === "finished" || g.status === "aborted") {
      return this.enrich(g);
    }

    let deltaW = 0;
    let deltaB = 0;
    if (g.white_id && g.black_id && g.white_id !== g.black_id) {
      const w = this.profiles.get(g.white_id);
      const b = this.profiles.get(g.black_id);
      if (w && b) {
        const kW = w.games_played < 30 ? 32 : 16;
        const kB = b.games_played < 30 ? 32 : 16;
        const expW = 1 / (1 + Math.pow(10, (b.rating - w.rating) / 400));
        const expB = 1 - expW;
        const scoreW = result === "1-0" ? 1 : result === "0-1" ? 0 : 0.5;
        const scoreB = 1 - scoreW;
        deltaW = Math.round(kW * (scoreW - expW));
        deltaB = Math.round(kB * (scoreB - expB));
        const newW = Math.max(100, w.rating + deltaW);
        const newB = Math.max(100, b.rating + deltaB);
        deltaW = newW - w.rating;
        deltaB = newB - b.rating;

        w.rating = newW;
        w.games_played += 1;
        if (result === "1-0") w.wins += 1;
        else if (result === "0-1") w.losses += 1;
        else w.draws += 1;

        b.rating = newB;
        b.games_played += 1;
        if (result === "0-1") b.wins += 1;
        else if (result === "1-0") b.losses += 1;
        else b.draws += 1;
      }
    }

    g.status = "finished";
    g.result = result;
    g.end_reason = reason;
    g.draw_offer_by = null;
    g.white_rating_delta = deltaW;
    g.black_rating_delta = deltaB;
    g.version += 1;
    g.updated_at = this.clock().toISOString();
    return this.enrich(g);
  }

  async abortGame(gameId: string, expectedVersion: number, userId: string): Promise<GameRecord> {
    this.queue.delete(userId);
    const g = this.games.get(gameId);
    if (!g || g.version !== expectedVersion) throw new ConflictError("Concurrent abort");
    g.status = "aborted";
    g.result = "*";
    g.end_reason = "abandoned";
    g.draw_offer_by = null;
    g.version += 1;
    g.updated_at = this.clock().toISOString();
    return this.enrich(g);
  }

  async setDrawOffer(
    gameId: string,
    expectedVersion: number,
    offeredBy: string | null,
  ): Promise<GameRecord> {
    const g = this.games.get(gameId);
    if (!g || g.status !== "active" || g.version !== expectedVersion) {
      throw new ConflictError("Concurrent draw offer update");
    }
    g.draw_offer_by = offeredBy;
    g.version += 1;
    g.updated_at = this.clock().toISOString();
    return this.enrich(g);
  }

  async setRematchOffer(
    gameId: string,
    expectedVersion: number,
    offeredBy: string | null,
  ): Promise<GameRecord> {
    const g = this.games.get(gameId);
    if (!g || g.version !== expectedVersion) throw new ConflictError("Concurrent rematch offer");
    g.rematch_offer_by = offeredBy;
    g.version += 1;
    g.updated_at = this.clock().toISOString();
    return this.enrich(g);
  }

  async createRematchGame(oldGame: GameRecord, turnStartedAt: string): Promise<GameRecord> {
    const stored = this.games.get(oldGame.id);
    if (!stored || stored.version !== oldGame.version || stored.rematch_game_id) {
      throw new ConflictError("Rematch already created");
    }
    const initialMs = oldGame.initial_seconds * 1000;
    const newGame: GameRecord = {
      id: crypto.randomUUID(),
      room_code: null,
      is_private: oldGame.is_private,
      status: "active",
      white_id: oldGame.black_id,
      black_id: oldGame.white_id,
      initial_seconds: oldGame.initial_seconds,
      increment_seconds: oldGame.increment_seconds,
      fen: START_FEN,
      moves: [],
      ply: 0,
      white_ms_left: initialMs,
      black_ms_left: initialMs,
      turn_started_at: turnStartedAt,
      result: "*",
      end_reason: null,
      draw_offer_by: null,
      rematch_offer_by: null,
      rematch_game_id: null,
      white_rating_delta: null,
      black_rating_delta: null,
      version: 1,
      created_at: turnStartedAt,
      updated_at: turnStartedAt,
    };
    this.games.set(newGame.id, newGame);
    stored.rematch_game_id = newGame.id;
    stored.rematch_offer_by = null;
    stored.version += 1;
    stored.updated_at = turnStartedAt;
    return this.enrich(newGame);
  }
}

const ALICE = "11111111-1111-4111-8111-111111111111";
const BOB = "22222222-2222-4222-8222-222222222222";
const CHARLIE = "33333333-3333-4333-8333-333333333333";

function setup() {
  let currentMs = Date.parse("2026-01-01T12:00:00.000Z");
  const now = () => new Date(currentMs);
  const advanceMs = (ms: number) => {
    currentMs += ms;
  };
  const store = new InMemoryGameStore(now);
  store.addProfile(ALICE, "Alice", 1200, 0);
  store.addProfile(BOB, "Bob", 1200, 0);
  store.addProfile(CHARLIE, "Charlie", 1400, 35);
  return { store, now, advanceMs };
}

test("unauthenticated request is rejected with 401", async () => {
  const { store, now } = setup();
  const res = await handleGameAction(null, { action: "find_match", initial_seconds: 300, increment_seconds: 0 }, { store, now });
  assert.equal(res.status, 401);
  assert.equal((res.body.error as { code: string }).code, "UNAUTHORIZED");
});

test("private room creation, code validation, joining, and non-participant isolation", async () => {
  const { store, now } = setup();

  // Alice creates a private room as white
  const createRes = await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 2, color_preference: "white" },
    { store, now },
  );
  assert.equal(createRes.status, 200);
  const created = createRes.body.game as GameRecord;
  assert.equal(created.is_private, true);
  assert.equal(created.status, "waiting");
  assert.equal(created.white_id, ALICE);
  assert.equal(created.black_id, null);
  assert.ok(created.room_code && created.room_code.length === 6);

  // Bob cannot join without a code
  const noCode = await handleGameAction(BOB, { action: "join_room" }, { store, now });
  assert.equal(noCode.status, 400);
  assert.equal((noCode.body.error as { code: string }).code, "INVALID_ROOM_CODE");

  // Bob cannot join with wrong code
  const wrongCode = await handleGameAction(BOB, { action: "join_room", room_code: "ZZZZZZ" }, { store, now });
  assert.equal(wrongCode.status, 404);
  assert.equal((wrongCode.body.error as { code: string }).code, "ROOM_NOT_FOUND");

  // Charlie cannot sync Alice's private room
  const snoop = await handleGameAction(CHARLIE, { action: "sync", game_id: created.id }, { store, now });
  assert.equal(snoop.status, 403);
  assert.equal((snoop.body.error as { code: string }).code, "NOT_PARTICIPANT");

  // Alice cannot join her own room
  const selfJoin = await handleGameAction(ALICE, { action: "join_room", room_code: created.room_code }, { store, now });
  assert.equal(selfJoin.status, 400);
  assert.equal((selfJoin.body.error as { code: string }).code, "CANNOT_JOIN_OWN_ROOM");

  // Bob joins with exact code (case-insensitive trimmed)
  const joinRes = await handleGameAction(
    BOB,
    { action: "join_room", room_code: created.room_code.toLowerCase() },
    { store, now },
  );
  assert.equal(joinRes.status, 200);
  const active = joinRes.body.game as GameRecord;
  assert.equal(active.status, "active");
  assert.equal(active.white_id, ALICE);
  assert.equal(active.black_id, BOB);
  assert.equal(active.white_name, "Alice");
  assert.equal(active.black_name, "Bob");

  // Charlie cannot join now-active room
  const lateJoin = await handleGameAction(CHARLIE, { action: "join_room", room_code: created.room_code }, { store, now });
  assert.equal(lateJoin.status, 409);
  assert.equal((lateJoin.body.error as { code: string }).code, "ROOM_UNAVAILABLE");
});

test("move authorization: out-of-turn, duplicate ply, illegal move, non-participant, increment clock", async () => {
  const { store, now, advanceMs } = setup();

  const room = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 180, increment_seconds: 2, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: room.room_code }, { store, now });

  // Non-participant Charlie cannot move
  const charlieMove = await handleGameAction(
    CHARLIE,
    { action: "move", game_id: room.id, uci: "e2e4", expected_ply: 0 },
    { store, now },
  );
  assert.equal(charlieMove.status, 403);
  assert.equal((charlieMove.body.error as { code: string }).code, "NOT_PARTICIPANT");

  // Bob cannot move on White's turn
  const bobOutOfTurn = await handleGameAction(
    BOB,
    { action: "move", game_id: room.id, uci: "e7e5", expected_ply: 0 },
    { store, now },
  );
  assert.equal(bobOutOfTurn.status, 403);
  assert.equal((bobOutOfTurn.body.error as { code: string }).code, "NOT_YOUR_TURN");

  // Illegal move by Alice
  const illegal = await handleGameAction(
    ALICE,
    { action: "move", game_id: room.id, uci: "e2e5", expected_ply: 0 },
    { store, now },
  );
  assert.equal(illegal.status, 400);
  assert.equal((illegal.body.error as { code: string }).code, "ILLEGAL_MOVE");

  // Valid move by Alice after 5 seconds -> 180000 - 5000 + 2000 = 177000 ms
  advanceMs(5000);
  const move1 = await handleGameAction(
    ALICE,
    { action: "move", game_id: room.id, uci: "e2e4", expected_ply: 0 },
    { store, now },
  );
  assert.equal(move1.status, 200);
  const g1 = move1.body.game as GameRecord;
  assert.equal(g1.ply, 1);
  assert.deepEqual(g1.moves, ["e2e4"]);
  assert.equal(g1.white_ms_left, 177000);
  assert.equal(g1.black_ms_left, 180000);

  // Duplicate ply submission rejected with 409 PLY_MISMATCH
  const dup = await handleGameAction(
    ALICE,
    { action: "move", game_id: room.id, uci: "e2e4", expected_ply: 0 },
    { store, now },
  );
  assert.equal(dup.status, 409);
  assert.equal((dup.body.error as { code: string }).code, "PLY_MISMATCH");

  // Non-participant Charlie cannot resign
  const charlieResign = await handleGameAction(CHARLIE, { action: "resign", game_id: room.id }, { store, now });
  assert.equal(charlieResign.status, 403);
  assert.equal((charlieResign.body.error as { code: string }).code, "NOT_PARTICIPANT");
});

test("clock expiry on move and claim_timeout (including timeout vs insufficient material)", async () => {
  const { store, now, advanceMs } = setup();

  // Case 1: Normal timeout when submitting move after clock expires
  const r1 = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 10, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: r1.room_code }, { store, now });

  // Claim timeout early should fail
  advanceMs(5000);
  const earlyClaim = await handleGameAction(BOB, { action: "claim_timeout", game_id: r1.id }, { store, now });
  assert.equal(earlyClaim.status, 409);
  assert.equal((earlyClaim.body.error as { code: string }).code, "CLOCK_NOT_EXPIRED");

  // Advance past 10s total; Alice tries to move -> server finishes game on timeout for Black
  advanceMs(6000);
  const lateMove = await handleGameAction(
    ALICE,
    { action: "move", game_id: r1.id, uci: "e2e4", expected_ply: 0 },
    { store, now },
  );
  assert.equal(lateMove.status, 200);
  const timedOut = lateMove.body.game as GameRecord;
  assert.equal(timedOut.status, "finished");
  assert.equal(timedOut.result, "0-1");
  assert.equal(timedOut.end_reason, "timeout");
  assert.equal(timedOut.white_ms_left, 0);
  assert.equal(timedOut.white_rating_delta, -16);
  assert.equal(timedOut.black_rating_delta, 16);

  // Case 2: Timeout vs insufficient material -> draw (1/2-1/2, timeoutVsInsufficientMaterial)
  const r2 = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 10, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: r2.room_code }, { store, now });

  // Set position where White (to move) has K+Q and Black has lone King (insufficient material)
  const rawGame = store.games.get(r2.id)!;
  rawGame.fen = "4k3/8/8/8/8/8/4Q3/4K3 w - - 0 1";

  advanceMs(12000);
  const claimDrawTimeout = await handleGameAction(BOB, { action: "claim_timeout", game_id: r2.id }, { store, now });
  assert.equal(claimDrawTimeout.status, 200);
  const drawn = claimDrawTimeout.body.game as GameRecord;
  assert.equal(drawn.status, "finished");
  assert.equal(drawn.result, "1/2-1/2");
  assert.equal(drawn.end_reason, "timeoutVsInsufficientMaterial");
});

test("matchmaking find_match and cancel_match flows", async () => {
  const { store, now } = setup();

  // Alice queues for 3+0 -> waiting
  const m1 = await handleGameAction(
    ALICE,
    { action: "find_match", initial_seconds: 180, increment_seconds: 0 },
    { store, now },
  );
  assert.equal(m1.status, 200);
  const waiting = m1.body.game as GameRecord;
  assert.equal(waiting.status, "waiting");

  // Cancel matchmaking aborts waiting game and removes from queue
  const cancel = await handleGameAction(ALICE, { action: "cancel_match" }, { store, now });
  assert.equal(cancel.status, 200);
  assert.equal(store.queue.has(ALICE), false);
  assert.equal(store.games.get(waiting.id)?.status, "aborted");

  // Alice queues again, Bob queues same time control -> paired into same active game
  const m2 = await handleGameAction(
    ALICE,
    { action: "find_match", initial_seconds: 300, increment_seconds: 3 },
    { store, now },
  );
  const gWaiting = m2.body.game as GameRecord;
  assert.equal(gWaiting.status, "waiting");

  const m3 = await handleGameAction(
    BOB,
    { action: "find_match", initial_seconds: 300, increment_seconds: 3 },
    { store, now },
  );
  assert.equal(m3.status, 200);
  const matched = m3.body.game as GameRecord;
  assert.equal(matched.id, gWaiting.id);
  assert.equal(matched.status, "active");
  assert.equal(matched.white_id, ALICE);
  assert.equal(matched.black_id, BOB);
});

test("draw offer/decline/accept, claim_draw (3-fold), abort rules, and rematch flow", async () => {
  const { store, now } = setup();

  const room = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: room.room_code }, { store, now });

  // Alice offers draw; cannot respond to own offer
  const offer = await handleGameAction(ALICE, { action: "offer_draw", game_id: room.id }, { store, now });
  assert.equal(offer.status, 200);
  assert.equal((offer.body.game as GameRecord).draw_offer_by, ALICE);

  const selfAccept = await handleGameAction(
    ALICE,
    { action: "respond_draw", game_id: room.id, accept: true },
    { store, now },
  );
  assert.equal(selfAccept.status, 409);
  assert.equal((selfAccept.body.error as { code: string }).code, "NO_DRAW_OFFER");

  // Bob declines draw
  const decline = await handleGameAction(
    BOB,
    { action: "respond_draw", game_id: room.id, accept: false },
    { store, now },
  );
  assert.equal(decline.status, 200);
  assert.equal((decline.body.game as GameRecord).draw_offer_by, null);

  // Claim draw invalid at ply 0
  const invalidClaim = await handleGameAction(ALICE, { action: "claim_draw", game_id: room.id }, { store, now });
  assert.equal(invalidClaim.status, 409);
  assert.equal((invalidClaim.body.error as { code: string }).code, "DRAW_CLAIM_INVALID");

  // Play 8 plies repeating start position 3 times: Ng1-f3, Ng8-f6, Nf3-g1, Nf6-g8 (x2)
  const moves = [
    [ALICE, "g1f3"],
    [BOB, "g8f6"],
    [ALICE, "f3g1"],
    [BOB, "f6g8"],
    [ALICE, "g1f3"],
    [BOB, "g8f6"],
    [ALICE, "f3g1"],
    [BOB, "f6g8"],
  ] as const;
  for (let i = 0; i < moves.length; i++) {
    const [player, uci] = moves[i];
    const r = await handleGameAction(
      player,
      { action: "move", game_id: room.id, uci, expected_ply: i },
      { store, now },
    );
    assert.equal(r.status, 200);
  }

  // Cannot abort after ply >= 2
  const lateAbort = await handleGameAction(ALICE, { action: "abort", game_id: room.id }, { store, now });
  assert.equal(lateAbort.status, 409);
  assert.equal((lateAbort.body.error as { code: string }).code, "CANNOT_ABORT");

  // Claim draw now succeeds via threefold repetition
  const claim = await handleGameAction(ALICE, { action: "claim_draw", game_id: room.id }, { store, now });
  assert.equal(claim.status, 200);
  const drawn = claim.body.game as GameRecord;
  assert.equal(drawn.status, "finished");
  assert.equal(drawn.result, "1/2-1/2");
  assert.equal(drawn.end_reason, "threefoldRepetition");

  // Rematch flow: Alice requests, Bob declines, Bob requests, Alice accepts -> returns NEW game with swapped colors
  const req1 = await handleGameAction(ALICE, { action: "request_rematch", game_id: room.id }, { store, now });
  assert.equal(req1.status, 200);
  assert.equal((req1.body.game as GameRecord).rematch_offer_by, ALICE);

  const dec1 = await handleGameAction(
    BOB,
    { action: "respond_rematch", game_id: room.id, accept: false },
    { store, now },
  );
  assert.equal(dec1.status, 200);
  assert.equal((dec1.body.game as GameRecord).rematch_offer_by, null);

  await handleGameAction(BOB, { action: "request_rematch", game_id: room.id }, { store, now });
  const acc = await handleGameAction(
    ALICE,
    { action: "respond_rematch", game_id: room.id, accept: true },
    { store, now },
  );
  assert.equal(acc.status, 200);
  const newGame = acc.body.game as GameRecord;
  assert.notEqual(newGame.id, room.id);
  assert.equal(newGame.status, "active");
  assert.equal(newGame.white_id, BOB); // swapped colors!
  assert.equal(newGame.black_id, ALICE);
  assert.equal(store.games.get(room.id)?.rematch_game_id, newGame.id);

  // Abort is allowed at ply 0 on the new game without Elo change
  const abortOk = await handleGameAction(BOB, { action: "abort", game_id: newGame.id }, { store, now });
  assert.equal(abortOk.status, 200);
  assert.equal((abortOk.body.game as GameRecord).status, "aborted");
});

test("automatic checkmate finishing and Elo update", async () => {
  const { store, now } = setup();

  const room = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: room.room_code }, { store, now });

  // Fool's Mate: 1. f3 e5 2. g4 Qh4#
  const seq = [
    [ALICE, "f2f3"],
    [BOB, "e7e5"],
    [ALICE, "g2g4"],
    [BOB, "d8h4"],
  ] as const;
  let lastGame: GameRecord | null = null;
  for (let i = 0; i < seq.length; i++) {
    const res = await handleGameAction(
      seq[i][0],
      { action: "move", game_id: room.id, uci: seq[i][1], expected_ply: i },
      { store, now },
    );
    assert.equal(res.status, 200);
    lastGame = res.body.game as GameRecord;
  }

  assert.ok(lastGame);
  assert.equal(lastGame.status, "finished");
  assert.equal(lastGame.result, "0-1");
  assert.equal(lastGame.end_reason, "checkmate");
  assert.equal(lastGame.white_rating_delta, -16);
  assert.equal(lastGame.black_rating_delta, 16);
  assert.equal(store.profiles.get(ALICE)?.rating, 1184);
  assert.equal(store.profiles.get(BOB)?.rating, 1216);
  assert.equal(store.profiles.get(ALICE)?.losses, 1);
  assert.equal(store.profiles.get(BOB)?.wins, 1);
});

test("50-move claim_draw, 75-move auto-draw, and optimistic concurrency conflict", async () => {
  const { store, now } = setup();

  // 50-move rule claim
  const r50 = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: r50.room_code }, { store, now });
  store.games.get(r50.id)!.fen = "4k3/8/8/8/8/8/4R3/4K3 w - - 100 60";
  const claim50 = await handleGameAction(ALICE, { action: "claim_draw", game_id: r50.id }, { store, now });
  assert.equal(claim50.status, 200);
  assert.equal((claim50.body.game as GameRecord).end_reason, "fiftyMoveRule");

  // 75-move rule automatic draw on move
  const r75 = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: r75.room_code }, { store, now });
  store.games.get(r75.id)!.fen = "4k3/8/8/8/8/8/4R3/4K3 w - - 149 85";
  const move75 = await handleGameAction(
    ALICE,
    { action: "move", game_id: r75.id, uci: "e2e3", expected_ply: 0 },
    { store, now },
  );
  assert.equal(move75.status, 200);
  assert.equal((move75.body.game as GameRecord).status, "finished");
  assert.equal((move75.body.game as GameRecord).end_reason, "seventyFiveMoveRule");

  // Optimistic concurrency conflict returns 409 CONFLICT
  const rConf = (await handleGameAction(
    ALICE,
    { action: "create_room", initial_seconds: 300, increment_seconds: 0, color_preference: "white" },
    { store, now },
  )).body.game as GameRecord;
  await handleGameAction(BOB, { action: "join_room", room_code: rConf.room_code }, { store, now });

  const racingStore: GameStore = {
    getGameById: (id) => store.getGameById(id),
    getGameByRoomCode: (code) => store.getGameByRoomCode(code),
    createPrivateRoom: (p) => store.createPrivateRoom(p),
    joinPrivateRoom: (a, b, c, d, e) => store.joinPrivateRoom(a, b, c, d, e),
    tryMatch: (a, b, c) => store.tryMatch(a, b, c),
    cancelMatch: (a) => store.cancelMatch(a),
    applyMove: async () => {
      throw new ConflictError("Concurrent update");
    },
    updateClocks: (a, b, c, d) => store.updateClocks(a, b, c, d),
    finishGame: (a, b, c) => store.finishGame(a, b, c),
    abortGame: (a, b, c) => store.abortGame(a, b, c),
    setDrawOffer: (a, b, c) => store.setDrawOffer(a, b, c),
    setRematchOffer: (a, b, c) => store.setRematchOffer(a, b, c),
    createRematchGame: (a, b) => store.createRematchGame(a, b),
  };

  const conflictRes = await handleGameAction(
    ALICE,
    { action: "move", game_id: rConf.id, uci: "e2e4", expected_ply: 0 },
    { store: racingStore, now },
  );
  assert.equal(conflictRes.status, 409);
  assert.equal((conflictRes.body.error as { code: string }).code, "CONFLICT");
});

