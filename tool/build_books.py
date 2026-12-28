"""Makes the free books that the app can download.

    pip install chess
    python tool/build_books.py build/books

Gets the sources from the internet, checks them, and writes the PGN files and what
`lib/features/books/free_books.dart` has to say about them. Upload the files with a release of their own.

- "Chess Fundamentals" by Capablanca (1921) is turned into PGN from its text. It has the moves in descriptive
  notation, such as "Kt - K B 3", which depends on who moves and on the position. A move is only taken if
  exactly one legal move fits. Otherwise this stops, rather than guess. The positions in the book are pictures,
  so they were typed in by hand below. The moves of the book prove most of them.
- "The Blue Book of Chess" has its games in PGN in the source already.
- The famous games come from a collection that says for each game where it is from.
"""

import hashlib
import html
import io
import re
import sys
import urllib.request
from collections import Counter
from pathlib import Path

import chess
import chess.pgn

SOURCES = {
    "capablanca.txt": (
        "https://www.gutenberg.org/cache/epub/33870/pg33870.txt",
        "86f8bbe769853ddac506c65f6b4fb2e78cb5f00761e6bee06c4d7a415b042639",
    ),
    "staunton.htm": (
        "https://www.gutenberg.org/files/16377/16377-h/16377-h.htm",
        "397cd3d816b6e685d30d3d7cfb36627cff415c754cc8f4e455c24da652d3c21e",
    ),
    "famous.pgn": (
        "https://raw.githubusercontent.com/mardakurt/kingfisher/master/public/data/annotated/"
        "famous-games-and-championship-classics.pgn",
        "2a0d0569f4d0c4df6f3ebdf120cae34368997bf7aacdd49b7fb17b87390872f6",
    ),
}

# --- Descriptive notation -------------------------------------------------------------------------------

FILES = {"R": "ah", "Kt": "bg", "B": "cf", "Q": "d", "K": "e"}
TYPES = {
    "K": chess.KING,
    "Q": chess.QUEEN,
    "R": chess.ROOK,
    "B": chess.BISHOP,
    "Kt": chess.KNIGHT,
    "P": chess.PAWN,
}
SQUARE = r"(?:[KQ] )?(?:Kt|K|Q|R|B) ?[1-8]"
MAN = r"(?:[KQ] (?:R|B|Kt) P|(?:R|B|Kt|K|Q) P|[KQ] (?:R|B|Kt)|Kt|K|Q|R|B|P)"
MOVE = re.compile(
    rf"(?P<castle>O - O(?: - O)?)|(?P<man>{MAN})(?: ?\((?P<origin>{SQUARE}|Kt)\))?"
    rf"(?: ?- ?| to )(?P<to>{SQUARE})(?P<queen> ?\(Q\))?|"
    rf"(?P<taker>{MAN})(?: ?\((?P<origin2>{SQUARE})\))? [xX] (?P<taken>{MAN})(?: ?\((?P<at>{SQUARE})\))?"
)
AFTER = re.compile(r"(?: e\.p\.)?(?P<check>,? (?:dis\. )?ch\b\.?)?(?P<mate> mate\b)?(?P<sign> ?[!?]+)?")


class Unclear(Exception):
    """[found] has the moves that fit, if there are several."""

    def __init__(self, message, found=()):
        super().__init__(message)
        self.found = list(found)


def squares(text, side):
    """All squares that "Kt 5" can mean for this side."""
    *files, last = re.findall(r"Kt|K|Q|R|B|[1-8]", text)
    rank = int(last) if side else 9 - int(last)
    return {chess.parse_square(f"{file}{rank}") for file in files_of(files)}


def files_of(names):
    files = FILES[names[-1]]
    if len(names) == 2:
        files = files[0] if names[0] == "Q" else files[1]
    return files


def fits(man, board, square):
    *names, kind = man.split()
    piece = board.piece_type_at(square)
    if piece != TYPES[kind]:
        return False
    if kind != "P" or not names:
        return True
    return chess.square_name(square)[0] in files_of(names)


def resolve(board, match, check, mate):
    side = board.turn
    if match["castle"]:
        name = match["castle"].replace(" ", "")
        try:
            return board.parse_san(name)
        except ValueError as error:
            raise Unclear(f"{name}: {error}") from error
    man = match["man"] or match["taker"]
    origin = match["origin"] or match["origin2"]
    found = []
    for move in board.legal_moves:
        if board.is_castling(move) or not fits(man, board, move.from_square):
            continue
        if origin and origin != "Kt" and move.from_square not in squares(origin, side):
            continue
        if origin == "Kt" and chess.square_name(move.from_square)[0] not in "bg":
            continue
        if match["to"]:
            if board.is_capture(move) or move.to_square not in squares(match["to"], side):
                continue
        else:
            if not board.is_capture(move):
                continue
            if board.is_en_passant(move):
                if match["taken"].split()[-1] != "P":
                    continue
            elif not fits(match["taken"], board, move.to_square):
                continue
            if match["at"] and move.to_square not in squares(match["at"], side):
                continue
        if move.promotion not in (None, chess.QUEEN):
            continue
        found.append(move)
    # "Q R" is the rook further on the side of the Queen.
    if len(found) > 1 and man[:2] in ("K ", "Q ") and man[-1] != "P":
        pick = min if man[0] == "Q" else max
        file = pick(chess.square_file(move.from_square) for move in found)
        found = [move for move in found if chess.square_file(move.from_square) == file]
    if len(found) > 1:
        found = [move for move in found if board.gives_check(move) == bool(check or mate)]
    if len(found) != 1:
        raise Unclear(f"{match[0]!r} fits {[board.san(move) for move in found]} in {board.fen()}", found)
    return found[0]


