"""Selects the puzzles that come with the app from the Lichess puzzle database, which is in the public
domain (CC0) and far too large to ship:

    curl https://database.lichess.org/lichess_db_puzzle.csv.zst | zstd -dc \
        | python tool/select_puzzles.py

Takes good puzzles that many people have played, as many of each level, and among those as many
different themes as possible. The same database always gives the same selection. Commit the result.
"""

import csv
import sys
from collections import Counter, defaultdict
from pathlib import Path

TARGET = Path(__file__).resolve().parent.parent / "assets/training/puzzles.csv"

PER_LEVEL = 500
LEVELS = range(400, 2800, 100)

# What the app offers to choose from. Must be the same as in lib/training/puzzle.dart.
THEMES = """mateIn1 mateIn2 mateIn3 fork pin skewer discoveredAttack doubleCheck deflection attraction
    hangingPiece trappedPiece sacrifice defensiveMove quietMove promotion backRankMate rookEndgame
    pawnEndgame opening middlegame endgame""".split()


def main() -> None:
    levels = defaultdict(list)
    for row in csv.DictReader(line.decode() for line in sys.stdin.buffer):
        level = int(row["Rating"]) // 100 * 100
        plays, popularity = int(row["NbPlays"]), int(row["Popularity"])
        if level not in LEVELS or popularity < 90 or int(row["RatingDeviation"]) > 90 or plays < 200:
            continue
        if len(row["Moves"].split()) > 12:
            continue
        themes = [theme for theme in row["Themes"].split() if theme in THEMES]
        if themes:
            # The better known come first. The identifiers are random, which makes this fair.
            levels[level].append((-popularity, -min(plays, 5000), row["PuzzleId"], themes, row))

    selected = []
    for level in LEVELS:
        candidates = sorted(levels[level], key=lambda it: it[:3])[: PER_LEVEL * 12]
        used = Counter()
        waiting = defaultdict(list)
        for candidate in reversed(candidates):
            for theme in candidate[3]:
                waiting[theme].append(candidate)
        chosen = {}
        while len(chosen) < PER_LEVEL and any(waiting.values()):
            theme = min((t for t in THEMES if waiting[t]), key=lambda t: used[t])
            candidate = waiting[theme].pop()
            if candidate[2] not in chosen:
                chosen[candidate[2]] = candidate
                used.update(candidate[3])
        selected += chosen.values()

    selected.sort(key=lambda it: (int(it[4]["Rating"]), it[2]))
    with TARGET.open("w", encoding="utf-8", newline="\n") as file:
        for _, _, name, themes, row in selected:
            file.write(",".join([name, row["Rating"], row["FEN"], row["Moves"], " ".join(themes)]) + "\n")
    print(len(selected), Counter(t for it in selected for t in it[3]).most_common())


main()
