// Van Chess — Pure Game Action Handler (unit-testable with an in-memory datastore)

import {
  START_FEN,
  applyMove,
  countCurrentPositionRepetitions,
  hasInsufficientMaterial,
  hasInsufficientMaterialForColor,
  isCheckmate,
  isStalemate,
  oppositeColor,
  parseFen,
} from "../_shared/chess.ts";

export type GameStatus = "waiting" | "active" | "finished" | "aborted";
export type GameResult = "1-0" | "0-1" | "1/2-1/2" | "*";
export type EndReason =
  | "checkmate"
  | "stalemate"
  | "insufficientMaterial"
  | "threefoldRepetition"
  | "fivefoldRepetition"
  | "fiftyMoveRule"
  | "seventyFiveMoveRule"
  | "agreement"
  | "resignation"
  | "timeout"
  | "timeoutVsInsufficientMaterial"
  | "abandoned";

export interface GameRecord {
  id: string;
  room_code: string | null;
  is_private: boolean;
  status: GameStatus;
  white_id: string | null;
  black_id: string | null;
  white_name?: string | null;
  black_name?: string | null;
  white_rating?: number | null;
  black_rating?: number | null;
  initial_seconds: number;
  increment_seconds: number;
  fen: string;
  moves: string[];
  ply: number;
  white_ms_left: number;
  black_ms_left: number;
  turn_started_at: string | null;
  server_now?: string;
  result: GameResult | null;
  end_reason: EndReason | null;
  draw_offer_by: string | null;
  rematch_offer_by: string | null;
  rematch_game_id: string | null;
  white_rating_delta: number | null;
  black_rating_delta: number | null;
  version: number;
  created_at: string;
  updated_at: string;
}

export class ConflictError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "ConflictError";
  }
}

export interface CreateRoomParams {
  room_code: string;
  white_id: string | null;
  black_id: string | null;
  initial_seconds: number;
  increment_seconds: number;
}

export interface ApplyMoveParams {
  game_id: string;
  expected_version: number;
  expected_ply: number;
  uci: string;
  san: string;
  fen_after: string;
  mover_id: string;
  white_ms_left: number;
  black_ms_left: number;
  mover_ms_left: number;
  turn_started_at: string;
}

export interface GameStore {
  getGameById(id: string): Promise<GameRecord | null>;
  getGameByRoomCode(roomCode: string): Promise<GameRecord | null>;
  createPrivateRoom(params: CreateRoomParams): Promise<GameRecord>;
  joinPrivateRoom(
    gameId: string,
    expectedVersion: number,
    whiteId: string,
    blackId: string,
    turnStartedAt: string,
  ): Promise<GameRecord>;
  tryMatch(userId: string, initialSeconds: number, incrementSeconds: number): Promise<GameRecord>;
  cancelMatch(userId: string): Promise<void>;
  applyMove(params: ApplyMoveParams): Promise<GameRecord>;
  updateClocks(
    gameId: string,
    expectedVersion: number,
    whiteMsLeft: number,
    blackMsLeft: number,
  ): Promise<GameRecord>;
  finishGame(gameId: string, result: "1-0" | "0-1" | "1/2-1/2", reason: EndReason): Promise<GameRecord>;
  abortGame(gameId: string, expectedVersion: number, userId: string): Promise<GameRecord>;
  setDrawOffer(gameId: string, expectedVersion: number, offeredBy: string | null): Promise<GameRecord>;
  setRematchOffer(gameId: string, expectedVersion: number, offeredBy: string | null): Promise<GameRecord>;
  createRematchGame(oldGame: GameRecord, turnStartedAt: string): Promise<GameRecord>;
}

export interface ActionRequest {
  action?: string;
  [key: string]: unknown;
}

export interface ActionResponse {
  status: number;
  body: Record<string, unknown>;
}

export interface HandlerDeps {
  store: GameStore;
  now?: () => Date;
  random?: () => number;
}

const ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

function errorResponse(status: number, code: string, message: string): ActionResponse {
  return {
    status,
    body: { error: { code, message } },
  };
}

function gameResponse(game: GameRecord, nowIso: string, extra?: Record<string, unknown>): ActionResponse {
  return {
    status: 200,
    body: {
      game: { ...game, server_now: nowIso },
      server_now: nowIso,
      ...(extra ?? {}),
    },
  };
}