NAGS = {"!": 1, "?": 2, "!!": 3, "??": 4, "!!!": 3}


def read_move(text, at, board):
    """The move that is written at [at], and where the text goes on."""
    match = MOVE.match(text, at)
    if not match:
        return None
    after = AFTER.match(text, match.end())
    move = resolve(board, match, after["check"], after["mate"])
    if after["check"] and not board.gives_check(move):
        raise Unclear(f"{match[0]!r} is no check in {board.fen()}")
    sign = (after["sign"] or "").strip()
    return move, NAGS.get(sign), after.end()


# --- The text of Capablanca -----------------------------------------------------------------------------

STARTS = {
    1: ["7k/8/8/8/8/8/8/R6K w"],
    2: ["8/8/8/4k3/8/8/8/4K2R w"],
    3: ["7k/8/8/8/8/8/8/2B1KB2 w"],
    4: ["8/8/8/4k3/8/8/8/4K2Q w"],
    5: ["8/8/8/8/4k3/8/3KP3/8 w"],
    6: ["8/8/5k2/8/5K2/8/4P3/8 w"],
    7: ["5k2/6p1/4K1P1/5P2/8/8/8/8 w"],
    8: ["8/6p1/3k4/8/3K1PP1/8/8/8 w"],
    9: ["8/6pp/3k4/8/3K1PPP/8/8/8 w"],
    10: ["8/p6p/4k3/8/4K3/8/P5PP/8 w"],
    11: ["5rk1/1b3p1p/ppq3p1/2p5/8/1P1P1R1Q/PBP3PP/7K b"],
    12: ["5rk1/1bq1bp1p/p1n3p1/1p6/3N4/1P1PR2Q/PBP3PP/7K w"],
    13: ["2q2rk1/1b3ppp/pp6/2p5/2P1N3/PP1Q4/1B3PPP/6K1 w"],
    14: ["2q1rrk1/1bpn1ppp/pp1p4/1B6/4N3/1P1QR3/PBP2PPP/6K1 w"],
    15: ["r3qrk1/1pp2ppp/p1np4/3Q4/8/P2B1N2/1PP2PPP/3R2K1 w"],
    16: ["2nb1rk1/1pqrnppp/p2p4/2pQ1N2/6P1/1P1B1N1P/P3RP2/3R2K1 w"],
    20: ["r2qkbnr/ppp2pp1/2np3p/4p3/2BPP1b1/2N2N2/PPP2PPP/R1BQK2R w"],
    # After 1...Kt - K B 3, which the text only mentions.
    21: ["rn1qkb1r/ppp1pppp/5n2/8/2B3b1/2N2N2/PPPP1PPP/R1BQK2R w"],
    22: ["8/p5p1/7p/6k1/8/7K/PP5P/8 w"],
    23: ["8/6p1/7p/8/4k3/8/6KP/8 w"],
    24: ["8/ppp4k/8/PPP5/8/8/8/7K w", "8/ppp4k/8/PPP5/8/8/8/7K b"],
    25: ["8/p5kp/8/1P6/8/1K6/P7/8 w"],
    26: ["8/8/4k3/1p5p/1P2K2P/8/8/8 w"],
    27: ["4k3/8/8/1p5p/1P5P/8/8/4K3 w"] * 2,
    28: ["8/8/8/4p1p1/8/5P2/6K1/3k4 w"] * 2,
    29: ["k7/8/1K1N4/7p/7N/8/8/8 w"],
    30: ["7k/8/8/6K1/8/3B4/7P/8 w"],
    31: ["8/8/5Np1/8/8/7p/5K2/7k b"],
    33: ["4k3/3n4/2p5/1pPp4/pP1P4/P7/8/2B1K3 w"],
    34: ["4k3/3n1ppp/8/8/8/8/5PPP/2B1K3 w"],
    35: ["4k3/pppn1ppp/8/8/8/8/PPP2PPP/2B1K3 w"],
    36: ["4k3/pppn1pp1/8/8/8/8/1PP2PPP/2B1K3 w"],
    37: ["4k3/pppn1p2/8/8/8/8/2P2PPP/2B1K3 w"],
    38: ["4k3/p1pn1p2/8/8/8/8/2P2P1P/2B1K3 w"],
    39: ["4k3/8/8/8/8/8/8/2B1K1N1 w"],
    40: ["1k6/1r6/2K5/Q7/8/8/8/8 w"],
    41: ["8/k7/2K5/4Q3/8/8/8/1r6 w"],
    42: ["8/5rk1/8/5Q1K/8/8/8/8 w"] * 3,
    43: ["2kr4/ppp1qp2/4bQ2/8/3P2r1/N1P5/PP4P1/R1B2RK1 b"],
    44: ["kr2r3/pRp3pp/Q1P5/5R2/Pp1q4/3pp2P/6PK/8 w"],
    45: ["3q1kn1/r5p1/1ppr1pQn/p2ppP2/P3P2R/1BPPB3/1P3PK1/7R w"],
    46: ["4r2r/p1pb1ppk/2ppn2p/1q3N1N/4PPP1/1P2Q3/4R2P/2R3K1 w"],
    47: ["r1bq1rk1/pp2nppp/4p3/2n5/8/2NBPN2/PP3PPP/R2Q1RK1 w"],
    48: ["2r1r1k1/2p2pbp/2ppq1p1/8/2n1P3/2N2P2/PPPBQ1PP/1R3RK1 b"],
    49: ["r4rk1/p3q1pp/1pb5/2pn1p2/8/3BPN2/PP2QPPP/2RR2K1 w"],
    50: ["r1bq1rk1/pp2nppp/4p3/2n5/8/2NBPN2/PP3PPP/R2Q1RK1 w - - 0 12"],
    51: ["r1bq1k1r/b5pp/1nRN4/4p3/1P2P1n1/5NB1/P4PPP/3Q1RK1 w - - 0 21"],
    56: ["6k1/p4p1p/1p4p1/3r4/2r5/P1P4P/2R2PP1/2R1K3 b"],
    57: ["2r2rk1/p1pp1p1p/2p2p2/8/8/2PP1P2/PP3P1P/R3R1K1 w"],
    58: ["2R5/p4p1k/5p1p/6r1/5K2/4P2P/Pr4P1/7R w"],
    59: [
        "8/7R/8/2k2P2/1p6/3r4/5PKP/8 w",
        "8/7R/3r1P2/2k5/1p6/8/5PKP/8 w - - 0 2",
        "8/5P1R/3r4/2k5/1p6/8/5PKP/8 b",
        "8/5P1R/3r4/2k5/1p6/8/5PKP/8 b",
        "8/2R5/1k1r1P2/8/1p6/8/5PKP/8 w",
    ],
    60: ["r4rk1/p5pp/2p5/3p1p2/2p5/2P1PP2/PPK2P1P/3R1R2 b"],
    61: ["1k2r3/1ppr2pp/p1p2p2/5R2/4P3/1P1P3P/P1P3P1/5RK1 w"],
    62: ["r1b3k1/p1p3pp/2p5/8/3pP3/6P1/PPP4P/RN3K2 b"],
    66: ["2r3k1/1q5p/p1p1r1p1/1pRpPp2/3P1PP1/Q6P/PP6/2R4K w"],
}

