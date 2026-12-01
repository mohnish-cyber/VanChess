#!/usr/bin/env python3
"""Stream Lichess CC0 puzzle database, curate ~660 validated puzzles, and write puzzles.json."""

from __future__ import annotations

import csv
import io
import json
import pathlib
import subprocess
import sys
from collections import defaultdict

import chess

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = REPO_ROOT / "VanChess" / "Resources" / "Data" / "puzzles.json"
PUZZLE_URL = "https://database.lichess.org/lichess_db_puzzle.csv.zst"

# Category quotas (70 * 8 + 40 + 60 = 660)
CATEGORY_TARGETS: dict[str, int] = {
    "mateIn1": 70,
    "mateIn2": 70,
    "mateIn3": 70,
    "fork": 70,
    "pin": 70,
    "skewer": 70,
    "discoveredAttack": 70,
    "endgame": 70,
    "opening": 40,
    "beginner": 60,
}

# Rating bands for diversity across 600..2400
MAIN_BANDS = [
    (600, 900),
    (900, 1200),
    (1200, 1500),
    (1500, 1800),
    (1800, 2100),
    (2100, 2400),
]

BEGINNER_BANDS = [
    (600, 700),
    (700, 800),
    (800, 900),
    (900, 1000),
]

THEME_DESCRIPTIONS = {
    "mateIn1": "checkmate in one move",
    "mateIn2": "a forced checkmate in two moves",
    "mateIn3": "a forced checkmate in three moves",
    "fork": "a tactical fork attacking two targets at once",
    "pin": "a tactical pin restricting an enemy piece",
    "skewer": "a skewer forcing a high-value piece to move and exposing the piece behind it",
    "discoveredAttack": "a discovered attack unleashing a hidden threat",
    "endgame": "precise endgame technique",
    "opening": "an opening tactical punishment",
    "backRankMate": "a back-rank checkmate threat",
    "smotheredMate": "a smothered mate pattern",
    "sacrifice": "a decisive material sacrifice",
    "deflection": "deflecting a key defender",
    "attraction": "luring the opponent's piece onto a vulnerable square",
    "clearance": "clearing a line or square for an attacking piece",
    "interference": "cutting off a defensive line",
    "hangingPiece": "capturing an undefended piece",
    "trappedPiece": "trapping an enemy piece with no safe retreat",
    "promotion": "advancing a pawn toward promotion",
    "doubleCheck": "a forcing double check",
    "discoveredCheck": "a discovered check",
    "xRayAttack": "an X-ray attack through an enemy piece",
    "zugzwang": "putting the opponent in zugzwang",
    "quietMove": "a quiet, forcing tactical move",
    "exposedKing": "exploiting an exposed enemy king",
    "kingsideAttack": "a direct attack against the kingside",
    "queensideAttack": "pressure along the queenside",
    "advancedPawn": "leveraging an advanced passed pawn",
}

CATEGORY_INTROS = {
    "mateIn1": "Find the immediate checkmate",
    "mateIn2": "Calculate the forced two-move checkmate",
    "mateIn3": "Find the three-move mating sequence",
    "fork": "Exploit the fork to win material or create a decisive threat",
    "pin": "Take advantage of the pin to win material or break the defense",
    "skewer": "Use a skewer to force a valuable piece aside and win what lies behind it",
    "discoveredAttack": "Unleash a discovered attack by moving the blocking piece with tempo",
    "endgame": "Convert the endgame with accurate calculation",
    "opening": "Punish the opponent's opening inaccuracy tactically",
    "beginner": "Look closely for forcing checks, captures, and undefended pieces",
}


def band_index(rating: int, bands: list[tuple[int, int]]) -> int:
    for i, (lo, hi) in enumerate(bands):
        if lo <= rating < hi:
            return i
    if rating == bands[-1][1]:
        return len(bands) - 1
    return -1


