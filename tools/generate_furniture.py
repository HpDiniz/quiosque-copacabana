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


if __name__ == "__main__":
    chair()
    table()
    wall()
    door()
    window()
    floor()
    facade()
    print("generated", len(list(OUT.glob("*.png"))), "sprites in", OUT)
