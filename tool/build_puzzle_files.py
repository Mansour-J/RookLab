"""Builds the puzzle databases that can be downloaded, from the one that Lichess publishes.

The source is https://database.lichess.org/lichess_db_puzzle.csv.zst (CC0). The app cannot read that: Dart
knows no zstd, and nobody can choose from a text of a gigabyte. The files are databases of SQLite, packed
with gzip. This needs 6 GB for a while, but little memory:

    zstd -dc lichess_db_puzzle.csv.zst | python -I tool/build_puzzle_files.py WORK_FOLDER OUT_FOLDER 2026-12

Building them again from the same source gives the same files with the same version of SQLite. What this
prints belongs in lib/downloads/download.dart. The app reads the files in lib/storage/puzzle_file.dart.
"""

import csv
import gzip
import hashlib
import heapq
import io
import os
import re
import sqlite3
import sys
from array import array
from collections import defaultdict

# The ones that PuzzleTheme knows, by which the smaller files are kept varied.
KNOWN = """mateIn1 mateIn2 mateIn3 backRankMate fork pin skewer discoveredAttack doubleCheck deflection
attraction hangingPiece trappedPiece sacrifice defensiveMove quietMove promotion opening middlegame endgame
rookEndgame pawnEndgame""".split()

# How long a puzzle is, who played the game and how large the advantage is are no themes.
LEFT_OUT = set(
    'oneMove short long veryLong master masterVsMaster superGM crushing advantage equality'.split()
)

# How many puzzles, and what is asked of them: popularity, deviation of the rating, how often played.
FILES = {
    'small': (100_000, (90, 90, 200)),
    'medium': (1_000_000, (80, 100, 50)),
    'all': (None, None),
}

ID = re.compile(r'[0-9A-Za-z]{3,12}')
FEN = re.compile(r'[1-8KQRBNPkqrbnp/]{15,71} [wb] (-|K?Q?k?q?) (-|[a-h][36]) \d+ \d+')
MOVES = re.compile(r'[a-h][1-8][a-h][1-8][qrbn]?( [a-h][1-8][a-h][1-8][qrbn]?)+')

LEVEL = 100


def read_source(stage):
    """Puts every puzzle into [stage], in the order in which it will be written."""
    names = {}
    skipped = 0

    def rows():
        nonlocal skipped
        for row in csv.DictReader(io.TextIOWrapper(sys.stdin.buffer, encoding='utf-8')):
            identifier, fen, moves = row['PuzzleId'], row['FEN'], row['Moves']
            if not (ID.fullmatch(identifier) and FEN.fullmatch(fen) and MOVES.fullmatch(moves)):
                skipped += 1
                continue
            themes = 0
            for name in row['Themes'].split():
                if name not in LEFT_OUT:
                    themes |= 1 << names.setdefault(name, len(names))
            # Chance, but the same each time.
            place = int.from_bytes(hashlib.blake2b(identifier.encode(), digest_size=7).digest())
            quality = (int(row['Popularity']), int(row['RatingDeviation']), int(row['NbPlays']))
            yield identifier, int(row['Rating']), place, fen, moves, themes, *quality

    stage.execute(
        'CREATE TABLE puzzles (id TEXT, rating INTEGER, place INTEGER, fen TEXT, moves TEXT, '
        'themes INTEGER, popularity INTEGER, deviation INTEGER, plays INTEGER, '
        'PRIMARY KEY (rating, place)) WITHOUT ROWID'
    )
    stage.executemany('INSERT INTO puzzles VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)', rows())
    stage.commit()
    if len(names) > 63:
        sys.exit(f'{len(names)} themes do not fit into a number')
    print(f'{skipped} lines skipped, {len(names)} themes')
    return names


