"""Takes over the boards and the chess pieces of ShareChess, as far as their licences allow it.

The source is https://github.com/sharechess/sharechess. It has the pieces as SVG, which Flutter cannot show,
and textures that are larger than any board. This makes small WebP files of them, and writes
lib/chessboard/sharechess.dart, which names everything. Pieces that are only called "freeware" or are "for
personal use" stay out: nobody has said that others may change them and pass them on.

    pip install resvg-py==0.6.0 pillow
    git clone https://github.com/sharechess/sharechess
    python tool/import_sharechess.py path/to/sharechess
    dart format -l 100 lib/chessboard/sharechess.dart
"""

import io
import json
import re
import shutil
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import resvg_py
from PIL import Image, ImageColor, ImageDraw

PIECE_SIZE = 256
BOARD_SIZE = 1024
# Only a narrow rim of these is ever seen.
BORDER_SIZE = 640
SQUARE_SIZE = 256

LICENCES = {
    'GPLv2+': ('GPL-2.0-or-later', 'https://www.gnu.org/licenses/old-licenses/gpl-2.0.html'),
    'GNU GPL v3': ('GPL-3.0', 'https://www.gnu.org/licenses/gpl-3.0.html'),
    'AGPLv3+': ('AGPL-3.0-or-later', 'https://www.gnu.org/licenses/agpl-3.0.html'),
    'Apache 2.0': ('Apache-2.0', 'https://www.apache.org/licenses/LICENSE-2.0'),
    'CC BY 3.0': ('CC BY 3.0', 'https://creativecommons.org/licenses/by/3.0/'),
    'CC BY 4.0': ('CC BY 4.0', 'https://creativecommons.org/licenses/by/4.0/'),
    'CC BY-SA 4.0': ('CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0/'),
    'CC BY-NC-SA 4.0': ('CC BY-NC-SA 4.0', 'https://creativecommons.org/licenses/by-nc-sa/4.0/'),
    'PDM 1.0': ('public domain', 'https://creativecommons.org/publicdomain/mark/1.0/'),
    # Maurizio Monge has published his pieces under this licence since.
    '"give credit in a suitable way"': ('MIT', 'https://github.com/maurimo/chess-art/blob/main/LICENSE'),
}

# Lichess, where they come from, does not know who made riohacha. ShareChess itself does not offer the
# other two.
LEFT_OUT = {'riohacha', 'anarchy-plug', 'tagged'}

# These are in chessground already, without the variants.
IN_CHESSGROUND = {'cburnett', 'merida', 'kosal', 'staunty'}

# Where the words of a name do not follow from the name of the file.
NAMES = {
    'bw': 'black and white', 'bw2': 'black and white 2', 'icon54': 'Icon 54', 'icpieces': 'IC Pieces',
    'coper': 'copper', 'gray': 'grey', 'sharechess': 'ink',
}


def words(name):
    text = ' '.join(NAMES.get(word, word) for word in re.split('[-_]', name))
    text = re.sub(r'([a-z])(\d+)$', r'\1 \2', text)
    return text[0].upper() + text[1:]


def as_webp(image, path, quality):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, 'WEBP', quality=quality, method=4)


