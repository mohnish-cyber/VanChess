// Van Chess — Server-side TypeScript Chess Rules Engine
// Pure TypeScript (compatible with Deno Edge Functions and Node 22 --experimental-strip-types).
// Board indexing matches ChessCore: a1 = 0, b1 = 1, ..., h1 = 7, a2 = 8, ..., h8 = 63.

export type Color = "w" | "b";
export type PieceKind = "p" | "n" | "b" | "r" | "q" | "k";
export type PromotionKind = "q" | "r" | "b" | "n";

// Compact piece encoding inside Int8Array(64):
// 0 = empty
// 1..6 = white p, n, b, r, q, k
// -1..-6 = black p, n, b, r, q, k
export const EMPTY = 0;
export const WP = 1;
export const WN = 2;
export const WB = 3;
export const WR = 4;
export const WQ = 5;
export const WK = 6;
export const BP = -1;
export const BN = -2;
export const BB = -3;
export const BR = -4;
export const BQ = -5;
export const BK = -6;

// Castling rights bitmask
export const CASTLE_WK = 1;
export const CASTLE_WQ = 2;
export const CASTLE_BK = 4;
export const CASTLE_BQ = 8;

export const START_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";

export interface Position {
  board: Int8Array; // length 64, a1 = 0 .. h8 = 63
  sideToMove: Color;
  castling: number; // bitmask of CASTLE_*
  enPassant: number; // -1 if none, else 0..63
  halfmoveClock: number;
  fullmoveNumber: number;
}

export interface Move {
  from: number;
  to: number;
  promotion?: PromotionKind;
}

export interface AppliedMove {
  move: Move;
  uci: string;
  san: string;
  position: Position;
  fen: string;
}

const FILES = "abcdefgh";
const KNIGHT_OFFSETS: ReadonlyArray<readonly [number, number]> = [
  [-2, -1], [-2, 1], [-1, -2], [-1, 2],
  [1, -2], [1, 2], [2, -1], [2, 1],
];
const KING_OFFSETS: ReadonlyArray<readonly [number, number]> = [
  [-1, -1], [-1, 0], [-1, 1],
  [0, -1], [0, 1],
  [1, -1], [1, 0], [1, 1],
];
const BISHOP_DIRS: ReadonlyArray<readonly [number, number]> = [
  [-1, -1], [-1, 1], [1, -1], [1, 1],
];
const ROOK_DIRS: ReadonlyArray<readonly [number, number]> = [
  [-1, 0], [1, 0], [0, -1], [0, 1],
];
const QUEEN_DIRS: ReadonlyArray<readonly [number, number]> = [
  ...BISHOP_DIRS,
  ...ROOK_DIRS,
];

export function oppositeColor(color: Color): Color {
  return color === "w" ? "b" : "w";
}

export function squareName(sq: number): string {
  const file = sq & 7;
  const rank = sq >> 3;
  return `${FILES[file]}${rank + 1}`;
}

export function parseSquare(name: string): number {
  if (name.length !== 2) return -1;
  const file = name.charCodeAt(0) - 97; // 'a'
  const rank = name.charCodeAt(1) - 49; // '1'
  if (file < 0 || file > 7 || rank < 0 || rank > 7) return -1;
  return (rank << 3) | file;
}

export function moveToUci(move: Move): string {
  return `${squareName(move.from)}${squareName(move.to)}${move.promotion ?? ""}`;
}

export function parseUci(uci: string): Move | null {
  const clean = uci.trim().toLowerCase();
  if (clean.length !== 4 && clean.length !== 5) return null;
  const from = parseSquare(clean.slice(0, 2));
  const to = parseSquare(clean.slice(2, 4));
  if (from < 0 || to < 0 || from === to) return null;
  if (clean.length === 5) {
    const p = clean[4];
    if (p !== "q" && p !== "r" && p !== "b" && p !== "n") return null;
    return { from, to, promotion: p };
  }
  return { from, to };
}

function charToPiece(ch: string): number {
  switch (ch) {
    case "P": return WP;
    case "N": return WN;
    case "B": return WB;
    case "R": return WR;
    case "Q": return WQ;
    case "K": return WK;
    case "p": return BP;
    case "n": return BN;
    case "b": return BB;
    case "r": return BR;
    case "q": return BQ;
    case "k": return BK;
    default: return 0;
  }
}

