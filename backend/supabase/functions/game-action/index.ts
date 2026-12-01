// Van Chess — Supabase Edge Function (Deno)
// Verifies caller JWT via Supabase Auth, then performs authoritative writes using SUPABASE_SERVICE_ROLE_KEY.

import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import {
  ConflictError,
  handleGameAction,
  type ActionRequest,
  type ApplyMoveParams,
  type CreateRoomParams,
  type EndReason,
  type GameRecord,
  type GameStore,
} from "./handler.ts";

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface RawGameRow extends GameRecord {
  white?: { username: string; rating: number } | null;
  black?: { username: string; rating: number } | null;
}

const GAME_SELECT =
  "*, white:profiles!games_white_id_fkey(username, rating), black:profiles!games_black_id_fkey(username, rating)";

function normalizeGameRow(row: RawGameRow): GameRecord {
  const { white, black, ...rest } = row;
  return {
    ...rest,
    moves: Array.isArray(rest.moves) ? rest.moves : [],
    white_name: white?.username ?? rest.white_name ?? null,
    black_name: black?.username ?? rest.black_name ?? null,
    white_rating: white?.rating ?? rest.white_rating ?? null,
    black_rating: black?.rating ?? rest.black_rating ?? null,
  };
}

class SupabaseGameStore implements GameStore {
  private readonly admin: SupabaseClient;

  constructor(admin: SupabaseClient) {
    this.admin = admin;
  }

  async getGameById(id: string): Promise<GameRecord | null> {
    const { data, error } = await this.admin
      .from("games")
      .select(GAME_SELECT)
      .eq("id", id)
      .maybeSingle();

    if (error) throw new Error(error.message);
    return data ? normalizeGameRow(data as unknown as RawGameRow) : null;
  }

  async getGameByRoomCode(roomCode: string): Promise<GameRecord | null> {
    const { data, error } = await this.admin
      .from("games")
      .select(GAME_SELECT)
      .eq("room_code", roomCode)
      .maybeSingle();

    if (error) throw new Error(error.message);
    return data ? normalizeGameRow(data as unknown as RawGameRow) : null;
  }

