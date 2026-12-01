#!/usr/bin/env python3
"""Build and validate VanChess/Resources/Data/lessons.json (25 interactive lessons)."""

from __future__ import annotations

import json
import pathlib
import sys

import chess

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = REPO_ROOT / "VanChess" / "Resources" / "Data" / "lessons.json"

VALID_CATEGORIES = {
    "Piece Movement",
    "Rules",
    "Opening Principles",
    "Tactics",
    "Endgames",
}

LESSONS: list[dict] = [
    # ==================== PIECE MOVEMENT (6) ====================
    {
        "id": "pawn",
        "title": "The Pawn",
        "category": "Piece Movement",
        "summary": "Learn how pawns march forward, take their opening double-step, and capture diagonally.",
        "steps": [
            {
                "text": "Pawns are the soul of chess. Each side starts with eight pawns. A pawn normally moves one square straight forward and can never move backward.",
                "fen": "4k3/8/8/8/8/4P3/8/4K3 w - - 0 1",
                "highlights": ["e3", "e4"],
                "task": {
                    "prompt": "Advance the white pawn one square forward to e4.",
                    "solution": ["e3e4"],
                },
            },
            {
                "text": "On its very first move from its starting rank (rank 2 for White, rank 7 for Black), a pawn may advance either one or two squares forward, provided both squares are empty.",
                "fen": "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1",
                "highlights": ["e2", "e3", "e4"],
                "task": {
                    "prompt": "Use the pawn's opening double-step to jump straight to e4.",
                    "solution": ["e2e4"],
                },
            },
            {
                "text": "Unlike every other piece, pawns capture differently from how they move: a pawn captures one square diagonally forward. A piece directly in front of a pawn blocks its advance.",
                "fen": "4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1",
                "highlights": ["e4", "d5"],
                "task": {
                    "prompt": "Capture the black pawn on d5 diagonally.",
                    "solution": ["e4d5"],
                },
            },
            {
                "text": "When two pawns meet head-on, both are locked in place until a neighboring pawn attacks diagonally or another piece intervenes. Use your f-pawn to challenge the blocked center.",
                "fen": "4k3/8/8/4p3/4P3/5P2/8/4K3 w - - 0 1",
                "highlights": ["f3", "f4", "e4", "e5"],
                "task": {
                    "prompt": "Advance your unblocked f-pawn to f4 to attack Black's e5 pawn.",
                    "solution": ["f3f4"],
                },
            },
        ],
    },
    {
        "id": "rook",
        "title": "The Rook",
        "category": "Piece Movement",
        "summary": "Master the rook's straight-line power along open files and the 7th rank.",
        "steps": [
            {
                "text": "The rook is a major piece worth 5 points. It moves any number of unobstructed squares horizontally along ranks or vertically along files, and cannot jump over other pieces.",
                "fen": "4k3/8/8/8/3R4/8/8/4K3 w - - 0 1",
                "highlights": ["d4", "d8", "d1", "a4", "h4"],
                "task": None,
            },
            {
                "text": "Rooks thrive on open files—vertical columns with no pawns blocking their path. Seizing an open file lets your rook invade the opponent's camp.",
                "fen": "3k4/ppp2ppp/8/8/8/8/PPP2PPP/R3K3 w - - 0 1",
                "highlights": ["a1", "d1", "d8"],
                "task": {
                    "prompt": "Slide the rook to the open d-file to deliver check to the black king.",
                    "solution": ["a1d1"],
                },
            },
            {
                "text": "Placing a rook on the 7th rank (or 2nd rank for Black) is famously strong because it attacks enemy pawns from the side while confining the enemy king.",
                "fen": "6k1/pp3ppp/8/8/8/8/PP3PPP/3R2K1 w - - 0 1",
                "highlights": ["d1", "d7", "b7", "f7"],
                "task": {
                    "prompt": "Invade the 7th rank with your rook.",
                    "solution": ["d1d7"],
                },
            },
            {
                "text": "Rooks capture by landing on the square occupied by an enemy piece along their rank or file.",
                "fen": "6k1/1p3ppp/8/8/1n6/8/5PPP/1R4K1 w - - 0 1",
                "highlights": ["b1", "b4"],
                "task": {
                    "prompt": "Capture the undefended black knight on b4 with your rook.",
                    "solution": ["b1b4"],
                },
            },
        ],
    },
    {
        "id": "bishop",
        "title": "The Bishop",
        "category": "Piece Movement",
        "summary": "Command long diagonals with light-squared and dark-squared bishops.",
        "steps": [
            {
                "text": "A bishop moves any number of clear squares diagonally. Because it only moves diagonally, a bishop remains on the same square color for the entire game.",
                "fen": "4k3/8/8/8/3B4/8/8/4K3 w - - 0 1",
                "highlights": ["d4", "a1", "h8", "a7", "g1"],
                "task": None,
            },
            {
                "text": "You begin with one light-squared bishop and one dark-squared bishop. Together—known as the 'bishop pair'—they cover every square color and dominate open boards.",
                "fen": "6k1/5ppp/8/8/8/1B6/5PPP/6K1 w - - 0 1",
                "highlights": ["b3", "f7"],
                "task": {
                    "prompt": "Capture the undefended f7 pawn with check using your light-squared bishop.",
                    "solution": ["b3f7"],
                },
            },
            {
                "text": "Bishops reach maximum strength on long, unobstructed diagonals (such as a1-h8 or h1-a8), exerting pressure across the whole board from safety.",
                "fen": "4k3/ppp2pp1/8/8/8/1P6/P1P2PPP/2B1K3 w - - 0 1",
                "highlights": ["c1", "b2", "g7"],
                "task": {
                    "prompt": "Fianchetto your bishop onto b2 to seize the long a1-h8 diagonal and target g7.",
                    "solution": ["c1b2"],
                },
            },
            {
                "text": "A fianchettoed bishop tucked on g2 acts like a sniper along the long diagonal. Spot the undefended rook waiting on the far corner!",
                "fen": "r5k1/5ppp/8/8/8/6P1/5PBP/6K1 w - - 0 1",
                "highlights": ["g2", "a8"],
                "task": {
                    "prompt": "Snipe the undefended black rook on a8 across the entire board.",
                    "solution": ["g2a8"],
                },
            },
        ],
    },
    {
        "id": "knight",
        "title": "The Knight",
        "category": "Piece Movement",
        "summary": "Harness the knight's unique L-shaped leap and ability to jump over other pieces.",
        "steps": [
            {
                "text": "The knight moves in an L-shape: two squares in one direction and one square perpendicular to it. It is the only piece that can jump over friendly and enemy pieces alike.",
                "fen": "4k3/8/8/8/3N4/8/8/4K3 w - - 0 1",
                "highlights": ["d4", "c6", "e6", "f5", "f3", "e2", "c2", "b3", "b5"],
                "task": None,
            },
            {
                "text": "Notice a subtle pattern: every single knight move changes the color of the square it stands on. From a light square, a knight always lands on a dark square, and vice versa.",
                "fen": "4k3/8/8/8/8/8/PPP5/1N2K3 w - - 0 1",
                "highlights": ["b1", "c3", "a3"],
                "task": {
                    "prompt": "Jump over your pawns to develop the knight toward the center on c3.",
                    "solution": ["b1c3"],
                },
            },
            {
                "text": "A classic chess saying goes: 'A knight on the rim is dim.' In a corner a knight controls only 2 squares, while in the center it controls 8! Activate your rim knight toward the center.",
                "fen": "4k3/ppp2ppp/8/8/8/N7/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["a3", "c4", "b5"],
                "task": {
                    "prompt": "Bring the rim knight into play toward the center on c4 or b5.",
                    "solution": ["a3c4", "a3b5"],
                },
            },
            {
                "text": "Knights are extraordinary tactical weapons because no other piece moves like them. Leap into c7 to attack both the king and the rook at once!",
                "fen": "r3k3/ppp2ppp/8/1N6/8/8/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["b5", "c7", "e8", "a8"],
                "task": {
                    "prompt": "Jump the knight to c7 to check the king and attack the rook simultaneously.",
                    "solution": ["b5c7"],
                },
            },
        ],
    },
    {
        "id": "queen",
        "title": "The Queen",
        "category": "Piece Movement",
        "summary": "Wield the most powerful piece on the board—combining the rook and bishop.",
        "steps": [
            {
                "text": "The queen is worth 9 points and combines the powers of both a rook and a bishop. She moves any number of unobstructed squares horizontally, vertically, or diagonally.",
                "fen": "4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1",
                "highlights": ["d4", "d8", "a4", "h4", "a7", "g7"],
                "task": None,
            },
            {
                "text": "Because the queen radiates power in eight directions, she excels at double attacks—delivering check while attacking an undefended piece at the exact same time.",
                "fen": "4k3/ppp2ppp/8/8/1n6/8/PP3PPP/3QK3 w - - 0 1",
                "highlights": ["d1", "a4", "e8", "b4"],
                "task": {
                    "prompt": "Move the queen to a4 to check the black king and attack the undefended knight on b4!",
                    "solution": ["d1a4"],
                },
            },
            {
                "text": "Here is another queen double attack across long lines: find the central square that checks Black's king on g8 and targets the undefended rook on a8 simultaneously.",
                "fen": "r5k1/5ppp/8/8/8/8/5PPP/3Q2K1 w - - 0 1",
                "highlights": ["d1", "d5", "g8", "a8"],
                "task": {
                    "prompt": "Play the queen move that forks the black king on g8 and the rook on a8.",
                    "solution": ["d1d5"],
                },
            },
            {
                "text": "Because the queen is worth 9 points, never leave her exposed to cheaper pieces. Here Black's knight attacks your queen—escape safely while capturing Black's undefended bishop!",
                "fen": "4k3/ppp2ppp/2n5/8/3Q2b1/8/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["d4", "c6", "g4"],
                "task": {
                    "prompt": "Move your queen out of danger by capturing the undefended bishop on g4.",
                    "solution": ["d4g4"],
                },
            },
        ],
    },
    {
        "id": "king",
        "title": "The King",
        "category": "Piece Movement",
        "summary": "Protect the king in the middlegame and activate it as a fighting piece in the endgame.",
        "steps": [
            {
                "text": "The king is the most important piece in chess—if it is checkmated, the game ends immediately. The king moves one square in any direction: horizontally, vertically, or diagonally.",
                "fen": "4k3/8/8/8/3K4/8/8/8 w - - 0 1",
                "highlights": ["d4", "c5", "d5", "e5", "c4", "e4", "c3", "d3", "e3"],
                "task": None,
            },
            {
                "text": "A king may NEVER step onto a square attacked by an enemy piece, and two kings can never stand directly adjacent to each other.",
                "fen": "4k3/8/8/8/8/4K3/8/3r4 w - - 0 1",
                "highlights": ["e3", "d1", "e4", "f4"],
                "task": {
                    "prompt": "Black's rook controls the entire d-file. Step your king safely toward the center on e4.",
                    "solution": ["e3e4"],
                },
            },
            {
                "text": "While you shelter your king in the opening and middlegame, once queens leave the board your king transforms into a strong fighting piece worth roughly 4 points!",
                "fen": "8/8/5k2/3p4/4K3/8/8/8 w - - 0 1",
                "highlights": ["e4", "d5"],
                "task": {
                    "prompt": "Use your active king to capture the undefended black pawn on d5.",
                    "solution": ["e4d5"],
                },
            },
            {
                "text": "An active endgame king protects its own pawns and clears a path toward the promotion rank.",
                "fen": "8/8/5k2/8/4P3/3K4/8/8 w - - 0 1",
                "highlights": ["d3", "d4", "e4"],
                "task": {
                    "prompt": "Step your king up to d4 to guard your e4 pawn and claim central space.",
                    "solution": ["d3d4"],
                },
            },
        ],
    },
    # ==================== RULES (7) ====================
    {
        "id": "material_value",
        "title": "Capturing & Piece Values",
        "category": "Rules",
        "summary": "Use the standard point scale (1-3-3-5-9) to evaluate trades and spot hanging pieces.",
        "steps": [
            {
                "text": "To evaluate trades quickly, chess players use relative piece values: Pawn = 1, Knight = 3, Bishop = 3, Rook = 5, Queen = 9. The King is priceless.",
                "fen": "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
                "highlights": ["d1", "a1", "c1", "b1", "e2"],
                "task": None,
            },
            {
                "text": "A 'hanging' piece is an undefended piece that can be captured for free. Always scan for hanging pieces before choosing your move!",
                "fen": "r1bqk2r/pppp1ppp/2n2n2/2b5/4N3/8/PPPP1PPP/R1BQK2R w KQkq - 0 1",
                "highlights": ["e4", "c5"],
                "task": {
                    "prompt": "Black's bishop on c5 is completely undefended! Capture it with your knight.",
                    "solution": ["e4c5"],
                },
            },
            {
                "text": "Winning 'the exchange' means trading a minor piece (3 points) for a rook (5 points)—a net gain of 2 points. Better yet, grab an undefended rook whenever it hangs!",
                "fen": "6k1/5ppp/8/3r4/8/1B6/5PPP/6K1 w - - 0 1",
                "highlights": ["b3", "d5"],
                "task": {
                    "prompt": "Capture the undefended black rook on d5 with your bishop.",
                    "solution": ["b3d5"],
                },
            },
            {
                "text": "Capturing a queen (9 points) with a knight (3 points) is a decisive 6-point gain—even if the opponent recaptures your knight afterward!",
                "fen": "4k3/ppp2ppp/3q4/8/2N5/8/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["c4", "d6"],
                "task": {
                    "prompt": "Capture the black queen on d6 with your knight.",
                    "solution": ["c4d6"],
                },
            },
        ],
    },
    {
        "id": "check_defense",
        "title": "Check & Getting Out of Check",
        "category": "Rules",
        "summary": "Respond to check immediately using the three legal defenses: Move, Block, or Capture.",
        "steps": [
            {
                "text": "When your king is attacked, you are in 'check'. You MUST resolve check on your very next move—no other move is legal. Remember the three defenses: Move the king, Block the check, or Capture the checking piece.",
                "fen": "4k3/8/8/8/8/8/4r3/4K3 w - - 0 1",
                "highlights": ["e1", "e2"],
                "task": {
                    "prompt": "Defense 1 (Capture): Your king is in check from an undefended rook right next to it. Capture the rook!",
                    "solution": ["e1e2"],
                },
            },
            {
                "text": "When the checking piece is protected or far away, you can slide another piece between the attacker and your king to block the check (note: knight checks can never be blocked!).",
                "fen": "4k3/8/8/8/8/2B5/5PPP/r5K1 w - - 0 1",
                "highlights": ["g1", "a1", "c3", "e1"],
                "task": {
                    "prompt": "Defense 2 (Block): Your king has no safe flight squares. Interpose your bishop on e1!",
                    "solution": ["c3e1"],
                },
            },
            {
                "text": "When you cannot safely capture or block the attacker, step your king to a safe square out of the line of fire.",
                "fen": "4k3/8/8/8/8/4q3/8/4K3 w - - 0 1",
                "highlights": ["e1", "d1", "f1"],
                "task": {
                    "prompt": "Defense 3 (Move): Step your king off the e-file to safety on d1 or f1.",
                    "solution": ["e1d1", "e1f1"],
                },
            },
            {
                "text": "In a double check—where two enemy pieces attack your king at once—you cannot capture both or block both, so moving the king is ALWAYS the only legal answer.",
                "fen": "4k3/8/8/8/1b6/8/4r3/4K3 w - - 0 1",
                "highlights": ["e1", "b4", "e2", "d1", "f1"],
                "task": {
                    "prompt": "Both the rook on e2 and the bishop on b4 check your king! Step your king to a safe square.",
                    "solution": ["e1d1", "e1f1"],
                },
            },
        ],
    },
    {
        "id": "checkmate",
        "title": "Checkmate Patterns",
        "category": "Rules",
        "summary": "Recognize essential checkmate patterns where the enemy king has zero escape.",
        "steps": [
            {
                "text": "Checkmate happens when a king is in check and has no legal way to move, block, or capture the attacker. Checkmate ends the game immediately, regardless of remaining material.",
                "fen": "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1",
                "highlights": ["d1", "d8", "g8"],
                "task": {
                    "prompt": "Deliver a classic Back-Rank Checkmate with your rook.",
                    "solution": ["d1d8"],
                },
            },
            {
                "text": "Early in the game, the f7 square is protected ONLY by Black's king. When a queen and bishop team up on f7, it produces the famous Scholar's Mate.",
                "fen": "r1bqkbnr/ppp2ppp/2np4/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR w KQkq - 0 4",
                "highlights": ["f3", "c4", "f7"],
                "task": {
                    "prompt": "Use your bishop's support to deliver checkmate on f7 with your queen!",
                    "solution": ["f3f7"],
                },
            },
            {
                "text": "The 'Kiss of Death' (supported queen mate) places the queen right in front of the enemy king while backed up by your own king so she cannot be captured.",
                "fen": "6k1/Q7/5K2/8/8/8/8/8 w - - 0 1",
                "highlights": ["a7", "g7", "f6"],
                "task": {
                    "prompt": "Deliver checkmate in one move with your queen on g7.",
                    "solution": ["a7g7"],
                },
            },
            {
                "text": "The Ladder Mate uses two major pieces working on adjacent ranks (or files): one rook seals off the 7th rank while the second delivers checkmate on the 8th.",
                "fen": "4k3/R7/8/8/8/8/1R6/4K3 w - - 0 1",
                "highlights": ["b2", "b8", "a7"],
                "task": {
                    "prompt": "Complete the Ladder Mate by swinging the b2 rook to the 8th rank.",
                    "solution": ["b2b8"],
                },
            },
        ],
    },
    {
        "id": "stalemate_draws",
        "title": "Stalemate & Draw Rules",
        "category": "Rules",
        "summary": "Understand stalemate, insufficient material, threefold repetition, and perpetual check.",
        "steps": [
            {
                "text": "Stalemate occurs when the player to move is NOT in check, yet has zero legal moves. Stalemate is an immediate DRAW (½–½), even if the opponent is ahead by a queen! Here Black to move is stalemated.",
                "fen": "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1",
                "highlights": ["h8", "g8", "h7", "g7"],
                "task": None,
            },
            {
                "text": "When winning with a queen, ALWAYS watch out for stalemate! Moving Qf7 here would trap Black's king without check and throw away the win. Deliver checkmate instead!",
                "fen": "7k/8/4Q1K1/8/8/8/8/8 w - - 0 1",
                "highlights": ["e6", "e8", "f7", "h8"],
                "task": {
                    "prompt": "Avoid stalemate (Qf7) and deliver checkmate in one move!",
                    "solution": ["e6e8"],
                },
            },
            {
                "text": "Games also end in a draw for Insufficient Material (such as K vs K, K+B vs K, or K+N vs K), Threefold Repetition (the same position occurring three times), or the 50-Move Rule (50 moves per side with no pawn move or capture).",
                "fen": "7k/8/8/8/8/8/5N2/6K1 w - - 0 1",
                "highlights": ["g1", "f2", "h8"],
                "task": None,
            },
            {
                "text": "When facing a crushing attack, Perpetual Check can rescue a draw by threefold repetition! Black threatens back-rank mate, so check the black king immediately on the 8th rank to start a perpetual check (Qe8+ Kh7 Qe4+ Kg8 Qe8+).",
                "fen": "6k1/5pp1/7p/8/8/1q6/r3QPPP/6K1 w - - 0 1",
                "highlights": ["e2", "e8", "g8"],
                "task": {
                    "prompt": "Start the game-saving perpetual check with Qe8+!",
                    "solution": ["e2e8"],
                },
            },
        ],
    },
    {
        "id": "castling",
        "title": "Castling",
        "category": "Rules",
        "summary": "Tuck your king to safety and activate a rook in one special move.",
        "steps": [
            {
                "text": "Castling is the only move in chess where two pieces move at once: your king slides TWO squares toward a rook, and that rook hops right over to the square the king crossed.",
                "fen": "r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1",
                "highlights": ["e1", "g1", "h1", "f1"],
                "task": {
                    "prompt": "Castle kingside (O-O) by moving your king two squares to g1.",
                    "solution": ["e1g1"],
                },
            },
            {
                "text": "You can also castle queenside (O-O-O), moving the king two squares to c1 while the a1 rook jumps to d1—putting your rook immediately onto a central file!",
                "fen": "r3k2r/ppp2ppp/8/8/8/8/PPP2PPP/R3K2R w KQkq - 0 1",
                "highlights": ["e1", "c1", "a1", "d1"],
                "task": {
                    "prompt": "Castle queenside (O-O-O) by moving your king to c1.",
                    "solution": ["e1c1"],
                },
            },
            {
                "text": "Castling has four strict requirements: (1) neither the king nor that rook has moved yet, (2) no pieces stand between them, (3) your king is not in check, and (4) your king does not cross or land on an attacked square.",
                "fen": "4k3/8/8/8/2b5/8/PPP2PPP/R3K2R w KQ - 0 1",
                "highlights": ["c4", "f1", "e1", "c1"],
                "task": {
                    "prompt": "Black's bishop on c4 attacks f1, making kingside castling illegal! Castle on the legal side instead.",
                    "solution": ["e1c1"],
                },
            },
            {
                "text": "Subtle rule: a ROOK is allowed to be under attack or pass through an attacked square (like b1) while castling queenside—only the king's squares (e1, d1, c1) must be safe.",
                "fen": "4k3/8/8/8/4b3/8/PPP2PPP/R3K2R w KQ - 0 1",
                "highlights": ["e4", "b1", "a1", "e1", "c1"],
                "task": {
                    "prompt": "Even though Black's bishop eyes b1, queenside castling is completely legal! Castle queenside now.",
                    "solution": ["e1c1"],
                },
            },
        ],
    },
    {
        "id": "en_passant",
        "title": "En Passant",
        "category": "Rules",
        "summary": "Learn the special 'in passing' pawn capture and its strict one-move timing rule.",
        "steps": [
            {
                "text": "En passant (French for 'in passing') prevents a pawn from using its two-square opening jump to sneak past an enemy pawn waiting on the 5th rank (or 4th rank for Black).",
                "fen": "4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1",
                "highlights": ["d7", "d5", "e5"],
                "task": None,
            },
            {
                "text": "Black has just pushed the pawn two squares from d7 to d5, landing directly beside White's e5 pawn. White may capture it as if it had only stepped one square to d6—landing on d6 and removing the d5 pawn!",
                "fen": "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2",
                "highlights": ["e5", "d6", "d5"],
                "task": {
                    "prompt": "Capture Black's d5 pawn en passant by moving your e5 pawn to d6.",
                    "solution": ["e5d6"],
                },
            },
            {
                "text": "The golden timing rule: you may ONLY capture en passant on the very next turn immediately after the two-square pawn advance. If you play any other move first, the opportunity disappears forever.",
                "fen": "4k3/8/8/8/4pP2/8/8/4K3 b - f3 0 1",
                "highlights": ["e4", "f3", "f4"],
                "task": {
                    "prompt": "White just played f2-f4! Play Black's en passant capture on f3 immediately.",
                    "solution": ["e4f3"],
                },
            },
            {
                "text": "En passant can even uncover devastating discovered checks! Capture en passant here to clear the e-file for your rook.",
                "fen": "4k3/8/8/3pP3/8/8/8/4RK2 w - d6 0 1",
                "highlights": ["e5", "d6", "e1", "e8"],
                "task": {
                    "prompt": "Capture en passant on d6 to unleash a discovered check from your e1 rook!",
                    "solution": ["e5d6"],
                },
            },
        ],
    },
    {
        "id": "promotion",
        "title": "Pawn Promotion",
        "category": "Rules",
        "summary": "Transform a pawn reaching the final rank into a queen, rook, bishop, or knight.",
        "steps": [
            {
                "text": "When a pawn reaches the far rank (rank 8 for White, rank 1 for Black), it MUST immediately promote into a Queen, Rook, Bishop, or Knight of the same color—even if you already have a queen on the board!",
                "fen": "6k1/4P3/8/8/8/8/8/6K1 w - - 0 1",
                "highlights": ["e7", "e8"],
                "task": {
                    "prompt": "Advance your e7 pawn to e8 and promote it to a Queen with check!",
                    "solution": ["e7e8q"],
                },
            },
            {
                "text": "You can also promote by capturing diagonally onto the final rank. Capture the rook on d8 and crown a new queen!",
                "fen": "3r2k1/4P3/8/8/8/8/8/6K1 w - - 0 1",
                "highlights": ["e7", "d8"],
                "task": {
                    "prompt": "Capture the rook on d8 and promote to a Queen.",
                    "solution": ["e7d8q"],
                },
            },
            {
                "text": "Most promotions choose a Queen, but occasionally 'underpromotion' to a Knight wins on the spot! Here promoting to a Queen allows Black to attack first, while promoting to a Knight delivers a royal fork!",
                "fen": "8/3q1P1k/8/8/8/8/r5PP/6K1 w - - 0 1",
                "highlights": ["f7", "f8", "h7", "d7"],
                "task": {
                    "prompt": "Underpromote to a Knight on f8 to fork Black's king on h7 and queen on d7!",
                    "solution": ["f7f8n"],
                },
            },
            {
                "text": "Underpromoting to a Rook can prevent a heartbreaking stalemate! Here promoting to a Queen on c8 would cover b7 and a6—stalemating Black's king on a7. Promote to a Rook instead to leave Black a legal move and win cleanly.",
                "fen": "8/k1P5/8/1K6/8/8/8/8 w - - 0 1",
                "highlights": ["c7", "c8", "a7", "b7"],
                "task": {
                    "prompt": "Avoid stalemate (c8=Q) by underpromoting your c7 pawn to a Rook!",
                    "solution": ["c7c8r"],
                },
            },
        ],
    },
    # ==================== OPENING PRINCIPLES (4) ====================
    {
        "id": "center_control",
        "title": "Controlling the Center",
        "category": "Opening Principles",
        "summary": "Claim the vital central squares d4, d5, e4, and e5 from move one.",
        "steps": [
            {
                "text": "The four central squares—d4, e4, d5, and e5—are the crossroads of the chessboard. Pieces placed in or aimed at the center control more squares and pivot rapidly to either wing.",
                "fen": "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
                "highlights": ["d4", "e4", "d5", "e5"],
                "task": {
                    "prompt": "Open the game by staking a claim in the center with e4 or d4.",
                    "solution": ["e2e4", "d2d4"],
                },
            },
            {
                "text": "If your opponent neglects the center with a slow flank move like 1...a6, gladly seize the entire two-pawn center right away!",
                "fen": "rnbqkbnr/1ppppppp/p7/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2",
                "highlights": ["d2", "d4", "e4"],
                "task": {
                    "prompt": "Build a classical two-pawn center by pushing d4.",
                    "solution": ["d2d4"],
                },
            },
            {
                "text": "Fight for the center with pieces as well as pawns. Developing a knight to f3 attacks e5 and reinforces d4 in a single move.",
                "fen": "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2",
                "highlights": ["g1", "f3", "e5", "d4"],
                "task": {
                    "prompt": "Develop your kingside knight to f3 to attack Black's e5 pawn.",
                    "solution": ["g1f3"],
                },
            },
            {
                "text": "When your central pawn is attacked, defend it with a developing piece move rather than a passive pawn push whenever possible.",
                "fen": "rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2",
                "highlights": ["b8", "c6", "e5"],
                "task": {
                    "prompt": "Develop Black's queenside knight to c6 to defend e5 naturally.",
                    "solution": ["b8c6"],
                },
            },
        ],
    },
    {
        "id": "piece_development",
        "title": "Developing Your Pieces",
        "category": "Opening Principles",
        "summary": "Mobilize knights and bishops rapidly, avoid wasted tempos, and connect your rooks.",
        "steps": [
            {
                "text": "In the opening, bring every minor piece (knights and bishops) into active play quickly. A helpful guideline is 'knights before bishops' because knights have clear ideal squares (f3/c3 or f6/c6).",
                "fen": "r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3",
                "highlights": ["f1", "c4", "b5"],
                "task": {
                    "prompt": "Develop your light-squared bishop to an active central diagonal (c4 or b5).",
                    "solution": ["f1c4", "f1b5"],
                },
            },
            {
                "text": "Avoid moving an already developed piece twice in the opening without a concrete reason. Every wasted tempo lets your opponent finish development first.",
                "fen": "r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4",
                "highlights": ["e1", "g1", "b1", "c3", "d2", "d3"],
                "task": {
                    "prompt": "Continue mobilizing your army: castle kingside, develop Nc3, or prepare the center with c3 or d3.",
                    "solution": ["e1g1", "b1c3", "c2c3", "d2d3"],
                },
            },
            {
                "text": "Never trap your own bishops behind pawns! Open diagonals for your queenside bishop so every minor piece joins the game smoothly.",
                "fen": "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/2N2N2/PPPP1PPP/R1BQK2R w KQkq - 6 5",
                "highlights": ["d2", "d3", "c1"],
                "task": {
                    "prompt": "Push d3 to solidify e4 and open the c1-h6 diagonal for your dark-squared bishop.",
                    "solution": ["d2d3"],
                },
            },
            {
                "text": "The final milestone of opening development is connecting your rooks: once your king is castled and minor pieces are out, moving the queen clears the back rank so your rooks defend each other.",
                "fen": "r1bq1rk1/ppp2ppp/2np1n2/2b1p3/2B1P3/2NP1N2/PPP2PPP/R1BQ1RK1 w - - 0 7",
                "highlights": ["c1", "e3", "g5", "a1", "f1"],
                "task": {
                    "prompt": "Develop your last minor piece (the c1 bishop) to e3 or g5 so your rooks can connect next.",
                    "solution": ["c1e3", "c1g5"],
                },
            },
        ],
    },
    {
        "id": "king_safety",
        "title": "King Safety & Castling Early",
        "category": "Opening Principles",
        "summary": "Castle within the first 10 moves and preserve the protective pawn shield in front of your king.",
        "steps": [
            {
                "text": "A king left in the center becomes a magnet for tactics once central files open. Clear your kingside pieces and castle within the first 6 to 10 moves.",
                "fen": "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4",
                "highlights": ["e1", "g1"],
                "task": {
                    "prompt": "Tuck your king safely into the corner by castling kingside.",
                    "solution": ["e1g1"],
                },
            },
            {
                "text": "After castling, your three pawns on f2, g2, and h2 form a protective shelter. Pushing them recklessly—especially the f-pawn—opens dangerous diagonals straight to your king.",
                "fen": "r1bq1rk1/ppp2ppp/2n2n2/2bpp3/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 w - - 0 6",
                "highlights": ["f2", "g2", "h2", "g1"],
                "task": None,
            },
            {
                "text": "When your opponent leaves their king stranded in the center, open central lines and aim your rooks straight down the e-file!",
                "fen": "r1bqk2r/ppp2ppp/2n5/2b1p3/4n3/5N2/PPP2PPP/RNBQR1K1 w kq - 0 7",
                "highlights": ["e1", "e4", "e8"],
                "task": {
                    "prompt": "Black's e4 knight is pinned to the uncastled king on e8! Capture it with your rook.",
                    "solution": ["e1e4"],
                },
            },
            {
                "text": "Remember that f7 (and f2) starts defended ONLY by the king. Castling brings your rook right next to it, doubling its protection!",
                "fen": "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 b kq - 0 5",
                "highlights": ["e8", "g8", "f7"],
                "task": {
                    "prompt": "Castle kingside as Black so your rook reinforces the sensitive f7 square.",
                    "solution": ["e8g8"],
                },
            },
        ],
    },
    {
        "id": "opening_traps",
        "title": "Defending Against Early Attacks",
        "category": "Opening Principles",
        "summary": "Refute Scholar's Mate, avoid Fool's Mate, and punish premature queen attacks.",
        "steps": [
            {
                "text": "Many beginners try Scholar's Mate (1.e4 e5 2.Qh5), aiming straight at e5 and f7. Stay calm—bringing the queen out early lets you develop with tempo!",
                "fen": "rnbqkbnr/pppp1ppp/8/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2",
                "highlights": ["h5", "e5", "b8", "c6"],
                "task": {
                    "prompt": "White threatens 3.Qxe5+! Do NOT play ...g6 yet (which loses the h8 rook to Qxe5+). Defend e5 first with Nc6.",
                    "solution": ["b8c6"],
                },
            },
            {
                "text": "Now White plays 3.Bc4, threatening immediate checkmate on f7 (Qxf7#). Because your e5 pawn is safely defended by c6, NOW you can kick the queen with ...g6!",
                "fen": "r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3",
                "highlights": ["g7", "g6", "h5", "f7"],
                "task": {
                    "prompt": "Block the mate threat on f7 and attack White's queen at the same time with ...g6.",
                    "solution": ["g7g6"],
                },
            },
            {
                "text": "White tries one last time with 4.Qf3, renewing the Qxf7# mate threat. Now develop your kingside knight to f6—blocking the f-file cleanly while preparing ...Bg7 and castling!",
                "fen": "r1bqkbnr/pppp1p1p/2n3p1/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR b KQkq - 1 4",
                "highlights": ["g8", "f6", "f3", "f7"],
                "task": {
                    "prompt": "Develop your knight to f6 to shut down Qxf7# for good.",
                    "solution": ["g8f6"],
                },
            },
            {
                "text": "Just as important: avoid Fool's Mate! Never push both your f-pawn and g-pawn recklessly while your king sits uncastled on e1 or e8. Here Black violated that rule—deliver immediate checkmate!",
                "fen": "rnbqkbnr/ppppp2p/8/5pp1/3PP3/8/PPP2PPP/RNBQKBNR w KQkq - 0 3",
                "highlights": ["d1", "h5", "e8"],
                "task": {
                    "prompt": "Punish Black's wide-open e8-h5 diagonal with checkmate in one move!",
                    "solution": ["d1h5"],
                },
            },
        ],
    },
    # ==================== TACTICS (5) ====================
    {
        "id": "forks",
        "title": "Forks & Double Attacks",
        "category": "Tactics",
        "summary": "Attack two high-value targets simultaneously so your opponent can save at most one.",
        "steps": [
            {
                "text": "A fork is a single move that attacks two or more enemy pieces at once. Knights are the most famous forking pieces because neither target can easily block or counterattack them.",
                "fen": "r3k3/ppp2ppp/8/3N4/8/8/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["d5", "c7", "e8", "a8"],
                "task": {
                    "prompt": "Play the classic knight fork hitting both the black king and rook.",
                    "solution": ["d5c7"],
                },
            },
            {
                "text": "A 'Royal Fork' attacks the enemy king and queen at the exact same time—forcing the king to move and winning the queen on the very next turn!",
                "fen": "6k1/3q1p1p/6p1/3N4/8/8/5PPP/6K1 w - - 0 1",
                "highlights": ["d5", "f6", "g8", "d7"],
                "task": {
                    "prompt": "Deliver a royal fork attacking Black's king on g8 and queen on d7!",
                    "solution": ["d5f6"],
                },
            },
            {
                "text": "Even humble pawns deliver deadly forks! Pushing a pawn forward to attack two enemy minor pieces at once guarantees winning a piece.",
                "fen": "4k3/ppp2ppp/8/2n1b3/8/3P4/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["d3", "d4", "c5", "e5"],
                "task": {
                    "prompt": "Push your d-pawn forward to fork Black's knight and bishop!",
                    "solution": ["d3d4"],
                },
            },
            {
                "text": "Bishops, rooks, and queens can also fork pieces along open lines. Spot the bishop move that attacks BOTH black rooks at the same time!",
                "fen": "r5r1/4p1kp/8/8/8/5B2/5PPP/6K1 w - - 0 1",
                "highlights": ["f3", "d5", "a8", "g8"],
                "task": {
                    "prompt": "Centralize your bishop on d5 to fork both black rooks on a8 and g8!",
                    "solution": ["f3d5"],
                },
            },
        ],
    },
    {
        "id": "pins",
        "title": "Absolute & Relative Pins",
        "category": "Tactics",
        "summary": "Immobilize enemy pieces against their king or queen and pile up attackers to win them.",
        "steps": [
            {
                "text": "A pin occurs when a sliding piece (bishop, rook, or queen) attacks an enemy piece shielding a more valuable piece behind it. If the piece behind is the KING, it is an 'absolute pin'—moving the pinned piece is illegal!",
                "fen": "4k3/4r3/8/8/8/8/8/3R2K1 w - - 0 1",
                "highlights": ["d1", "e1", "e7", "e8"],
                "task": {
                    "prompt": "Pin Black's rook to its king along the e-file!",
                    "solution": ["d1e1"],
                },
            },
            {
                "text": "The golden rule of exploiting a pin is 'PP on the PP'—Put Pressure on the Pinned Piece! Because a pinned piece cannot run away, attacking it again wins it cleanly.",
                "fen": "4k3/ppp2ppp/2n5/1B6/8/8/PPP2PPP/4K3 w - - 0 1",
                "highlights": ["b5", "c6", "e8"],
                "task": None,
            },
            {
                "text": "Here Black's knight on f6 is pinned to the queen on d8 by White's bishop on g5 (a 'relative pin'). Add a second attacker with your knight to overload and win the pinned piece!",
                "fen": "r2qk2r/ppp2ppp/2np1n2/2b1p1B1/2B1P3/2NP4/PPP2PPP/R2QK2R w KQkq - 0 6",
                "highlights": ["c3", "d5", "f6", "g5", "d8"],
                "task": {
                    "prompt": "Leap your c3 knight to d5 to pile irresistible pressure onto the pinned f6 knight!",
                    "solution": ["c3d5"],
                },
            },
            {
                "text": "An absolute pin can even win an enemy queen! Slide your rook onto the file where Black's queen stands directly in front of the black king.",
                "fen": "4k3/4q3/8/8/8/8/5PPP/R5K1 w - - 0 1",
                "highlights": ["a1", "e1", "e7", "e8"],
                "task": {
                    "prompt": "Pin the black queen to the black king with your rook.",
                    "solution": ["a1e1"],
                },
            },
        ],
    },
    {
        "id": "skewers",
        "title": "Skewers",
        "category": "Tactics",
        "summary": "Force a high-value piece to step aside and capture the valuable target hiding behind it.",
        "steps": [
            {
                "text": "A skewer is the reverse of a pin: you attack a MORE valuable piece (usually the King or Queen), forcing it to move aside and exposing a valuable piece sitting right behind it.",
                "fen": "4k2r/8/8/8/8/8/8/R5K1 w - - 0 1",
                "highlights": ["a1", "a8", "e8", "h8"],
                "task": {
                    "prompt": "Check the black king on the 8th rank to skewer the rook behind it on h8!",
                    "solution": ["a1a8"],
                },
            },
            {
                "text": "Bishops create sneaky diagonal skewers, especially in endgames when kings and rooks accidentally line up on the same color squares.",
                "fen": "8/6k1/8/8/3r4/8/1B6/6K1 w - - 0 1",
                "highlights": ["b2", "d4", "g7"],
                "task": None,
            },
            {
                "text": "Spot the diagonal skewer below: check the black king on e6 so it must step off the diagonal, leaving the rook behind it on g8 defenseless!",
                "fen": "6r1/8/4k3/8/8/8/4B3/5K2 w - - 0 1",
                "highlights": ["e2", "c4", "e6", "g8"],
                "task": {
                    "prompt": "Move your bishop to c4 to skewer Black's king on e6 and rook on g8!",
                    "solution": ["e2c4"],
                },
            },
            {
                "text": "You can also skewer a Queen in front of a Rook! Because the queen is worth 9 points and a rook is worth 5, Black must move the queen and surrender the rook behind it.",
                "fen": "6rk/8/8/3q4/8/8/P1B2PPP/6K1 w - - 0 1",
                "highlights": ["c2", "b3", "d5", "g8"],
                "task": {
                    "prompt": "Slide your bishop to b3 (protected by your a2 pawn!) to skewer Black's queen and rook.",
                    "solution": ["c2b3"],
                },
            },
        ],
    },
    {
        "id": "discovered_attacks",
        "title": "Discovered Attacks & Double Check",
        "category": "Tactics",
        "summary": "Unleash hidden long-range pieces by moving a blocking piece away with devastating tempo.",
        "steps": [
            {
                "text": "A discovered attack happens when you move one piece out of the way to reveal a hidden attack from a rook, bishop, or queen standing behind it—effectively making two threats in one turn!",
                "fen": "4k3/3q4/8/8/4N3/8/8/4R1K1 w - - 0 1",
                "highlights": ["e4", "f6", "e1", "e8", "d7"],
                "task": {
                    "prompt": "Move your e4 knight to f6 for a discovered check from the e1 rook while attacking Black's queen on d7!",
                    "solution": ["e4f6"],
                },
            },
            {
                "text": "A 'discovered check' is especially deadly because your opponent MUST answer the check, giving the moving piece a free turn to capture almost anything—even a queen!",
                "fen": "4k3/8/2q5/8/4B3/8/8/4R1K1 w - - 0 1",
                "highlights": ["e4", "c6", "e1", "e8"],
                "task": {
                    "prompt": "Capture Black's queen on c6 with your bishop while unleashing a discovered check from your e1 rook!",
                    "solution": ["e4c6"],
                },
            },
            {
                "text": "Look for discovered checks that attack an undefended queen or rook even when the moving piece doesn't capture immediately.",
                "fen": "r2qk2r/ppp2ppp/8/4N3/8/8/PPP2PPP/4R1K1 w - - 0 1",
                "highlights": ["e5", "c6", "e1", "e8", "d8"],
                "task": {
                    "prompt": "Leap the e5 knight to c6 to unleash a discovered check from Re1 while attacking Black's queen on d8!",
                    "solution": ["e5c6"],
                },
            },
            {
                "text": "The strongest discovered attack of all is a Double Check: BOTH the moving piece and the uncovered slider check the king at once! The king is forced to flee (here setting up Re8# next move).",
                "fen": "4k3/5ppp/4N3/8/8/8/5PPP/4R1K1 w - - 0 1",
                "highlights": ["e6", "c7", "g7", "e1", "e8"],
                "task": {
                    "prompt": "Deliver a devastating double check with your e6 knight (Nc7+ or Nxg7+)!",
                    "solution": ["e6c7", "e6g7"],
                },
            },
        ],
    },
    {
        "id": "deflection_backrank",
        "title": "Deflection & Overloading",
        "category": "Tactics",
        "summary": "Lure a key defender away from its duty to break open a fortress or deliver back-rank mate.",
        "steps": [
            {
                "text": "A defender is 'overloaded' when it has to guard two critical jobs at once. Deflection forces that overworked piece to abandon one of its duties—often through a dramatic sacrifice!",
                "fen": "3r2k1/2q2ppp/8/8/8/8/3Q1PPP/3R2K1 w - - 0 1",
                "highlights": ["d2", "d8", "d1", "c7"],
                "task": {
                    "prompt": "Sacrifice your queen on d8! After Black's queen recaptures (Qxd8), your d1 rook finishes with Rxd8#!",
                    "solution": ["d2d8"],
                },
            },
            {
                "text": "Here Black's rook on e8 is overloaded: it must guard BOTH the queen on e5 AND the back rank against Qd8+! Exploit the overload to win the queen.",
                "fen": "4r1k1/5ppp/8/4q3/8/8/3Q1PPP/4R1K1 w - - 0 1",
                "highlights": ["e1", "e5", "e8", "d2"],
                "task": {
                    "prompt": "Capture Black's queen on e5 with your rook (if Rxe5, Qd8+ Re8 Qxe8# is checkmate)!",
                    "solution": ["e1e5"],
                },
            },
            {
                "text": "Spot the exact same back-rank overload on the b-file: Black's b8 rook cannot recapture your queen without abandoning the 8th rank to Re8#!",
                "fen": "1r4k1/1q3ppp/8/8/8/8/5PPP/1Q2R1K1 w - - 0 1",
                "highlights": ["b1", "b7", "b8", "e1", "e8"],
                "task": {
                    "prompt": "Capture Black's queen on b7—if Black recaptures with Rxb7, Re8# is checkmate!",
                    "solution": ["b1b7"],
                },
            },
            {
                "text": "Removing the defender is deflection's twin: directly capture or exchange off the piece guarding a critical mating square. Here Black's f6 knight is the sole defender of h7.",
                "fen": "r2q1rk1/ppp2ppp/3p1n2/4p1B1/4P3/3B1Q2/PPP2PPP/R4RK1 w - - 0 1",
                "highlights": ["g5", "f6", "d3", "h7"],
                "task": {
                    "prompt": "Eliminate the f6 defender with your bishop to shatter Black's kingside defense!",
                    "solution": ["g5f6"],
                },
            },
        ],
    },
    # ==================== ENDGAMES (3) ====================
    {
        "id": "queen_mate",
        "title": "Checkmate with King & Queen",
        "category": "Endgames",
        "summary": "Force the lone enemy king to the edge with a knight's-move box, then bring your king in for mate.",
        "steps": [
            {
                "text": "To checkmate a lone king with King + Queen, follow a three-step method: (1) place your queen a knight's move away to shrink the enemy king's box, (2) trap it on an edge WITHOUT stalemating, and (3) walk your king up to support mate.",
                "fen": "8/8/8/4k3/8/8/2Q5/4K3 w - - 0 1",
                "highlights": ["c2", "c4", "c6", "d3", "e5"],
                "task": {
                    "prompt": "Shrink the black king's box by placing your queen a knight's move away on c4, d3, or c6.",
                    "solution": ["c2c4", "c2c6", "c2d3"],
                },
            },
            {
                "text": "Once the enemy king is penned on the back rank, STOP moving your queen and leave the king at least two squares to shuffle between (preventing stalemate!). Now march your own king closer.",
                "fen": "5k2/3Q4/8/8/4K3/8/8/8 w - - 0 1",
                "highlights": ["e4", "e5", "f5", "f8"],
                "task": {
                    "prompt": "Keep Black trapped on the 8th rank and walk your king closer via e5 or f5.",
                    "solution": ["e4e5", "e4f5"],
                },
            },
            {
                "text": "Your king has arrived on f6, directly opposite the black king on f8! Finish the game with a checkmate on the back rank or right in front of the king.",
                "fen": "5k2/3Q4/5K2/8/8/8/8/8 w - - 0 1",
                "highlights": ["d7", "f7", "d8", "c8"],
                "task": {
                    "prompt": "Deliver checkmate in one move!",
                    "solution": ["d7f7", "d7d8", "d7c8"],
                },
            },
            {
                "text": "Always double-check for stalemate near the corner—and deliver immediate checkmate as soon as your king supports the mating square.",
                "fen": "7k/8/5KQ1/8/8/8/8/8 w - - 0 1",
                "highlights": ["g6", "g7", "f6"],
                "task": {
                    "prompt": "Deliver checkmate in one move!",
                    "solution": ["g6g7"],
                },
            },
        ],
    },
    {
        "id": "rook_mate",
        "title": "Checkmate with King & Rook",
        "category": "Endgames",
        "summary": "Cut off the enemy king, use king opposition and a waiting move, and deliver edge checkmate.",
        "steps": [
            {
                "text": "Unlike a queen, a single rook needs your king's constant teamwork to drive the enemy king to the edge. First, cut off the enemy king along a rank or file so it cannot return to the center.",
                "fen": "8/8/4k3/8/8/4K3/8/R7 w - - 0 1",
                "highlights": ["a1", "a5", "e6"],
                "task": {
                    "prompt": "Cut off the black king along the 5th rank by playing Ra5.",
                    "solution": ["a1a5"],
                },
            },
            {
                "text": "When the two kings face each other with one square between them ('opposition'), a rook check along the enemy king's rank forces it backward toward the edge of the board!",
                "fen": "8/4k3/8/4K3/8/8/8/R7 w - - 0 1",
                "highlights": ["a1", "a7", "e5", "e7"],
                "task": {
                    "prompt": "Both kings stand in opposition! Swing your rook to the 7th rank to drive Black's king to the edge.",
                    "solution": ["a1a7"],
                },
            },
            {
                "text": "What if the enemy king is NOT directly opposite yours yet? Make a 'waiting move' with your rook along the 7th rank, forcing the enemy king to step in front of your king!",
                "fen": "3k4/R7/4K3/8/8/8/8/8 w - - 0 1",
                "highlights": ["a7", "b7", "d8", "e6"],
                "task": {
                    "prompt": "Play a waiting move along the 7th rank (such as Rb7 or Rc7) to force Black's king to give ground!",
                    "solution": ["a7b7", "a7c7", "a7d7", "a7e7", "a7f7", "a7g7", "a7h7"],
                },
            },
            {
                "text": "Black's king has stepped directly opposite your king on the back rank. Deliver the final checkmate!",
                "fen": "4k3/1R6/4K3/8/8/8/8/8 w - - 0 1",
                "highlights": ["b7", "b8", "e6", "e8"],
                "task": {
                    "prompt": "Deliver checkmate on the 8th rank with your rook!",
                    "solution": ["b7b8"],
                },
            },
        ],
    },
    {
        "id": "king_pawn_endgame",
        "title": "King & Pawn Endgames: Opposition",
        "category": "Endgames",
        "summary": "Win king-and-pawn endgames using king opposition, key squares, and outflanking.",
        "steps": [
            {
                "text": "In king-and-pawn endgames, your king MUST lead the pawn rather than trail behind it. Whoever forces the opponent to move away holds the 'opposition' (facing the enemy king directly with one square between them when it is the opponent's turn).",
                "fen": "4k3/8/4K3/4P3/8/8/8/8 b - - 0 1",
                "highlights": ["e6", "e8", "e5", "d7", "f7"],
                "task": None,
            },
            {
                "text": "Rule of Key Squares: for a pawn on ranks 2–5, landing your king on one of the three key squares two ranks ahead of the pawn (for an e4 pawn: d6, e6, or f6) guarantees victory regardless of whose turn it is! Lead with your king, NOT your pawn.",
                "fen": "4k3/8/8/4K3/4P3/8/8/8 w - - 0 1",
                "highlights": ["e5", "d6", "f6"],
                "task": {
                    "prompt": "Do NOT push e5 (which allows Black to draw with Ke7!). Step your king forward onto a key square (d6 or f6).",
                    "solution": ["e5d6", "e5f6"],
                },
            },
            {
                "text": "Once your king reaches the 6th rank ahead of your pawn (e6 with pawn on e5), you win no matter whose turn it is! Here Black stepped to d8, so outflank by stepping into f7 to control the promotion square e8.",
                "fen": "3k4/8/4K3/4P3/8/8/8/8 w - - 0 1",
                "highlights": ["e6", "f7", "e8"],
                "task": {
                    "prompt": "Outflank Black's king by stepping your king to f7, guaranteeing e6-e7-e8=Q!",
                    "solution": ["e6f7"],
                },
            },
            {
                "text": "When defending a pawn-down king-and-pawn endgame, step directly in front of the enemy king to seize the opposition and hold the draw!",
                "fen": "8/4k3/8/4P3/4K3/8/8/8 b - - 0 1",
                "highlights": ["e7", "e6", "e4"],
                "task": {
                    "prompt": "Take direct opposition on e6 to block White's king from advancing!",
                    "solution": ["e7e6"],
                },
            },
        ],
    },
]