function pieceToChar(p: number): string {
  switch (p) {
    case WP: return "P";
    case WN: return "N";
    case WB: return "B";
    case WR: return "R";
    case WQ: return "Q";
    case WK: return "K";
    case BP: return "p";
    case BN: return "n";
    case BB: return "b";
    case BR: return "r";
    case BQ: return "q";
    case BK: return "k";
    default: return "";
  }
}

function promotionToCode(promo: PromotionKind, isWhite: boolean): number {
  const sign = isWhite ? 1 : -1;
  switch (promo) {
    case "q": return sign * 5;
    case "r": return sign * 4;
    case "b": return sign * 3;
    case "n": return sign * 2;
  }
}

export function parseFen(fen: string): Position {
  const parts = fen.trim().split(/\s+/);
  if (parts.length < 4 || parts.length > 6) {
    throw new Error(`Invalid FEN field count: ${fen}`);
  }
  const [boardPart, sidePart, castlingPart, epPart, halfPart = "0", fullPart = "1"] = parts;
  const ranks = boardPart.split("/");
  if (ranks.length !== 8) {
    throw new Error(`Invalid FEN rank count: ${fen}`);
  }

  const board = new Int8Array(64);
  for (let r = 0; r < 8; r++) {
    const rankStr = ranks[r];
    const boardRank = 7 - r;
    let file = 0;
    for (let i = 0; i < rankStr.length; i++) {
      const ch = rankStr[i];
      if (ch >= "1" && ch <= "8") {
        file += ch.charCodeAt(0) - 48;
      } else {
        const piece = charToPiece(ch);
        if (piece === 0 || file > 7) {
          throw new Error(`Invalid FEN piece '${ch}' in ${fen}`);
        }
        board[(boardRank << 3) | file] = piece;
        file++;
      }
    }
    if (file !== 8) {
      throw new Error(`Invalid FEN rank width in ${fen}`);
    }
  }

  if (sidePart !== "w" && sidePart !== "b") {
    throw new Error(`Invalid side to move: ${sidePart}`);
  }

  let castling = 0;
  if (castlingPart !== "-") {
    for (const ch of castlingPart) {
      if (ch === "K") castling |= CASTLE_WK;
      else if (ch === "Q") castling |= CASTLE_WQ;
      else if (ch === "k") castling |= CASTLE_BK;
      else if (ch === "q") castling |= CASTLE_BQ;
      else throw new Error(`Invalid castling char: ${ch}`);
    }
  }

  let enPassant = -1;
  if (epPart !== "-") {
    enPassant = parseSquare(epPart);
    if (enPassant < 0) {
      throw new Error(`Invalid en passant square: ${epPart}`);
    }
  }

  const halfmoveClock = Number.parseInt(halfPart, 10);
  const fullmoveNumber = Number.parseInt(fullPart, 10);
  if (!Number.isFinite(halfmoveClock) || halfmoveClock < 0) {
    throw new Error(`Invalid halfmove clock: ${halfPart}`);
  }
  if (!Number.isFinite(fullmoveNumber) || fullmoveNumber < 1) {
    throw new Error(`Invalid fullmove number: ${fullPart}`);
  }

  return {
    board,
    sideToMove: sidePart,
    castling,
    enPassant,
    halfmoveClock,
    fullmoveNumber,
  };
}

export function toFen(pos: Position): string {
  const rankStrings: string[] = [];
  for (let rank = 7; rank >= 0; rank--) {
    let empty = 0;
    let s = "";
    for (let file = 0; file < 8; file++) {
      const p = pos.board[(rank << 3) | file];
      if (p === EMPTY) {
        empty++;
      } else {
        if (empty > 0) {
          s += String(empty);
          empty = 0;
        }
        s += pieceToChar(p);
      }
    }
    if (empty > 0) s += String(empty);
    rankStrings.push(s);
  }

  let castlingStr = "";
  if (pos.castling & CASTLE_WK) castlingStr += "K";
  if (pos.castling & CASTLE_WQ) castlingStr += "Q";
  if (pos.castling & CASTLE_BK) castlingStr += "k";
  if (pos.castling & CASTLE_BQ) castlingStr += "q";
  if (castlingStr === "") castlingStr = "-";

  const epStr = pos.enPassant >= 0 ? squareName(pos.enPassant) : "-";
  return `${rankStrings.join("/")} ${pos.sideToMove} ${castlingStr} ${epStr} ${pos.halfmoveClock} ${pos.fullmoveNumber}`;
}

