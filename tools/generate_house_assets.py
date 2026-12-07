"""Generate crisp pixel-art house exterior and interior PNG textures."""

from pathlib import Path
from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parent.parent / "game" / "art" / "environment"


def _rect(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, color: tuple[int, ...]) -> None:
    draw.rectangle([x0, y0, x1, y1], fill=color)


def generate_house_exterior(out_path: Path) -> None:
    w, h = 96, 88
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Soft ground shadow under house base
    d.ellipse([6, 72, 89, 85], fill=(22, 24, 18, 95))

    # Right-side brick chimney (x=70..80, y=4..26) + subtle smoke puffs
    _rect(d, 70, 8, 80, 28, (132, 68, 56, 255))
    _rect(d, 71, 8, 78, 28, (156, 82, 68, 255))
    _rect(d, 69, 6, 81, 9, (94, 46, 40, 255))
    for sy in range(11, 25, 4):
        d.line([70, sy, 80, sy], fill=(98, 48, 42, 255))
    # Chimney smoke puffs
    d.ellipse([72, 1, 77, 5], fill=(235, 238, 244, 150))
    d.ellipse([76, 0, 82, 4], fill=(245, 247, 252, 110))

    # Pitched shingled roof (y=6..44) - warm slate-blue & terracotta ridge
    for row in range(6, 45):
        t = (row - 6) / 38.0
        half_w = int(20 + t * 26)  # 40px at top ridge -> 92px at eaves
        x0 = max(2, 48 - half_w)
        x1 = min(93, 48 + half_w - 1)
        if row <= 10:
            col = (84, 60, 50, 255) if row in (6, 10) else (164, 92, 68, 255)
        elif row >= 42:
            col = (58, 38, 28, 255)
        else:
            band = (row - 11) % 5
            if band == 4:
                col = (44, 58, 82, 255)
            elif band == 0:
                col = (82, 106, 140, 255)
            else:
                col = (64, 84, 116, 255)
        d.line([x0, row, x1, row], fill=col)

        # Shingle stagger ticks
        if 11 <= row <= 41 and (row - 11) % 5 in (1, 2, 3):
            offset = 4 if ((row - 11) // 5) % 2 == 0 else 0
            for sx in range(x0 + 3 + offset, x1 - 2, 8):
                d.point((sx, row), fill=(48, 64, 90, 255))

        # Roof side outline & warm highlight
        d.point((x0, row), fill=(36, 40, 56, 255))
        d.point((x1, row), fill=(36, 40, 56, 255))

    # Decorative front gable trim over doorway
    for gy in range(28, 45):
        hw = gy - 27
        d.line([48 - hw, gy, 48 + hw, gy], fill=(74, 48, 34, 255))
        if gy > 30:
            d.line([48 - hw + 2, gy, 48 + hw - 2, gy], fill=(224, 206, 174, 255))

    # Cream plaster cottage walls (x=8..87, y=44..77)
    _rect(d, 8, 44, 87, 77, (232, 218, 186, 255))
    # Subtle eave shadow & plaster texture
    _rect(d, 8, 44, 87, 46, (186, 168, 138, 255))
    # Stone foundation strip
    _rect(d, 8, 72, 87, 77, (132, 128, 122, 255))
    _rect(d, 8, 76, 87, 77, (86, 82, 78, 255))
    for sx in range(12, 86, 8):
        d.line([sx, 72, sx, 76], fill=(98, 94, 88, 255))

    # Dark timber pillars & wall border
    for px0, px1 in [(8, 11), (34, 36), (59, 61), (84, 87)]:
        _rect(d, px0, 44, px1, 77, (92, 58, 36, 255))
        d.line([px0 + 1, 45, px0 + 1, 76], fill=(118, 76, 48, 255))
    d.line([8, 44, 87, 44], fill=(56, 36, 24, 255))

    # Two warm amber-lit lattice windows
    for wx0 in (16, 66):
        wx1 = wx0 + 13
        _rect(d, wx0, 51, wx1, 64, (74, 46, 28, 255))
        _rect(d, wx0 + 2, 53, wx1 - 2, 62, (252, 206, 102, 255))
        _rect(d, wx0 + 3, 54, wx1 - 3, 57, (255, 232, 154, 255))
        # Lattice crossbars
        mid_x = (wx0 + wx1) // 2
        d.line([mid_x, 52, mid_x, 63], fill=(74, 46, 28, 255))
        d.line([wx0 + 1, 57, wx1 - 1, 57], fill=(74, 46, 28, 255))
        # Flower box beneath window
        _rect(d, wx0 - 1, 64, wx1 + 1, 67, (116, 72, 42, 255))
        for fx in range(wx0, wx1 + 1, 3):
            d.point((fx, 63), fill=(68, 148, 64, 255))
            d.point((fx + 1, 62), fill=(238, 106, 116, 255) if fx % 2 == 0 else (246, 212, 86, 255))

    # Centered arched wooden doorway (x=38..57, y=50..77)
    _rect(d, 38, 50, 57, 77, (68, 42, 26, 255))
    _rect(d, 40, 52, 55, 77, (40, 26, 20, 255))
    # Subtle warm interior glow spilling out
    _rect(d, 42, 55, 53, 76, (92, 58, 34, 255))
    _rect(d, 44, 60, 51, 76, (134, 84, 44, 255))
    # Door frame trim & threshold
    _rect(d, 39, 76, 56, 78, (158, 126, 92, 255))

    # Small hanging red-gold lantern beside right doorpost (x=59..63, y=52..59)
    _rect(d, 60, 51, 62, 52, (62, 40, 24, 255))
    _rect(d, 59, 53, 63, 58, (226, 72, 58, 255))
    _rect(d, 60, 54, 62, 57, (255, 206, 104, 255))

    # Stepping stones leading straight down from the doorway (y=79..87)
    _rect(d, 40, 79, 55, 82, (166, 158, 146, 255))
    d.rectangle([40, 79, 55, 82], outline=(98, 92, 84, 255))
    _rect(d, 42, 84, 53, 87, (156, 148, 136, 255))
    d.rectangle([42, 84, 53, 87], outline=(98, 92, 84, 255))

    img.save(out_path)


def generate_house_interior(out_path: Path) -> None:
    w, h = 224, 160
    img = Image.new("RGBA", (w, h), (20, 16, 24, 255))
    d = ImageDraw.Draw(img)

    # Wooden plank floor (x=16..207, y=34..143)
    _rect(d, 16, 34, 207, 143, (176, 128, 82, 255))
    for y in range(34, 144, 8):
        d.line([16, y, 207, y], fill=(124, 86, 52, 255))
        _rect(d, 16, y + 1, 207, min(143, y + 2), (190, 142, 94, 255))
        offset = 12 if (y // 8) % 2 == 0 else 0
        for x in range(24 + offset, 204, 28):
            d.line([x, y, x, min(143, y + 7)], fill=(138, 96, 58, 255))

    # Plaster back wall (x=16..207, y=8..33)
    _rect(d, 16, 8, 207, 33, (226, 212, 182, 255))
    _rect(d, 16, 30, 207, 33, (144, 102, 64, 255))  # baseboard
    d.line([16, 33, 207, 33], fill=(82, 52, 32, 255))

    # Timber outer border walls with bottom-center exit cutout (x=94..130)
    wall_dark = (68, 44, 28, 255)
    wall_mid = (104, 68, 44, 255)
    # Top beam
    _rect(d, 0, 0, 223, 7, wall_dark)
    _rect(d, 2, 2, 221, 5, wall_mid)
    # Left wall
    _rect(d, 0, 0, 15, 159, wall_dark)
    _rect(d, 4, 4, 12, 155, wall_mid)
    # Right wall
    _rect(d, 208, 0, 223, 159, wall_dark)
    _rect(d, 211, 4, 219, 155, wall_mid)
    # Bottom wall left & right
    _rect(d, 0, 144, 93, 159, wall_dark)
    _rect(d, 4, 147, 91, 156, wall_mid)
    _rect(d, 131, 144, 223, 159, wall_dark)
    _rect(d, 133, 147, 219, 156, wall_mid)

    # Back wall windows (x=40..66, x=158..184)
    for wx0 in (40, 158):
        wx1 = wx0 + 26
        _rect(d, wx0, 11, wx1, 26, (88, 56, 34, 255))
        _rect(d, wx0 + 2, 13, wx1 - 2, 24, (176, 222, 244, 255))
        _rect(d, wx0 + 4, 14, wx0 + 10, 19, (226, 246, 255, 255))
        mid = (wx0 + wx1) // 2
        d.line([mid, 12, mid, 25], fill=(88, 56, 34, 255))
        d.line([wx0 + 1, 18, wx1 - 1, 18], fill=(88, 56, 34, 255))

    # Hanging papermaking wall scroll in back center (x=98..126, y=9..28)
    _rect(d, 98, 9, 126, 11, (108, 72, 42, 255))
    _rect(d, 100, 11, 124, 26, (244, 236, 214, 255))
    _rect(d, 98, 26, 126, 28, (108, 72, 42, 255))
    d.line([105, 15, 112, 15], fill=(74, 82, 92, 255))
    d.line([105, 18, 119, 18], fill=(74, 82, 92, 255))
    d.line([105, 21, 116, 21], fill=(74, 82, 92, 255))
    _rect(d, 118, 21, 121, 24, (196, 68, 56, 255))  # red seal stamp

    # Center crimson & gold woven rug (x=86..137, y=64..105)
    _rect(d, 86, 64, 137, 105, (148, 46, 46, 255))
    d.rectangle([88, 66, 135, 103], outline=(224, 184, 92, 255))
    d.rectangle([92, 70, 131, 99], outline=(112, 32, 32, 255))
    _rect(d, 107, 80, 116, 89, (224, 184, 92, 255))
    _rect(d, 109, 82, 114, 87, (176, 58, 52, 255))

    # Top-left Bed + Nightstand (x=22..64, y=36..66)
    _rect(d, 22, 36, 60, 66, (94, 58, 36, 255))  # bed frame
    _rect(d, 24, 38, 58, 47, (238, 232, 218, 255))  # sheet
    _rect(d, 26, 39, 39, 45, (252, 248, 240, 255))  # pillow
    _rect(d, 24, 48, 58, 64, (64, 116, 146, 255))  # teal-indigo quilt
    d.line([24, 48, 58, 48], fill=(224, 198, 128, 255))
    # Nightstand + candle
    _rect(d, 63, 36, 75, 48, (112, 70, 42, 255))
    _rect(d, 67, 37, 70, 41, (246, 240, 222, 255))
    d.point((68, 36), fill=(255, 210, 90, 255))

    # Top-right Bookshelf (x=158..201, y=35..58)
    _rect(d, 158, 35, 201, 58, (96, 60, 36, 255))
    _rect(d, 160, 38, 199, 44, (58, 36, 22, 255))
    _rect(d, 160, 47, 199, 53, (58, 36, 22, 255))
    # Books & rolled paper scrolls
    book_colors = [(176, 68, 58), (74, 134, 96), (78, 112, 164), (226, 198, 132), (242, 236, 218)]
    for idx, bx in enumerate(range(162, 196, 5)):
        col = book_colors[idx % len(book_colors)] + (255,)
        _rect(d, bx, 38, bx + 3, 44, col)
        _rect(d, bx, 47, bx + 3, 53, book_colors[(idx + 2) % len(book_colors)] + (255,))

    # Mid-left Papermaker's Work Desk + Paper + Stool (x=24..70, y=88..114)
    _rect(d, 24, 88, 70, 114, (118, 76, 44, 255))
    _rect(d, 26, 90, 68, 108, (146, 98, 58, 255))
    # Spread white paper sheet on desk
    _rect(d, 34, 93, 54, 104, (246, 242, 228, 255))
    d.line([37, 96, 50, 96], fill=(104, 104, 112, 255))
    d.line([37, 99, 47, 99], fill=(104, 104, 112, 255))
    # Inkstone & teacup
    _rect(d, 58, 93, 64, 98, (48, 50, 58, 255))
    _rect(d, 28, 94, 31, 97, (124, 174, 128, 255))
    # Wooden stool next to desk
    _rect(d, 74, 96, 82, 106, (128, 84, 48, 255))
    d.rectangle([74, 96, 82, 106], outline=(82, 50, 28, 255))

    # Mid-right Tea Cabinet + Bamboo Vase (x=180..202, y=88..122)
    _rect(d, 180, 88, 202, 122, (104, 66, 40, 255))
    _rect(d, 182, 90, 200, 114, (136, 90, 56, 255))
    # Ceramic vase with green bamboo stalks
    _rect(d, 186, 94, 195, 103, (96, 152, 168, 255))
    d.line([189, 86, 189, 94], fill=(82, 154, 74, 255))
    d.line([192, 88, 192, 94], fill=(104, 178, 86, 255))

    # Bottom-center Doorway Exit & Straw Mat (x=94..130, y=136..159)
    _rect(d, 94, 144, 130, 159, (194, 156, 108, 255))
    _rect(d, 98, 136, 126, 148, (214, 176, 104, 255))  # straw mat
    d.rectangle([98, 136, 126, 148], outline=(138, 104, 54, 255))
    for mx in range(101, 125, 4):
        d.line([mx, 138, mx, 146], fill=(176, 138, 76, 255))
    # Subtle daylight fade at bottom threshold
    _rect(d, 94, 154, 130, 159, (238, 224, 188, 255))

    img.save(out_path)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generate_house_exterior(OUT_DIR / "house_exterior.png")
    generate_house_interior(OUT_DIR / "house_interior.png")
    print(f"Generated house assets in {OUT_DIR}")


if __name__ == "__main__":
    main()