# Positions without kings, which no chess program accepts.
DESCRIBED = {
    32: "White has a Knight on a5, Black a Bishop on d5.",
    63: "White has Pawns on a2, b3, b4, d4, e5, f2, g2 and h2, Black on a6, b5, c7, d5, e6, f7, g6 and h7.",
    64: "White has Pawns on a2, b2, c2, d4, e5, f2, g2 and h2, Black on a7, b7, c7, d5, e6, f7, g7 and h7.",
}

# In these the moves are not in a table but in the sentences.
IN_SENTENCES = {1, 2, 3, 4, 5, 7, 8, 11, 15, 16}

# What the text says in a way that only people understand, and slips of the source.
PATCHES = [
    ("/*    7. Q - Q Kt 3 P - Q Kt 3    8. Kt - B 3 P - Q B 3 */",
     "\n        7. Q - Q Kt 3     P - Q Kt 3\n        8. Kt - B 3       P - Q B 3\n"),
    ("/*    18. ........ B - K 2    19. R - B 2 B - B 4    20. Q - Kt 2\nP - B 3 */",
     "\n       18. ........       B - K 2\n       19. R - B 2       B - B 4\n       20. Q - Kt 2      P - B 3\n"),
    ("30. P K 4 !", "30. P - K 4 !"),
    ("(Berlin 1913)", "(Berlin, 1913)"),
    ("        4 ........                P x P\n", "        4. ........               P x P\n"),
    # Which of the moves in the sentences are played.
    ("On move\n5 Black could have played K - K 1, and, according to principle, White would\nhave continued 6 K",
     "On move\n5 Black could have played «5...K - K 1, and, according to principle, White would\nhave continued «6 K"),
    ("if 2... K - B 5 instead, then also\n3 R - R 5. If now 3... K", "if »2... K - B 5 instead, then also\n»3 R - R 5. If now «3... K"),
    ("there follows 4 K - Q 3; but if instead\n3...", "there follows «4 K - Q 3; but if instead\n»3..."),
    ("White cannot win by playing 1 P - B 6, because Black\n", "White cannot win by playing «1 P - B 6, because Black\n"),
    ("but 1...K - Kt 1, and if then 2 P x P,\n", "but «1...K - Kt 1, and if then «2 P x P,\n"),
    ("If 2 P - B 7 ch, K - B 1,", "If «2 P - B 7 ch, K - B 1,"),
    ("If\n2 K - K 7, P x P; 3", "If\n«2 K - K 7, P x P; 3"),
    ("White can't win by 1 P", "White can't win by ¤1 P"),
    ("cannot win by 1 P - Kt 5", "cannot win by ¤1 P - Kt 5"),
    ("as against 16 P", "as against ¤16 P"),
    ("Black plays 1 ... R", "Black plays ¤1 ... R"),
    ("If 3..K - R 1", "If 3...K - R 1"),
    ("R - B 1; {24} 6 Q", "R - B 1; 6 Q"),
    ("/*    35. K - Kt 1 P - Kt 5 */", "\n       35. K - Kt 1      P - Kt 5\n"),
    ("/*    10. ........ P x P ch */", "\n       10. ........       P x P ch\n"),
    ("        1. P x P, P x P; 2. Q - K B 3, Q - Q 2\n",
     "        1. P x P          P x P\n        2. Q - K B 3      Q - Q 2\n"),
]