  async createPrivateRoom(params: CreateRoomParams): Promise<GameRecord> {
    const initialMs = params.initial_seconds * 1000;
    const { data, error } = await this.admin
      .from("games")
      .insert({
        room_code: params.room_code,
        is_private: true,
        status: "waiting",
        white_id: params.white_id,
        black_id: params.black_id,
        initial_seconds: params.initial_seconds,
        increment_seconds: params.increment_seconds,
        white_ms_left: initialMs,
        black_ms_left: initialMs,
        result: "*",
      })
      .select(GAME_SELECT)
      .single();

    if (error) {
      if (error.code === "23505") {
        throw new ConflictError("Room code collision");
      }
      throw new Error(error.message);
    }
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async joinPrivateRoom(
    gameId: string,
    expectedVersion: number,
    whiteId: string,
    blackId: string,
    turnStartedAt: string,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin
      .from("games")
      .update({
        status: "active",
        white_id: whiteId,
        black_id: blackId,
        turn_started_at: turnStartedAt,
        result: "*",
        version: expectedVersion + 1,
        updated_at: turnStartedAt,
      })
      .eq("id", gameId)
      .eq("status", "waiting")
      .eq("version", expectedVersion)
      .select(GAME_SELECT)
      .maybeSingle();

    if (error) throw new Error(error.message);
    if (!data) {
      throw new ConflictError("Room state changed concurrently");
    }
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async tryMatch(
    userId: string,
    initialSeconds: number,
    incrementSeconds: number,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin.rpc("try_match", {
      p_user_id: userId,
      p_initial_seconds: initialSeconds,
      p_increment_seconds: incrementSeconds,
    });
    if (error) throw new Error(error.message);
    const raw = data as GameRecord;
    const enriched = await this.getGameById(raw.id);
    return enriched ?? raw;
  }

  async cancelMatch(userId: string): Promise<void> {
    const { error: qErr } = await this.admin
      .from("matchmaking_queue")
      .delete()
      .eq("user_id", userId);
    if (qErr) throw new Error(qErr.message);

    const { error: gErr } = await this.admin
      .from("games")
      .update({
        status: "aborted",
        result: "*",
        end_reason: "abandoned",
        updated_at: new Date().toISOString(),
      })
      .eq("status", "waiting")
      .eq("is_private", false)
      .or(`white_id.eq.${userId},black_id.eq.${userId}`);
    if (gErr) throw new Error(gErr.message);
  }

  async applyMove(params: ApplyMoveParams): Promise<GameRecord> {
    const { data, error } = await this.admin.rpc("apply_move", {
      p_game_id: params.game_id,
      p_expected_version: params.expected_version,
      p_expected_ply: params.expected_ply,
      p_uci: params.uci,
      p_san: params.san,
      p_fen_after: params.fen_after,
      p_mover_id: params.mover_id,
      p_white_ms_left: params.white_ms_left,
      p_black_ms_left: params.black_ms_left,
      p_mover_ms_left: params.mover_ms_left,
      p_turn_started_at: params.turn_started_at,
    });

    if (error) {
      if (error.code === "40001" || error.message.includes("CONFLICT")) {
        throw new ConflictError(error.message);
      }
      throw new Error(error.message);
    }
    const raw = data as GameRecord;
    const enriched = await this.getGameById(raw.id);
    return enriched ?? raw;
  }

  async updateClocks(
    gameId: string,
    expectedVersion: number,
    whiteMsLeft: number,
    blackMsLeft: number,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin
      .from("games")
      .update({
        white_ms_left: whiteMsLeft,
        black_ms_left: blackMsLeft,
        version: expectedVersion + 1,
        updated_at: new Date().toISOString(),
      })
      .eq("id", gameId)
      .eq("version", expectedVersion)
      .select(GAME_SELECT)
      .maybeSingle();

    if (error) throw new Error(error.message);
    if (!data) throw new ConflictError("Game state changed concurrently");
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async finishGame(
    gameId: string,
    result: "1-0" | "0-1" | "1/2-1/2",
    reason: EndReason,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin.rpc("finish_game", {
      p_game_id: gameId,
      p_result: result,
      p_reason: reason,
    });
    if (error) throw new Error(error.message);
    const raw = data as GameRecord;
    const enriched = await this.getGameById(raw.id);
    return enriched ?? raw;
  }

  async abortGame(gameId: string, expectedVersion: number, userId: string): Promise<GameRecord> {
    await this.admin.from("matchmaking_queue").delete().eq("user_id", userId);

    const { data, error } = await this.admin
      .from("games")
      .update({
        status: "aborted",
        result: "*",
        end_reason: "abandoned",
        draw_offer_by: null,
        version: expectedVersion + 1,
        updated_at: new Date().toISOString(),
      })
      .eq("id", gameId)
      .eq("version", expectedVersion)
      .select(GAME_SELECT)
      .maybeSingle();

    if (error) throw new Error(error.message);
    if (!data) throw new ConflictError("Game state changed concurrently");
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async setDrawOffer(
    gameId: string,
    expectedVersion: number,
    offeredBy: string | null,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin
      .from("games")
      .update({
        draw_offer_by: offeredBy,
        version: expectedVersion + 1,
        updated_at: new Date().toISOString(),
      })
      .eq("id", gameId)
      .eq("status", "active")
      .eq("version", expectedVersion)
      .select(GAME_SELECT)
      .maybeSingle();

    if (error) throw new Error(error.message);
    if (!data) throw new ConflictError("Game state changed concurrently");
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async setRematchOffer(
    gameId: string,
    expectedVersion: number,
    offeredBy: string | null,
  ): Promise<GameRecord> {
    const { data, error } = await this.admin
      .from("games")
      .update({
        rematch_offer_by: offeredBy,
        version: expectedVersion + 1,
        updated_at: new Date().toISOString(),
      })
      .eq("id", gameId)
      .eq("version", expectedVersion)
      .select(GAME_SELECT)
      .maybeSingle();

    if (error) throw new Error(error.message);
    if (!data) throw new ConflictError("Game state changed concurrently");
    return normalizeGameRow(data as unknown as RawGameRow);
  }

  async createRematchGame(oldGame: GameRecord, turnStartedAt: string): Promise<GameRecord> {
    const initialMs = oldGame.initial_seconds * 1000;
    const { data: created, error: createErr } = await this.admin
      .from("games")
      .insert({
        is_private: oldGame.is_private,
        status: "active",
        white_id: oldGame.black_id,
        black_id: oldGame.white_id,
        initial_seconds: oldGame.initial_seconds,
        increment_seconds: oldGame.increment_seconds,
        white_ms_left: initialMs,
        black_ms_left: initialMs,
        turn_started_at: turnStartedAt,
        result: "*",
      })
      .select(GAME_SELECT)
      .single();

    if (createErr) throw new Error(createErr.message);
    const newGame = normalizeGameRow(created as unknown as RawGameRow);

    const { data: linked, error: linkErr } = await this.admin
      .from("games")
      .update({
        rematch_game_id: newGame.id,
        rematch_offer_by: null,
        version: oldGame.version + 1,
        updated_at: turnStartedAt,
      })
      .eq("id", oldGame.id)
      .eq("version", oldGame.version)
      .is("rematch_game_id", null)
      .select("id")
      .maybeSingle();

    if (linkErr || !linked) {
      // Clean up orphan rematch if concurrent request won.
      await this.admin.from("games").delete().eq("id", newGame.id);
      throw new ConflictError("Rematch was already accepted concurrently");
    }

    return newGame;
  }
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "application/json",
    },
  });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return jsonResponse(405, {
      error: { code: "METHOD_NOT_ALLOWED", message: "Only POST requests are supported" },
    });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse(500, {
      error: { code: "SERVER_MISCONFIGURED", message: "Supabase server credentials are not configured" },
    });
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!match) {
    return jsonResponse(401, {
      error: { code: "UNAUTHORIZED", message: "Missing Bearer Authorization header" },
    });
  }
  const jwt = match[1].trim();

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: userData, error: authErr } = await admin.auth.getUser(jwt);
  if (authErr || !userData?.user) {
    return jsonResponse(401, {
      error: { code: "INVALID_TOKEN", message: "Invalid or expired authentication token" },
    });
  }

  let payload: ActionRequest;
  try {
    payload = (await req.json()) as ActionRequest;
  } catch {
    return jsonResponse(400, {
      error: { code: "INVALID_JSON", message: "Request body must be valid JSON" },
    });
  }

  const store = new SupabaseGameStore(admin);
  const result = await handleGameAction(userData.user.id, payload, { store });
  return jsonResponse(result.status, result.body);
});
