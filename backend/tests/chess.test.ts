import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import {
  START_FEN,
  applyMove,
  countCurrentPositionRepetitions,
  hasInsufficientMaterial,
  hasInsufficientMaterialForColor,
  isCheckmate,
  isInCheck,
  isStalemate,
  legalMoves,
  moveToUci,
  parseFen,
  perft,
  repetitionKey,
  toFen,
} from "../supabase/functions/_shared/chess.ts";

interface PerftPosition {
  name: string;
  fen: string;
  quick: Record<string, number>;
  deep: Record<string, number>;
}

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const perftPath = path.resolve(__dirname, "../../docs/test-vectors/perft.json");
const perftData = JSON.parse(fs.readFileSync(perftPath, "utf8")) as {
  positions: PerftPosition[];
};

test("shared perft quick test vectors match exact node counts", () => {
  assert.ok(perftData.positions.length >= 11, "Expected at least 11 perft positions");

  for (const entry of perftData.positions) {
    const pos = parseFen(entry.fen);
    assert.equal(toFen(pos), entry.fen, `FEN round-trip failed for ${entry.name}`);

    for (const [depthStr, expected] of Object.entries(entry.quick)) {
      const depth = Number.parseInt(depthStr, 10);
      const actual = perft(pos, depth);
      assert.equal(
        actual,
        expected,
        `perft mismatch for ${entry.name} depth ${depth}: expected ${expected}, got ${actual}`,
      );
    }
  }
});

test("castling rules: kingside, queenside, through check, and rights loss", () => {
  // Both sides can castle when clear and not in check
  const openCastle = parseFen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1");
  const wMoves = legalMoves(openCastle).map(moveToUci);
  assert.ok(wMoves.includes("e1g1"), "White kingside castling should be legal");
  assert.ok(wMoves.includes("e1c1"), "White queenside castling should be legal");

  const wkApplied = applyMove(openCastle, "e1g1");
  assert.ok(wkApplied);
  assert.equal(wkApplied.san, "O-O");
  assert.equal(wkApplied.fen, "r3k2r/8/8/8/8/8/8/R4RK1 b kq - 1 1");

  const wqApplied = applyMove(openCastle, "e1c1");
  assert.ok(wqApplied);
  assert.equal(wqApplied.san, "O-O-O");
  assert.equal(wqApplied.fen, "r3k2r/8/8/8/8/8/8/2KR3R b kq - 1 1");

  // Cannot castle through check (f1 attacked by black rook on f8)
  const throughCheck = parseFen("5r2/8/8/8/8/8/8/R3K2R w KQ - 0 1");
  const tcMoves = legalMoves(throughCheck).map(moveToUci);
  assert.ok(!tcMoves.includes("e1g1"), "Cannot castle through attacked f1");
  assert.ok(tcMoves.includes("e1c1"), "Queenside castling should remain legal");

  // Cannot castle out of check
  const inCheck = parseFen("4r3/8/8/8/8/8/8/R3K2R w KQ - 0 1");
  const icMoves = legalMoves(inCheck).map(moveToUci);
  assert.ok(!icMoves.includes("e1g1"));
  assert.ok(!icMoves.includes("e1c1"));

  // Capturing rook on h8 removes black kingside castling right
  const rookCapture = parseFen("r3k2r/8/8/8/8/8/1B6/R3K2R w KQkq - 0 1");
  const cap = applyMove(rookCapture, "b2h8");
  assert.ok(cap);
  assert.equal(cap.fen.split(" ")[2], "KQq");
});

test("en passant capture and horizontal discovered check pin", () => {
  // Normal en passant capture
  const normalEp = parseFen("rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3");
  const res = applyMove(normalEp, "e5d6");
  assert.ok(res);
  assert.equal(res.san, "exd6");
  assert.equal(res.fen, "rnbqkbnr/ppp1pppp/3P4/8/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 3");

  // Horizontal pin: white king on a5, white pawn on c5, black pawn just played d7d5, black rook on h5.
  // Capturing c5xd6 would expose white king on a5 to black rook on h5!
  const pinnedEp = parseFen("8/8/8/K1Pp3r/8/8/8/7k w - d6 0 1");
  const moves = legalMoves(pinnedEp).map(moveToUci);
  assert.ok(!moves.includes("c5d6"), "En passant exposing king to rook must be illegal");
  // Repetition key should ignore ineffective EP square
  assert.equal(repetitionKey(pinnedEp).endsWith(" -"), true);
});