def quotas(available, count):
    """Shares [count] evenly between the levels, and what a level does not have between the others."""
    shares, left = {}, count
    for index, level in enumerate(sorted(available, key=available.get)):
        shares[level] = min(available[level], left // (len(available) - index))
        left -= shares[level]
    return shares


def select(stage, names, count, quality):
    """Marks as many puzzles from each level, and in each level as many of each theme, as there are."""
    good = 'popularity >= ? AND deviation <= ? AND plays >= ?'
    stage.execute('DROP TABLE IF EXISTS chosen')
    stage.execute('CREATE TABLE chosen (rating INTEGER, place INTEGER, PRIMARY KEY (rating, place)) WITHOUT ROWID')
    available = dict(
        stage.execute(f'SELECT rating / {LEVEL}, count(*) FROM puzzles WHERE {good} GROUP BY 1', quality)
    )
    bits = [names[name] for name in KNOWN]
    for level, share in quotas(available, count).items():
        seen = defaultdict(int)

        def ranked():
            for rating, place, themes in stage.execute(
                f'SELECT rating, place, themes FROM puzzles WHERE rating >= ? AND rating < ? AND {good} '
                'ORDER BY place',
                (level * LEVEL, (level + 1) * LEVEL, *quality),
            ):
                # The rarer the theme, the earlier its puzzles come.
                rank = 1 << 40
                for bit in bits:
                    if themes >> bit & 1:
                        seen[bit] += 1
                        rank = min(rank, seen[bit])
                yield rank, place, rating

        best = heapq.nsmallest(share, ranked())
        stage.executemany('INSERT INTO chosen VALUES (?, ?)', ((it[2], it[1]) for it in best))
    stage.commit()


def write(stage, names, path, version, is_all):
    """Writes the file at [path]. The puzzles are numbered by rating, so that those of a rating are next
    to each other, and chance decides within it."""
    if os.path.exists(path):
        os.remove(path)
    out = sqlite3.connect(path, isolation_level=None)
    out.executescript(
        """
        PRAGMA page_size = 4096;
        PRAGMA journal_mode = OFF;
        PRAGMA synchronous = OFF;
        PRAGMA user_version = 1;
        CREATE TABLE about (name TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL) STRICT, WITHOUT ROWID;
        CREATE TABLE themes (bit INTEGER NOT NULL PRIMARY KEY, name TEXT NOT NULL) STRICT;
        CREATE TABLE ratings (
          rating INTEGER NOT NULL PRIMARY KEY, first INTEGER NOT NULL, count INTEGER NOT NULL) STRICT;
        CREATE TABLE themed (
          cell INTEGER NOT NULL PRIMARY KEY, count INTEGER NOT NULL, places BLOB NOT NULL) STRICT;
        CREATE TABLE puzzles (
          key INTEGER NOT NULL PRIMARY KEY, id TEXT NOT NULL, rating INTEGER NOT NULL, fen TEXT NOT NULL,
          moves TEXT NOT NULL, themes INTEGER NOT NULL) STRICT;
        """
    )
    ratings, themed = [], {}
    first, last, cells = 0, None, {}

    def finish(key):
        """What is known about a rating once all of its puzzles have been written."""
        if last is None:
            return
        if key - first > 65536:
            sys.exit(f'{key - first} puzzles rated {last} do not fit')
        ratings.append((last, first, key - first))
        for bit, places in cells.items():
            if sys.byteorder == 'big':
                places.byteswap()
            themed[bit * 10_000 + last] = (len(places), places.tobytes())

    def rows():
        nonlocal first, last, cells
        key = 0
        for identifier, rating, fen, moves, themes in stage.execute(
            'SELECT id, rating, fen, moves, themes FROM puzzles '
            + ('' if is_all else 'WHERE (rating, place) IN (SELECT rating, place FROM chosen) ')
            + 'ORDER BY rating, place'
        ):
            if rating != last:
                finish(key)
                first, last, cells = key, rating, defaultdict(lambda: array('H'))
            for bit in names.values():
                if themes >> bit & 1:
                    cells[bit].append(key - first)
            yield key, identifier, rating, fen, moves, themes
            key += 1
        finish(key)

    out.execute('BEGIN')
    out.executemany('INSERT INTO puzzles VALUES (?, ?, ?, ?, ?, ?)', rows())
    out.executemany('INSERT INTO ratings VALUES (?, ?, ?)', ratings)
    out.executemany(
        'INSERT INTO themed VALUES (?, ?, ?)', ((cell, *themed[cell]) for cell in sorted(themed))
    )
    out.executemany('INSERT INTO themes VALUES (?, ?)', ((bit, name) for name, bit in names.items()))
    count = sum(it[2] for it in ratings)
    out.executemany(
        'INSERT INTO about VALUES (?, ?)',
        [
            ('source', 'https://database.lichess.org/#puzzles'),
            ('licence', 'CC0-1.0'),
            ('version', version),
            ('puzzles', str(count)),
        ],
    )
    out.execute('COMMIT')
    assert out.execute('PRAGMA quick_check').fetchone() == ('ok',)
    out.close()
    return count, {name: sum(themed.get(bit * 10_000 + it[0], (0,))[0] for it in ratings) for name, bit in names.items()}


def pack(path, packed):
    """Returns the size and the checksum of the packed file."""
    with open(path, 'rb') as source, open(packed, 'wb') as raw:
        # No name and no time in it, so that it is the same each time.
        with gzip.GzipFile('', 'wb', 9, raw, mtime=0) as out:
            while block := source.read(1 << 20):
                out.write(block)
    digest = hashlib.sha256()
    with open(packed, 'rb') as file:
        while block := file.read(1 << 20):
            digest.update(block)
    return os.path.getsize(packed), digest.hexdigest()


def main():
    work, folder, version = sys.argv[1:]
    staged = os.path.join(work, 'stage.db')
    if os.path.exists(staged):
        os.remove(staged)
    stage = sqlite3.connect(staged)
    stage.executescript('PRAGMA journal_mode = OFF; PRAGMA synchronous = OFF; PRAGMA cache_size = -200000;')
    names = read_source(stage)
    for name, (count, quality) in FILES.items():
        if count is not None:
            select(stage, names, count, quality)
        path = os.path.join(work, f'{name}.db')
        written, themes = write(stage, names, path, version, count is None)
        packed = os.path.join(folder, f'rooklab-puzzles-{name}-{version}.db.gz')
        size, digest = pack(path, packed)
        print(
            f'{os.path.basename(packed)}: {written} puzzles, {size} bytes, '
            f'{os.path.getsize(path)} unpacked, sha256 {digest}'
        )
        print('  ' + ', '.join(f'{it} {themes[it]}' for it in sorted(themes, key=themes.get)), flush=True)
    stage.close()


if __name__ == '__main__':
    main()
