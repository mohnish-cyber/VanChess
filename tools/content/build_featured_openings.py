#!/usr/bin/env python3
"""Build and validate VanChess/Resources/Data/featured_openings.json (14 openings)."""

from __future__ import annotations

import json
import pathlib
import sys

import chess

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = REPO_ROOT / "VanChess" / "Resources" / "Data" / "featured_openings.json"

OPENINGS: list[dict] = [
    {
        "id": "italian",
        "name": "Italian Game",
        "eco": "C50",
        "family": "Open Game (1.e4 e5)",
        "description": (
            "The Italian Game is one of the oldest and most instructive openings in chess, "
            "characterized by rapid piece development and immediate pressure against Black's "
            "vulnerable f7 square. By placing the bishop on c4, White contests the central d5 "
            "square while clearing the kingside for early castling. Modern grandmaster practice "
            "treats the Italian as a rich strategic battleground that can either explode into "
            "tactical sacrifices or unfold into slow, maneuvering middlegames. Its clear plans "
            "and harmonious piece placement make it equally prized by beginners and world champions."
        ),
        "ideas": [
            "Target the weak f7 pawn on the a2-g8 diagonal while preparing rapid kingside castling.",
            "Build a strong pawn center with c3 and d4, or opt for the patient d3-c3-Nbd2-Re1-Nf1-Ng3 maneuver.",
            "Preserve the light-squared bishop against ...Na5 by preparing a retreat square on b3 or c2.",
            "Black seeks counterplay with ...Bc5, ...Nf6, and a timely ...d5 central break.",
            "Control the d5 and f5 outposts once the central pawn structure clarifies.",
        ],
        "moves": ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5", "c3", "Nf6", "d3", "d6", "O-O", "a6"],
        "explanations": [
            "White stakes a classical claim in the center and opens diagonals for the queen and light-squared bishop.",
            "Black mirrors White's central advance, contesting d4 and f4 directly.",
            "White develops with tempo, attacking the e5 pawn and controlling the d4 square.",
            "Black defends e5 naturally while reinforcing control over d4.",
            "The defining move of the Italian Game, eyeing the sensitive f7 square and preparing to castle.",
            "Black adopts the Giuoco Piano setup, developing the bishop actively to contest d4 and target f2.",
            "White prepares a future d4 push and creates an escape square on c2 or b3 for the c4 bishop.",
            "Black develops the kingside knight with a counterattack on White's e4 pawn.",
            "The Giuoco Pianissimo ('very quiet game'): White solidly defends e4 and plans gradual kingside buildup.",
            "Black solidifies e5 and opens the diagonal for the light-squared bishop.",
            "White safeguards the king and prepares to bring the rook to e1 to support the center.",
            "Black creates an a7 retreat square for the c5 bishop so it cannot be harassed by d4 or Na4.",
        ],
        "variations": [
            {
                "name": "Giuoco Piano (Classical d4)",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5", "c3", "Nf6", "d4", "exd4", "cxd4", "Bb4+"],
            },
            {
                "name": "Two Knights Defense",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6", "Ng5", "d5", "exd5", "Na5", "Bb5+", "c6"],
            },
            {
                "name": "Evans Gambit",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5", "b4", "Bxb4", "c3", "Ba5", "d4", "exd4"],
            },
            {
                "name": "Hungarian Defense",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bc4", "Be7", "d4", "d6", "O-O", "Nf6"],
            },
        ],
    },
    {
        "id": "ruy_lopez",
        "name": "Ruy Lopez",
        "eco": "C60",
        "family": "Open Game (1.e4 e5)",
        "description": (
            "Named after the 16th-century Spanish priest Ruy López de Segura, the Spanish Opening "
            "has been the premier test of 1...e5 at the highest levels of chess for over a century. "
            "With 3.Bb5, White puts indirect pressure on Black's e5 pawn by threatening the knight "
            "that defends it, aiming for lasting structural and spatial advantages. The resulting "
            "positions blend deep strategic maneuvering—such as the classic Nbd2-Nf1-Ng3 knight "
            "tour—with sharp tactical battles over the center and kingside. Mastery of the Ruy "
            "Lopez teaches fundamental lessons in pawn tension, piece coordination, and long-term planning."
        ),
        "ideas": [
            "Maintain long-term pressure against Black's center without immediately surrendering the bishop pair.",
            "Build a classical center with c3 and d4 while preserving the Spanish bishop on the a2-g8 diagonal.",
            "Reroute the queenside knight via Nbd2-f1-g3 (or e3) toward kingside attacking squares.",
            "Black challenges the bishop with ...a6 and ...b5 to gain queenside space and unpin the c6 knight.",
            "Watch for tactical counterstrikes like the Marshall Attack (...d5) or the solid Chigorin and Breyer setups.",
        ],
        "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4", "Nf6", "O-O", "Be7", "Re1", "b5", "Bb3", "d6"],
        "explanations": [
            "White occupies the center and frees the queen and f1 bishop.",
            "Black responds symmetrically to fight for central space.",
            "White develops with a direct attack on the e5 pawn.",
            "Black defends e5 while developing a piece toward the center.",
            "The Ruy Lopez: White pressures the defender of e5 and prepares rapid castling.",
            "The Morphy Defense puts the question to White's bishop right away.",
            "White keeps the pin motif alive and preserves the bishop for a future retreat to c2.",
            "Black develops actively, attacking White's undefended e4 pawn.",
            "White ignores the e4 threat (since ...Nxe4 can be met by Re1) and secures the king.",
            "Black develops solidly, shielding the e-file and preparing to castle kingside.",
            "White defends e4, finally creating a genuine positional threat of Bxc6 followed by Nxe5.",
            "Black gains queenside space and forces the bishop off the a4-e8 diagonal.",
            "The Spanish bishop settles on its ideal b3-f7 diagonal, poised to support a c3-d4 push.",
            "Black fortifies e5 and opens the c8-h3 diagonal, entering the classic Closed Ruy Lopez.",
        ],
        "variations": [
            {
                "name": "Berlin Defense",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "Nf6", "O-O", "Nxe4", "d4", "Nd6", "Bxc6", "dxc6", "dxe5", "Nf5"],
            },
            {
                "name": "Exchange Variation",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Bxc6", "dxc6", "O-O", "f6", "d4", "exd4"],
            },
            {
                "name": "Open Ruy Lopez",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4", "Nf6", "O-O", "Nxe4", "d4", "b5", "Bb3", "d5"],
            },
            {
                "name": "Marshall Attack",
                "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4", "Nf6", "O-O", "Be7", "Re1", "b5", "Bb3", "O-O", "c3", "d5"],
            },
        ],
    },
    {
        "id": "sicilian",
        "name": "Sicilian Defense",
        "eco": "B20",
        "family": "Semi-Open Game (1.e4 c5)",
        "description": (
            "The Sicilian Defense (1.e4 c5) is Black's most combative and statistically successful "
            "response to 1.e4, immediately breaking symmetry to play for an imbalanced fight. By "
            "trading a flank c-pawn for White's central d-pawn in the Open Sicilian, Black secures "
            "a long-term central pawn majority and a semi-open c-file for queenside counterplay. "
            "White compensates with faster development, open lines, and dangerous kingside attacking "
            "chances. From the razor-sharp Najdorf and Dragon to the flexible Scheveningen and "
            "Sveshnikov, the Sicilian rewards concrete calculation and fearless dynamic play."
        ),
        "ideas": [
            "Black trades the c-pawn for White's d-pawn to build a central pawn majority and use the half-open c-file.",
            "White seeks quick piece development, control over the d5 outpost, and a kingside pawn storm.",
            "Black often aims for the thematic ...d5 break to equalize completely and seize the initiative.",
            "Opposite-side castling frequently leads to tense mutual attacks where every tempo counts.",
            "Control of the d5 and c4 squares defines the strategic skeleton of most Open Sicilian lines.",
        ],
        "moves": ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "a6", "Be3", "e5"],
        "explanations": [
            "White opens with the king's pawn to claim central space and rapid development.",
            "The Sicilian Defense: Black fights for the d4 square asymmetrically from move one.",
            "White develops naturally and prepares to blow open the center with d4.",
            "Black controls e5 and prepares to develop the kingside knight without allowing e5 harassment.",
            "White enters the Open Sicilian, opening lines for all pieces at the cost of a central pawn.",
            "Black exchanges a flank pawn for a central pawn, gaining the half-open c-file.",
            "White recaptures in the center with an active knight controlling key squares.",
            "Black develops with tempo, attacking the e4 pawn immediately.",
            "White defends e4 and increases influence over the d5 square.",
            "The famous Najdorf move: Black stops Bb5+/Ndb5 ideas and prepares ...e5 or ...b5 expansion.",
            "The English Attack setup: White develops centrally and prepares f3, Qd2, and queenside castling.",
            "Black kicks the central knight and seizes space, accepting a backward d6 pawn for active piece play.",
        ],
        "variations": [
            {
                "name": "Dragon Variation",
                "moves": ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "g6", "Be3", "Bg7"],
            },
            {
                "name": "Classical Variation",
                "moves": ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "Nc6", "Bg5", "e6"],
            },
            {
                "name": "Sveshnikov Variation",
                "moves": ["e4", "c5", "Nf3", "Nc6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "e5", "Ndb5", "d6"],
            },
            {
                "name": "Alapin Variation",
                "moves": ["e4", "c5", "c3", "Nf6", "e5", "Nd5", "d4", "cxd4", "Nf3", "Nc6"],
            },
        ],
    },
    {
        "id": "french",
        "name": "French Defense",
        "eco": "C00",
        "family": "Semi-Open Game (1.e4 e6)",
        "description": (
            "The French Defense (1.e4 e6) is a resilient, counterattacking opening built around "
            "challenging White's center immediately with 2...d5. In exchange for temporarily blocking "
            "the light-squared bishop on c8, Black establishes a rock-solid pawn chain and generates "
            "relentless pressure against White's d4 pawn with ...c5 and ...Nc6. White typically "
            "enjoys more space on the kingside and attacking prospects against Black's castled king, "
            "creating a classic clash between White's kingside initiative and Black's queenside "
            "counterplay. It is favored by players who enjoy rich pawn structures and principled counterattacks."
        ),
        "ideas": [
            "Black attacks the base of White's e5-d4 pawn chain with ...c5, ...Nc6, ...Qb6, and sometimes ...f6.",
            "Solving the 'French bishop' on c8 via ...Bd7-b5, ...b6 and ...Ba6, or opening the center is a core goal.",
            "White uses the kingside space advantage from the e5 pawn to launch piece or f4-f5 attacks.",
            "When White plays Nc3, Black can choose between the sharp Winawer (...Bb4), Classical (...Nf6), or solid Rubinstein (...dxe4).",
            "Pawn chain breaks (...c5 and ...f6 for Black; f4-f5 or c4 for White) govern the middlegame transition.",
        ],
        "moves": ["e4", "e6", "d4", "d5", "Nc3", "Nf6", "e5", "Nfd7", "f4", "c5", "Nf3", "Nc6"],
        "explanations": [
            "White claims central space with the king's pawn.",
            "The French Defense prepares a supported ...d5 strike while keeping the f7 square shielded.",
            "White builds a full two-pawn center, accepting Black's challenge.",
            "Black strikes directly at e4, forcing White to decide how to handle the central tension.",
            "The Classical main move develops a piece while defending e4 and keeping central flexibility.",
            "Black attacks e4 again and develops the kingside knight toward the center.",
            "The Steinitz Variation gains kingside space and drives Black's knight away from f6.",
            "The knight retreats to d7, where it supports both the ...c5 and ...f6 pawn breaks.",
            "White reinforces the e5 spearhead and prepares a possible kingside offensive.",
            "Black immediately strikes at the d4 base of White's pawn chain, the signature French counterattack.",
            "White develops and adds extra protection to the embattled d4 square.",
            "Black piles more pressure onto d4, preparing ...Qb6 and active queenside play.",
        ],
        "variations": [
            {
                "name": "Winawer Variation",
                "moves": ["e4", "e6", "d4", "d5", "Nc3", "Bb4", "e5", "c5", "a3", "Bxc3+", "bxc3", "Ne7"],
            },
            {
                "name": "Tarrasch Variation",
                "moves": ["e4", "e6", "d4", "d5", "Nd2", "c5", "exd5", "Qxd5", "Ngf3", "cxd4"],
            },
            {
                "name": "Advance Variation",
                "moves": ["e4", "e6", "d4", "d5", "e5", "c5", "c3", "Nc6", "Nf3", "Qb6"],
            },
            {
                "name": "Exchange Variation",
                "moves": ["e4", "e6", "d4", "d5", "exd5", "exd5", "Nf3", "Nf6", "Bd3", "Bd6"],
            },
        ],
    },
    {
        "id": "caro_kann",
        "name": "Caro-Kann Defense",
        "eco": "B10",
        "family": "Semi-Open Game (1.e4 c6)",
        "description": (
            "The Caro-Kann Defense (1.e4 c6) combines the structural solidity of the French Defense "
            "with free development for Black's light-squared bishop. By preparing 2...d5 with the "
            "c-pawn rather than the e-pawn, Black avoids blocking the c8 bishop and enters healthy "
            "middlegames and endgames with very few structural weaknesses. White can respond with "
            "ambitious space-grabbing lines like the Advance Variation or classical development, "
            "leading to deep positional struggles. World champions from Capablanca to Karpov and "
            "Carlsen have relied on the Caro-Kann whenever soundness and endgame edge mattered most."
        ),
        "ideas": [
            "Develop the light-squared bishop outside the pawn chain (to f5 or g4) before playing ...e6.",
            "Maintain a rock-solid pawn structure that favors Black in simplified endgames.",
            "Undermine White's center with timely ...c5 or ...e5 breaks once piece development is safe.",
            "White seeks to exploit the slight tempo cost of ...c6-...c5 with quick piece activity and kingside pressure.",
            "In the Classical Variation, Black trades knights or bishops cleanly while neutralizing White's initiative.",
        ],
        "moves": ["e4", "c6", "d4", "d5", "Nc3", "dxe4", "Nxe4", "Bf5", "Ng3", "Bg6", "h4", "h6"],
        "explanations": [
            "White opens centrally with the king's pawn.",
            "The Caro-Kann prepares 2...d5 without shutting in the c8 bishop.",
            "White claims the full center while the opportunity is open.",
            "Black challenges e4 immediately, aiming to trade off White's central pawn.",
            "White develops and defends e4, inviting the Classical main line.",
            "Black captures to open the d-file and prepare active piece development.",
            "White centralizes the knight with an eye on kingside attacking squares.",
            "The hallmark of the Classical Caro-Kann: Black develops the light-squared bishop with tempo.",
            "White drives the bishop back while eyeing the f5 square.",
            "Black keeps the bishop on the strong h7-b1 diagonal where it pressures c2 and d3.",
            "White grabs kingside space and threatens h5 to trap or harass the bishop.",
            "Black creates an h7 luft square for the bishop so it remains safe and active.",
        ],
        "variations": [
            {
                "name": "Advance Variation",
                "moves": ["e4", "c6", "d4", "d5", "e5", "Bf5", "Nf3", "e6", "Be2", "c5"],
            },
            {
                "name": "Panov-Botvinnik Attack",
                "moves": ["e4", "c6", "d4", "d5", "exd5", "cxd5", "c4", "Nf6", "Nc3", "e6"],
            },
            {
                "name": "Tartakower / Korchnoi Variation",
                "moves": ["e4", "c6", "d4", "d5", "Nc3", "dxe4", "Nxe4", "Nf6", "Nxf6+", "exf6"],
            },
            {
                "name": "Two Knights Attack",
                "moves": ["e4", "c6", "Nc3", "d5", "Nf3", "Bg4", "h3", "Bxf3", "Qxf3", "e6"],
            },
        ],
    },
    {
        "id": "queens_gambit",
        "name": "Queen's Gambit",
        "eco": "D06",
        "family": "Closed Game (1.d4 d5 2.c4)",
        "description": (
            "The Queen's Gambit (1.d4 d5 2.c4) is the cornerstone of classical 1.d4 chess, "
            "offering a wing pawn to deflect Black's central d5 pawn and establish central "
            "dominance. Unlike true gambits, Black cannot safely cling to the c4 pawn without "
            "suffering severe positional or tactical damage, so the opening revolves around "
            "central control and harmonious piece development. Whether Black declines solidly "
            "with 2...e6, reinforces with the Slav 2...c6, or accepts with 2...dxc4, the resulting "
            "middlegames are models of strategic clarity, minority attacks, and central pawn breaks."
        ),
        "ideas": [
            "Pressure Black's d5 pawn with c4, Nc3, and Bg5 to force concessions in the center.",
            "In Exchange structures, White often executes a queenside minority attack with b4-b5 to create a weak c6 pawn.",
            "Black aims to free the light-squared bishop and achieve either the ...c5 or ...e5 liberating pawn break.",
            "If Black accepts with ...dxc4, White regains the pawn comfortably while enjoying superior central presence.",
            "Control of the e4 and c5 squares anchors both sides' middlegame plans.",
        ],
        "moves": ["d4", "d5", "c4", "e6", "Nc3", "Nf6", "Bg5", "Be7", "e3", "O-O", "Nf3", "h6"],
        "explanations": [
            "White stakes a central claim with the protected queen's pawn.",
            "Black stakes an equal share of the center and prevents White from playing e4 freely.",
            "The Queen's Gambit: White challenges d5 from the flank to build a broader center.",
            "The Queen's Gambit Declined solidly defends d5 with a pawn and opens the f8 bishop's diagonal.",
            "White intensifies pressure against d5 and prepares to contest e4.",
            "Black develops naturally, bolstering d5 and eyeing the e4 square.",
            "White pins the f6 knight indirectly to the queen, increasing pressure on d5.",
            "Black breaks the pin cleanly and prepares kingside castling.",
            "White reinforces d4 and opens the f1 bishop's path to d3 or e2.",
            "Black tucks the king away before committing to a queenside setup.",
            "White develops the kingside knight to its most natural central square.",
            "Black questions the g5 bishop, preparing either the Tartakower (...b6) or Lasker (...Ne4) defense.",
        ],
        "variations": [
            {
                "name": "Queen's Gambit Accepted",
                "moves": ["d4", "d5", "c4", "dxc4", "Nf3", "Nf6", "e3", "e6", "Bxc4", "c5"],
            },
            {
                "name": "Slav Defense",
                "moves": ["d4", "d5", "c4", "c6", "Nf3", "Nf6", "Nc3", "dxc4", "a4", "Bf5"],
            },
            {
                "name": "Exchange Variation",
                "moves": ["d4", "d5", "c4", "e6", "Nc3", "Nf6", "cxd5", "exd5", "Bg5", "c6", "e3", "Be7"],
            },
            {
                "name": "Tarrasch Defense",
                "moves": ["d4", "d5", "c4", "e6", "Nc3", "c5", "cxd5", "exd5", "Nf3", "Nc6"],
            },
        ],
    },
    {
        "id": "kings_gambit",
        "name": "King's Gambit",
        "eco": "C30",
        "family": "Open Game (1.e4 e5 2.f4)",
        "description": (
            "The King's Gambit (1.e4 e5 2.f4) embodies the swashbuckling romantic era of chess, "
            "sacrificing the f-pawn on move two to divert Black's e5 pawn and tear open the f-file. "
            "White accepts a slightly weakened kingside diagonal in return for rapid development, "
            "a commanding pawn center with d4, and fierce attacking pressure against f7. While "
            "modern defensive technique gives Black solid ways to fight back, even one passive "
            "move can invite a decisive tactical storm. It remains a thrilling weapon for players "
            "who love initiative, open lines, and fearless piece sacrifices."
        ),
        "ideas": [
            "Open the f-file for the rook after castling kingside to aim directly at Black's f7 pawn.",
            "Seize the full center with d4 once Black's e5 pawn is deflected by 2...exf4.",
            "Prevent ...Qh4+ checks with 3.Nf3 and develop every piece rapidly toward the kingside.",
            "Black can defend the f4 pawn with ...g5, counterstrike in the center with ...d5, or decline via 2...Bc5.",
            "Prioritize piece activity and king-hunt tactics over strict material equality.",
        ],
        "moves": ["e4", "e5", "f4", "exf4", "Nf3", "g5", "h4", "g4", "Ne5", "Nf6"],
        "explanations": [
            "White opens the center and prepares fast piece mobilization.",
            "Black answers symmetrically, contesting the d4 square.",
            "The King's Gambit immediately attacks e5 to lure it away from the center and open the f-file.",
            "Black accepts the gambit pawn, opening the e1-h4 diagonal and testing White's compensation.",
            "White develops naturally and guards h4 to stop an immediate ...Qh4+ check.",
            "Black defends the extra f4 pawn and threatens to kick White's knight with ...g4.",
            "The Kieseritzky Gambit undermines Black's kingside pawn chain right away.",
            "Black advances with tempo, attacking the knight while keeping the f4 pawn protected.",
            "The knight leaps to a commanding central outpost, eyeing both g4 and f7.",
            "Black develops rapidly, attacks e4, and prepares ...d6 to challenge the e5 knight.",
        ],
        "variations": [
            {
                "name": "Fischer Defense",
                "moves": ["e4", "e5", "f4", "exf4", "Nf3", "d6", "d4", "g5", "h4", "g4", "Ng1", "Bh6"],
            },
            {
                "name": "King's Gambit Declined (Classical)",
                "moves": ["e4", "e5", "f4", "Bc5", "Nf3", "d6", "c3", "Nf6", "d4", "exd4"],
            },
            {
                "name": "Falkbeer Countergambit",
                "moves": ["e4", "e5", "f4", "d5", "exd5", "e4", "d3", "Nf6", "dxe4", "Nxe4"],
            },
            {
                "name": "Bishop's Gambit",
                "moves": ["e4", "e5", "f4", "exf4", "Bc4", "Nf6", "Nc3", "c6", "Nf3", "d5"],
            },
        ],
    },
    {
        "id": "london",
        "name": "London System",
        "eco": "D02",
        "family": "Queen's Pawn System (1.d4)",
        "description": (
            "The London System is a dependable, low-theory opening system in which White develops "
            "the dark-squared bishop to f4 before locking the center with the sturdy e3-d4-c3 "
            "pawn pyramid. Because White's setup works cleanly against almost every Black response, "
            "it lets players skip memorizing sprawling tactical trees and focus directly on "
            "middlegame plans. Beneath its calm exterior lies serious attacking potential, "
            "including a knight outpost on e5, a kingside battery with Bd3 and Qc2, and timely "
            "h4-h5 thrusts. Its blend of structural resilience and clear plans has made it a "
            "favorite from club chess all the way to world championship matches."
        ),
        "ideas": [
            "Place the dark-squared bishop on f4 early so it sits actively outside the e3-d4-c3 pawn triangle.",
            "Plant a knight on the e5 outpost, supported by d4 and f4, to launch a kingside attack.",
            "Create a retreat square on h2 with h3 so Black cannot easily trade off the prized f4 bishop.",
            "Meet Black's ...c5 counterplay calmly with c3, keeping the d4 anchor rock solid.",
            "Look for the e4 central break or a rook lift along the kingside once development is complete.",
        ],
        "moves": ["d4", "d5", "Bf4", "Nf6", "e3", "c5", "c3", "Nc6", "Nd2", "e6", "Ngf3", "Bd6"],
        "explanations": [
            "White establishes a central foothold and opens the c1-h6 diagonal for the dark-squared bishop.",
            "Black stakes an equal claim in the center and prepares natural piece development.",
            "The signature London move develops the bishop outside the future pawn chain and controls e5.",
            "Black develops the kingside knight to contest e4 and support d5.",
            "White shores up d4 and prepares to develop the light-squared bishop to d3.",
            "Black challenges White's center immediately, the most principled antidote to the London.",
            "White completes the resilient London pyramid (c3-d4-e3), keeping d4 rock solid.",
            "Black develops actively and increases pressure on d4 and e5.",
            "White develops the queenside knight flexibly, supporting both e4 and c4 ideas without blocking c3.",
            "Black solidly prepares to develop the dark-squared bishop and castle kingside.",
            "White finishes minor-piece mobilization, controlling the pivotal e5 outpost.",
            "Black challenges White's strong f4 bishop directly; White typically meets ...Bxf4 with exf4 or retreats to g3.",
        ],
        "variations": [
            {
                "name": "Jobava London",
                "moves": ["d4", "d5", "Nc3", "Nf6", "Bf4", "e6", "Nb5", "Na6", "e3", "Be7"],
            },
            {
                "name": "Against King's Indian Setup",
                "moves": ["d4", "Nf6", "Bf4", "g6", "Nc3", "d5", "e3", "Bg7", "h4", "O-O"],
            },
            {
                "name": "Early ...Qb6 Counterplay",
                "moves": ["d4", "d5", "Bf4", "c5", "e3", "Nc6", "c3", "Qb6", "Qb3", "c4", "Qc2", "Bf5"],
            },
        ],
    },
    {
        "id": "english",
        "name": "English Opening",
        "eco": "A10",
        "family": "Flank Opening (1.c4)",
        "description": (
            "The English Opening (1.c4) is a sophisticated flank opening that fights for the "
            "central d5 square from the wing while keeping White's central pawns flexible. By "
            "fianchettoing the light-squared bishop to g2, White creates a laser beam along the "
            "h1-a8 diagonal that reinforces the center and pressures Black's queenside. Depending "
            "on Black's reply, the English can morph into a Reversed Sicilian with an extra tempo, "
            "a quiet symmetrical positional duel, or transpose directly into Queen's Gambit "
            "territory. It excels for strategic players who relish subtle move-order nuances and "
            "long-term control of the light squares."
        ),
        "ideas": [
            "Dominate the d5 square and the long h1-a8 diagonal using the g2 fianchettoed bishop and c4 pawn.",
            "Against 1...e5, play a Reversed Sicilian with an extra tempo, preparing queenside expansion via Rb1 and b4.",
            "Use flexible move orders to transpose into favorable d4 openings when Black commits early.",
            "Target the queenside dark/light-square weaknesses with a timely b4 or d4 pawn break.",
            "Maintain structural harmony while waiting for Black to reveal their central plan.",
        ],
        "moves": ["c4", "e5", "Nc3", "Nf6", "Nf3", "Nc6", "g3", "d5", "cxd5", "Nxd5", "Bg2", "Nb6"],
        "explanations": [
            "The English Opening fights for the d5 square immediately from the c-file.",
            "Black seizes central space, creating a Reversed Sicilian structure.",
            "White develops naturally and increases pressure on the central d5 square.",
            "Black develops the kingside knight to contest d5 and e4.",
            "White develops with an attack on e5 and keeps d2-d4 options open.",
            "Black defends e5 cleanly, entering the Four Knights English.",
            "White prepares the signature kingside fianchetto to turn the light-squared bishop into a powerhouse.",
            "Black strikes in the center right away, seeking active piece play like White in an Open Sicilian.",
            "White trades a flank pawn for Black's central d-pawn, securing a long-term central majority.",
            "Black recaptures centrally with the knight, gaining space and open lines.",
            "The fianchettoed bishop takes aim directly at d5 and the entire h1-a8 diagonal.",
            "Black retreats the knight out of the g2 bishop's line of fire while guarding c4 and d5.",
        ],
        "variations": [
            {
                "name": "Symmetrical Variation",
                "moves": ["c4", "c5", "Nc3", "Nc6", "g3", "g6", "Bg2", "Bg7", "Nf3", "Nf6"],
            },
            {
                "name": "Botvinnik System",
                "moves": ["c4", "e5", "Nc3", "Nc6", "g3", "g6", "Bg2", "Bg7", "e4", "d6", "Nge2", "f5"],
            },
            {
                "name": "Anglo-Indian Defense",
                "moves": ["c4", "Nf6", "Nc3", "e6", "e4", "d5", "e5", "d4", "exf6", "dxc3"],
            },
        ],
    },
    {
        "id": "indian_defense",
        "name": "Indian Defense",
        "eco": "A50",
        "family": "Indian Systems (1.d4 Nf6)",
        "description": (
            "The Indian Defense complex begins with 1.d4 Nf6, a hypermodern response in which Black "
            "prevents White from casually playing 2.e4 without committing a central pawn on move one. "
            "From this flexible starting point, Black steers the game into rich strategic battles "
            "such as the Nimzo-Indian (pinning the c3 knight to control e4), the Queen's Indian "
            "(fianchettoing on b7), or the Bogo-Indian. Rather than occupying the center immediately "
            "with pawns, Black uses piece pressure to fight for the crucial e4 and d5 squares before "
            "counterstriking with ...c5 or ...d5. The Indian Defenses form the backbone of modern "
            "grandmaster repertoires against 1.d4."
        ),
        "ideas": [
            "Control the central e4 square with pieces (Nf6, Bb4, or Bb7) before committing central pawns.",
            "In the Nimzo-Indian, trade the dark-squared bishop on c3 if needed to inflict doubled c-pawns and blockade them.",
            "Strike back against White's pawn center with ...c5 and ...d5 once the king is safely castled.",
            "White seeks to claim the bishop pair and build a strong central pawn roller with e4 and f3.",
            "Balance piece activity against pawn structure—often trading long-term structural damage for dynamic compensation.",
        ],
        "moves": ["d4", "Nf6", "c4", "e6", "Nc3", "Bb4", "e3", "O-O", "Bd3", "d5", "Nf3", "c5"],
        "explanations": [
            "White opens with the queen's pawn to claim central territory.",
            "The Indian Defense stops 2.e4 immediately while keeping Black's pawn structure completely flexible.",
            "White expands on the queenside and fights for d5, inviting Black's choice of Indian system.",
            "Black opens the f8 bishop's diagonal and prepares either the Nimzo-Indian or Queen's Indian.",
            "White develops naturally and threatens to build a massive center with e4.",
            "The Nimzo-Indian Defense pins the knight, neutralizing White's threat of e4 right away.",
            "The Rubinstein System develops calmly, avoids early weaknesses, and prepares Bd3 and Nf3.",
            "Black castles quickly to ensure king safety before opening the center.",
            "White places the bishop on its active attacking diagonal aimed at h7.",
            "Black stakes a classical central claim now that White cannot easily push e4.",
            "White develops the kingside knight and prepares to castle on the next turn.",
            "Black challenges White's center from the flank, aiming for balanced, dynamic piece play.",
        ],
        "variations": [
            {
                "name": "Queen's Indian Defense",
                "moves": ["d4", "Nf6", "c4", "e6", "Nf3", "b6", "g3", "Ba6", "b3", "Bb4+"],
            },
            {
                "name": "Bogo-Indian Defense",
                "moves": ["d4", "Nf6", "c4", "e6", "Nf3", "Bb4+", "Bd2", "Qe7", "g3", "Nc6"],
            },
            {
                "name": "Benoni Defense",
                "moves": ["d4", "Nf6", "c4", "c5", "d5", "e6", "Nc3", "exd5", "cxd5", "d6"],
            },
            {
                "name": "Grünfeld Defense",
                "moves": ["d4", "Nf6", "c4", "g6", "Nc3", "d5", "cxd5", "Nxd5", "e4", "Nxc3", "bxc3", "Bg7"],
            },
        ],
    },
    {
        "id": "kings_indian",
        "name": "King's Indian Defense",
        "eco": "E60",
        "family": "Indian Systems (1.d4 Nf6 2.c4 g6)",
        "description": (
            "The King's Indian Defense is the ultimate hypermodern counterattacking weapon against "
            "1.d4, famously championed by Bobby Fischer and Garry Kasparov. Black voluntarily lets "
            "White construct an imposing central pawn wall with c4, d4, and e4, while fianchettoing "
            "the bishop to g7 and castling rapidly. Once White locks the center with d5, the board "
            "splits into a dramatic race: White storms the queenside with c4-c5, while Black "
            "unleashes a ferocious kingside pawn avalanche starting with ...f5 and ...g5. Few "
            "openings produce sharper mutual attacks or clearer strategic storytelling."
        ),
        "ideas": [
            "Fianchetto the dark-squared bishop on g7 so it acts as a defender and long-range striker.",
            "Challenge White's broad center with ...e5 (or ...c5) once castling is complete.",
            "When the center closes with d5, reroute the f6 knight and launch a kingside pawn storm with ...f5, ...f4, and ...g5.",
            "White counterattacks on the queenside with b4, c5, and Rc1 to break into Black's flank before the kingside attack lands.",
            "Protect the g7 bishop's scope and know when to sacrifice a piece on h3 or g4 to rip open White's king.",
        ],
        "moves": ["d4", "Nf6", "c4", "g6", "Nc3", "Bg7", "e4", "d6", "Nf3", "O-O", "Be2", "e5", "O-O", "Nc6"],
        "explanations": [
            "White stakes a central claim with the queen's pawn.",
            "Black develops dynamically and keeps the center flexible.",
            "White seizes queenside space and prepares to build a broad pawn center.",
            "Black initiates the King's Indian fianchetto, preparing ...Bg7.",
            "White develops naturally and prepares to take over the center with e4.",
            "The trademark King's Indian bishop claims the long h8-a1 diagonal.",
            "White builds an imposing three-pawn center across c4, d4, and e4.",
            "Black controls e5 and prepares to challenge White's center after castling.",
            "White develops smoothly into the Classical Variation, eyeing castling.",
            "Black secures the king before launching central counterplay.",
            "White clears the kingside for castling while avoiding ...Bg4 pins.",
            "Black strikes at the center immediately, asking White to clarify the pawn tension.",
            "White castles safely while maintaining tension between d4 and e5.",
            "Black pressures d4, practically inviting White's 8.d5 into the famous Mar del Plata race.",
        ],
        "variations": [
            {
                "name": "Mar del Plata Main Line",
                "moves": ["d4", "Nf6", "c4", "g6", "Nc3", "Bg7", "e4", "d6", "Nf3", "O-O", "Be2", "e5", "O-O", "Nc6", "d5", "Ne7"],
            },
            {
                "name": "Sämisch Variation",
                "moves": ["d4", "Nf6", "c4", "g6", "Nc3", "Bg7", "e4", "d6", "f3", "O-O", "Be3", "e5"],
            },
            {
                "name": "Four Pawns Attack",
                "moves": ["d4", "Nf6", "c4", "g6", "Nc3", "Bg7", "e4", "d6", "f4", "O-O", "Nf3", "c5"],
            },
            {
                "name": "Fianchetto Variation",
                "moves": ["d4", "Nf6", "c4", "g6", "Nf3", "Bg7", "g3", "O-O", "Bg2", "d6", "O-O", "Nbd7"],
            },
        ],
    },
    {
        "id": "scandinavian",
        "name": "Scandinavian Defense",
        "eco": "B01",
        "family": "Semi-Open Game (1.e4 d5)",
        "description": (
            "The Scandinavian Defense (1.e4 d5), also known as the Center Counter Defense, is one "
            "of the oldest recorded openings in chess history. Black challenges White's king pawn "
            "immediately on move one, forcing an open central structure and steering the game out "
            "of heavy Sicilian or Ruy Lopez theory. After 2.exd5 Qxd5 3.Nc3, Black retreats the "
            "queen to a5, d6, or d8 and builds a super-solid Caro-Kann-like pawn structure with "
            "...c6 and ...e6 while developing the c8 bishop freely. White gains a lead in development "
            "and open lines, creating an absorbing contest between White's initiative and Black's solidity."
        ),
        "ideas": [
            "Immediately liquidate White's e4 pawn to create clear, symmetrical-style central lines.",
            "Develop the light-squared bishop to f5 or g4 before closing the diagonal with ...e6.",
            "Build a resilient ...c6 and ...e6 pawn shield that blunts White's piece activity.",
            "White seeks to exploit the tempo gained on Black's queen by developing rapidly and opening lines.",
            "Black can choose between active queen retreats (...Qa5, ...Qd6), solid ...Qd8, or the gambit-like 2...Nf6.",
        ],
        "moves": ["e4", "d5", "exd5", "Qxd5", "Nc3", "Qa5", "d4", "Nf6", "Nf3", "c6", "Bc4", "Bf5"],
        "explanations": [
            "White opens with the king's pawn to control d5 and f5.",
            "The Scandinavian challenges e4 immediately, sidestepping all main-line 1...e5 and 1...c5 theory.",
            "White's best move captures the pawn and prepares to gain development time against Black's queen.",
            "Black recaptures centrally with the queen, keeping material equal.",
            "White develops with tempo, attacking the queen and claiming the initiative.",
            "The classical retreat keeps the queen active, pins the c3 knight indirectly, and clears d8 for a rook.",
            "White stakes a firm claim in the center and opens the c1 bishop's diagonal.",
            "Black develops naturally, contesting the central e4 and d5 squares.",
            "White reinforces d4 and prepares to castle kingside.",
            "Black guards b5 and d5 while opening the c7 escape square for the queen.",
            "White places the bishop on an aggressive diagonal targeting f7 and d5.",
            "Black develops the light-squared bishop outside the pawn chain before playing ...e6.",
        ],
        "variations": [
            {
                "name": "Modern Scandinavian (2...Nf6)",
                "moves": ["e4", "d5", "exd5", "Nf6", "d4", "Nxd5", "Nf3", "Bg4", "Be2", "e6"],
            },
            {
                "name": "3...Qd6 Variation",
                "moves": ["e4", "d5", "exd5", "Qxd5", "Nc3", "Qd6", "d4", "Nf6", "Nf3", "c6"],
            },
            {
                "name": "Valencian / 3...Qd8 Retreat",
                "moves": ["e4", "d5", "exd5", "Qxd5", "Nc3", "Qd8", "d4", "Nf6", "Nf3", "Bg4"],
            },
        ],
    },
    {
        "id": "pirc",
        "name": "Pirc Defense",
        "eco": "B07",
        "family": "Semi-Open / Hypermodern Defense (1.e4 d6)",
        "description": (
            "Named after Slovenian Grandmaster Vasja Pirc, the Pirc Defense (1.e4 d6 2.d4 Nf6 "
            "3.Nc3 g6) applies hypermodern King's Indian philosophy directly against 1.e4. Black "
            "allows White to erect a classical pawn center on d4 and e4, intending to undermine "
            "it later with a fianchettoed g7 bishop and well-timed ...e5 or ...c5 pawn breaks. "
            "White can attack aggressively with the Austrian Attack (4.f4), build a solid positional "
            "edge with the Classical 4.Nf3, or launch opposite-side castling assaults via 4.Be3. "
            "The Pirc is an enterprising choice for Black players who welcome sharp, asymmetrical fights."
        ),
        "ideas": [
            "Fianchetto the bishop on g7 to pressure White's d4 square and shield the castled king.",
            "Undermine White's central pawns with ...e5, ...c5, or queenside expansion (...c6 and ...b5).",
            "White uses central space to launch kingside attacks with f4-e5 or Be3-Qd2-Bh6-h4.",
            "Avoid allowing White's e4-e5 push to disrupt Black's coordination without counterplay.",
            "Wait for White to overextend in the center, then strike back dynamically with pieces and flank breaks.",
        ],
        "moves": ["e4", "d6", "d4", "Nf6", "Nc3", "g6", "f4", "Bg7", "Nf3", "O-O", "Bd3", "Na6"],
        "explanations": [
            "White opens centrally with the king's pawn.",
            "Black invites White to build a center while preparing ...Nf6 and a kingside fianchetto.",
            "White accepts the invitation and forms a full two-pawn center.",
            "Black attacks e4 immediately, compelling White to defend or advance.",
            "White develops naturally and protects e4 cleanly.",
            "Black completes the Pirc setup, preparing ...Bg7 and rapid kingside castling.",
            "The aggressive Austrian Attack grabs maximum space and prepares an eventual e5 thrust.",
            "The fianchettoed bishop aims directly at White's d4 anchor.",
            "White develops the kingside knight to support d4 and e5.",
            "Black safeguards the king before striking back at White's broad center.",
            "White develops actively toward the kingside and clears the way for castling.",
            "A sharp modern move preparing the ...c5 counterstrike while keeping the a8-h1 diagonal open.",
        ],
        "variations": [
            {
                "name": "Classical System (4.Nf3)",
                "moves": ["e4", "d6", "d4", "Nf6", "Nc3", "g6", "Nf3", "Bg7", "Be2", "O-O", "O-O", "c6"],
            },
            {
                "name": "150 Attack (4.Be3)",
                "moves": ["e4", "d6", "d4", "Nf6", "Nc3", "g6", "Be3", "Bg7", "Qd2", "c6", "f3", "b5"],
            },
            {
                "name": "Austrian Attack (5...c5)",
                "moves": ["e4", "d6", "d4", "Nf6", "Nc3", "g6", "f4", "Bg7", "Nf3", "c5", "Bb5+", "Bd7"],
            },
        ],
    },
    {
        "id": "vienna",
        "name": "Vienna Game",
        "eco": "C25",
        "family": "Open Game (1.e4 e5 2.Nc3)",
        "description": (
            "The Vienna Game (1.e4 e5 2.Nc3) is a flexible, venomous cousin of the King's Gambit "
            "that develops the queenside knight before committing the f-pawn. By keeping the f2-f4 "
            "option ready while defending e4 and controlling d5, White can pivot smoothly between "
            "aggressive gambit play (the Vienna Gambit with 3.f4) and subtle positional lines with "
            "Bc4 or g3-Bg2. Against unprepared opponents, the Vienna packs devastating tactical "
            "punches along the f-file and central light squares, yet even against optimal play it "
            "yields lively, well-coordinated middlegames."
        ),
        "ideas": [
            "Keep f2-f4 available as a delayed, better-prepared King's Gambit once Black's pieces are committed.",
            "Control the central d5 and e4 squares firmly with the c3 knight before deciding on Bc4 or g3.",
            "Meet 2...Nf6 with 3.f4 (Vienna Gambit) to seize rapid space after 3...d5 4.fxe5 Nxe4.",
            "Against 2...Nc6, White can play 3.Bc4 aiming for a sharp kingside initiative with f4 and Qf3.",
            "Black neutralizes the Vienna best with timely central ...d5 counterstrikes rather than passive defense.",
        ],
        "moves": ["e4", "e5", "Nc3", "Nf6", "f4", "d5", "fxe5", "Nxe4", "Nf3", "Bc5", "d4", "Bb4"],
        "explanations": [
            "White opens with the king's pawn, staking a central claim.",
            "Black replies symmetrically to fight for central space.",
            "The Vienna Game defends e4, controls d5, and leaves the f-pawn free to advance.",
            "Black's most principled reply develops the knight and hits e4.",
            "The Vienna Gambit attacks e5 aggressively—accepting with 3...exf4 runs into 4.e5!.",
            "Black responds with the textbook central counterstrike, the best way to fight flank attacks.",
            "White captures e5 to open the f-file and force Black's knight into action.",
            "Black recaptures the e4 pawn with an active central knight.",
            "White develops smoothly, stopping ...Qh4+ checks and contesting the center.",
            "Black develops the bishop actively toward White's weakened f2 square.",
            "White seizes the center with tempo, blunting the c5 bishop's diagonal.",
            "Black pins the c3 knight to maintain active counterplay and contest White's central pawns.",
        ],
        "variations": [
            {
                "name": "Max Lange Defense (2...Nc6 3.Bc4)",
                "moves": ["e4", "e5", "Nc3", "Nc6", "Bc4", "Nf6", "d3", "Bc5", "f4", "d6"],
            },
            {
                "name": "Copycat / Mieses Variation",
                "moves": ["e4", "e5", "Nc3", "Nc6", "g3", "Bc5", "Bg2", "Nf6", "Nge2", "d6"],
            },
            {
                "name": "Frankenstein-Dracula Variation",
                "moves": ["e4", "e5", "Nc3", "Nf6", "Bc4", "Nxe4", "Qh5", "Nd6", "Bb3", "Nc6", "Nb5", "g6", "Qf3", "f5"],
            },
        ],
    },
]