NOTE = re.compile(r"\s?\[(\d+)\]")
# In the sentences, "»" is before what is played, "«" before a variation, and "¤" before what is neither.
NUMBER = re.compile(r"(?<![\w-])([»«¤]?)(\d{1,2})(?: ?\. ?(?!\.))? ?(\.{2,3})? ?(?=(?:O - O|(?:Kt|K|Q|R|B|P)[ (]))")
ROW = re.compile(r"^ {6,}(?:\([ab]\) +)?(\d{1,2})\. ?(.*)$|^  \([ab]\) +(\d{1,2})\. ?(.*)$")


def plain(text):
    text = re.sub(r"\s+", " ", text).strip()
    text = re.sub(r"(?<!\w)_(.+?)_(?!\w)", r"\1", text)
    text = text.replace("_", "").replace("--", "—")
    return re.sub(r" ([,.;])(?!\.)", r"\1", text)


def add_words(node, text):
    text = plain(text)
    if text and text not in ".,;":
        node.comment = f"{node.comment} {text}".strip()


class Entry:
    """One chapter of the book: a game, a position, or only text."""

    def __init__(self, tags, fen=None, in_sentences=False):
        self.game = chess.pgn.Game()
        self.game.headers.clear()
        for name, value in tags.items():
            self.game.headers[name] = value
        if fen:
            rest = " - - 0 1" if fen.count(" ") == 1 else ""
            board = chess.Board(fen + rest)
            assert board.is_valid(), (tags, board.status())
            self.game.setup(board)
        self.node = self.game
        self.in_sentences = in_sentences
        self.variation = None
        self.result = "*"

    def ply(self, node):
        """The number and the side of the move after [node]."""
        board = node.board()
        return board.fullmove_number, board.turn

    def play(self, move, nag=None):
        self.node = self.node.add_main_variation(move)
        if nag:
            self.node.nags.add(nag)
        self.variation = None

    def write(self, text):
        """Words about the last move. Moves with numbers in them become variations if they are possible instead
        of that move, and are written in today's notation if they come after it."""
        for paragraph in re.split(r"\n\s*\n", text):
            if self.in_sentences and "«" not in paragraph:
                self.variation = None
            self._write(re.sub(r"\s+", " ", paragraph).strip())

    def _target(self):
        node = self.node
        # What comes after a variation has to stay after it.
        if node.parent and len(node.parent.variations) > 1:
            node = node.parent.variations[-1].end()
        return node

    def _write(self, text):
        at = 0
        begun = 0
        while match := NUMBER.search(text, at):
            number, turn = int(match[2]), not match[3]
            line = self._line(text, match.end(), number, turn, text[: match.start()], match[1])
            if line and line[0] != "main" and not match[1] and _is_about_another(text, match.start(), line[2]):
                UNRESOLVED.append(f"{self.game.headers.get('White')}: …{text[match.start() - 30:line[2] + 30]}…")
                line = None
            if line is None:
                at = match.end()
                continue
            kind, moves, end = line
            before = text[begun : match.start()]
            if kind == "text":
                node, words = moves
                CONVERTED.append(f"{self.game.headers.get('White')}: {text[match.start() - 50:line[2]]}  =>  {words}")
                add_words(self._target(), before + words)
            elif match[1] == "«":
                # The variation is somewhere else, so the sentence needs its moves too.
                add_words(self._target(), before + self._as_text(kind, moves))
                node = kind
                for move, nag, _ in moves:
                    node = node.add_variation(move)
                self.variation = node
            elif kind == "main":
                add_words(self._target(), before)
                for move, nag, words in moves:
                    if words not in LINKS:
                        add_words(self._target(), words)
                    self.play(move, nag)
            else:
                add_words(self._target(), before)
                node = kind
                for move, nag, words in moves:
                    if words:
                        add_words(node, words)
                    node = node.add_variation(move)
                    if nag:
                        node.nags.add(nag)
                self.variation = node
            begun = at = end
        add_words(self._target(), text[begun:])

    def _line(self, text, at, number, turn, before, mark):
        ply = (number, turn)
        inside = before.count("(") > before.count(")")
        played = mark == "»" or not (mark or inside)
        if self.in_sentences and played and ply == self.ply(self.node):
            moves, end = self._moves(text, at, self.node, main=True)
            return ("main", moves, end) if moves else None
        if mark == "«":
            node = self.variation or self.node
            while node is not None and self.ply(node) != ply:
                node = node.parent
            assert node is not None, text[at:]
            moves, end = self._moves(text, at, node)
            assert moves, text[at:]
            return node, moves, end
        if self.node.parent and ply == self.ply(self.node.parent):
            moves, end = self._moves(text, at, self.node.parent)
            if moves and moves[0][0] != self.node.move:
                return self.node.parent, moves, end
        if self.variation is not None and ply == self.ply(self.variation):
            moves, end = self._moves(text, at, self.variation)
            if moves:
                return self.variation, moves, end
        # A line that begins later, or repeats what was played.
        nodes = [self.node, *([self.variation] if self.variation else [])]
        for last in nodes:
            node = last
            while node is not None:
                if self.ply(node) == ply:
                    moves, end = self._moves(text, at, node)
                    if moves:
                        return "text", (node, self._as_text(node, moves)), end
                node = node.parent
        UNRESOLVED.append(f"{self.game.headers.get('White')}: …{text[max(0, at - 40):at + 50]}…")
        return None

    @staticmethod
    def _as_text(node, moves):
        board = node.board()
        parts = []
        for i, (move, _, words) in enumerate(moves):
            if words:
                parts.append(plain(words))
            if board.turn:
                parts.append(f"{board.fullmove_number}. {board.san(move)}")
            elif i == 0 or words:
                parts.append(f"{board.fullmove_number}... {board.san(move)}")
            else:
                parts.append(board.san(move))
            board.push(move)
        return " ".join(parts)

    def _moves(self, text, at, node, main=False):
        """The moves from [at] on, as far as they go, with what is said between them in brackets."""
        board = node.board()
        moves = []
        end = at
        words = ""
        while True:
            try:
                found = read_move(text, at, board)
            except Unclear as error:
                PROBLEMS.append(str(error))
                found = None
            if not found:
                break
            move, nag, end = found
            moves.append((move, nag, words))
            board.push(move)
            words = ""
            at = end
            best = re.compile(r" (?:best|\(best\))(?=[;,.]| )").match(text, at)
            if best:
                end = at = best.end()
            gap = re.compile(r" ?[,;]? ?").match(text, at).end()
            # Something in brackets, and then the line goes on.
            aside = re.compile(r" ?\((?!If \d)((?:[^()]|\([^()]*\))*)\)[;,.]? ?").match(text, at)
            link = LINK.match(text, at)
            if link and _goes_on(text, link.end(), board):
                words, gap = link[1], link.end()
            elif aside and _goes_on(text, aside.end(), board):
                words, gap = f"({aside[1]})", aside.end()
            number = NUMBER.match(text, gap)
            if number:
                if (int(number[2]), not number[3]) != (board.fullmove_number, board.turn):
                    break
                gap = number.end()
            elif board.turn:
                break
            at = gap
        return moves, end


