#!/usr/bin/env python3
"""Generate CC0 pixel-art furniture sprites for the Café Mania construction mode.

Original work, no external assets. Run from the project root:
    python3 tools/generate_furniture.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path("assets/sprites/furniture")
OUT.mkdir(parents=True, exist_ok=True)

WOOD_DARK = (92, 58, 34, 255)
WOOD = (156, 103, 55, 255)
WOOD_LIGHT = (198, 146, 86, 255)
BAMBOO = (206, 166, 96, 255)
BAMBOO_DARK = (150, 110, 58, 255)
LEAF = (63, 130, 78, 255)
GLASS = (126, 196, 214, 255)
WHITE = (245, 239, 220, 255)
SAND = (232, 206, 150, 255)


def new(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def chair():
    img, d = new(40, 56)
    d.rectangle((8, 26, 32, 32), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((8, 8, 14, 46), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((26, 8, 32, 46), fill=WOOD, outline=WOOD_DARK)
    for y in (12, 18, 24):
        d.rectangle((10, y, 30, y + 2), fill=BAMBOO)
    d.rectangle((10, 32, 14, 52), fill=WOOD_DARK)
    d.rectangle((26, 32, 30, 52), fill=WOOD_DARK)
    d.rectangle((6, 4, 34, 8), fill=BAMBOO_DARK)
    img.save(OUT / "chair_bamboo.png")


def table():
    img, d = new(84, 60)
    d.polygon([(6, 22), (42, 6), (78, 22), (42, 38)], fill=WOOD_LIGHT, outline=WOOD_DARK)
    for offset in (0, 8, 16, 24):
        d.line((12 + offset, 24 - offset // 2, 48 + offset, 8 - offset // 2), fill=WOOD, width=2)
    d.rectangle((16, 28, 22, 54), fill=WOOD_DARK)
    d.rectangle((60, 28, 66, 54), fill=WOOD_DARK)
    d.rectangle((36, 34, 44, 58), fill=WOOD_DARK)
    d.rectangle((8, 20, 76, 24), fill=BAMBOO_DARK)
    img.save(OUT / "table_bamboo.png")


def wall():
    img, d = new(64, 72)
    d.rectangle((6, 8, 58, 68), fill=(0, 0, 0, 0))
    for x in (8, 20, 32, 44, 56):
        d.rectangle((x - 4, 6, x + 4, 68), fill=BAMBOO, outline=BAMBOO_DARK)
    for y in (22, 42, 62):
        d.rectangle((4, y, 60, y + 4), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((6, 4, 58, 8), fill=LEAF)
    img.save(OUT / "wall_bamboo.png")


def door():
    img, d = new(56, 84)
    d.rectangle((6, 4, 50, 80), fill=WOOD, outline=WOOD_DARK)
    for x in (12, 21, 30, 39):
        d.rectangle((x, 10, x + 6, 74), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((10, 4, 46, 10), fill=BAMBOO_DARK)
    d.ellipse((38, 42, 44, 48), fill=(232, 206, 92, 255), outline=WOOD_DARK)
    img.save(OUT / "door_bamboo.png")


def window():
    img, d = new(64, 60)
    d.rectangle((4, 4, 60, 56), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((10, 10, 54, 50), fill=GLASS, outline=WOOD_DARK)
    d.rectangle((30, 10, 34, 50), fill=WOOD_DARK)
    d.rectangle((10, 28, 54, 32), fill=WOOD_DARK)
    d.rectangle((4, 52, 60, 56), fill=WOOD)
    img.save(OUT / "window_bamboo.png")


def floor():
    img, d = new(96, 48)
    d.polygon([(48, 0), (96, 24), (48, 48), (0, 24)], fill=WOOD_LIGHT, outline=WOOD_DARK)
    for i in range(1, 4):
        y = i * 48 // 4
        d.line((i * 12, y, 96 - i * 12, y), fill=WOOD, width=2)
    d.line((48, 2, 48, 46), fill=WOOD, width=2)
    img.save(OUT / "floor_wood.png")


def facade():
    img, d = new(128, 100)
    d.polygon([(4, 44), (64, 4), (124, 44), (64, 84)], fill=(214, 142, 92, 255), outline=WOOD_DARK)
    d.polygon([(16, 40), (64, 12), (112, 40), (64, 68)], fill=(236, 178, 112, 255))
    for x in (20, 38, 56, 74, 92, 110):
        d.line((x, 40 - abs(x - 64) * 0.28, x, 66 - abs(x - 64) * 0.28), fill=(196, 126, 78, 255), width=2)
    d.rectangle((12, 62, 116, 96), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((20, 68, 108, 90), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((8, 58, 120, 64), fill=BAMBOO_DARK)
    img.save(OUT / "facade_kiosk.png")


# --- P3 catalogue sprites (23 new CC0/original pieces) -------------------
# Every function draws with the same Copacabana palette so the shop cards and
# the isometric grid stay visually consistent with the P2 furniture.

CORAL = (255, 107, 53, 255)
TURQUOISE = (78, 205, 196, 255)
DARK = (48, 36, 28, 255)


def prep_counter():
    img, d = new(96, 62)
    d.rectangle((6, 24, 90, 54), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((6, 20, 90, 28), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((12, 30, 40, 48), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((48, 30, 84, 48), fill=SAND, outline=WOOD_DARK)
    d.rectangle((54, 34, 62, 40), fill=LEAF)
    d.rectangle((66, 34, 74, 40), fill=CORAL)
    d.rectangle((14, 54, 22, 60), fill=WOOD_DARK)
    d.rectangle((74, 54, 82, 60), fill=WOOD_DARK)
    img.save(OUT / "prep_counter.png")


def bar_table():
    img, d = new(48, 72)
    d.polygon([(4, 18), (24, 8), (44, 18), (24, 28)], fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((20, 24, 28, 62), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((12, 62, 36, 68), fill=WOOD_DARK)
    d.line((10, 20, 10, 66), fill=WOOD_DARK, width=2)
    d.line((38, 20, 38, 66), fill=WOOD_DARK, width=2)
    d.rectangle((14, 30, 34, 34), fill=WOOD_LIGHT)
    img.save(OUT / "bar_table.png")


def round_table():
    img, d = new(88, 76)
    d.ellipse((4, 12, 84, 52), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.ellipse((12, 18, 76, 46), fill=BAMBOO)
    d.ellipse((34, 40, 54, 58), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((28, 54, 60, 62), fill=WOOD_DARK)
    d.ellipse((40, 22, 52, 32), fill=WHITE, outline=WOOD_DARK)
    d.ellipse((54, 26, 64, 34), fill=CORAL, outline=WOOD_DARK)
    img.save(OUT / "round_table.png")


def bench():
    img, d = new(88, 46)
    d.rectangle((4, 14, 84, 22), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((4, 22, 84, 30), fill=WOOD_LIGHT, outline=WOOD_DARK)
    for x in (10, 38, 66):
        d.rectangle((x, 30, x + 10, 42), fill=WOOD_DARK)
    d.rectangle((4, 8, 84, 14), fill=WOOD, outline=WOOD_DARK)
    img.save(OUT / "bench_bamboo.png")


def beach_chair():
    img, d = new(48, 60)
    d.polygon([(6, 32), (20, 8), (38, 32)], fill=CORAL, outline=WOOD_DARK)
    d.rectangle((6, 32, 42, 40), fill=WHITE, outline=WOOD_DARK)
    d.line((6, 32, 42, 52), fill=WOOD_DARK, width=2)
    d.line((42, 32, 10, 54), fill=WOOD_DARK, width=2)
    d.line((42, 32, 42, 56), fill=WOOD_DARK, width=2)
    d.rectangle((10, 34, 38, 38), fill=TURQUOISE)
    img.save(OUT / "beach_chair.png")


def bar_counter():
    img, d = new(100, 68)
    d.rectangle((6, 22, 94, 58), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((2, 16, 98, 26), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((12, 30, 88, 54), fill=WOOD_LIGHT, outline=WOOD_DARK)
    for x in (18, 34, 50, 66, 82):
        d.line((x, 30, x, 54), fill=WOOD_DARK, width=2)
    d.rectangle((16, 10, 84, 16), fill=WOOD_DARK)
    for x in (22, 38, 54, 70):
        d.line((x, 10, x, 16), fill=BAMBOO)
    img.save(OUT / "bar_counter.png")


def cashier_counter():
    img, d = new(100, 70)
    d.rectangle((4, 20, 96, 62), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((10, 26, 90, 56), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((14, 32, 40, 50), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((48, 8, 84, 30), fill=DARK, outline=WOOD_DARK)
    d.rectangle((52, 12, 80, 26), fill=TURQUOISE)
    d.rectangle((56, 16, 76, 20), fill=WHITE)
    d.rectangle((0, 16, 100, 22), fill=WOOD_DARK)
    img.save(OUT / "cashier_counter.png")


def potted_plant():
    img, d = new(48, 72)
    d.polygon([(10, 44), (38, 44), (34, 68), (14, 68)], fill=(196, 116, 78, 255), outline=WOOD_DARK)
    d.rectangle((8, 40, 40, 48), fill=(170, 94, 62, 255), outline=WOOD_DARK)
    d.line((24, 42, 24, 14), fill=LEAF, width=3)
    for cx, cy, rx in ((14, 22, 12), (34, 18, 12), (24, 10, 10)):
        d.ellipse((cx - rx, cy - 8, cx + rx, cy + 8), fill=LEAF, outline=(44, 100, 58, 255))
    img.save(OUT / "potted_plant.png")


def beach_painting():
    img, d = new(56, 48)
    d.rectangle((4, 4, 52, 44), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((10, 10, 46, 38), fill=(126, 196, 214, 255), outline=WOOD_DARK)
    d.rectangle((10, 26, 46, 38), fill=SAND)
    d.ellipse((32, 12, 42, 22), fill=(255, 224, 130, 255))
    d.polygon([(14, 38), (20, 24), (26, 38)], fill=(63, 130, 78, 255))
    d.line((10, 30, 46, 30), fill=TURQUOISE, width=2)
    img.save(OUT / "beach_painting.png")


def bamboo_lantern():
    img, d = new(44, 64)
    d.line((22, 4, 22, 18), fill=WOOD_DARK, width=2)
    d.polygon([(10, 18), (34, 18), (38, 42), (6, 42)], fill=BAMBOO, outline=BAMBOO_DARK)
    for y in (24, 32, 40):
        d.line((8, y, 36, y), fill=BAMBOO_DARK, width=2)
    d.rectangle((12, 42, 32, 46), fill=WOOD_DARK)
    d.ellipse((16, 24, 28, 38), fill=(255, 214, 120, 120))
    d.rectangle((18, 46, 26, 50), fill=WOOD_DARK)
    img.save(OUT / "bamboo_lantern.png")


def ceiling_light():
    img, d = new(64, 40)
    d.line((32, 0, 32, 10), fill=WOOD_DARK, width=2)
    d.polygon([(6, 14), (58, 14), (46, 30), (18, 30)], fill=WOOD, outline=WOOD_DARK)
    d.polygon([(14, 16), (50, 16), (42, 26), (22, 26)], fill=(255, 224, 150, 255))
    d.ellipse((18, 22, 46, 38), fill=(255, 214, 120, 90))
    img.save(OUT / "ceiling_light.png")


def half_wall():
    img, d = new(64, 48)
    d.rectangle((4, 16, 60, 42), fill=BAMBOO, outline=BAMBOO_DARK)
    for x in (10, 20, 30, 40, 50):
        d.line((x, 18, x, 40), fill=BAMBOO_DARK, width=2)
    d.rectangle((2, 12, 62, 18), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((4, 42, 60, 46), fill=WOOD_DARK)
    img.save(OUT / "half_wall.png")


def wood_fence():
    img, d = new(72, 48)
    d.rectangle((4, 18, 68, 22), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((4, 32, 68, 36), fill=WOOD_LIGHT, outline=WOOD_DARK)
    for x in (8, 22, 36, 50, 64):
        d.rectangle((x - 3, 8, x + 3, 44), fill=WOOD, outline=WOOD_DARK)
        d.polygon([(x - 3, 8), (x + 3, 8), (x, 2)], fill=WOOD_LIGHT)
    img.save(OUT / "wood_fence.png")


def double_door():
    img, d = new(88, 84)
    d.rectangle((4, 4, 84, 80), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((10, 10, 42, 76), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((46, 10, 78, 76), fill=WOOD_LIGHT, outline=WOOD_DARK)
    for x in (16, 26, 36, 52, 62, 72):
        d.line((x, 14, x, 72), fill=BAMBOO_DARK, width=2)
    d.ellipse((36, 40, 42, 46), fill=(232, 206, 92, 255))
    d.ellipse((46, 40, 52, 46), fill=(232, 206, 92, 255))
    d.rectangle((4, 4, 84, 10), fill=BAMBOO_DARK)
    img.save(OUT / "double_door.png")


def rustic_door():
    img, d = new(60, 86)
    d.rectangle((6, 4, 54, 82), fill=(120, 78, 44, 255), outline=WOOD_DARK)
    for x in (14, 24, 34, 44):
        d.rectangle((x, 10, x + 6, 76), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((10, 30, 50, 34), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.rectangle((10, 54, 50, 58), fill=WOOD_LIGHT, outline=WOOD_DARK)
    d.ellipse((40, 42, 48, 50), fill=(232, 206, 92, 255), outline=WOOD_DARK)
    d.rectangle((4, 4, 56, 10), fill=DARK)
    img.save(OUT / "rustic_door.png")


def louver_window():
    img, d = new(64, 64)
    d.rectangle((4, 4, 60, 60), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((10, 10, 54, 54), fill=(90, 160, 170, 255), outline=WOOD_DARK)
    for y in range(14, 52, 6):
        d.line((12, y, 52, y + 3), fill=WOOD_LIGHT, width=2)
    d.rectangle((4, 56, 60, 60), fill=WOOD)
    img.save(OUT / "louver_window.png")


def large_window():
    img, d = new(100, 64)
    d.rectangle((4, 4, 96, 60), fill=BAMBOO, outline=BAMBOO_DARK)
    d.rectangle((10, 10, 90, 54), fill=GLASS, outline=WOOD_DARK)
    d.rectangle((48, 10, 52, 54), fill=WOOD_DARK)
    d.rectangle((10, 30, 90, 34), fill=WOOD_DARK)
    d.polygon([(14, 26), (22, 14), (30, 26)], fill=LEAF)
    d.ellipse((62, 14, 74, 24), fill=(255, 224, 130, 255))
    d.rectangle((4, 56, 96, 60), fill=WOOD)
    img.save(OUT / "large_window.png")


def sand_floor():
    img, d = new(96, 48)
    d.polygon([(48, 0), (96, 24), (48, 48), (0, 24)], fill=SAND, outline=(196, 166, 112, 255))
    for i in range(1, 4):
        d.line((i * 12, i * 6, 96 - i * 12, i * 6), fill=(212, 184, 128, 255), width=2)
    for x, y in ((30, 18), (58, 30), (70, 14), (22, 32)):
        d.ellipse((x, y, x + 4, y + 3), fill=(214, 186, 132, 255))
    img.save(OUT / "sand_floor.png")


def brick_floor():
    img, d = new(96, 48)
    d.polygon([(48, 0), (96, 24), (48, 48), (0, 24)], fill=(186, 104, 78, 255), outline=(120, 62, 46, 255))
    for i in range(1, 4):
        d.line((i * 12, i * 6, 96 - i * 12, i * 6), fill=(150, 78, 58, 255), width=2)
    for i in range(1, 4):
        d.line((i * 24, 12, i * 24, 36), fill=(150, 78, 58, 255), width=2)
    img.save(OUT / "brick_floor.png")


def striped_awning():
    img, d = new(128, 64)
    for i in range(8):
        color = CORAL if i % 2 == 0 else WHITE
        d.polygon([(i * 16, 8), (i * 16 + 16, 8), (i * 16 + 20, 44), (i * 16 - 4, 44)], fill=color)
    d.rectangle((0, 4, 128, 10), fill=WOOD_DARK)
    for x in range(8, 128, 24):
        d.arc((x - 8, 34, x + 8, 54), 0, 180, fill=WOOD_DARK, width=2)
    img.save(OUT / "striped_awning.png")


def name_sign():
    img, d = new(72, 48)
    d.rectangle((4, 10, 68, 40), fill=WOOD, outline=WOOD_DARK)
    d.rectangle((10, 16, 62, 34), fill=(242, 226, 188, 255), outline=WOOD_DARK)
    d.line((18, 25, 54, 25), fill=CORAL, width=3)
    d.line((24, 30, 48, 30), fill=TURQUOISE, width=2)
    d.rectangle((16, 40, 20, 46), fill=WOOD_DARK)
    d.rectangle((52, 40, 56, 46), fill=WOOD_DARK)
    img.save(OUT / "name_sign.png")


def beach_lounger():
    img, d = new(52, 88)
    d.polygon([(6, 30), (46, 18), (46, 30), (6, 42)], fill=WHITE, outline=WOOD_DARK)
    d.polygon([(6, 42), (46, 30), (46, 64), (6, 76)], fill=CORAL, outline=WOOD_DARK)
    for i in range(1, 4):
        d.line((6, 42 + i * 9, 46, 30 + i * 9), fill=WHITE, width=2)
    d.line((10, 64, 10, 84), fill=WOOD_DARK, width=3)
    d.line((42, 52, 42, 72), fill=WOOD_DARK, width=3)
    img.save(OUT / "beach_lounger.png")


def trash_bin():
    img, d = new(44, 56)
    d.polygon([(8, 16), (36, 16), (32, 52), (12, 52)], fill=(78, 140, 120, 255), outline=DARK)
    d.rectangle((6, 10, 38, 18), fill=(58, 110, 94, 255), outline=DARK)
    d.rectangle((18, 4, 26, 10), fill=DARK)
    for y in (24, 34, 44):
        d.line((14, y, 30, y), fill=(58, 110, 94, 255), width=2)
    d.rectangle((16, 20, 28, 28), fill=WHITE)
    img.save(OUT / "trash_bin.png")


if __name__ == "__main__":
    chair()
    table()
    wall()
    door()
    window()
    floor()
    facade()
    prep_counter()
    bar_table()
    round_table()
    bench()
    beach_chair()
    bar_counter()
    cashier_counter()
    potted_plant()
    beach_painting()
    bamboo_lantern()
    ceiling_light()
    half_wall()
    wood_fence()
    double_door()
    rustic_door()
    louver_window()
    large_window()
    sand_floor()
    brick_floor()
    striped_awning()
    name_sign()
    beach_lounger()
    trash_bin()
    print("generated", len(list(OUT.glob("*.png"))), "sprites in", OUT)