function isParticipant(game: GameRecord, userId: string): boolean {
  return game.white_id === userId || game.black_id === userId;
}

function opponentOf(game: GameRecord, userId: string): string | null {
  if (game.white_id === userId) return game.black_id;
  if (game.black_id === userId) return game.white_id;
  return null;
}

function isValidTimeControl(initialSeconds: unknown, incrementSeconds: unknown): boolean {
  return (
    typeof initialSeconds === "number" &&
    Number.isInteger(initialSeconds) &&
    initialSeconds >= 0 &&
    initialSeconds <= 86400 &&
    typeof incrementSeconds === "number" &&
    Number.isInteger(incrementSeconds) &&
    incrementSeconds >= 0 &&
    incrementSeconds <= 300
  );
}

function generateRoomCode(random: () => number): string {
  let code = "";
  for (let i = 0; i < 6; i++) {
    const idx = Math.floor(random() * ROOM_CODE_ALPHABET.length) % ROOM_CODE_ALPHABET.length;
    code += ROOM_CODE_ALPHABET[idx];
  }
  return code;
}

function parseElapsedMs(turnStartedAt: string | null, nowMs: number): number {
  if (!turnStartedAt) return 0;
  const startedMs = Date.parse(turnStartedAt);
  if (!Number.isFinite(startedMs)) return 0;
  return Math.max(0, nowMs - startedMs);
}