def _is_about_another(text, start, end):
    """Whether the moves from [start] to [end] belong to a line that begins with a move without a number, as in
    "if K - R 2; 2 Q - Kt 6 ch", or go on with a move that is not possible. Then the position is another one, and
    a move that seems to fit would be wrong."""
    *_, last = [None, *MOVE.finditer(text, 0, start)]
    if last and re.fullmatch(r"(?:,? (?:dis\. )?ch\b\.?)?(?: ?!+)?[;,] ?", text[last.end() : start]):
        return True
    follows = re.compile(r" ?[;,]? ?(?:\d{1,2} ?\.* ?)?").match(text, end)
    return bool(re.search(r"[;,]", follows[0]) and MOVE.match(text, follows.end()))


def _goes_on(text, at, board):
    number = NUMBER.match(text, at)
    if number:
        return (int(number[2]), not number[3]) == (board.fullmove_number, board.turn)
    return not board.turn and MOVE.match(text, at) is not None


# Words between two moves of the same line.
LINK = re.compile(r"[,;]? (because(?: of)?|and|then|followed by) ")
LINKS = ("", "and", "then")

PROBLEMS = []
CONVERTED = []
UNRESOLVED = []


def capablanca(source):
    text = source.replace("\r\n", "\n")
    notes = text[text.index("\nNotes\n") : text.index("End of Project Gutenberg's")]
    notes = {int(n): plain(t) for n, t in re.findall(r"\[(\d+)\] (.*?)(?=\n\[\d+\]|\Z)", notes, re.S)}
    notes[7] = notes[7].split(" Thus, in the following")[0]
    notes[1] = notes[1].replace(", p. 77", "")
    # These only lead to a page.
    for number in (2, 3):
        notes[number] = ""
    text = text[text.index("\nCHESS FUNDAMENTALS\n\nPART I\n") : text.index("\nNotes\n")]
    for old, new in PATCHES:
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    text = re.sub(r"^\{\d+\} ?", "", text, flags=re.M)
    text = re.sub(r" *\{\d+\}", "", text)
    text = NOTE.sub(lambda it: f" ({notes[int(it[1])]})" if notes[int(it[1])] else "", text)
    text = text.replace("[Illustration]", "")
    # There are no pages here.
    text = text.replace("shown on page 122", "shown above")
    text = re.sub(r" \(p(?:age|\.) \d+\.?\)|, page \d+", "", text)
    text = re.sub(r"\n(?:       )?\*(?: +\*){2,}\n", "\n", text)

    heading = re.compile(
        r"^(?:(CHESS FUNDAMENTALS|PART I+|CHAPTER [IV]+)\n+|(\d+)\. ([A-Z][^a-z]{4,}?)\n\n|"
        r"EXAMPLE (\d+)\.(?:—|--)?|GAME (\d+)\. (.+)\n)",
        re.M,
    )
    entries = [introduction()]
    section = None
    pending = ""
    found = list(heading.finditer(text))
    for i, match in enumerate(found):
        body = text[match.end() : found[i + 1].start() if i + 1 < len(found) else len(text)]
        if match[1]:
            # The title of a chapter is in capitals, and says no more than its sections.
            title = re.match(r"\s*([A-Z][A-Z ,\-:]{5,})\n", body)
            pending += "\n\n" + (body[title.end() :] if title else body)
        elif match[2]:
            if pending.strip():
                entries.append(only_text(section or "Introduction", pending))
            section = f"{match[2]}. {title_case(match[3])}"
            pending = body
            following = found[i + 1] if i + 1 < len(found) else None
            if not (following and following[4]):
                entries.append(only_text(section, body))
                pending = ""
        elif match[4]:
            entries += example(int(match[4]), section, pending, body)
            pending = ""
        else:
            if pending.strip():
                entries.append(only_text("About the games", pending))
                pending = ""
            entries += [game(int(match[5]), match[6], body)]
    return entries