def validate_lessons() -> None:
    seen_ids: set[str] = set()
    total_steps = 0
    total_tasks = 0
    cat_counts: dict[str, int] = {c: 0 for c in VALID_CATEGORIES}

    for lesson in LESSONS:
        lid = lesson["id"]
        assert lid not in seen_ids, f"Duplicate lesson id: {lid}"
        seen_ids.add(lid)
        cat = lesson["category"]
        assert cat in VALID_CATEGORIES, f"Invalid category {cat!r} in {lid}"
        cat_counts[cat] += 1
        assert isinstance(lesson["title"], str) and lesson["title"]
        assert isinstance(lesson["summary"], str) and lesson["summary"]
        steps = lesson["steps"]
        assert 3 <= len(steps) <= 7, f"{lid}: expected 3-7 steps, got {len(steps)}"

        for s_idx, step in enumerate(steps, start=1):
            total_steps += 1
            assert isinstance(step["text"], str) and len(step["text"]) > 20
            board = chess.Board(step["fen"])
            assert board.is_valid(), f"{lid} step {s_idx}: invalid FEN {step['fen']}"
            for sq_name in step["highlights"]:
                chess.parse_square(sq_name)  # raises ValueError if invalid
            task = step["task"]
            if task is not None:
                total_tasks += 1
                assert isinstance(task["prompt"], str) and len(task["prompt"]) > 10
                sols = task["solution"]
                assert isinstance(sols, list) and len(sols) >= 1
                for uci in sols:
                    mv = chess.Move.from_uci(uci)
                    assert mv in board.legal_moves, (
                        f"{lid} step {s_idx}: illegal solution move {uci} in FEN {step['fen']}"
                    )

    # Extra semantic assertions for key tactical/rule steps
    # 1. Stalemate step 1 really is stalemate
    b_stale = chess.Board(LESSONS[9]["steps"][0]["fen"])
    assert b_stale.is_stalemate(), "stalemate_draws step 1 should be stalemate"
    # 2. Stalemate step 2: Qf7 is stalemate, all solutions are checkmate
    b_avoid = chess.Board(LESSONS[9]["steps"][1]["fen"])
    b_tmp = b_avoid.copy()
    b_tmp.push(chess.Move.from_uci("e6f7"))
    assert b_tmp.is_stalemate(), "Qf7 in stalemate_draws step 2 should stalemate"
    for uci in LESSONS[9]["steps"][1]["task"]["solution"]:
        b_tmp = b_avoid.copy()
        b_tmp.push(chess.Move.from_uci(uci))
        assert b_tmp.is_checkmate(), f"{uci} in stalemate_draws step 2 should be checkmate"
    # 3. Promotion step 4: c7c8q stalemates, c7c8r does not
    b_prom = chess.Board(LESSONS[12]["steps"][3]["fen"])
    b_q = b_prom.copy()
    b_q.push(chess.Move.from_uci("c7c8q"))
    assert b_q.is_stalemate(), "c7c8q should be stalemate"
    b_r = b_prom.copy()
    b_r.push(chess.Move.from_uci("c7c8r"))
    assert not b_r.is_stalemate(), "c7c8r should NOT be stalemate"
    # 4. Check all checkmate-in-1 steps deliver checkmate
    mate_checks = [
        ("checkmate", [0, 1, 2, 3]),
        ("opening_traps", [3]),
        ("queen_mate", [2, 3]),
        ("rook_mate", [3]),
    ]
    by_id = {l["id"]: l for l in LESSONS}
    for lid, step_indices in mate_checks:
        for si in step_indices:
            st = by_id[lid]["steps"][si]
            b = chess.Board(st["fen"])
            for uci in st["task"]["solution"]:
                b2 = b.copy()
                b2.push(chess.Move.from_uci(uci))
                assert b2.is_checkmate(), f"{lid} step {si + 1}: {uci} did not checkmate!"

    # 5. Check en passant steps are actually en passant captures
    for si in (1, 2, 3):
        st = by_id["en_passant"]["steps"][si]
        b = chess.Board(st["fen"])
        mv = chess.Move.from_uci(st["task"]["solution"][0])
        assert b.is_en_passant(mv), f"en_passant step {si + 1}: {mv} is not en passant!"

    # 6. Check castling steps are actually castling moves
    for si in (0, 1, 2, 3):
        st = by_id["castling"]["steps"][si]
        b = chess.Board(st["fen"])
        mv = chess.Move.from_uci(st["task"]["solution"][0])
        assert b.is_castling(mv), f"castling step {si + 1}: {mv} is not castling!"

    print(
        f"Validated {len(LESSONS)} lessons, {total_steps} steps, {total_tasks} interactive tasks. "
        f"Categories: {cat_counts}"
    )


def main() -> int:
    validate_lessons()
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload = {"lessons": LESSONS}
    OUT_PATH.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {len(LESSONS)} lessons to {OUT_PATH} ({OUT_PATH.stat().st_size:,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