export async function handleGameAction(
  userId: string | null | undefined,
  payload: ActionRequest,
  deps: HandlerDeps,
): Promise<ActionResponse> {
  if (!userId || typeof userId !== "string" || userId.trim() === "") {
    return errorResponse(401, "UNAUTHORIZED", "Authentication required");
  }

  const action = payload?.action;
  if (typeof action !== "string" || action.trim() === "") {
    return errorResponse(400, "INVALID_ACTION", "Missing or invalid action");
  }

  const nowDate = (deps.now ?? (() => new Date()))();
  const nowMs = nowDate.getTime();
  const nowIso = nowDate.toISOString();
  const random = deps.random ?? Math.random;
  const { store } = deps;

  try {
    switch (action) {
      case "create_room": {
        const initialSeconds = payload.initial_seconds;
        const incrementSeconds = payload.increment_seconds ?? 0;
        const colorPreference = (payload.color_preference ?? "random") as string;

        if (!isValidTimeControl(initialSeconds, incrementSeconds)) {
          return errorResponse(400, "INVALID_TIME_CONTROL", "Invalid time control parameters");
        }
        if (colorPreference !== "white" && colorPreference !== "black" && colorPreference !== "random") {
          return errorResponse(400, "INVALID_COLOR_PREFERENCE", "color_preference must be white, black, or random");
        }

        const asWhite =
          colorPreference === "white"
            ? true
            : colorPreference === "black"
              ? false
              : random() < 0.5;

        let created: GameRecord | null = null;
        for (let attempt = 0; attempt < 5; attempt++) {
          const roomCode = generateRoomCode(random);
          try {
            created = await store.createPrivateRoom({
              room_code: roomCode,
              white_id: asWhite ? userId : null,
              black_id: asWhite ? null : userId,
              initial_seconds: initialSeconds as number,
              increment_seconds: incrementSeconds as number,
            });
            break;
          } catch (err) {
            if (err instanceof ConflictError && attempt < 4) continue;
            throw err;
          }
        }
        if (!created) {
          return errorResponse(500, "ROOM_CREATION_FAILED", "Could not allocate unique room code");
        }
        return gameResponse(created, nowIso);
      }

      case "join_room": {
        const rawCode = payload.room_code;
        if (typeof rawCode !== "string" || !/^[A-Za-z0-9]{6}$/.test(rawCode.trim())) {
          return errorResponse(400, "INVALID_ROOM_CODE", "A valid 6-character room code is required");
        }
        const roomCode = rawCode.trim().toUpperCase();
        const game = await store.getGameByRoomCode(roomCode);
        if (!game || !game.is_private) {
          return errorResponse(404, "ROOM_NOT_FOUND", "Private room not found");
        }
        if (game.white_id === userId || game.black_id === userId) {
          return errorResponse(400, "CANNOT_JOIN_OWN_ROOM", "You are already in this room");
        }
        if (game.status !== "waiting") {
          return errorResponse(409, "ROOM_UNAVAILABLE", "Room is no longer waiting for a player");
        }
        if (game.white_id !== null && game.black_id !== null) {
          return errorResponse(409, "ROOM_FULL", "Room is already full");
        }

        const whiteId = game.white_id ?? userId;
        const blackId = game.black_id ?? userId;
        const joined = await store.joinPrivateRoom(game.id, game.version, whiteId, blackId, nowIso);
        return gameResponse(joined, nowIso);
      }

      case "find_match": {
        const initialSeconds = payload.initial_seconds;
        const incrementSeconds = payload.increment_seconds ?? 0;
        if (!isValidTimeControl(initialSeconds, incrementSeconds)) {
          return errorResponse(400, "INVALID_TIME_CONTROL", "Invalid time control parameters");
        }
        const game = await store.tryMatch(
          userId,
          initialSeconds as number,
          incrementSeconds as number,
        );
        return gameResponse(game, nowIso);
      }

      case "cancel_match": {
        await store.cancelMatch(userId);
        return {
          status: 200,
          body: { cancelled: true, server_now: nowIso },
        };
      }

      case "sync": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) {
          return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        }
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        return gameResponse(game, nowIso);
      }

      case "move": {
        const gameId = payload.game_id;
        const uci = payload.uci;
        const expectedPly = payload.expected_ply;

        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        if (typeof uci !== "string" || uci.trim() === "") {
          return errorResponse(400, "INVALID_MOVE", "Missing uci move");
        }
        if (typeof expectedPly !== "number" || !Number.isInteger(expectedPly) || expectedPly < 0) {
          return errorResponse(400, "INVALID_EXPECTED_PLY", "expected_ply must be a non-negative integer");
        }

        const game = await store.getGameById(gameId);
        if (!game) {
          return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        }
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }
        if (expectedPly !== game.ply) {
          return errorResponse(
            409,
            "PLY_MISMATCH",
            `Expected ply ${expectedPly} does not match current ply ${game.ply}`,
          );
        }

        const pos = parseFen(game.fen);
        const moverIsWhite = pos.sideToMove === "w";
        const expectedMoverId = moverIsWhite ? game.white_id : game.black_id;
        if (expectedMoverId !== userId) {
          return errorResponse(403, "NOT_YOUR_TURN", "It is not your turn to move");
        }

        // Server-authoritative clock check
        let whiteMsLeft = game.white_ms_left;
        let blackMsLeft = game.black_ms_left;
        let moverMsLeft = moverIsWhite ? whiteMsLeft : blackMsLeft;

        if (game.initial_seconds > 0) {
          const elapsed = parseElapsedMs(game.turn_started_at, nowMs);
          const remainingBeforeInc = moverMsLeft - elapsed;
          if (remainingBeforeInc <= 0) {
            // Mover flagged on time before completing the move.
            const zeroedWhite = moverIsWhite ? 0 : whiteMsLeft;
            const zeroedBlack = moverIsWhite ? blackMsLeft : 0;
            await store.updateClocks(game.id, game.version, zeroedWhite, zeroedBlack);

            const oppColor = oppositeColor(pos.sideToMove);
            const oppInsufficient = hasInsufficientMaterialForColor(pos, oppColor);
            const finished = await store.finishGame(
              game.id,
              oppInsufficient ? "1/2-1/2" : moverIsWhite ? "0-1" : "1-0",
              oppInsufficient ? "timeoutVsInsufficientMaterial" : "timeout",
            );
            return gameResponse(finished, nowIso);
          }

          moverMsLeft = remainingBeforeInc + game.increment_seconds * 1000;
          if (moverIsWhite) whiteMsLeft = moverMsLeft;
          else blackMsLeft = moverMsLeft;
        } else {
          whiteMsLeft = 0;
          blackMsLeft = 0;
          moverMsLeft = 0;
        }

        // Validate move legality server-side
        const applied = applyMove(pos, uci);
        if (!applied) {
          return errorResponse(400, "ILLEGAL_MOVE", `Move '${uci}' is not legal in the current position`);
        }

        // Persist move with optimistic concurrency on version and ply
        let updated = await store.applyMove({
          game_id: game.id,
          expected_version: game.version,
          expected_ply: game.ply,
          uci: applied.uci,
          san: applied.san,
          fen_after: applied.fen,
          mover_id: userId,
          white_ms_left: whiteMsLeft,
          black_ms_left: blackMsLeft,
          mover_ms_left: moverMsLeft,
          turn_started_at: nowIso,
        });

        // Automatic terminal rules (FIDE order: checkmate overrides 75-move/5-fold draw)
        const nextPos = applied.position;
        if (isCheckmate(nextPos)) {
          updated = await store.finishGame(
            updated.id,
            moverIsWhite ? "1-0" : "0-1",
            "checkmate",
          );
        } else if (isStalemate(nextPos)) {
          updated = await store.finishGame(updated.id, "1/2-1/2", "stalemate");
        } else if (hasInsufficientMaterial(nextPos)) {
          updated = await store.finishGame(updated.id, "1/2-1/2", "insufficientMaterial");
        } else {
          let reps = 1;
          if (updated.moves.length > 0) {
            try {
              reps = countCurrentPositionRepetitions(updated.moves, START_FEN);
            } catch {
              // Custom starting FEN without full history; skip history-based repetition check.
              reps = 1;
            }
          }
          if (reps >= 5) {
            updated = await store.finishGame(updated.id, "1/2-1/2", "fivefoldRepetition");
          } else if (nextPos.halfmoveClock >= 150) {
            updated = await store.finishGame(updated.id, "1/2-1/2", "seventyFiveMoveRule");
          }
        }

        return gameResponse(updated, nowIso);
      }

      case "resign": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }
        const result: "1-0" | "0-1" = game.white_id === userId ? "0-1" : "1-0";
        const finished = await store.finishGame(game.id, result, "resignation");
        return gameResponse(finished, nowIso);
      }

      case "offer_draw": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }
        if (game.draw_offer_by === userId) {
          return errorResponse(409, "DRAW_ALREADY_OFFERED", "You already have a pending draw offer");
        }
        // Mutual offer agrees the draw immediately
        if (game.draw_offer_by !== null && game.draw_offer_by !== userId) {
          const finished = await store.finishGame(game.id, "1/2-1/2", "agreement");
          return gameResponse(finished, nowIso);
        }
        const updated = await store.setDrawOffer(game.id, game.version, userId);
        return gameResponse(updated, nowIso);
      }

      case "respond_draw": {
        const gameId = payload.game_id;
        const accept = payload.accept;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        if (typeof accept !== "boolean") {
          return errorResponse(400, "INVALID_ACCEPT", "accept must be a boolean");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }
        if (!game.draw_offer_by || game.draw_offer_by === userId) {
          return errorResponse(409, "NO_DRAW_OFFER", "There is no pending draw offer from your opponent");
        }
        if (accept) {
          const finished = await store.finishGame(game.id, "1/2-1/2", "agreement");
          return gameResponse(finished, nowIso);
        }
        const updated = await store.setDrawOffer(game.id, game.version, null);
        return gameResponse(updated, nowIso);
      }

      case "claim_timeout": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }
        if (game.initial_seconds <= 0) {
          return errorResponse(400, "UNLIMITED_CLOCK", "Cannot claim timeout in an unlimited game");
        }

        const pos = parseFen(game.fen);
        const activeIsWhite = pos.sideToMove === "w";
        const activeMs = activeIsWhite ? game.white_ms_left : game.black_ms_left;
        const elapsed = parseElapsedMs(game.turn_started_at, nowMs);
        if (activeMs - elapsed > 0) {
          return errorResponse(409, "CLOCK_NOT_EXPIRED", "Active player's clock has not expired");
        }

        const zeroedWhite = activeIsWhite ? 0 : game.white_ms_left;
        const zeroedBlack = activeIsWhite ? game.black_ms_left : 0;
        await store.updateClocks(game.id, game.version, zeroedWhite, zeroedBlack);

        const nonFlaggedColor = oppositeColor(pos.sideToMove);
        const nonFlaggedInsufficient = hasInsufficientMaterialForColor(pos, nonFlaggedColor);
        const finished = await store.finishGame(
          game.id,
          nonFlaggedInsufficient ? "1/2-1/2" : activeIsWhite ? "0-1" : "1-0",
          nonFlaggedInsufficient ? "timeoutVsInsufficientMaterial" : "timeout",
        );
        return gameResponse(finished, nowIso);
      }

      case "claim_draw": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "active") {
          return errorResponse(409, "GAME_NOT_ACTIVE", "Game is not active");
        }

        const pos = parseFen(game.fen);
        let reps = 1;
        if (game.moves.length > 0) {
          try {
            reps = countCurrentPositionRepetitions(game.moves, START_FEN);
          } catch {
            reps = 1;
          }
        }
        if (reps >= 3) {
          const finished = await store.finishGame(game.id, "1/2-1/2", "threefoldRepetition");
          return gameResponse(finished, nowIso);
        }
        if (pos.halfmoveClock >= 100) {
          const finished = await store.finishGame(game.id, "1/2-1/2", "fiftyMoveRule");
          return gameResponse(finished, nowIso);
        }
        return errorResponse(
          409,
          "DRAW_CLAIM_INVALID",
          "Neither threefold repetition nor the 50-move rule currently applies",
        );
      }

      case "abort": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        const canAbort = game.status === "waiting" || (game.status === "active" && game.ply < 2);
        if (!canAbort) {
          return errorResponse(409, "CANNOT_ABORT", "Game can only be aborted while waiting or before move 2");
        }
        const aborted = await store.abortGame(game.id, game.version, userId);
        return gameResponse(aborted, nowIso);
      }

      case "request_rematch": {
        const gameId = payload.game_id;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "finished" && game.status !== "aborted") {
          return errorResponse(409, "GAME_NOT_FINISHED", "Rematch can only be requested after the game ends");
        }
        if (!opponentOf(game, userId)) {
          return errorResponse(409, "NO_OPPONENT", "Cannot request rematch without an opponent");
        }
        if (game.rematch_game_id) {
          return errorResponse(409, "REMATCH_ALREADY_CREATED", "A rematch game has already been created");
        }
        if (game.rematch_offer_by === userId) {
          return gameResponse(game, nowIso);
        }
        const updated = await store.setRematchOffer(game.id, game.version, userId);
        return gameResponse(updated, nowIso);
      }

      case "respond_rematch": {
        const gameId = payload.game_id;
        const accept = payload.accept;
        if (typeof gameId !== "string" || gameId.trim() === "") {
          return errorResponse(400, "INVALID_GAME_ID", "Missing game_id");
        }
        if (typeof accept !== "boolean") {
          return errorResponse(400, "INVALID_ACCEPT", "accept must be a boolean");
        }
        const game = await store.getGameById(gameId);
        if (!game) return errorResponse(404, "GAME_NOT_FOUND", "Game not found");
        if (!isParticipant(game, userId)) {
          return errorResponse(403, "NOT_PARTICIPANT", "You are not a participant in this game");
        }
        if (game.status !== "finished" && game.status !== "aborted") {
          return errorResponse(409, "GAME_NOT_FINISHED", "Rematch is only valid on a completed game");
        }
        if (game.rematch_game_id) {
          return errorResponse(409, "REMATCH_ALREADY_CREATED", "A rematch game has already been created");
        }
        if (!game.rematch_offer_by || game.rematch_offer_by === userId) {
          return errorResponse(409, "NO_REMATCH_OFFER", "There is no pending rematch offer from your opponent");
        }
        if (!accept) {
          const declined = await store.setRematchOffer(game.id, game.version, null);
          return gameResponse(declined, nowIso);
        }
        const newGame = await store.createRematchGame(game, nowIso);
        return gameResponse(newGame, nowIso, { original_game_id: game.id });
      }

      default:
        return errorResponse(400, "UNKNOWN_ACTION", `Unsupported action: ${action}`);
    }
  } catch (err) {
    if (err instanceof ConflictError) {
      return errorResponse(409, "CONFLICT", err.message);
    }
    const message = err instanceof Error ? err.message : "Internal server error";
    return errorResponse(500, "INTERNAL_ERROR", message);
  }
}