export function kingSquare(board: Int8Array, color: Color): number {
  const target = color === "w" ? WK : BK;
  for (let i = 0; i < 64; i++) {
    if (board[i] === target) return i;
  }
  return -1;
}

export function isSquareAttacked(board: Int8Array, sq: number, byColor: Color): boolean {
  const file = sq & 7;
  const rank = sq >> 3;
  const isWhite = byColor === "w";
  const sign = isWhite ? 1 : -1;

  // Pawn attacks
  const pawnRank = isWhite ? rank - 1 : rank + 1;
  if (pawnRank >= 0 && pawnRank < 8) {
    const pawn = isWhite ? WP : BP;
    if (file > 0 && board[(pawnRank << 3) | (file - 1)] === pawn) return true;
    if (file < 7 && board[(pawnRank << 3) | (file + 1)] === pawn) return true;
  }

  // Knight attacks
  const knight = sign * 2;
  for (let i = 0; i < KNIGHT_OFFSETS.length; i++) {
    const nf = file + KNIGHT_OFFSETS[i][0];
    const nr = rank + KNIGHT_OFFSETS[i][1];
    if (nf >= 0 && nf < 8 && nr >= 0 && nr < 8) {
      if (board[(nr << 3) | nf] === knight) return true;
    }
  }

  // King attacks
  const king = sign * 6;
  for (let i = 0; i < KING_OFFSETS.length; i++) {
    const kf = file + KING_OFFSETS[i][0];
    const kr = rank + KING_OFFSETS[i][1];
    if (kf >= 0 && kf < 8 && kr >= 0 && kr < 8) {
      if (board[(kr << 3) | kf] === king) return true;
    }
  }

  // Diagonal sliders (bishop / queen)
  const bishop = sign * 3;
  const queen = sign * 5;
  for (let i = 0; i < BISHOP_DIRS.length; i++) {
    const df = BISHOP_DIRS[i][0];
    const dr = BISHOP_DIRS[i][1];
    let f = file + df;
    let r = rank + dr;
    while (f >= 0 && f < 8 && r >= 0 && r < 8) {
      const p = board[(r << 3) | f];
      if (p !== EMPTY) {
        if (p === bishop || p === queen) return true;
        break;
      }
      f += df;
      r += dr;
    }
  }

  // Orthogonal sliders (rook / queen)
  const rook = sign * 4;
  for (let i = 0; i < ROOK_DIRS.length; i++) {
    const df = ROOK_DIRS[i][0];
    const dr = ROOK_DIRS[i][1];
    let f = file + df;
    let r = rank + dr;
    while (f >= 0 && f < 8 && r >= 0 && r < 8) {
      const p = board[(r << 3) | f];
      if (p !== EMPTY) {
        if (p === rook || p === queen) return true;
        break;
      }
      f += df;
      r += dr;
    }
  }

  return false;
}

export function isInCheck(pos: Position, color: Color = pos.sideToMove): boolean {
  const kSq = kingSquare(pos.board, color);
  if (kSq < 0) return false;
  return isSquareAttacked(pos.board, kSq, oppositeColor(color));
}

