"""Makes the pictures of the website from pictures of the app. tool/film/README.md says how to take those.

    python tool/site_images.py
    python tool/site_images.py scan studies    # only those with one of these in their names

Needs Pillow. Commit the result.
"""

import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
PICTURES = ROOT / "build/film/pictures"
IMAGES = ROOT / "site/img"

# The chessboard of the page: see site/style.css.
BOARD = "#2c4469"
BOARD_LIGHTER = "#324c72"

# How many pixels the pictures of the app have for each of its own, and the screenshots on a phone.
DENSITY = 2
SHOT_DENSITY = 3

# How wide the page needs them.
WIDTHS = {"phone": (412, 824), "tablet": (1000, 2000), "desktop": (1000, 2000)}

# What the page calls the screenshots of tool/film/shots_test.dart that it shows as well.
SHOTS = {
    "phone-today": "today-1-page",
    "phone-own-games": "today-3-own-games",
    "phone-woodpecker": "books-4-woodpecker",
    "phone-spaced": "books-5-spaced",
    "phone-signs": "threats-8-while-you-play",
    "phone-choice": "threats-9-choose",
}

# What the first page shows of them: left, top, and the length of a side, in the pixels of the app.
SQUARES = {
    "games": ("desktop-report", 908, 122, 400),
    "training": ("phone-puzzle", 0, 56, 412),
    "sets": ("phone-woodpecker", 0, 280, 412),
    "signs": ("phone-signs", 0, 56, 412),
    "play": ("phone-bots", 0, 168, 412),
    "engine": ("desktop-engine", 904, 328, 408),
    "books": ("tablet-book", 822, 114, 328),
    "scan": ("phone-scan", 0, 56, 412),
    "studies": ("phone-studies", 0, 380, 412),
}

BOARDS = 9


def picture(name: str) -> Image.Image:
    file = f"shots/{SHOTS[name]}" if name in SHOTS else name
    return Image.open(PICTURES / f"{file}.png").convert("RGB")


def crop(name: str, left: int, top: int, width: int, height: int | None = None) -> Image.Image:
    box = (left, top, left + width, top + (height or width))
    density = SHOT_DENSITY if name in SHOTS else DENSITY
    return picture(name).crop([side * density for side in box])


def save(name: str, image: Image.Image, *widths: int) -> None:
    for width in widths:
        height = round(image.height * width / image.width)
        smaller = image.resize((width, height), Image.LANCZOS)
        smaller.save(IMAGES / f"{name}-{width}.webp", quality=84, method=6)


def rounded(image: Image.Image, radius: int) -> Image.Image:
    # Drawn four times as large, because Pillow does not smooth shapes.
    mask = Image.new("L", (image.width * 4, image.height * 4))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *mask.size), radius * 4, fill=255)
    image = image.copy()
    image.putalpha(mask.resize(image.size, Image.LANCZOS))
    return image


def board(number: int) -> Image.Image:
    return crop(f"board-{number}", 0, 64, 412)


def wall() -> Image.Image:
    """All the boards, three in a row."""
    side = 720 // 3
    picture = Image.new("RGB", (720, 720))
    for number in range(BOARDS):
        place = (number % 3 * side, number // 3 * side)
        picture.paste(board(number).resize((side, side), Image.LANCZOS), place)
    return picture


def social() -> Image.Image:
    """The picture that other sites show next to a link to the page."""
    image = Image.new("RGB", (1200, 630), BOARD)
    draw = ImageDraw.Draw(image)
    for row in range(3):
        for column in range(5):
            if (row + column) % 2:
                corner = (column * 240, row * 240)
                draw.rectangle((*corner, corner[0] + 239, corner[1] + 239), BOARD_LIGHTER)

    app = picture("desktop-engine")
    app = rounded(app.resize((1024, 1024 * app.height // app.width), Image.LANCZOS), 14)
    image.paste(app, (560, (image.height - app.height) // 2), app)

    # The mark of the app, without a tile behind it.
    mark = Image.open(ROOT / "android/app/src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png")
    mark = mark.convert("RGBA").crop(mark.getbbox())
    mark = mark.resize((round(150 * mark.width / mark.height), 150), Image.LANCZOS)
    image.paste(mark, (68, 78), mark)

    def font(size: int, weight: int) -> ImageFont.FreeTypeFont:
        font = ImageFont.truetype(ROOT / "assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf", size)
        font.set_variation_by_axes([weight])
        return font

    draw.text((68, 250), "RookLab", "#ffffff", font(88, 700))
    draw.text((72, 372), "A chess app for getting\nbetter at chess", "#d7dde7", font(38, 400), spacing=12)
    return image


def save_picture(name: str) -> None:
    save(name, picture(name), *WIDTHS[name.split("-")[0]])


def save_square(name: str) -> None:
    save(f"square-{name}", crop(*SQUARES[name]), 720)


def save_board(number: int) -> None:
    save(f"board-{number}", board(number), 412)


def main() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    names = [file.stem for file in PICTURES.glob("*.png") if file.stem.split("-")[0] in WIDTHS]
    names += SHOTS
    wanted = sys.argv[1:]

    def is_wanted(name: str) -> bool:
        return not wanted or any(it in name for it in wanted)

    with ThreadPoolExecutor() as pool:
        tasks = [
            *(pool.submit(save_picture, name) for name in names if is_wanted(name)),
            *(pool.submit(save_square, name) for name in SQUARES if is_wanted(name)),
            *(pool.submit(save_board, number) for number in range(6) if is_wanted("boards")),
        ]
    for task in tasks:
        task.result()
    if is_wanted("boards"):
        save("square-style", wall(), 720)
    if is_wanted("desktop-engine"):
        social().save(IMAGES / "social.png", optimize=True)
    for file in sorted(IMAGES.iterdir()):
        print(f"{file.stat().st_size / 1024:6.0f} KB  {file.name}")


main()