test("promotions: all 4 pieces, missing promotion rejected, check/mate suffix", () => {
  const pos = parseFen("3k4/4P3/8/8/8/8/8/4K3 w - - 0 1");
  assert.equal(applyMove(pos, "e7e8"), null, "Promotion without piece suffix must be rejected");

  const q = applyMove(pos, "e7e8q");
  assert.ok(q);
  assert.equal(q.san, "e8=Q+");

  const r = applyMove(pos, "e7e8r");
  assert.ok(r);
  assert.equal(r.san, "e8=R+");

  const b = applyMove(pos, "e7e8b");
  assert.ok(b);
  assert.equal(b.san, "e8=B");

  const n = applyMove(pos, "e7e8n");
  assert.ok(n);
  assert.equal(n.san, "e8=N");
});

test("checkmate (Fool's Mate) and stalemate detection", () => {
  let pos = parseFen(START_FEN);
  const seq = ["f2f3", "e7e5", "g2g4", "d8h4"];
  let lastSan = "";
  for (const uci of seq) {
    const applied = applyMove(pos, uci);
    assert.ok(applied, `Expected ${uci} to be legal`);
    pos = applied.position;
    lastSan = applied.san;
  }
  assert.equal(lastSan, "Qh4#");
  assert.equal(isInCheck(pos), true);
  assert.equal(isCheckmate(pos), true);
  assert.equal(isStalemate(pos), false);

  // Stalemate: black king on h8, white queen on f7, white king on g6
  const stale = parseFen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1");
  assert.equal(isInCheck(stale), false);
  assert.equal(isCheckmate(stale), false);
  assert.equal(isStalemate(stale), true);
});

test("insufficient material (dead position and timeout per-color rule)", () => {
  // K vs K
  assert.equal(hasInsufficientMaterial(parseFen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")), true);
  // K+B vs K
  assert.equal(hasInsufficientMaterial(parseFen("4k3/8/8/8/8/8/2B5/4K3 w - - 0 1")), true);
  // K+N vs K
  assert.equal(hasInsufficientMaterial(parseFen("4k3/8/8/8/8/8/2N5/4K3 w - - 0 1")), true);
  // K+B vs K+B on same color squares (c1 = dark, f8 = dark)
  assert.equal(hasInsufficientMaterial(parseFen("4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1")), true);
  // K+B vs K+B on opposite color squares (c1 = dark, c8 = light)
  assert.equal(hasInsufficientMaterial(parseFen("2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1")), false);
  // K+P vs K is NOT insufficient
  assert.equal(hasInsufficientMaterial(parseFen("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")), false);

  // Per-color timeout insufficient material:
  // White has K+Q, Black has lone K -> White can mate (false), Black cannot (true)
  const kqVsK = parseFen("4k3/8/8/8/8/8/4Q3/4K3 w - - 0 1");
  assert.equal(hasInsufficientMaterialForColor(kqVsK, "w"), false);
  assert.equal(hasInsufficientMaterialForColor(kqVsK, "b"), true);

  // White has K+B(light)+B(dark) -> can mate (false)
  const twoBishops = parseFen("4k3/8/8/8/8/8/2BB4/4K3 w - - 0 1");
  assert.equal(hasInsufficientMaterialForColor(twoBishops, "w"), false);
});

test("threefold and fivefold repetition counting", () => {
  // Repeat start position via Ng1-f3, Ng8-f6, Nf3-g1, Nf6-g8
  const cycle = ["g1f3", "g8f6", "f3g1", "f6g8"];
  assert.equal(countCurrentPositionRepetitions(cycle), 2);
  assert.equal(countCurrentPositionRepetitions([...cycle, ...cycle]), 3);
  assert.equal(countCurrentPositionRepetitions([...cycle, ...cycle, ...cycle, ...cycle]), 5);
});

test("SAN disambiguation by file and rank", () => {
  // Two white rooks on a1 and h1 (with king on e2) moving to d1 -> file disambiguation Rad1
  const fileDisambig = parseFen("4k3/8/8/8/8/8/4K3/R6R w - - 0 1");
  const m1 = applyMove(fileDisambig, "a1d1");
  assert.ok(m1);
  assert.equal(m1.san, "Rad1");

  // Two white rooks on a1 and a8 moving to a4 -> rank disambiguation R1a4
  const rankDisambig = parseFen("R7/6k1/8/8/8/8/8/R3K3 w - - 0 1");
  const m2 = applyMove(rankDisambig, "a1a4");
  assert.ok(m2);
  assert.equal(m2.san, "R1a4");
});

test("50-move and 75-move halfmove clock tracking", () => {
  const nearFifty = parseFen("4k3/8/8/8/8/8/4R3/4K3 w - - 99 60");
  const quiet = applyMove(nearFifty, "e2e3");
  assert.ok(quiet);
  assert.equal(quiet.position.halfmoveClock, 100);

  const nearSeventyFive = parseFen("4k3/8/8/8/8/8/4R3/4K3 w - - 149 85");
  const quiet75 = applyMove(nearSeventyFive, "e2e3");
  assert.ok(quiet75);
  assert.equal(quiet75.position.halfmoveClock, 150);
});
