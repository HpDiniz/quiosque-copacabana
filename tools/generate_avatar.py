#!/usr/bin/env python3
"""Generate the 32x32 player avatar sheet (original pixel art, CC0).

Frame order: local neutral/happy/thinking, tourist neutral/happy/thinking.
Output: assets/sprites/player/player_avatar_32x32.png (192x32).
"""
from PIL import Image

SIZE = 32
OUTLINE = (62, 39, 35, 255)       # #3E2723
SKIN = (232, 168, 124, 255)
SKIN_DARK = (198, 132, 92, 255)
HAIR = (74, 45, 32, 255)
STRAW = (244, 211, 94, 255)       # #F4D35E
STRAW_DARK = (196, 160, 58, 255)
TURQUOISE = (78, 205, 196, 255)   # #4ECDC4
TURQUOISE_DARK = (42, 160, 154, 255)
ORANGE = (255, 107, 53, 255)      # #FF6B35
ORANGE_DARK = (198, 74, 32, 255)
BROWN = (139, 90, 43, 255)


def draw_frame(px, variant, expression):
    """Draw one 32x32 beachgoer frame; variant: local/tourist."""
    # Hat / cap
    if variant == "local":
        px.rectangle([9, 2, 22, 5], fill=STRAW)
        px.rectangle([6, 6, 25, 7], fill=STRAW)
        px.rectangle([7, 7, 24, 7], fill=STRAW_DARK)
        px.rectangle([9, 5, 22, 5], fill=BROWN)
    else:
        px.rectangle([9, 2, 22, 6], fill=TURQUOISE)
        px.rectangle([7, 6, 24, 7], fill=TURQUOISE_DARK)
        px.rectangle([14, 3, 17, 5], fill=ORANGE)
        px.rectangle([9, 6, 22, 6], fill=TURQUOISE_DARK)

    # Head and hair
    px.rectangle([10, 7, 21, 15], fill=SKIN)
    px.rectangle([10, 7, 21, 8], fill=HAIR)
    px.rectangle([9, 8, 10, 11], fill=HAIR)
    px.rectangle([21, 8, 22, 11], fill=HAIR)
    px.rectangle([9, 11, 10, 14], fill=SKIN_DARK)
    px.rectangle([21, 11, 22, 14], fill=SKIN_DARK)

    # Eyes and mouth per expression
    if expression == "neutral":
        px.rectangle([12, 11, 13, 12], fill=OUTLINE)
        px.rectangle([18, 11, 19, 12], fill=OUTLINE)
        px.rectangle([14, 14, 17, 14], fill=SKIN_DARK)
        px.rectangle([15, 15, 16, 15], fill=SKIN_DARK)
    elif expression == "happy":
        px.rectangle([12, 11, 13, 12], fill=OUTLINE)
        px.rectangle([18, 11, 19, 12], fill=OUTLINE)
        px.rectangle([11, 13, 12, 13], fill=ORANGE)
        px.rectangle([19, 13, 20, 13], fill=ORANGE)
        px.rectangle([14, 14, 17, 14], fill=SKIN_DARK)
        px.rectangle([15, 15, 16, 15], fill=SKIN_DARK)
        px.rectangle([13, 15, 14, 15], fill=SKIN_DARK)
        px.rectangle([17, 15, 18, 15], fill=SKIN_DARK)
    else:  # thinking
        px.rectangle([12, 10, 13, 11], fill=OUTLINE)
        px.rectangle([18, 10, 19, 11], fill=OUTLINE)
        px.rectangle([11, 9, 13, 9], fill=HAIR)
        px.rectangle([18, 9, 20, 9], fill=HAIR)
        px.rectangle([14, 14, 17, 14], fill=SKIN_DARK)
        px.rectangle([19, 3, 20, 3], fill=OUTLINE)
        px.rectangle([21, 4, 22, 4], fill=OUTLINE)

    # Neck and tank top
    px.rectangle([14, 16, 17, 17], fill=SKIN)
    px.rectangle([10, 17, 21, 24], fill=TURQUOISE if variant == "local" else ORANGE)
    px.rectangle([12, 17, 19, 17], fill=SKIN)
    px.rectangle([10, 24, 21, 24], fill=TURQUOISE_DARK if variant == "local" else ORANGE_DARK)
    px.rectangle([9, 18, 9, 26], fill=OUTLINE)
    px.rectangle([22, 18, 22, 26], fill=OUTLINE)
    if variant == "tourist":
        px.rectangle([14, 19, 17, 21], fill=STRAW)

    # Arms
    px.rectangle([8, 18, 9, 24], fill=SKIN)
    px.rectangle([22, 18, 23, 24], fill=SKIN)
    px.rectangle([8, 25, 9, 25], fill=SKIN_DARK)
    px.rectangle([22, 25, 23, 25], fill=SKIN_DARK)
    px.rectangle([7, 18, 7, 26], fill=OUTLINE)
    px.rectangle([24, 18, 24, 26], fill=OUTLINE)

    # Shorts, legs, sandals
    px.rectangle([10, 25, 21, 27], fill=ORANGE if variant == "local" else TURQUOISE)
    px.rectangle([10, 27, 21, 27], fill=ORANGE_DARK if variant == "local" else TURQUOISE_DARK)
    px.rectangle([11, 28, 14, 30], fill=SKIN)
    px.rectangle([17, 28, 20, 30], fill=SKIN)
    px.rectangle([10, 31, 15, 31], fill=BROWN)
    px.rectangle([16, 31, 21, 31], fill=BROWN)


def main():
    sheet = Image.new("RGBA", (SIZE * 6, SIZE), (0, 0, 0, 0))
    variants = ["local", "tourist"]
    expressions = ["neutral", "happy", "thinking"]
    for vi, variant in enumerate(variants):
        for ei, expression in enumerate(expressions):
            frame = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            from PIL import ImageDraw
            draw = ImageDraw.Draw(frame)
            draw_frame(draw, variant, expression)
            sheet.paste(frame, ((vi * 3 + ei) * SIZE, 0))
    sheet.save("assets/sprites/player/player_avatar_32x32.png")
    print("wrote", sheet.size)


if __name__ == "__main__":
    main()