def format_solution_and_validate(
    fen: str, moves_uci: list[str], category: str, themes: list[str]
) -> str | None:
    """Validate puzzle legality & mate-in-N constraints, and return explanation string."""
    if len(moves_uci) < 2 or len(moves_uci) % 2 != 0:
        return None
    try:
        board = chess.Board(fen)
    except ValueError:
        return None
    if not board.is_valid():
        return None

    # Validate mateInN exact solver move count
    if category == "mateIn1" and len(moves_uci) != 2:
        return None
    if category == "mateIn2" and len(moves_uci) != 4:
        return None
    if category == "mateIn3" and len(moves_uci) != 6:
        return None

    san_moves: list[str] = []
    # Apply opponent setup move (moves[0])
    try:
        setup_move = chess.Move.from_uci(moves_uci[0])
    except ValueError:
        return None
    if setup_move not in board.legal_moves:
        return None
    setup_mover = "White" if board.turn == chess.WHITE else "Black"
    setup_san = board.san(setup_move)
    board.push(setup_move)

    solver_color = "White" if board.turn == chess.WHITE else "Black"

    # Format remaining moves with proper move numbering
    formatted_parts: list[str] = []
    for idx, uci in enumerate(moves_uci[1:], start=1):
        try:
            mv = chess.Move.from_uci(uci)
        except ValueError:
            return None
        if mv not in board.legal_moves:
            return None
        move_no = board.fullmove_number
        is_white_turn = board.turn == chess.WHITE
        san = board.san(mv)
        san_moves.append(san)
        if is_white_turn:
            formatted_parts.append(f"{move_no}. {san}")
        else:
            if idx == 1:
                formatted_parts.append(f"{move_no}... {san}")
            else:
                formatted_parts.append(san)
        board.push(mv)
        # For mateInN, must not checkmate earlier than the final move
        if category in ("mateIn1", "mateIn2", "mateIn3") and idx < len(moves_uci) - 1:
            if board.is_checkmate():
                return None

    if category in ("mateIn1", "mateIn2", "mateIn3") and not board.is_checkmate():
        return None

    solution_str = " ".join(formatted_parts)

    # Build theme highlights (up to 3 readable themes)
    readable_themes: list[str] = []
    for t in themes:
        desc = THEME_DESCRIPTIONS.get(t)
        if desc and desc not in readable_themes:
            readable_themes.append(desc)
        if len(readable_themes) == 3:
            break

    intro = CATEGORY_INTROS[category]
    if readable_themes:
        motif_clause = f" Key motif: {', '.join(readable_themes)}."
    else:
        motif_clause = ""

    explanation = (
        f"After {setup_mover} plays {setup_san}, it is {solver_color} to move. "
        f"{intro}.{motif_clause} Solution: {solution_str}."
    )
    return explanation