def drawn(svg, size):
    # Without the dots per inch, drawings that are measured in millimetres have no size.
    png = resvg_py.svg_to_bytes(svg_path=str(svg), width=size, skip_system_fonts=True, dpi=96)
    image = Image.open(io.BytesIO(bytes(png))).convert('RGBA')
    if image.size == (size, size):
        return image
    image.thumbnail((size, size), Image.LANCZOS)
    square = Image.new('RGBA', (size, size))
    square.paste(image, ((size - image.width) // 2, (size - image.height) // 2))
    return square


def rgba(color):
    if color == 'transparent':
        return (0, 0, 0, 0)
    values = ImageColor.getrgb(color)
    return values if len(values) == 4 else (*values, 255)


def dart_color(color):
    red, green, blue, alpha = rgba(color)
    return f'Color(0x{alpha:02X}{red:02X}{green:02X}{blue:02X})'


def layers(style):
    return style if isinstance(style, list) else [style]


def picture(style, size, textures):
    """What the layers look like, to find out how light they are."""
    image = Image.new('RGBA', (size, size))
    for layer in layers(style):
        data = layer['data']
        if layer['type'] == 'solid':
            top = Image.new('RGBA', (size, size), rgba(data['color']))
        elif layer['type'] == 'image':
            top = textures[data['src']].resize((size, size))
        else:
            top = Image.new('RGBA', (size, size))
            draw = ImageDraw.Draw(top)
            colors = [rgba(color) for color in data['colors']]
            for y in range(size):
                for x in range(size):
                    part = {'horizontal': x, 'vertical': y, 'diagonal-top': (x + y) / 2}[data['dir']]
                    place = part / size * (len(colors) - 1)
                    first, share = colors[int(place)], place % 1
                    second = colors[min(int(place) + 1, len(colors) - 1)]
                    draw.point((x, y), tuple(round(a + (b - a) * share) for a, b in zip(first, second)))
        image = Image.alpha_composite(image, top)
    return image


def average(image):
    red, green, blue, _ = image.resize((1, 1), Image.BOX).getpixel((0, 0))
    return f'#{red:02x}{green:02x}{blue:02x}'


def dart_layers(style, assets):
    parts = []
    for layer in layers(style):
        data = layer['data']
        if layer['type'] == 'solid':
            if data['color'] != 'transparent':
                parts.append(f"SolidLayer({dart_color(data['color'])})")
        elif layer['type'] == 'image':
            parts.append(f"ImageLayer('{assets[data['src']]}')")
        else:
            direction = {'horizontal': 'horizontal', 'vertical': 'vertical', 'diagonal-top': 'diagonal'}
            colors = ', '.join(dart_color(color) for color in data['colors'])
            parts.append(f"GradientLayer(GradientWay.{direction[data['dir']]}, [{colors}])")
    return f"[{', '.join(parts)}]"


def group_of(name, category):
    for start in ('wood', 'leather', 'grass', 'asphalt', 'clouds', 'lines', 'chessception'):
        if name.startswith(start):
            return {'chessception': 'patterns', 'lines': 'patterns', 'asphalt': 'ground', 'grass': 'ground'}.get(
                start, start
            )
    if category == 'seasonal':
        return 'halloween'
    if category == 'gradient':
        return 'gradients'
    return 'single' if name.startswith('mono_') else 'colors'


def import_boards(source, code):
    target = Path('assets/boards')
    shutil.rmtree(target, ignore_errors=True)
    templates = {
        path.stem: json.loads(path.read_text(encoding='utf-8'))
        for path in (source / 'public/board-templates').glob('*.json')
    }
    textures, assets = {}, {}
    for style in templates.values():
        for part in ('background', 'light', 'dark', 'border'):
            for layer in layers(style[part]):
                if layer['type'] != 'image' or layer['data']['src'] in textures:
                    continue
                name = layer['data']['src']
                file = source / 'public' / name.lstrip('/')
                is_square = '/squares/' in name
                size = SQUARE_SIZE if is_square else BORDER_SIZE if part == 'border' else BOARD_SIZE
                if file.suffix == '.svg':
                    image = drawn(file, size)
                else:
                    image = Image.open(file).convert('RGBA').resize((size, size), Image.LANCZOS)
                if image.getextrema()[3][0] == 255:
                    image = image.convert('RGB')
                path = target / f'{file.stem}.webp'
                as_webp(image, path, quality=68)
                textures[name] = image.convert('RGBA')
                assets[name] = path.as_posix()

    def order(name):
        return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', name)]

    code.append('/// The boards of ShareChess, in the order of their names.\nconst sharechessBoards = [')
    for name in sorted(templates, key=order):
        style = templates[name]
        size = 64
        base = picture(style['background'], size * 2, textures)
        light, dark = (
            average(Image.alpha_composite(base.crop(box), picture(style[part], size, textures)))
            for part, box in (('light', (0, 0, size, size)), ('dark', (size, 0, size * 2, size)))
        )
        if 'image' in {layer['type'] for layer in layers(style['background'])}:
            # The texture has the squares in it, so look at the first two.
            whole = base.resize((size * 8, size * 8))
            light = average(Image.alpha_composite(whole.crop((0, 0, size, size)), picture(style['light'], size, textures)))
            dark = average(
                Image.alpha_composite(whole.crop((size, 0, size * 2, size)), picture(style['dark'], size, textures))
            )
        label = words(re.sub('^mono_', '', name) if name.startswith('mono_') else name)
        code.append(
            f"""  BoardDesign(
    name: '{name}',
    label: '{label}',
    group: BoardGroup.{group_of(name, style['category'])},
    light: {dart_color(light)},
    dark: {dart_color(dark)},
    mark: {dart_color(style['moveIndicator']['color'])},
    background: {dart_layers(style['background'], assets)},
    lightSquares: {dart_layers(style['light'], assets)},
    darkSquares: {dart_layers(style['dark'], assets)},
    border: {dart_layers(style['border'], assets)},
    letters: BoardLetters(
      onLight: {dart_color(style['coords']['onLight'])},
      onDark: {dart_color(style['coords']['onDark'])},
      onBorder: {dart_color(style['coords']['onBorder'])},
    ),
  ),"""
        )
    code.append('];\n')
    return len(templates)


def convert_piece(file, target, name):
    piece, color = file.stem
    as_webp(drawn(file, PIECE_SIZE), target / f'{name}_{color}{piece.upper()}.webp', quality=82)


def import_pieces(source, code, credits):
    target = Path('assets/pieces')
    shutil.rmtree(target, ignore_errors=True)
    known = json.loads((source / 'PIECES_CREDITS.json').read_text(encoding='utf-8'))
    refused = {}
    code.append('/// The pieces of ShareChess. Each family has its variants after it.\nconst sharechessPieces = [')
    count = 0
    folders = sorted(path.name for path in (source / 'public/pieces').iterdir() if path.is_dir())
    for family in sorted({name.split('_')[0] for name in folders}):
        credit = known.get(family)
        licence = credit and LICENCES.get(credit['license']['name'])
        if family in LEFT_OUT or licence is None:
            refused[family] = credit['license']['name'] if credit else 'no licence'
            continue
        for name in (name for name in folders if name.split('_')[0] == family):
            if name in IN_CHESSGROUND:
                continue
            files = list((source / 'public/pieces' / name).glob('*.svg'))
            assert len(files) == 12, name
            with ThreadPoolExecutor(6) as pool:
                list(pool.map(lambda file: convert_piece(file, target, name), files))
            variant = name[len(family) + 1:]
            code.append(
                f"  PieceDesign('{name}', '{words(family)}'"
                + (f", variant: '{words(variant)}'" if variant else '')
                + '),'
            )
            count += 1
        credits.append((family, credit, licence))
    code.append('];')
    return count, refused


def main():
    source = Path(sys.argv[1])
    code = [
        '// Written by tool/import_sharechess.py. Change that instead.\n'
        "import 'dart:ui';\n\n"
        "import 'package:rooklab/chessboard/board_design.dart';\n"
        "import 'package:rooklab/chessboard/piece_design.dart';\n"
    ]
    credits = []
    boards = import_boards(source, code)
    pieces, refused = import_pieces(source, code, credits)
    Path('lib/chessboard/sharechess.dart').write_text('\n'.join(code) + '\n', encoding='utf-8', newline='\n')

    # Licences that have to be passed on in full.
    texts = {'MIT': 'tool/licences/celtic.txt', 'Apache-2.0': 'tool/apache-2.0.txt'}
    notice = []
    table = ['| Pieces | Designer | Licence |', '| --- | --- | --- |']
    for family, credit, (licence, link) in credits:
        author = credit['author']['name'].replace('\\', '')
        text = Path(texts[licence]).read_text(encoding='utf-8').strip() + '\n' if licence in texts else ''
        notice.append(
            f'{family} chess pieces\n\nDesigned by {author} ({credit["source"]["link"]}).\n'
            f'Licensed under {licence} ({link}).\n'
            'The variants in other colours are by caderek (https://github.com/caderek), under the same licence.\n'
            'They come from ShareChess (https://github.com/sharechess/sharechess), and were converted from SVG\n'
            'to WebP for RookLab.\n' + (f'\n{text}' if text else '')
        )
        table.append(f'| `{family}` | {author} | [{licence}]({link}) |')
    Path('assets/pieces/LICENSE.txt').write_text(f"{'-' * 80}\n".join(notice), encoding='utf-8', newline='\n')
    Path('assets/boards/LICENSE.txt').write_text(
        'ShareChess boards\n\n'
        'The textures in this folder are by caderek (https://github.com/caderek), from ShareChess\n'
        '(https://github.com/sharechess/sharechess), under CC BY-NC-SA 4.0\n'
        '(https://creativecommons.org/licenses/by-nc-sa/4.0/), so not for commercial use.\n'
        'For RookLab they were made smaller and converted to WebP.\n\n'
        'The colours of the boards are part of ShareChess too, which is licensed under the GNU General Public\n'
        'License, version 3.\n',
        encoding='utf-8', newline='\n',
    )
    print('\n'.join(table))
    print(f'{boards} boards, {pieces} sets of pieces. Left out:')
    for family, why in refused.items():
        print(f'  {family}: {why}')


if __name__ == '__main__':
    main()
