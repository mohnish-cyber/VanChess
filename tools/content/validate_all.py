#!/usr/bin/env python3
"""Master verification suite for all VanChess Content & Assets deliverables."""

from __future__ import annotations

import csv
import io
import json
import pathlib
import subprocess
import sys
import wave

import chess
import chess.pgn
from PIL import Image

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
RES_DIR = REPO_ROOT / "VanChess" / "Resources"


def verify_eco() -> dict:
    p = RES_DIR / "Data" / "eco.tsv"
    assert p.is_file(), f"Missing {p}"
    lines = p.read_text(encoding="utf-8").splitlines()
    assert lines[0] == "eco\tname\tpgn", f"Bad header: {lines[0]!r}"
    count = 0
    for idx, line in enumerate(lines[1:], start=2):
        parts = line.split("\t")
        assert len(parts) == 3, f"eco.tsv:{idx} expected 3 columns"
        game = chess.pgn.read_game(io.StringIO(parts[2]))
        assert game is not None and not game.errors, f"eco.tsv:{idx} PGN error"
        b = game.board()
        plies = 0
        for mv in game.mainline_moves():
            assert mv in b.legal_moves
            b.push(mv)
            plies += 1
        assert plies > 0
        count += 1
    return {"file": str(p.relative_to(REPO_ROOT)), "count": count, "bytes": p.stat().st_size}


def verify_featured_openings() -> dict:
    p = RES_DIR / "Data" / "featured_openings.json"
    data = json.loads(p.read_text(encoding="utf-8"))
    ops = data["openings"]
    expected_names = {
        "Italian Game",
        "Ruy Lopez",
        "Sicilian Defense",
        "French Defense",
        "Caro-Kann Defense",
        "Queen's Gambit",
        "King's Gambit",
        "London System",
        "English Opening",
        "Indian Defense",
        "King's Indian Defense",
        "Scandinavian Defense",
        "Pirc Defense",
        "Vienna Game",
    }
    found_names = {o["name"] for o in ops}
    assert found_names == expected_names, f"Mismatch openings: {expected_names ^ found_names}"
    var_count = 0
    for o in ops:
        assert 4 <= len(o["ideas"]) <= 6
        assert 8 <= len(o["moves"]) <= 14
        assert len(o["explanations"]) == len(o["moves"])
        assert 2 <= len(o["variations"]) <= 4
        b = chess.Board()
        for san in o["moves"]:
            mv = b.parse_san(san)
            assert b.san(mv) == san
            b.push(mv)
        for v in o["variations"]:
            var_count += 1
            bv = chess.Board()
            for san in v["moves"]:
                mv = bv.parse_san(san)
                assert bv.san(mv) == san
                bv.push(mv)
    return {
        "file": str(p.relative_to(REPO_ROOT)),
        "openings": len(ops),
        "variations": var_count,
        "bytes": p.stat().st_size,
    }


def verify_puzzles() -> dict:
    p = RES_DIR / "Data" / "puzzles.json"
    data = json.loads(p.read_text(encoding="utf-8"))
    assert data["source"] == "Lichess puzzle database"
    assert data["license"] == "CC0-1.0"
    puzzles = data["puzzles"]
    cats: dict[str, int] = {}
    ids: set[str] = set()
    for pz in puzzles:
        assert pz["id"] not in ids
        ids.add(pz["id"])
        cat = pz["category"]
        cats[cat] = cats.get(cat, 0) + 1
        if cat == "beginner":
            assert pz["rating"] < 1000
        b = chess.Board(pz["fen"])
        assert b.is_valid()
        assert len(pz["moves"]) >= 2 and len(pz["moves"]) % 2 == 0
        for uci in pz["moves"]:
            mv = chess.Move.from_uci(uci)
            assert mv in b.legal_moves
            b.push(mv)
        if cat == "mateIn1":
            assert len(pz["moves"]) == 2 and b.is_checkmate()
        elif cat == "mateIn2":
            assert len(pz["moves"]) == 4 and b.is_checkmate()
        elif cat == "mateIn3":
            assert len(pz["moves"]) == 6 and b.is_checkmate()
        assert pz["explanation"]
    return {
        "file": str(p.relative_to(REPO_ROOT)),
        "count": len(puzzles),
        "categories": cats,
        "bytes": p.stat().st_size,
    }


def verify_lessons() -> dict:
    p = RES_DIR / "Data" / "lessons.json"
    data = json.loads(p.read_text(encoding="utf-8"))
    lessons = data["lessons"]
    cats: dict[str, int] = {}
    steps_n = 0
    tasks_n = 0
    for l in lessons:
        cats[l["category"]] = cats.get(l["category"], 0) + 1
        assert 3 <= len(l["steps"]) <= 7
        for st in l["steps"]:
            steps_n += 1
            b = chess.Board(st["fen"])
            assert b.is_valid()
            for sq in st["highlights"]:
                chess.parse_square(sq)
            if st["task"] is not None:
                tasks_n += 1
                assert len(st["task"]["solution"]) >= 1
                for uci in st["task"]["solution"]:
                    assert chess.Move.from_uci(uci) in b.legal_moves
    return {
        "file": str(p.relative_to(REPO_ROOT)),
        "lessons": len(lessons),
        "steps": steps_n,
        "tasks": tasks_n,
        "categories": cats,
        "bytes": p.stat().st_size,
    }