function applyMoveUnchecked(pos: Position, move: Move): Position {
  const board = new Int8Array(pos.board);
  const piece = board[move.from];
  const captured = board[move.to];
  const isWhite = pos.sideToMove === "w";
  const absPiece = Math.abs(piece);

  board[move.from] = EMPTY;

  // En passant capture
  let isEnPassant = false;
  if (absPiece === 1 && move.to === pos.enPassant && captured === EMPTY) {
    isEnPassant = true;
    const capSq = isWhite ? move.to - 8 : move.to + 8;
    board[capSq] = EMPTY;
  }

  // Place moving or promoted piece
  if (absPiece === 1 && move.promotion) {
    board[move.to] = promotionToCode(move.promotion, isWhite);
  } else {
    board[move.to] = piece;
  }

  // Castling rook movement
  if (absPiece === 6 && Math.abs((move.to & 7) - (move.from & 7)) === 2) {
    if (move.to === 6) { // e1 -> g1
      board[7] = EMPTY;
      board[5] = WR;
    } else if (move.to === 2) { // e1 -> c1
      board[0] = EMPTY;
      board[3] = WR;
    } else if (move.to === 62) { // e8 -> g8
      board[63] = EMPTY;
      board[61] = BR;
    } else if (move.to === 58) { // e8 -> c8
      board[56] = EMPTY;
      board[59] = BR;
    }
  }

  // Update castling rights
  let castling = pos.castling;
  if (castling !== 0) {
    if (move.from === 4 || move.to === 4) castling &= ~(CASTLE_WK | CASTLE_WQ);
    if (move.from === 60 || move.to === 60) castling &= ~(CASTLE_BK | CASTLE_BQ);
    if (move.from === 7 || move.to === 7) castling &= ~CASTLE_WK;
    if (move.from === 0 || move.to === 0) castling &= ~CASTLE_WQ;
    if (move.from === 63 || move.to === 63) castling &= ~CASTLE_BK;
    if (move.from === 56 || move.to === 56) castling &= ~CASTLE_BQ;
  }

  // Update en passant square
  let enPassant = -1;
  if (absPiece === 1 && Math.abs((move.to >> 3) - (move.from >> 3)) === 2) {
    enPassant = (move.from + move.to) >> 1;
  }

  const halfmoveClock =
    absPiece === 1 || captured !== EMPTY || isEnPassant ? 0 : pos.halfmoveClock + 1;
  const fullmoveNumber = isWhite ? pos.fullmoveNumber : pos.fullmoveNumber + 1;

  return {
    board,
    sideToMove: isWhite ? "b" : "w",
    castling,
    enPassant,
    halfmoveClock,
    fullmoveNumber,
  };
}