def stream_and_collect() -> list[dict]:
    """Stream Lichess puzzle DB and gather high-quality candidates per (category, rating band)."""
    # Keep a generous candidate pool per (category, band) so we can sort by quality & deduplicate.
    pool_limit_per_band = 45
    pools: dict[str, dict[int, list[tuple[int, int, dict]]]] = {
        cat: defaultdict(list) for cat in CATEGORY_TARGETS
    }

    # Stop scanning once every category has plenty of candidates across bands (or after max_rows)
    cmd = f"curl -sSL --fail {PUZZLE_URL} | zstd -dc"
    print(f"Streaming {PUZZLE_URL} ...")
    proc = subprocess.Popen(
        cmd,
        shell=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    assert proc.stdout is not None

    scanned = 0
    max_scan = 1_400_000  # plenty to find top popularity/plays across all bands
    min_plays = 400
    min_pop = 88

    reader = csv.reader(proc.stdout)
    for row in reader:
        if not row or row[0] == "PuzzleId":
            continue
        scanned += 1
        if scanned > max_scan:
            break
        if len(row) < 8:
            continue

        pid, fen, moves_str, rating_s, _rd, pop_s, plays_s, themes_str = row[:8]
        try:
            rating = int(rating_s)
            pop = int(pop_s)
            plays = int(plays_s)
        except ValueError:
            continue

        if rating < 600 or rating > 2400:
            continue
        if pop < min_pop or plays < min_plays:
            continue

        themes = themes_str.split()
        theme_set = set(themes)
        moves = moves_str.split()
        if len(moves) < 2 or len(moves) > 10 or len(moves) % 2 != 0:
            continue

        # Assign to candidate categories that match
        matched_cats: list[str] = []
        if rating < 1000 and len(moves) <= 4:
            matched_cats.append("beginner")

        for cat in (
            "mateIn1",
            "mateIn2",
            "mateIn3",
            "fork",
            "pin",
            "skewer",
            "discoveredAttack",
            "endgame",
            "opening",
        ):
            if cat in theme_set:
                # Extra purity checks so mateIn1/2/3 match exact lengths
                if cat == "mateIn1" and len(moves) != 2:
                    continue
                if cat == "mateIn2" and len(moves) != 4:
                    continue
                if cat == "mateIn3" and len(moves) != 6:
                    continue
                # For tactical categories, avoid mixing trivial mateIn1 unless also tactical
                if cat in ("fork", "pin", "skewer", "discoveredAttack") and "mateIn1" in theme_set:
                    continue
                matched_cats.append(cat)

        if not matched_cats:
            continue

        # Score: prioritize popularity and play count
        score = pop * 100_000 + min(plays, 50_000)

        for cat in matched_cats:
            bands = BEGINNER_BANDS if cat == "beginner" else MAIN_BANDS
            b_idx = band_index(rating, bands)
            if b_idx < 0:
                continue
            bucket = pools[cat][b_idx]
            if len(bucket) < pool_limit_per_band:
                bucket.append(
                    (
                        score,
                        plays,
                        {
                            "id": pid,
                            "fen": fen,
                            "moves": moves,
                            "rating": rating,
                            "themes": themes,
                            "category": cat,
                        },
                    )
                )
            elif score > bucket[-1][0]:
                # Keep top candidates
                bucket.append(
                    (
                        score,
                        plays,
                        {
                            "id": pid,
                            "fen": fen,
                            "moves": moves,
                            "rating": rating,
                            "themes": themes,
                            "category": cat,
                        },
                    )
                )
                bucket.sort(key=lambda x: x[0], reverse=True)
                del bucket[pool_limit_per_band:]

        if scanned % 200_000 == 0:
            # Check if all pools are well stocked
            ready = True
            for cat, target in CATEGORY_TARGETS.items():
                total_avail = sum(len(v) for v in pools[cat].values())
                if total_avail < target * 2:
                    ready = False
                    break
            print(f"  scanned {scanned:,} puzzles ...")
            if ready and scanned >= 600_000:
                print("  sufficient high-quality candidates collected across all categories/bands.")
                break

    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()

    # Now select final puzzles per category, balanced across rating bands, deduplicated by ID
    selected: list[dict] = []
    used_ids: set[str] = set()

    # Order from most specific/scarce categories first
    category_order = [
        "mateIn1",
        "mateIn2",
        "mateIn3",
        "skewer",
        "pin",
        "discoveredAttack",
        "fork",
        "opening",
        "endgame",
        "beginner",
    ]

    for cat in category_order:
        target = CATEGORY_TARGETS[cat]
        bands = BEGINNER_BANDS if cat == "beginner" else MAIN_BANDS
        num_bands = len(bands)
        # Sort each band descending by score
        sorted_bands: list[list[dict]] = []
        for b_idx in range(num_bands):
            items = sorted(pools[cat][b_idx], key=lambda x: x[0], reverse=True)
            sorted_bands.append([it[2] for it in items])

        cat_selected: list[dict] = []
        # Round-robin across bands so ratings are smoothly spread from 600 to 2400
        band_ptrs = [0] * num_bands
        progress = True
        while len(cat_selected) < target and progress:
            progress = False
            for b_idx in range(num_bands):
                if len(cat_selected) >= target:
                    break
                while band_ptrs[b_idx] < len(sorted_bands[b_idx]):
                    cand = sorted_bands[b_idx][band_ptrs[b_idx]]
                    band_ptrs[b_idx] += 1
                    if cand["id"] in used_ids:
                        continue
                    explanation = format_solution_and_validate(
                        cand["fen"], cand["moves"], cat, cand["themes"]
                    )
                    if explanation is None:
                        continue
                    used_ids.add(cand["id"])
                    cand["explanation"] = explanation
                    cat_selected.append(cand)
                    progress = True
                    break

        # Sort within category by rating ascending for clean progression
        cat_selected.sort(key=lambda p: (p["rating"], p["id"]))
        ratings = [p["rating"] for p in cat_selected]
        print(
            f"  category={cat:16s} count={len(cat_selected):3d} "
            f"rating_range={min(ratings) if ratings else 0}..{max(ratings) if ratings else 0}"
        )
        selected.extend(cat_selected)

    return selected


def verify_output(path: pathlib.Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    assert data["source"] == "Lichess puzzle database"
    assert data["license"] == "CC0-1.0"
    puzzles = data["puzzles"]
    seen: set[str] = set()
    counts: dict[str, int] = defaultdict(int)
    for p in puzzles:
        assert p["id"] not in seen, f"Duplicate ID {p['id']}"
        seen.add(p["id"])
        cat = p["category"]
        assert cat in CATEGORY_TARGETS
        counts[cat] += 1
        if cat == "beginner":
            assert p["rating"] < 1000
        board = chess.Board(p["fen"])
        assert board.is_valid()
        assert len(p["moves"]) >= 2 and len(p["moves"]) % 2 == 0
        for uci in p["moves"]:
            mv = chess.Move.from_uci(uci)
            assert mv in board.legal_moves, f"Illegal move {uci} in {p['id']}"
            board.push(mv)
        if cat == "mateIn1":
            assert len(p["moves"]) == 2 and board.is_checkmate()
        elif cat == "mateIn2":
            assert len(p["moves"]) == 4 and board.is_checkmate()
        elif cat == "mateIn3":
            assert len(p["moves"]) == 6 and board.is_checkmate()
        assert isinstance(p["explanation"], str) and len(p["explanation"]) > 20
    print(f"Verified {len(puzzles)} puzzles across {len(counts)} categories: OK")


def main() -> int:
    puzzles = stream_and_collect()
    payload = {
        "source": "Lichess puzzle database",
        "license": "CC0-1.0",
        "puzzles": puzzles,
    }
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {len(puzzles)} puzzles to {OUT_PATH} ({OUT_PATH.stat().st_size:,} bytes)")
    verify_output(OUT_PATH)
    return 0


if __name__ == "__main__":
    sys.exit(main())
