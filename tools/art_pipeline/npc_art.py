"""Original Greywake character art: one authored costume and prop per named NPC."""
from __future__ import annotations

import math

from PIL import Image, ImageColor, ImageDraw


# Coat, trim, skin, hair, headwear, garment, tool, stature (height and build).
CAST = {
    "edda_varn":     ("753c37", "e6b583", "bf855a", "523536", "bun", "apron", "mug", .94, 1.12),
    "senn_marr":     ("394d6b", "bfd8e6", "ba845d", "bdc6c2", "bare", "longcoat", "pencil", 1.01, .86),
    "tovi_reed":     ("466654", "f2b860", "a76d4e", "2c2225", "cap", "jacket", "letter", .72, .80),
    "bran_oc":       ("734933", "edaa62", "986247", "4a2a22", "beard", "apron", "hammer", 1.04, 1.25),
    "ylsa_fen":      ("426756", "c9dda5", "955c41", "26282b", "braid", "shawl", "herbs", .96, .98),
    "kerrit_bale":   ("206b70", "f7cc76", "bd865e", "4a2628", "cap", "waistcoat", "compass", 1.00, 1.07),
    "maelin_vey":    ("694567", "ffb981", "ce956e", "573442", "goggles", "jacket", "sock", .95, .97),
    "orra_pike":     ("405e40", "bbce75", "895238", "3c2f29", "reedhat", "mantle", "reed", 1.01, 1.13),
    "hollan_grey":   ("323f67", "b4cbd9", "d5a27f", "a6abae", "tricorn", "uniform", "rope", 1.09, .99),
    "nim_aster":     ("514778", "cbd3f8", "be8769", "d6d2ca", "starhat", "robe", "astrolabe", .96, .97),
    "jori_tern":     ("4e5a43", "d6af79", "a9684a", "342e2b", "braid", "jacket", "bow", 1.08, .89),
    "pell_under":   ("73543a", "f7b648", "8e5940", "322724", "hardhat", "vest", "lantern", 1.01, 1.25),
    "ada_clasp":    ("385c71", "ebbd72", "ca9276", "753f32", "goggles", "apron", "key", .93, .90),
    "venn_soot":    ("733e3e", "f3e2c9", "ad7452", "343032", "cookhat", "apron", "ladle", .92, 1.14),
    "rusk_candle":  ("494456", "ead5a6", "b57c60", "5d4246", "brim", "longcoat", "candle", 1.09, .90),
    "iven_snow":    ("497087", "dfc98c", "d7a885", "8b5542", "hood", "mantle", "pack", 1.05, 1.02),
    "sister_calve": ("344d79", "dcdfec", "ad7857", "514050", "veil", "robe", "oar", 1.04, .98),
    "daro_flint":   ("73374b", "e4ba93", "6c4436", "292632", "bare", "uniform", "seal", 1.08, 1.08),
    "mara_quill":   ("715634", "e9d99b", "d39169", "603c2c", "beret", "waistcoat", "map", .94, .91),
    "old_kest":     ("365762", "dfcfbb", "b47e62", "d1cec1", "beard", "mantle", "oar", .97, 1.08),
    "little_ash":   ("486678", "a9eeea", "a9c5ce", "62839c", "wisp", "ghost", "caps", .77, .86),
    "torren_vale":  ("507689", "e8e0ca", "956953", "453434", "furhood", "parka", "rope", 1.08, 1.17),
    "siva_rime":    ("763b4d", "c7c4cf", "bd815e", "42343b", "braid", "armour", "pick", 1.04, 1.04),
    "brother_olt":  ("5d485f", "e6bf78", "d9a68d", "87767c", "tonsure", "robe", "bell", 1.02, 1.07),
    "cera_wind":    ("455679", "ecc292", "92604a", "423238", "bare", "armour", "horn", 1.08, .97),
    "the_tallyman": ("494255", "e7c976", "e0d1ab", "3f344b", "mask", "longcoat", "book", 1.13, .93),
}

INK = "#202630"
WOOD = "#946c48"
METAL = "#dfddd5"
BRASS = "#edc57b"
PAPER = "#efdfb8"


def shade(color, factor):
    rgb = ImageColor.getrgb(color) if isinstance(color, str) else color
    return tuple(min(255, round(c * factor)) for c in rgb[:3])