def validate_san_line(moves: list[str], label: str) -> list[str]:
    board = chess.Board()
    canonical: list[str] = []
    for idx, san in enumerate(moves, start=1):
        try:
            mv = board.parse_san(san)
        except ValueError as exc:
            raise ValueError(f"{label}: illegal/invalid SAN {san!r} at ply {idx}: {exc}") from exc
        canon = board.san(mv)
        if canon != san:
            raise ValueError(f"{label}: non-canonical SAN {san!r} != {canon!r} at ply {idx}")
        canonical.append(canon)
        board.push(mv)
    return canonical


def main() -> int:
    assert len(OPENINGS) == 14, f"Expected 14 openings, got {len(OPENINGS)}"
    seen_ids: set[str] = set()
    for op in OPENINGS:
        oid = op["id"]
        assert oid not in seen_ids, f"Duplicate opening id {oid}"
        seen_ids.add(oid)
        assert isinstance(op["name"], str) and op["name"]
        assert isinstance(op["eco"], str) and len(op["eco"]) == 3
        assert isinstance(op["family"], str) and op["family"]
        assert isinstance(op["description"], str) and len(op["description"]) >= 180
        assert 4 <= len(op["ideas"]) <= 6, f"{oid}: expected 4-6 ideas, got {len(op['ideas'])}"
        assert 8 <= len(op["moves"]) <= 14, f"{oid}: expected 8-14 plies, got {len(op['moves'])}"
        assert len(op["explanations"]) == len(op["moves"]), (
            f"{oid}: explanations ({len(op['explanations'])}) != moves ({len(op['moves'])})"
        )
        validate_san_line(op["moves"], f"{oid}.main")
        assert 2 <= len(op["variations"]) <= 4, f"{oid}: expected 2-4 variations"
        for var in op["variations"]:
            assert isinstance(var["name"], str) and var["name"]
            assert len(var["moves"]) >= 6
            validate_san_line(var["moves"], f"{oid}.var({var['name']})")
        print(
            f"  OK {op['eco']} {op['name']:24s} main={len(op['moves']):2d} plies, "
            f"vars={len(op['variations'])}, ideas={len(op['ideas'])}"
        )

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload = {"openings": OPENINGS}
    OUT_PATH.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {len(OPENINGS)} featured openings to {OUT_PATH} ({OUT_PATH.stat().st_size:,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
