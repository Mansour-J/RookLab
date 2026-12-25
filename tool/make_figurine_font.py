"""Makes the font with the chess pieces for the notation, from DejaVu Sans 2.37:

    python tool/make_figurine_font.py DejaVuSans.ttf

Needs fontTools. https://github.com/dejavu-fonts/dejavu-fonts/releases/tag/version_2_37 has the original.
"""

import sys

from fontTools import subset
from fontTools.ttLib import TTFont

NAME = "RookLab Figurines"

font = TTFont(sys.argv[1])
options = subset.Options(layout_features=[], name_IDs=["*"], hinting=False)
subsetter = subset.Subsetter(options)
# The solid king, queen, rook, bishop, knight and pawn. They are easier to read when they are small.
subsetter.populate(unicodes=range(0x265A, 0x2660))
subsetter.subset(font)
# The licence asks for another name when the font is changed.
for record in font["name"].names:
    if record.nameID in (1, 3, 4, 16):
        record.string = NAME
    elif record.nameID == 6:
        record.string = NAME.replace(" ", "")
font.save("assets/fonts/RookLabFigurines.ttf")