def person(profile, direction, animation, frame, portrait=False):
    raw, trim, skin, hair, hat, garment, tool, height, build = profile
    coat, trim, skin, hair = ("#" + color for color in (raw, trim, skin, hair))
    sx = 5 if portrait else 2
    image = Image.new("RGBA", (64 * sx, 80 * sx))
    d = ImageDraw.Draw(image)
    side = (0, -.58, -1, -.62, 0, .62, 1, .58)[direction]
    rear = direction in (3, 4, 5)
    swing = round(math.sin(frame * math.pi / 2) * (4 if animation == "walk" else 1))
    lean = -1 if animation == "sleep" else 0
    bob = (0, -1, 0, 1)[frame] if animation != "sleep" else 2
    foot = 68
    def xy(x, y):
        return (round((32 + x) * sx), round((foot + y) * sx))
    def points(coords):
        return [xy(x, y) for x, y in coords]
    def poly(coords, color, outline=INK):
        d.polygon(points(coords), fill=color, outline=outline, width=max(1, sx // 2))
    def line(coords, color, w=1):
        d.line(points(coords), fill=color, width=max(1, round(w * sx)), joint="curve")
    def oval(x, y, a, b, color, outline=None):
        d.ellipse([xy(x, y), xy(a, b)], fill=color, outline=outline, width=max(1, sx // 2))
    def box(x, y, a, b, color, outline=INK):
        d.rectangle([xy(x, y), xy(a, b)], fill=color, outline=outline, width=max(1, sx // 2))
    def h(y):
        return y * height + bob

    x = side * 4 + lean
    narrow = 1 - abs(side) * .19
    head = 7.4 * narrow
    shoulder = 11 * build * narrow
    long = garment in {"robe", "longcoat", "ghost"}
    foot_y = -3 if long else -12
    top = h(-37)
    for sign in (-1, 1):
        leg = sign * (5 + swing * .55) * narrow
        poly([(sign * 3, h(-19)), (leg + sign * 2, -2), (leg - sign * 2, -2), (sign, h(-17))],
             shade(coat, .52))
        oval(leg - 3, -4, leg + 3, 0, "#352d30", INK)
    hem = shoulder * (1.38 if long else .93)
    if garment == "ghost":
        poly([(-shoulder, top), (-hem, -8), (-7, -13), (-4, -5), (2, -10), (8, -5),
              (hem, -12), (shoulder, top), (x, top - 5)], "#5d92a0")
        line([(-hem, -8), (-7, -13), (-4, -5), (2, -10), (8, -5)], "#85d3d8", 1.3)
    else:
        poly([(-shoulder, top), (-hem, foot_y), (hem, foot_y + 1), (shoulder, top), (x, top - 5)], coat)
        poly([(x, top), (shoulder, top), (hem, foot_y + 1), (4, foot_y)], shade(coat, .75), None)
        line([(-hem + 1, foot_y), (hem - 1, foot_y + 1)], shade(trim, .73), 1)
    hand_y = h(-23) - (6 + swing if animation == "interact" else 0)
    prop_side = -1 if rear else 1
    for sign in (-1, 1):
        tx = sign * (shoulder + (4 if sign == prop_side else 1.5))
        ty = hand_y + (0 if sign == prop_side else 1)
        poly([(sign * shoulder, top), (sign * (shoulder + 3), top + 3),
              (tx + sign * 2, ty), (tx - sign * 2, ty + 1), (sign * (shoulder - 4), top + 7)],
             shade(coat, .87 if sign > 0 else 1.15))
        oval(tx - 2.2, ty - 1, tx + 2.2, ty + 3, skin, INK)
    yy = h(-26)
    if garment in {"shawl", "mantle", "parka", "robe", "ghost"}:
        poly([(-shoulder - 1, top + 2), (x - 5, top - 5), (x + 4, top - 5),
              (shoulder + 1, top + 3), (x + 2, yy)], shade(coat, 1.28))
        line([(-shoulder, top + 2), (x + 2, yy), (shoulder, top + 3)], trim, 1.1)
        oval(x, top + 4, x + 3, top + 7, trim, INK)
    elif not rear:
        if garment == "apron":
            poly([(x - 6, top + 4), (x + 5, top + 4), (9 * narrow, yy + 13), (-9 * narrow, yy + 12)],
                 shade(trim, .75 if tool == "hammer" else .9))
            line([(x - 5, top - 1), (x - 4, top + 5), (x + 5, top + 5), (x + 5, top - 1)], trim, 1.4)
            box(-4, yy + 3, 4, yy + 8, shade(trim, .71))
        elif garment == "armour":
            poly([(-shoulder, top + 1), (x, top + 5), (shoulder, top + 1), (8, yy), (x, yy + 4), (-8, yy)],
                 shade(trim, .73))
            line([(-8, yy - 4), (x, yy), (8, yy - 4)], trim, 1.6)
            for sign in (-1, 1):
                oval(sign * shoulder - 4, top - 2, sign * shoulder + 4, top + 5, trim, INK)
        elif garment == "vest":
            poly([(-shoulder + 1, top), (x, top + 8), (shoulder - 1, top), (shoulder, yy), (-shoulder, yy)], shade(trim, .65))
            line([(-shoulder, yy - 3), (shoulder, yy - 2)], trim, 2)
        else:
            line([(x - 6, top), (x, top + 8), (x - 1, foot_y + 2)], trim, 1.4)
            if garment in {"waistcoat", "uniform"}:
                for y in (top + 10, top + 14, top + 18):
                    oval(x + 2, y, x + 3.8, y + 1.8, trim)
            if garment == "uniform":
                line([(-shoulder, top + 1), (-shoulder + 5, top + 2)], trim, 2.4)
                line([(shoulder - 5, top + 2), (shoulder, top + 1)], trim, 2.4)
        if garment not in {"robe", "ghost"}:
            line([(-shoulder * .86, yy + 1), (shoulder * .86, yy + 2)], "#3d3436", 2)
            box(x - 1, yy, x + 2, yy + 3, trim)
    else:
        line([(x, top + 2), (x - 2, foot_y)], shade(trim, .58), 1)

    tophead, bottom = h(-55), h(-38)
    if hat in {"veil", "hood", "furhood", "wisp", "mask"}:
        edge = trim if hat in {"veil", "furhood", "wisp"} else shade(coat, 1.40)
        poly([(x - head - 4, top + 3), (x - head - 2, tophead + 3),
              (x - 3, tophead - 4), (x + 4, tophead - 3), (x + head + 2, tophead + 5),
              (x + head + 4, top + 3), (x, top + (6 if hat == "veil" else 2))], edge)
    if hat in {"bun", "braid"}:
        oval(x - head - 3, tophead - 3, x - head + 3, tophead + 3, hair, INK)
        if hat == "braid":
            for i in range(4):
                oval(x - head - 3, tophead + 6 + i * 3, x - head + 2, tophead + 11 + i * 3, hair, INK)
            line([(x - head - 2, tophead + 18), (x - head + 1, tophead + 18)], trim, 1.4)
    oval(x - head, tophead, x + head, bottom, hair if rear else shade(skin, .79), INK)
    if not rear:
        oval(x - head + 1, tophead + 1, x + head - .6, bottom - 2, skin)
        poly([(x - head + 1, tophead + 8), (x - head + 2, tophead + 3), (x + 1, tophead + 1),
              (x + head - 1, tophead + 4), (x + 2, tophead + 4), (x - 3, tophead + 8)], hair, None)
        line([(x - 2 + side * 3, tophead + 10), (x + side * 3, tophead + 12),
              (x + side * 3 + 1.4, tophead + 12)], shade(skin, .72), .8)
        if hat in {"mask", "wisp"}:
            poly([(x - head + 1, tophead + 5), (x + head - 1, tophead + 5), (x + 2, bottom - 1),
                  (x - 2, bottom)], skin)
        for eye in ([-1] if side < -.8 else ([1] if side > .8 else [-1, 1])):
            ex = x + eye * 3.1 * narrow + side * 1.5
            line([(ex - .8, tophead + 8), (ex + .9, tophead + 8)], INK, 1.2)
            if hat in {"mask", "wisp"}:
                oval(ex - .5, tophead + 7.8, ex + .5, tophead + 8.9, trim)
        line([(x - 2 + side * 2, bottom - 4), (x + 2 + side * 2, bottom - 4)], shade(skin, .57), .75)
    if hat == "beard" and not rear:
        poly([(x - head + 1, bottom - 7), (x - 3, bottom - 4), (x + 3, bottom - 4),
              (x + head - 1, bottom - 7), (x + 3, bottom + 4), (x - 3, bottom + 3)], hair)
        line([(x - 3, bottom - 1), (x - 2, bottom + 1)], shade(hair, 1.24), .7)
    if hat in {"cap", "beret", "hardhat", "brim", "reedhat", "tricorn", "cookhat", "starhat"}:
        accent = shade(coat, 1.28) if hat in {"cap", "brim", "starhat", "tricorn", "beret"} else trim
        span = head + (5 if hat in {"brim", "reedhat", "starhat", "tricorn"} else 2.5)
        if hat == "starhat":
            poly([(x - span, tophead + 5), (x - 3, tophead - 3), (x + 1, tophead - 13),
                  (x + 5, tophead - 10), (x + 8, tophead + 4)], accent)
            line([(x - 5, tophead + 1), (x + 7, tophead + 2)], trim, 1.7)
        elif hat == "tricorn":
            poly([(x - span, tophead + 3), (x - 6, tophead - 4), (x, tophead - 1),
                  (x + 6, tophead - 5), (x + span, tophead + 3), (x, tophead + 6)], accent)
        elif hat == "cookhat":
            for off, rise in ((-5, 4), (0, 6), (5, 4)):
                oval(x + off - 4, tophead - rise - 2, x + off + 4, tophead + 2, trim, INK)
            box(x - head, tophead - 1, x + head, tophead + 4, trim)
        else:
            oval(x - head - 1, tophead - 3, x + head + 1, tophead + 6, accent, INK)
            oval(x - span, tophead + 2, x + span + side * 2, tophead + 6, shade(accent, .84), INK)
        if hat == "hardhat":
            oval(x - 3, tophead, x + 3, tophead + 5, "#fff1b3", INK)
        elif hat in {"cap", "beret", "tricorn"}:
            oval(x - 2, tophead + 1, x + 1, tophead + 4, trim, INK)
    if hat == "goggles":
        line([(x - head, tophead + 3), (x + head, tophead + 3)], "#583c33", 2)
        lens_y = tophead + (5 if tool == "key" else 1)
        for off in (-3.5, 3.5):
            oval(x + off - 2.7, lens_y - 2.7, x + off + 2.7, lens_y + 2.7, trim, INK)
            oval(x + off - 1.6, lens_y - 1.8, x + off + 1.6, lens_y + 1.6, "#44727e")
    if hat == "tonsure":
        oval(x - 4, tophead + 1, x + 4, tophead + 4, skin)
    if tool in {"rope", "pack"}:
        for j in range(3):
            oval(-shoulder - 2 + j * 2, top + 4 + j, -shoulder + 6 + j * 2, yy + 8 + j, WOOD, INK)
            line([(-shoulder + j * 2, top + 6 + j), (-shoulder + 2 + j * 2, yy + 5)], BRASS, .8)
        if tool == "pack":
            box(-shoulder - 4, top + 2, -shoulder + 4, yy + 5, "#6e4d37")
            box(-shoulder - 3, top + 4, -shoulder + 3, top + 10, "#92714c")
    u = prop_side * (shoulder + 4)
    # Keep accessories in the portrait crop, higher in the NPC's hands.
    v = min(hand_y, -27) if portrait else hand_y
    if portrait and v != hand_y:
        line([(u - prop_side * 4, top + 4), (u, v)], shade(coat, .83), 3)
        oval(u - 2, v - 1, u + 2, v + 2, skin, INK)
    def pl(coords, c, w=1):
        line([(u + prop_side * a, v + b) for a, b in coords], c, w)
    def po(a, b, c, e, fill, outline=INK):
        l, r = sorted((u + prop_side * a, u + prop_side * c))
        oval(l, v + b, r, v + e, fill, outline)
    def pp(coords, color):
        poly([(u + prop_side * a, v + b) for a, b in coords], color)

    if tool in {"oar", "reed", "pencil", "ladle"}:
        span = 23 if tool in {"oar", "reed"} else 12
        pl([(0, min(13, -v - 1)), (3, -span)], WOOD if tool != "reed" else "#9cac68", 2.2)
        if tool == "oar":
            pp([(2, -span + 5), (0, -span - 3), (5, -span - 8), (8, -span - 5), (6, -span + 4)], "#bd8f5a")
        if tool == "reed":
            for i in range(3):
                pl([(2, -6 - 4 * i), (7, -12 - 4 * i)], "#c5d38c", 1.5)
        if tool == "ladle":
            po(-1, -15, 7, -7, METAL)
        if tool == "pencil":
            pl([(2, -9), (3, -14)], PAPER, 1.8)
    elif tool in {"hammer", "pick", "key"}:
        pl([(-1, 8), (3, -14)], WOOD if tool != "key" else BRASS, 2.8)
        if tool == "hammer":
            pp([(-3, -16), (7, -16), (8, -9), (-3, -8)], METAL)
            pl([(-2, -15), (6, -15)], "#fff0c9", 1.2)
        elif tool == "pick":
            pp([(-4, -17), (4, -17), (11, -10), (7, -12), (1, -13), (-4, -13)], METAL)
        else:
            po(-.5, -18, 7, -10, BRASS)
            po(2, -15, 5, -12, "#664b43", None)
            pl([(-1, 5), (3, 5), (3, 2)], BRASS, 1.7)
    elif tool in {"lantern", "candle", "bell", "mug"}:
        if tool == "lantern":
            po(-2, -9, 5, -1, "#5d4836")
            pp([(-4, -1), (6, -1), (5, 10), (-3, 10)], "#f3ba55")
            pl([(-3, 0), (5, 0), (5, 9), (-3, 9), (-3, 0)], "#654930", 1.6)
            pl([(1, 2), (1, 7)], "#fff1ac", 2.6)
        elif tool == "candle":
            pp([(-2, 1), (3, 1), (3, -10), (-2, -10)], PAPER)
            po(-1.8, -16, 2.6, -10, "#ffd274")
            pl([(-4, 1), (5, 1)], BRASS, 2)
        elif tool == "bell":
            pp([(-1, -8), (3, -8), (6, 0), (8, 3), (-5, 3), (-3, -1)], BRASS)
            po(0, 2, 3, 6, BRASS)
        else:
            po(4, -4, 9, 2, "#b47c5f")
            pp([(-4, -7), (5, -7), (4, 5), (-3, 5)], "#d29768")
            pl([(-4, -6), (5, -6)], PAPER, 1.4)
    elif tool in {"letter", "map", "book", "seal", "sock"}:
        if tool == "sock":
            pp([(-3, -7), (3, -8), (4, 1), (8, 5), (6, 9), (0, 8), (-2, 3)], "#e5a285")
            pl([(-3, -5), (3, -6)], "#f6d5ad", 1.4)
        elif tool == "seal":
            pp([(-3, -8), (5, -7), (5, 4), (0, 9), (-4, 3)], "#dd997f")
            po(-1, -3, 3, 1, BRASS)
        else:
            pp([(-6, -5), (4, -9), (9, 2), (0, 7)], PAPER if tool != "book" else "#4c333c")
            pl([(-5, -4), (0, 6), (8, 2)], BRASS, 1.4)
            if tool == "letter":
                pl([(-5, -4), (1, -1), (4, -8)], "#a26746", .8)
                po(0, -2, 2.5, .5, "#9c4d50", None)
            else:
                pl([(-2, -4), (2, -1), (2, 3), (6, 1)], "#678587" if tool == "map" else BRASS, 1)
    elif tool in {"compass", "astrolabe", "horn", "bow", "herbs", "caps"}:
        if tool in {"compass", "astrolabe"}:
            radius = 5 if tool == "compass" else 7
            po(1 - radius, -2 - radius, 1 + radius, -2 + radius, BRASS)
            po(2 - radius, -1 - radius, radius, -3 + radius, "#344c5b")
            pl([(-1, 1), (3, -6)], "#e98167", 1.45)
            pl([(1, -6), (1, 2)], PAPER, .8)
            if tool == "astrolabe":
                pl([(-6, -2), (8, -2)], BRASS, 1.3)
        elif tool == "horn":
            pp([(-3, 5), (3, 3), (4, -1), (3, -8), (10, -9), (9, -4),
                (7, 4), (1, 8)], BRASS)
            pl([(3, -8), (10, -9)], PAPER, 1.5)
        elif tool == "bow":
            pl([(1, -18), (6, -13), (8, -5), (8, 3), (5, 10), (1, 14)], WOOD, 2.2)
            pl([(1, -18), (1, 14)], PAPER, .7)
        else:
            for i in range(3):
                a, b = -3 + i * 4, -10 - (i % 2) * 4
                pl([(0, 5), (a, b)], "#e0dbc0" if tool == "caps" else "#91ac74", 1.5)
                po(a - 2.7, b - 3, a + 2.7, b + 1, "#81cfda" if tool == "caps" else "#adce86")
    return image


def frame_for(profile, direction, animation, frame):
    return person(profile, direction, animation, frame).resize((64, 80), Image.Resampling.LANCZOS)


def portrait_for(profile, background):
    d = ImageDraw.Draw(background)
    d.ellipse((26, 25, 165, 164), fill=shade("#" + profile[0], .68), outline="#947651", width=2)
    d.arc((35, 34, 156, 155), 190, 350, fill="#c7a97a", width=2)
    art = person(profile, 0, "interact", 1, portrait=True)
    # A tighter crop for younger/shorter characters keeps faces the same
    # readable size while the world frame retains their smaller silhouette.
    top = max(0, art.getbbox()[1] - 8)
    bottom = round((68 - 15 * profile[7]) * 5)
    art = art.crop((5 * 5, top, 5 * 60, bottom))
    art.thumbnail((174, 190), Image.Resampling.LANCZOS)
    background.alpha_composite(art, ((192 - art.width) // 2, 216 - art.height))
    d.rounded_rectangle((8, 8, 183, 231), radius=12, outline="#a88758", width=3)
    d.line((38, 220, 154, 220), fill="#9a7a54", width=2)
    return background