function generatePseudoLegalMoves(pos: Position): Move[] {
  const moves: Move[] = [];
  const board = pos.board;
  const isWhite = pos.sideToMove === "w";
  const sign = isWhite ? 1 : -1;
  const enemy = oppositeColor(pos.sideToMove);

  for (let sq = 0; sq < 64; sq++) {
    const piece = board[sq];
    if (piece === EMPTY || (isWhite ? piece < 0 : piece > 0)) continue;

    const abs = piece * sign;
    const file = sq & 7;
    const rank = sq >> 3;

    if (abs === 1) {
      // Pawn
      const dir = isWhite ? 1 : -1;
      const startRank = isWhite ? 1 : 6;
      const promoRank = isWhite ? 7 : 0;
      const nextRank = rank + dir;

      if (nextRank >= 0 && nextRank < 8) {
        const oneStep = (nextRank << 3) | file;
        if (board[oneStep] === EMPTY) {
          if (nextRank === promoRank) {
            moves.push(
              { from: sq, to: oneStep, promotion: "q" },
              { from: sq, to: oneStep, promotion: "r" },
              { from: sq, to: oneStep, promotion: "b" },
              { from: sq, to: oneStep, promotion: "n" },
            );
          } else {
            moves.push({ from: sq, to: oneStep });
            if (rank === startRank) {
              const twoStep = ((rank + 2 * dir) << 3) | file;
              if (board[twoStep] === EMPTY) {
                moves.push({ from: sq, to: twoStep });
              }
            }
          }
        }

        // Captures (including en passant)
        for (const df of [-1, 1]) {
          const nf = file + df;
          if (nf < 0 || nf > 7) continue;
          const targetSq = (nextRank << 3) | nf;
          const targetPiece = board[targetSq];
          const isEnemyCapture = targetPiece !== EMPTY && (isWhite ? targetPiece < 0 : targetPiece > 0);
          const isEpCapture = targetSq === pos.enPassant;
          if (isEnemyCapture || isEpCapture) {
            if (nextRank === promoRank) {
              moves.push(
                { from: sq, to: targetSq, promotion: "q" },
                { from: sq, to: targetSq, promotion: "r" },
                { from: sq, to: targetSq, promotion: "b" },
                { from: sq, to: targetSq, promotion: "n" },
              );
            } else {
              moves.push({ from: sq, to: targetSq });
            }
          }
        }
      }
    } else if (abs === 2) {
      // Knight
      for (let i = 0; i < KNIGHT_OFFSETS.length; i++) {
        const nf = file + KNIGHT_OFFSETS[i][0];
        const nr = rank + KNIGHT_OFFSETS[i][1];
        if (nf < 0 || nf > 7 || nr < 0 || nr > 7) continue;
        const targetSq = (nr << 3) | nf;
        const target = board[targetSq];
        if (target === EMPTY || (isWhite ? target < 0 : target > 0)) {
          moves.push({ from: sq, to: targetSq });
        }
      }
    } else if (abs === 3 || abs === 4 || abs === 5) {
      // Sliders
      const dirs = abs === 3 ? BISHOP_DIRS : abs === 4 ? ROOK_DIRS : QUEEN_DIRS;
      for (let i = 0; i < dirs.length; i++) {
        const df = dirs[i][0];
        const dr = dirs[i][1];
        let nf = file + df;
        let nr = rank + dr;
        while (nf >= 0 && nf < 8 && nr >= 0 && nr < 8) {
          const targetSq = (nr << 3) | nf;
          const target = board[targetSq];
          if (target === EMPTY) {
            moves.push({ from: sq, to: targetSq });
          } else {
            if (isWhite ? target < 0 : target > 0) {
              moves.push({ from: sq, to: targetSq });
            }
            break;
          }
          nf += df;
          nr += dr;
        }
      }
    } else if (abs === 6) {
      // King
      for (let i = 0; i < KING_OFFSETS.length; i++) {
        const nf = file + KING_OFFSETS[i][0];
        const nr = rank + KING_OFFSETS[i][1];
        if (nf < 0 || nf > 7 || nr < 0 || nr > 7) continue;
        const targetSq = (nr << 3) | nf;
        const target = board[targetSq];
        if (target === EMPTY || (isWhite ? target < 0 : target > 0)) {
          moves.push({ from: sq, to: targetSq });
        }
      }

      // Castling
      if (isWhite && sq === 4) {
        if (
          (pos.castling & CASTLE_WK) !== 0 &&
          board[5] === EMPTY &&
          board[6] === EMPTY &&
          board[7] === WR &&
          !isSquareAttacked(board, 4, enemy) &&
          !isSquareAttacked(board, 5, enemy) &&
          !isSquareAttacked(board, 6, enemy)
        ) {
          moves.push({ from: 4, to: 6 });
        }
        if (
          (pos.castling & CASTLE_WQ) !== 0 &&
          board[3] === EMPTY &&
          board[2] === EMPTY &&
          board[1] === EMPTY &&
          board[0] === WR &&
          !isSquareAttacked(board, 4, enemy) &&
          !isSquareAttacked(board, 3, enemy) &&
          !isSquareAttacked(board, 2, enemy)
        ) {
          moves.push({ from: 4, to: 2 });
        }
      } else if (!isWhite && sq === 60) {
        if (
          (pos.castling & CASTLE_BK) !== 0 &&
          board[61] === EMPTY &&
          board[62] === EMPTY &&
          board[63] === BR &&
          !isSquareAttacked(board, 60, enemy) &&
          !isSquareAttacked(board, 61, enemy) &&
          !isSquareAttacked(board, 62, enemy)
        ) {
          moves.push({ from: 60, to: 62 });
        }
        if (
          (pos.castling & CASTLE_BQ) !== 0 &&
          board[59] === EMPTY &&
          board[58] === EMPTY &&
          board[57] === EMPTY &&
          board[56] === BR &&
          !isSquareAttacked(board, 60, enemy) &&
          !isSquareAttacked(board, 59, enemy) &&
          !isSquareAttacked(board, 58, enemy)
        ) {
          moves.push({ from: 60, to: 58 });
        }
      }
    }
  }

  return moves;
}