def title_case(text):
    # A quotation mark would end the title in PGN.
    text = plain(text).replace('"', "'")
    small = text.capitalize()
    for name in ("Queen", "Knight", "Bishop", "Rook", "Pawn", "Ruy Lopez"):
        small = re.sub(rf"\b{name}", name, small, flags=re.I)
    return small.replace("Queen first", "queen first").replace(" to Queen", " to queen")


def introduction():
    return only_text(
        "About this edition",
        "This is Chess Fundamentals by José Raúl Capablanca, from 1921, the year in which he became champion of the "
        "world. The words are his. The moves of the examples and games, and the lines with numbers in his notes, were "
        "turned into today's notation, so that they can be played on the board.\n\n"
        "Single moves in his sentences are as he wrote them. Kt is the Knight. Files have the name of the piece that "
        "stands there at the start: Q R, Q Kt, Q B, Q, K, K B, K Kt and K R are the files from a to h. Ranks are "
        "counted from the side of the player who moves. So P - K 4 is e4 for White and e5 for Black, Kt - K B 3 is "
        "Nf3 or Nf6, and P x P is a Pawn that takes a Pawn.",
    )


def only_text(title, text):
    entry = Entry({"Event": title})
    add_words(entry.game, text)
    return entry


def example(number, section, before, body):
    if number in DESCRIBED:
        entry = Entry({"Event": section, "White": f"Example {number}"})
        add_words(entry.game, f"{before} ({DESCRIBED[number]}) {body}")
        return [entry]
    tags = {"Event": section, "White": f"Example {number}"}
    players = re.search(r"White: (.+?)\. Black: ((?:Mr\. |Sir )?.+?)\.\s*\n\n", body, re.S)
    if players:
        title = plain(body[: players.start()])
        tags = {
            "Event": f"Example {number}. {section.split('. ', 1)[1]}",
            "Date": f"{year[0]}.??.??" if (year := re.search(r"19\d\d", title)) else "1920.??.??",
            "White": player(players[1]),
            "Black": player(players[2]),
        }
        before = f"{before}\n\n{title}"
        body = body[players.end() :]
    starts = STARTS.get(number, [None])
    entries = run(tags, starts, before, body, in_sentences=number in IN_SENTENCES)
    assert len(entries) == len(starts), (number, len(entries), len(starts))
    for i, entry in enumerate(entries[1:], 2):
        entry.game.headers["White"] = f"Example {number}, part {i}"
    return entries


def player(name):
    name = plain(name).removeprefix("Mr. ").replace("J.R.", "J. R.")
    title, first, last = re.fullmatch(r"(Dr\. |Sir )?(.+?) ([\w-]+)", name).groups()
    return f"{last}, {title or ''}{first}".strip()


def game(number, opening, body):
    match = re.match(r"\s*\((.+?), (\d{4})\)\s+White: (.+?)\. Black: (.+?)\.?\s*\n\n", body, re.S)
    place, year, white, black = match.groups()
    tags = {
        "Event": f"Game {number}. {title_case(opening)}, {plain(place)}",
        "Date": f"{year}.??.??",
        "White": player(white),
        "Black": player(black),
    }
    (entry,) = run(tags, [None], "", body[match.end() :])
    # In two games only the words say who won.
    entry.result = {3: "1-0", 6: "1-0"}.get(number, entry.result)
    return entry


