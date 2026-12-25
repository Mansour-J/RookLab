"""Makes the pictures of the web page from screenshots of the app:

    flutter test tool/screenshots_test.dart
    python tool/site_images.py

Needs Pillow. Commit the result.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ROOT / "site/img"

PETROL = "#1f4a4a"
PETROL_LIGHTER = "#245252"


def screenshot(name: str) -> Image.Image:
    return Image.open(ROOT / f"build/screenshots/{name}.png").convert("RGB")


def save(name: str, image: Image.Image, *widths: int) -> None:
    for width in widths:
        height = round(image.height * width / image.width)
        smaller = image.resize((width, height), Image.LANCZOS)
        smaller.save(IMAGES / f"{name}-{width}.webp", quality=88, method=6)


def rounded(image: Image.Image, radius: int) -> Image.Image:
    # Drawn four times as large, because Pillow does not smooth shapes.
    mask = Image.new("L", (image.width * 4, image.height * 4))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *mask.size), radius * 4, fill=255)
    image = image.copy()
    image.putalpha(mask.resize(image.size, Image.LANCZOS))
    return image


def social() -> Image.Image:
    """The picture that other sites show next to a link to the page."""
    picture = Image.new("RGB", (1200, 630), PETROL)
    draw = ImageDraw.Draw(picture)
    for row in range(3):
        for column in range(5):
            if (row + column) % 2:
                corner = (column * 240, row * 240)
                draw.rectangle((*corner, corner[0] + 239, corner[1] + 239), PETROL_LIGHTER)

    app = screenshot("desktop-dark-game-engine").resize((1024, 640), Image.LANCZOS)
    app = rounded(app, 14)
    picture.paste(app, (560, 95), app)

    icon = Image.open(ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png")
    icon = icon.convert("RGBA").resize((150, 150), Image.LANCZOS)
    picture.paste(icon, (52, 78), icon)

    def font(size: int, weight: int) -> ImageFont.FreeTypeFont:
        font = ImageFont.truetype(ROOT / "assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf", size)
        font.set_variation_by_axes([weight])
        return font

    draw.text((68, 250), "RookLab", "#ffffff", font(88, 700))
    draw.text((72, 372), "A chess app for getting\nbetter at chess", "#cde1de", font(38, 400), spacing=12)
    return picture


def main() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    save("desktop", screenshot("desktop-dark-game-engine"), 1200, 2000)
    save("phone", screenshot("phone-light-board"), 412, 824)
    save("engine", screenshot("phone-dark-game-engine"), 412, 824)
    save("openings", screenshot("phone-dark-openings"), 412, 824)
    save("play", screenshot("phone-light-play-mistake"), 412, 824)
    save("report", screenshot("phone-light-report"), 412, 824)
    # The panel with the moves, beside the board.
    save("moves", screenshot("desktop-light-game").crop((2186, 60, 2836, 1740)), 650)
    for number in range(1, 7):
        save(f"design-{number}", screenshot(f"design-{number}").crop((0, 128, 824, 952)), 412)
    social().save(IMAGES / "social.png", optimize=True)
    for file in sorted(IMAGES.iterdir()):
        print(f"{file.stat().st_size / 1024:6.0f} KB  {file.name}")


main()