export function legalMoves(pos: Position): Move[] {
  const pseudo = generatePseudoLegalMoves(pos);
  const legal: Move[] = [];
  const mover = pos.sideToMove;
  const enemy = oppositeColor(mover);

  for (let i = 0; i < pseudo.length; i++) {
    const m = pseudo[i];
    const next = applyMoveUnchecked(pos, m);
    const kSq = kingSquare(next.board, mover);
    if (kSq >= 0 && !isSquareAttacked(next.board, kSq, enemy)) {
      legal.push(m);
    }
  }
  return legal;
}

export function isCheckmate(pos: Position): boolean {
  return isInCheck(pos) && legalMoves(pos).length === 0;
}

export function isStalemate(pos: Position): boolean {
  return !isInCheck(pos) && legalMoves(pos).length === 0;
}

export function toSan(pos: Position, move: Move, allLegal?: Move[]): string {
  const piece = pos.board[move.from];
  const abs = Math.abs(piece);
  const isCapture =
    pos.board[move.to] !== EMPTY || (abs === 1 && move.to === pos.enPassant);
  const next = applyMoveUnchecked(pos, move);

  let san = "";
  if (abs === 6 && Math.abs((move.to & 7) - (move.from & 7)) === 2) {
    san = (move.to & 7) === 6 ? "O-O" : "O-O-O";
  } else {
    if (abs === 1) {
      if (isCapture) {
        san += FILES[move.from & 7] + "x";
      }
      san += squareName(move.to);
      if (move.promotion) {
        san += "=" + move.promotion.toUpperCase();
      }
    } else {
      const letter = abs === 2 ? "N" : abs === 3 ? "B" : abs === 4 ? "R" : abs === 5 ? "Q" : "K";
      san += letter;

      // Disambiguation against other legal moves of the same piece type to the same target square
      const moves = allLegal ?? legalMoves(pos);
      const ambiguous = moves.filter(
        (m) =>
          m.from !== move.from &&
          m.to === move.to &&
          pos.board[m.from] === piece,
      );
      if (ambiguous.length > 0) {
        const fromFile = move.from & 7;
        const fromRank = move.from >> 3;
        const sameFile = ambiguous.some((m) => (m.from & 7) === fromFile);
        const sameRank = ambiguous.some((m) => (m.from >> 3) === fromRank);
        if (!sameFile) {
          san += FILES[fromFile];
        } else if (!sameRank) {
          san += String(fromRank + 1);
        } else {
          san += squareName(move.from);
        }
      }

      if (isCapture) san += "x";
      san += squareName(move.to);
    }
  }

  if (isInCheck(next)) {
    san += legalMoves(next).length === 0 ? "#" : "+";
  }
  return san;
}

export function applyMove(pos: Position, uci: string): AppliedMove | null {
  const parsed = parseUci(uci);
  if (!parsed) return null;

  const moves = legalMoves(pos);
  const match = moves.find(
    (m) =>
      m.from === parsed.from &&
      m.to === parsed.to &&
      (m.promotion ?? undefined) === (parsed.promotion ?? undefined),
  );
  if (!match) return null;

  const san = toSan(pos, match, moves);
  const next = applyMoveUnchecked(pos, match);
  return {
    move: match,
    uci: moveToUci(match),
    san,
    position: next,
    fen: toFen(next),
  };
}

function squareIsLight(sq: number): boolean {
  const file = sq & 7;
  const rank = sq >> 3;
  return ((file + rank) & 1) === 1;
}

/**
 * Dead position check (FIDE): neither side can possibly checkmate.
 * Covers K vs K, K+B vs K, K+N vs K, and K+B(s) vs K+B(s) where all bishops are on the same square color.
 */
