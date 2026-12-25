"""Asks the original Maia-3 for its opinion on some positions, to compare RookLab's with.

    git clone https://github.com/CSSLab/maia3
    pip install torch chess
    PYTHONPATH=maia3 python tool/maia_reference.py maia3-5m.pt

Writes test/maia/reference.json.
"""

import json
import sys

import torch
from maia3.uci import Maia3UCIEngine, parse_args
from maia3.dataset import get_legal_moves_mask
from maia3.utils import mirror_move

START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
POSITIONS = [
    (START, "", 1100),
    (START, "e2e4", 2600),
    (START, "e2e4 e7e5 g1f3 d7d6 d2d4 c8g4 d4e5 g4f3 d1f3 d6e5 f1c4 g8f6 f3b3", 600),
    (START, "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6", 1500),
    # En passant.
    (START, "e2e4 g8f6 e4e5 d7d5", 1900),
    # Castling to both sides, without knowing what came before.
    ("r3k2r/pppq1ppp/2npbn2/2b1p3/4P3/2NPBN2/PPPQBPPP/R3K2R b KQkq - 0 9", "", 1700),
    # Promoting, with and without a capture.
    ("1n5k/P7/8/8/8/8/6p1/K6R b - - 0 1", "", 1300),
    ("1n5k/P7/8/8/8/8/6p1/K5R1 w - - 0 1", "", 1300),
]


@torch.no_grad()
def main(checkpoint):
    engine = Maia3UCIEngine(
        parse_args(["--model", "maia3-5m", "--checkpoint-path", checkpoint, "--use-uci-history", "--device", "cpu", "--no-use-amp"])
    )
    engine.ensure_model_loaded()
    results = []
    for fen, moves, rating in POSITIONS:
        engine.cmd_position(f"position fen {fen} moves {moves}")
        tokens = engine._tokens_from_history(engine.history).unsqueeze(0)
        ratings = torch.tensor([rating])
        logits = engine.model(tokens, ratings, ratings)[0][0]
        mask = get_legal_moves_mask(engine.board, engine.all_moves_dict)
        chances = torch.softmax(logits.masked_fill(~mask, float("-inf")), dim=-1)
        turn = (lambda move: move) if engine.board.turn else mirror_move
        results.append(
            {
                "fen": fen,
                "moves": moves,
                "rating": rating,
                "chances": {turn(engine.idx_to_move[i]): round(chances[i].item(), 6) for i in mask.nonzero()[:, 0].tolist()},
            }
        )
    with open("test/maia/reference.json", "w", newline="\n") as file:
        json.dump(results, file, indent=1)
        file.write("\n")


if __name__ == "__main__":
    main(sys.argv[1])
