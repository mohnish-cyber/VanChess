#!/usr/bin/env python3
"""Download and validate Lichess CC0 chess-openings (a.tsv..e.tsv) into eco.tsv."""

from __future__ import annotations

import csv
import io
import pathlib
import sys
import urllib.request

import chess
import chess.pgn

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = REPO_ROOT / "VanChess" / "Resources" / "Data" / "eco.tsv"
BASE_URL = "https://raw.githubusercontent.com/lichess-org/chess-openings/master/{vol}.tsv"
VOLUMES = ("a", "b", "c", "d", "e")


def validate_pgn_moves(pgn_text: str) -> int:
    """Validate that a single opening PGN line consists purely of legal moves."""
    game = chess.pgn.read_game(io.StringIO(pgn_text))
    if game is None:
        raise ValueError(f"Could not parse PGN: {pgn_text!r}")
    if game.errors:
        raise ValueError(f"PGN errors for {pgn_text!r}: {game.errors}")
    board = game.board()
    ply_count = 0
    for move in game.mainline_moves():
        if move not in board.legal_moves:
            raise ValueError(f"Illegal move {move} in {pgn_text!r}")
        board.push(move)
        ply_count += 1
    if ply_count == 0:
        raise ValueError(f"Empty move list in {pgn_text!r}")
    return ply_count


def main() -> int:
    rows: list[tuple[str, str, str]] = []
    for vol in VOLUMES:
        url = BASE_URL.format(vol=vol)
        print(f"Downloading {url} ...")
        req = urllib.request.Request(url, headers={"User-Agent": "VanChess-ContentBuilder/1.0"})
        with urllib.request.urlopen(req, timeout=30) as resp:
            text = resp.read().decode("utf-8")
        reader = csv.reader(io.StringIO(text), delimiter="\t")
        header = next(reader, None)
        if header != ["eco", "name", "pgn"]:
            raise RuntimeError(f"Unexpected header in {vol}.tsv: {header}")
        vol_count = 0
        for line_no, row in enumerate(reader, start=2):
            if not row:
                continue
            if len(row) != 3:
                raise RuntimeError(f"{vol}.tsv:{line_no} expected 3 cols, got {len(row)}: {row}")
            eco, name, pgn = (c.strip() for c in row)
            if not eco or not name or not pgn:
                raise RuntimeError(f"{vol}.tsv:{line_no} empty field: {row}")
            validate_pgn_moves(pgn)
            rows.append((eco, name, pgn))
            vol_count += 1
        print(f"  {vol}.tsv: {vol_count} openings validated")

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    with OUT_PATH.open("w", encoding="utf-8", newline="\n") as f:
        f.write("eco\tname\tpgn\n")
        for eco, name, pgn in rows:
            f.write(f"{eco}\t{name}\t{pgn}\n")

    print(f"Wrote {len(rows)} validated openings to {OUT_PATH} ({OUT_PATH.stat().st_size:,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