export function hasInsufficientMaterial(pos: Position): boolean {
  let wKnights = 0;
  let bKnights = 0;
  let bishopColors = 0; // bit 1 = dark, bit 2 = light

  for (let sq = 0; sq < 64; sq++) {
    const p = pos.board[sq];
    if (p === EMPTY || p === WK || p === BK) continue;
    const abs = Math.abs(p);
    if (abs === 1 || abs === 4 || abs === 5) return false; // pawn, rook, or queen
    if (abs === 2) {
      if (p > 0) wKnights++;
      else bKnights++;
    } else if (abs === 3) {
      bishopColors |= squareIsLight(sq) ? 2 : 1;
    }
  }

  const totalKnights = wKnights + bKnights;
  // Any knight + any bishop, or >= 2 knights can construct a mate (except maybe K+N vs K).
  if (totalKnights === 0) {
    // Only kings and bishops: dead if 0 bishops or all bishops share one square color
    return bishopColors !== 3;
  }
  if (totalKnights === 1 && bishopColors === 0) {
    return true; // K+N vs K
  }
  return false;
}

/**
 * Timeout rule: returns true if `color` cannot deliver checkmate on their own
 * (lone King, King + single Knight, or King + bishop(s) of a single square color, with no pawns/rooks/queens).
 */
export function hasInsufficientMaterialForColor(pos: Position, color: Color): boolean {
  const isWhite = color === "w";
  let knights = 0;
  let bishopColors = 0;

  for (let sq = 0; sq < 64; sq++) {
    const p = pos.board[sq];
    if (p === EMPTY) continue;
    if (isWhite ? p < 0 : p > 0) continue;
    const abs = Math.abs(p);
    if (abs === 6) continue; // king
    if (abs === 1 || abs === 4 || abs === 5) return false; // pawn, rook, queen can mate
    if (abs === 2) knights++;
    else if (abs === 3) bishopColors |= squareIsLight(sq) ? 2 : 1;
  }

  // Lone king
  if (knights === 0 && bishopColors === 0) return true;
  // Single knight only
  if (knights === 1 && bishopColors === 0) return true;
  // Only bishop(s) of a single color
  if (knights === 0 && bishopColors !== 3) return true;

  return false;
}

/**
 * Position key for threefold/fivefold repetition: board, sideToMove, castling,
 * and en passant square ONLY if a legal en passant capture actually exists.
 */
export function repetitionKey(pos: Position): string {
  let effectiveEp = -1;
  if (pos.enPassant >= 0) {
    const ep = pos.enPassant;
    const epFile = ep & 7;
    const isWhite = pos.sideToMove === "w";
    const pawnRank = isWhite ? 4 : 3;
    const pawn = isWhite ? WP : BP;
    const enemy = oppositeColor(pos.sideToMove);

    for (const df of [-1, 1]) {
      const f = epFile + df;
      if (f < 0 || f > 7) continue;
      const from = (pawnRank << 3) | f;
      if (pos.board[from] === pawn) {
        const next = applyMoveUnchecked(pos, { from, to: ep });
        const kSq = kingSquare(next.board, pos.sideToMove);
        if (kSq >= 0 && !isSquareAttacked(next.board, kSq, enemy)) {
          effectiveEp = ep;
          break;
        }
      }
    }
  }

  const parts = toFen(pos).split(" ");
  const epStr = effectiveEp >= 0 ? squareName(effectiveEp) : "-";
  return `${parts[0]} ${parts[1]} ${parts[2]} ${epStr}`;
}

/**
 * Counts how many times the current (final) position has occurred in the game history.
 */
export function countCurrentPositionRepetitions(
  uciMoves: readonly string[],
  startFen: string = START_FEN,
): number {
  let pos = parseFen(startFen);
  const counts = new Map<string, number>();
  let key = repetitionKey(pos);
  counts.set(key, 1);

  for (const uci of uciMoves) {
    const applied = applyMove(pos, uci);
    if (!applied) {
      throw new Error(`Invalid move in history: ${uci}`);
    }
    pos = applied.position;
    key = repetitionKey(pos);
    counts.set(key, (counts.get(key) ?? 0) + 1);
  }

  return counts.get(key) ?? 1;
}

export function perft(pos: Position, depth: number): number {
  if (depth === 0) return 1;
  const moves = legalMoves(pos);
  if (depth === 1) return moves.length;
  let nodes = 0;
  for (let i = 0; i < moves.length; i++) {
    nodes += perft(applyMoveUnchecked(pos, moves[i]), depth - 1);
  }
  return nodes;
}