def the_one_that_fits(unclear, board, text, at, following):
    """The author sometimes writes a move that can mean two. The rest of the game tells which one was played."""
    if len(unclear.found) < 2:
        raise unclear
    match = MOVE.match(text, at)
    rest = [text[AFTER.match(text, match.end()).end() :], *following]
    lengths = []
    for move in unclear.found:
        after = board.copy(stack=False)
        after.push(move)
        lengths.append((_length(after, rest), move))
    lengths.sort(key=lambda it: it[0], reverse=True)
    if lengths[0][0] == lengths[1][0]:
        raise Unclear(f"{unclear}, and the rest does not tell")
    return lengths[0][1]


def _length(board, texts):
    """How many of the moves in [texts] are possible."""
    count = 0
    for i, text in enumerate(texts):
        at = 0
        while match := MOVE.search(text, at):
            after = AFTER.match(text, match.end())
            try:
                board.push(resolve(board, match, after["check"], after["mate"]))
            except Unclear as unclear:
                best = 0
                for move in unclear.found:
                    other = board.copy(stack=False)
                    other.push(move)
                    best = max(best, 1 + _length(other, [text[after.end() :], *texts[i + 1 :]]))
                return count + best
            count += 1
            at = after.end()
    return count


def rows_of(line):
    """The numbers and moves in a line of a table, or nothing if it is something else."""
    row = ROW.match(line)
    if not row:
        return []
    # Some tables are lines: "1. K - K 4, K - K 3; 2. ..."
    rows = [(int(row[1] or row[3]), row[2] if row[1] else row[4])]
    while more := re.search(r"[;.] +(\d{1,2})\. ", rows[-1][1]):
        last, moves = rows[-1]
        rows[-1:] = [(last, moves[: more.start()]), (int(more[1]), moves[more.end() :])]
    return rows


def run(tags, starts, before, body, in_sentences=False):
    """Goes through the tables of moves and the words between them."""
    entry = Entry(tags, starts[0], in_sentences)
    entries = [entry]
    words = [before, "\n\n"]

    def flush():
        text = "\n".join(words)
        words.clear()
        if text.strip():
            entries[-1].write(text)

    table = [(moves, number) for line in body.split("\n") for number, moves in rows_of(line)]
    index = -1
    for line in body.split("\n"):
        rows = rows_of(line)
        if not rows:
            if re.fullmatch(r"\s*(White )?[Rr]esigns\.?( A very fine finish\.)?\s*", line):
                flush()
                entry.result = "0-1" if "White" in line or entry.node.board().turn else "1-0"
                if "fine" in line:
                    words.append(line.strip())
                continue
            words.append(line)
            continue
        for number, moves in rows:
            index += 1
            if "White mates" in moves:
                words.append(f"{number}. White mates.")
                continue
            dots = re.match(r"\.{2,} *", moves)
            at = dots.end() if dots else 0
            turn = not dots
            if (number, turn) != entry.ply(entry.node):
                flush()
                assert len(entries) < len(starts), (tags, number, turn, entry.ply(entry.node))
                # The words that lead to another line belong to it.
                entry = Entry(dict(tags), starts[len(entries)])
                entries.append(entry)
                assert (number, turn) == entry.ply(entry.node), (tags, number)
            flush()
            while at < len(moves):
                gap = re.compile(r"[\s,.;]*").match(moves, at)
                at = gap.end()
                if at == len(moves):
                    break
                if resigns := re.compile(r"[Rr]esigns\.?").match(moves, at):
                    entry.result = "0-1" if entry.node.board().turn else "1-0"
                    at = resigns.end()
                    continue
                if comment := re.compile(r"\(?best\b\)?|and (?:White )?wins\.?|wins\b", re.I).match(moves, at):
                    words.append(comment[0].strip("()"))
                    at = comment.end()
                    continue
                if vague := re.compile(
                    r"K to R 1 or to R 2|(?:K|Black|King) moves"
                ).match(moves, at):
                    choice = VAGUE.get((tags.get("White"), len(entries), number, vague[0]))
                    if choice:
                        entry.play(entry.node.board().parse_san(choice))
                    words.append(f"({vague[0]}.)")
                    at = vague.end()
                    if not choice:
                        assert at == len(moves.rstrip()), moves
                    continue
                try:
                    read = read_move(moves, at, entry.node.board())
                except Unclear as unclear:
                    following = [text for text, start in table[index + 1 :]]
                    choice = CHOICES.get((tags["White"], tags["Event"].split(".")[0], number, moves[at:].strip()))
                    move = (
                        entry.node.board().parse_san(choice)
                        if choice
                        else the_one_that_fits(unclear, entry.node.board(), moves, at, following)
                    )
                    match = MOVE.match(moves, at)
                    after = AFTER.match(moves, match.end())
                    read = move, NAGS.get((after["sign"] or "").strip()), after.end()
                if not read:
                    raise Unclear(f"{tags}: {number}. {moves[at:]!r}")
                entry.play(*read[:2])
                at = read[2]
    flush()
    return entries