def verify_textures() -> dict:
    tdir = RES_DIR / "Textures"
    names = [
        "wood_light", "wood_dark", "walnut_frame",
        "marble_white", "marble_black", "marble_green",
        "stone_light", "stone_dark", "obsidian",
        "gold_brushed", "silver_brushed", "glass_noise",
        "wood_normal", "marble_normal", "stone_normal", "metal_normal",
        "wood_rough", "marble_rough", "stone_rough", "metal_rough",
    ]
    total = 0
    count = 0
    for n in names:
        for suf, exp in [("_hi.jpg", (1024, 1024)), ("_lo.jpg", (512, 512))]:
            fp = tdir / f"{n}{suf}"
            assert fp.is_file(), f"Missing {fp}"
            with Image.open(fp) as im:
                assert im.size == exp, f"{fp}: {im.size} != {exp}"
                assert im.mode == "RGB"
            total += fp.stat().st_size
            count += 1
    for env in ["env_studio.jpg", "env_dark.jpg"]:
        fp = tdir / env
        assert fp.is_file(), f"Missing {fp}"
        with Image.open(fp) as im:
            assert im.size == (1024, 512), f"{fp}: {im.size}"
        total += fp.stat().st_size
        count += 1
    assert (tdir / "README.md").is_file()
    return {"count": count, "bytes": total}


def verify_audio() -> dict:
    sdir = RES_DIR / "Sounds"
    expected = [
        "move.wav", "move_2.wav", "move_3.wav",
        "capture.wav", "castle.wav", "check.wav", "promote.wav",
        "gameStart.wav", "gameEnd.wav", "lowTime.wav",
        "illegal.wav", "notify.wav", "click.wav",
    ]
    sfx_bytes = 0
    for fn in expected:
        fp = sdir / fn
        assert fp.is_file(), f"Missing {fp}"
        with wave.open(str(fp), "rb") as wf:
            assert wf.getnchannels() == 1
            assert wf.getsampwidth() == 2
            assert wf.getframerate() in (22050, 44100)
            assert wf.getnframes() > 0
        sfx_bytes += fp.stat().st_size

    music = RES_DIR / "Music" / "ambient.m4a"
    assert music.is_file(), f"Missing {music}"
    probe = subprocess.check_output(
        [
            "ffprobe", "-v", "error", "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1:nokey=1", str(music),
        ],
        text=True,
    ).strip()
    dur = float(probe)
    assert 40.0 <= dur <= 50.0, f"Unexpected ambient duration {dur}"
    return {
        "sfx_count": len(expected),
        "sfx_bytes": sfx_bytes,
        "music_file": str(music.relative_to(REPO_ROOT)),
        "music_duration_s": round(dur, 2),
        "music_bytes": music.stat().st_size,
    }


def verify_assets() -> dict:
    adir = RES_DIR / "Assets.xcassets"
    # Validate all JSON files inside Assets.xcassets
    json_files = sorted(adir.rglob("*.json"))
    assert len(json_files) >= 8
    for jf in json_files:
        json.loads(jf.read_text(encoding="utf-8"))

    icon = adir / "AppIcon.appiconset" / "AppIcon-1024.png"
    with Image.open(icon) as im:
        assert im.size == (1024, 1024)
        assert im.mode == "RGB"
        assert "transparency" not in im.info

    logo = adir / "SplashLogo.imageset" / "SplashLogo.png"
    with Image.open(logo) as im:
        assert im.mode == "RGBA"

    bg = adir / "SplashBackground.imageset" / "SplashBackground.jpg"
    with Image.open(bg) as im:
        assert im.mode == "RGB"

    for cset in ["AccentColor.colorset", "VCGold.colorset", "VCBackground.colorset", "VCSurface.colorset"]:
        assert (adir / cset / "Contents.json").is_file()

    total = sum(p.stat().st_size for p in adir.rglob("*") if p.is_file())
    return {"json_files": len(json_files), "bytes": total}


def verify_licenses() -> dict:
    lp = RES_DIR / "Licenses" / "ContentLicenses.txt"
    text = lp.read_text(encoding="utf-8")
    assert "CC0" in text and "Lichess" in text
    return {"file": str(lp.relative_to(REPO_ROOT)), "bytes": lp.stat().st_size}


def main() -> int:
    results = {
        "eco": verify_eco(),
        "featured_openings": verify_featured_openings(),
        "puzzles": verify_puzzles(),
        "lessons": verify_lessons(),
        "textures": verify_textures(),
        "audio": verify_audio(),
        "assets": verify_assets(),
        "licenses": verify_licenses(),
    }
    total_res_bytes = sum(p.stat().st_size for p in RES_DIR.rglob("*") if p.is_file())
    results["total_resources_bytes"] = total_res_bytes
    results["total_resources_mb"] = round(total_res_bytes / (1024 * 1024), 2)
    print(json.dumps(results, indent=2))
    print("ALL VALIDATIONS PASSED!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