# Where any move will do, the one that lets the line go on.
VAGUE = {
    ("Example 40", 1, 1, "K to R 1 or to R 2"): "Ka8",
    ("Example 21", 1, 2, "K moves"): "Kg8",
    ("Example 59", 3, 5, "K moves"): "Kb6",
    ("Example 59", 4, 4, "K moves"): "Kd3",
}


# Moves that can mean two, with nothing after them that tells which one it is.
CHOICES = {
    ("Example 49", "19", 5, "R x P"): "Rxd3",
    # The rook that came from the side of the Queen.
    ("Example 57", "26", 3, "Q R - K 3              R (B 1) - K 1"): "R1e3",
    # The text before it says "R - K B 3".
    ("Example 59", "28", 1, "R - B 3"): "Rf6",
}


def tidy(text):
    """Leaves out the punctuation that stood around a move that is now next to the text."""
    text = re.sub(r"[»«¤]", "", text)
    text = re.sub(r" ([,.;:])(?!\.)", r"\1", re.sub(r"\s+", " ", text))
    text = re.sub(r"^(?:[,.;:]+(?!\.) ?)+", "", text.strip())
    # A bracket that is closed after a variation, or was opened before it.
    open_ones, wrong = [], set()
    for i, letter in enumerate(text):
        if letter == "(":
            open_ones.append(i)
        elif letter == ")":
            open_ones.pop() if open_ones else wrong.add(i)
    wrong.update(open_ones)
    text = "".join(letter for i, letter in enumerate(text) if i not in wrong)
    return "" if re.fullmatch(r"[\W_]*", text) else text.strip()


def write_entries(entries):
    parts = []
    for entry in entries:
        nodes = [entry.game]
        while nodes:
            node = nodes.pop()
            node.comment = tidy(node.comment)
            nodes += node.variations
        entry.game.headers["Result"] = entry.result
        exporter = chess.pgn.StringExporter(columns=100)
        parts.append(entry.game.accept(exporter))
    return "\n\n".join(parts) + "\n"


# --- The other books ------------------------------------------------------------------------------------


def staunton(source):
    parts = re.findall(r'<a id="PGN_\d+".*?<p>\s*(\[Event.*?)</p>', source, re.S)
    assert len(parts) == 85, len(parts)
    games = [html.unescape(re.sub(r"<[^>]+>", "", part)).replace("\xa0", " ").strip() for part in parts]
    # A bracket within a note would end the note.
    text = "\n\n".join(games).replace("{K. B.}", "K. B.") + "\n"
    return text


def famous(source):
    """Tidies up a few names, and leaves out a game that the collection has only the first moves of."""
    games = re.split(r"\n(?=\[Title )", source.replace("London m4 ;HCL 18 (", "London ("))
    whole = [game.strip() for game in games if "Aronian vs. Anand, Wijk aan Zee 2013" not in game]
    assert len(whole) == len(games) - 1
    return re.sub(r'(\[(?:White|Black) "[^"]*?)(?: [A-Z]{3}| )"\]', r'\1"]', "\n\n".join(whole)) + "\n"


# --- All of them ----------------------------------------------------------------------------------------


def check(name, pgn):
    games = Counter()
    file = io.StringIO(pgn)
    while (read := chess.pgn.read_game(file)) is not None:
        games["games"] += 1
        if read.errors:
            sys.exit(f"{name}, {read.headers}: {read.errors}")
        length = read.headers.get("PlyCount")
        if length and int(length) != read.end().ply():
            sys.exit(f"{name}, {read.headers}: has {read.end().ply()} half-moves")
        nodes = [read]
        while nodes:
            node = nodes.pop()
            games["notes"] += bool(node.comment)
            games["moves"] += isinstance(node, chess.pgn.ChildNode)
            nodes += node.variations
    return dict(games)


def fetch(folder, name):
    address, expected = SOURCES[name]
    file = folder / name
    if not file.exists():
        agent = {"User-Agent": "RookLab (+https://github.com/Mansour-J/RookLab)"}
        with urllib.request.urlopen(urllib.request.Request(address, headers=agent)) as answer:
            file.write_bytes(answer.read())
    data = file.read_bytes()
    if expected and hashlib.sha256(data).hexdigest() != expected:
        sys.exit(f"{address} has changed. Look at it, and then at its checksum here.")
    return data.decode("utf-8-sig", errors="strict")


def main():
    folder = Path(sys.argv[1])
    sources = folder / "sources"
    sources.mkdir(parents=True, exist_ok=True)
    books = {
        "chess-fundamentals.pgn": write_entries(capablanca(fetch(sources, "capablanca.txt"))),
        "blue-book-of-chess.pgn": staunton(fetch(sources, "staunton.htm")),
        "famous-games.pgn": famous(fetch(sources, "famous.pgn")),
    }
    for name, pgn in books.items():
        data = pgn.encode()
        (folder / name).write_bytes(data)
        print(name, check(name, pgn), len(data), hashlib.sha256(data).hexdigest())
    if UNRESOLVED:
        print("\nLeft as printed, because the moves do not fit:")
        print("\n".join(UNRESOLVED))


if __name__ == "__main__":
    main()
