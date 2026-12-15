"""Original 2:1 environment tiles and relics. All variation is local to the provided seed."""

import math

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageOps


# Pavement, stone face, top growth / patina, edge light. Keep paths brighter than walls.
PALETTES = {
    "burial": ("657367", "48555a", "688745", "c4ce75"),
    "mine": ("786050", "514846", "915b39", "ffc270"),
    "flooded": ("487877", "325666", "3e927b", "a1e3c9"),
    "frozen": ("65849e", "44546e", "709ac1", "c2f6ff"),
    "roots": ("596d52", "40494a", "638235", "bdcf58"),
    "workshop": ("796955", "51494b", "ba7640", "ffce80"),
    "haunted": ("756479", "4b405f", "975884", "e9acd8"),
    "fungal": ("4b7566", "36545a", "3789a4", "80ede3"),
    "volcanic": ("88574a", "4f3c43", "c65027", "ffba54"),
    "observatory": ("596487", "414366", "94714d", "fddea1"),
    "citadel": ("6c8790", "3e5167", "417289", "d6e6d4"),
    "supernatural": ("715b82", "41385e", "af699b", "ffc3db"),
}


def tint(rgb, adjustment):
    return tuple(max(0, min(255, value + int(adjustment))) for value in rgb)


def empty(w, h):
    return Image.new("RGBA", (w, h))


def patina(im, rnd, grain=8):
    pixels = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = pixels[x, y]
            if a:
                pixels[x, y] = tint((r, g, b), rnd.randint(-grain, grain)) + (a,)
    return im


def diamond(cx, cy, w):
    return [(cx, cy - w // 2), (cx + w, cy), (cx, cy + w // 2), (cx - w, cy)]


def halo(im, x, y, radius, color, alpha):
    glow = empty(*im.size)
    d = ImageDraw.Draw(glow)
    for r in range(radius, 0, -1):
        d.ellipse((x-r, y-r, x+r, y+r), color + (int(alpha * (1 - r / radius) ** 2),))
    im.alpha_composite(glow)


def sprig(d, x, y, green, edge, rnd, height=9):
    for n in range(-4, 5):
        h = rnd.randint(2, height)
        d.line((x+n, y-h, x+n//2, y), tint(green, rnd.randint(-44, 16)), 2)
        d.point((x+n, y-h), edge)


def crystal(d, x, y, height, color, glint):
    w = max(3, height // 5)
    peak = x + w//2, y - height
    d.polygon([(x-w, y-2), (x-w, y-height+7), peak, (x+w, y-height+8),
               (x+w, y-1), (x, y+2)], tint(color, -30), tint(color, -60))
    d.polygon([(x-w, y-2), (x-w, y-height+7), peak, (x, y-height+9), (x, y)], color)
    d.line([(x-w, y-height+7), peak, (x+w, y-height+8)], glint, 2)
    d.line((x, y-height+9, x, y-1), tint(color, 36))


def cog(d, x, y, r, copper, glint):
    for i in range(16):
        t = math.pi * i / 8
        cx, cy = round(x + math.cos(t) * r), round(y + math.sin(t) * r)
        d.line((x, y, cx, cy), tint(copper, -60), 4)
    d.ellipse((x-r+2, y-r+2, x+r-2, y+r-2), "#262734", copper, 3)
    d.arc((x-r+2, y-r+2, x+r-2, y+r-2), 200, 320, glint, 2)
    for dx, dy in [(0, r-3), (r-3, 0)]:
        d.line((x-dx, y-dy, x+dx, y+dy), copper, 3)
    d.ellipse((x-3, y-3, x+3, y+3), glint, "#472f29")


def flagstones(im, y, base, accent, rnd):
    """Isometric joints with chipped bevels, fractured inlay and worn patches."""
    d = ImageDraw.Draw(im)
    d.polygon(diamond(48, y, 48), tint(base, -37))
    def point(u, v):
        return 48 + u - v, y - 24 + (u + v) // 2

    for a, b in [(0, 24), (24, 48)]:
        cut = rnd.choice([14, 22, 30, 48])
        for left, right in [(0, cut), (cut, 48)]:
            if left == right:
                continue
            slab = [point(left+1, a+2), point(left+4, a), point(right-2, a),
                    point(right, a+3), point(right, b-3), point(right-2, b),
                    point(left+2, b), point(left, b-2)]
            c = tint(base, rnd.randint(-9, 7))
            d.polygon(slab, c)
            d.line(slab[:3], tint(c, 20))
            d.line(slab[4:7], tint(c, -12))
            for _ in range(10):
                px, py = point(rnd.randint(left+4, right-4), rnd.randint(a+3, b-3))
                d.line((px-2, py-1, px+2, py+1), tint(c, rnd.randint(-14, 13)), rnd.choice([1, 2]))
    for _ in range(rnd.randint(1, 3)):
        px, py = point(rnd.randint(8, 40), rnd.randint(8, 40))
        for _ in range(6):
            dx, dy = px+rnd.randint(-6, 3), py+rnd.randint(-3, 3)
            d.line((dx, dy, dx+2, dy-1), tint(accent, rnd.randint(-45, 2)))


def masonry(im, center, base, rnd):
    d = ImageDraw.Draw(im)
    for side in (-1, 1):
        # Height above floor falls to 12 for foreground cutaways.
        dark = tint(base, -39)
        height = 112 - center
        d.polygon([(48, center+24), (48+48*side, center),
                   (48+48*side, 112), (48, 136)], dark)
        for course in range(0, height, 12):
            joints = [0, 13, 35, 48] if course % 24 == 0 else [0, 26, 48]
            for a, b in zip(joints, joints[1:]):
                color = tint(base, rnd.randint(-7, 11) - course // 3 + side * 10)
                x1, x2 = 48+side*a, 48+side*(b-1)
                y1, y2 = center + 24 + course - a//2, center + 24 + course - (b-1)//2
                d.polygon([(x1,y1), (x2,y2), (x2,y2+10), (x1,y1+10)], color)
                d.line((x1,y1, x2,y2), tint(color, 20))
                d.line((x1,y1+1, x1,y1+8), tint(color, 10))
                d.line((x1,y1+10, x2,y2+10), tint(color, -20))


def crest(im, biome, v, accent, edge, rnd):
    d = ImageDraw.Draw(im)
    if biome in {"burial", "roots", "fungal", "flooded"}:
        for _ in range(7):
            x = rnd.randint(14, 81)
            y = 86 - abs(x-48)//2
            vine = [(x, y), (x-2, y+7), (x+1, y+rnd.randint(10, 23))]
            d.line(vine, "#293c31", 3)
            d.line(vine, tint(accent, -25))
            for ox, oy in vine[:2]:
                d.ellipse((ox-3, oy-1, ox+1, oy+2), accent)
        for _ in range(6):
            x, y = rnd.randint(17, 76), rnd.randint(58, 69)
            sprig(d, x, y, accent, edge, rnd, 16 if biome == "flooded" else 8)
    if v == 0:
        return
    if v == 1:
        # Tumbled coping: small, low silhouettes between the taller ornaments.
        for x, y, h in [(57, 58, 8), (38, 63, 16), (53, 69, 5)]:
            d.polygon([(x-11, y-h), (x, y-h+5), (x, y+5), (x-11, y)], "#495158", "#232e37")
            d.polygon([(x, y-h+5), (x+10, y-h), (x+10, y), (x, y+5)], "#313742", "#232e37")
            d.polygon(diamond(x, y-h, 11), "#6d7577", "#363d43")
            d.line((x-7,y-h-2,x,y-h-5), tint(edge, -50))
        if biome in {"burial", "roots", "fungal", "flooded"}:
            sprig(d, 47, 69, accent, edge, rnd, 13)
        return
    if v == 3:
        # Weathered, chained watchlights. The glass takes the biome's rim color.
        d.ellipse((27,60,70,71), "#27343a")
        for x, offset in [(38, 3), (57, 0)]:
            d.line((x,62+offset,x,32+offset), "#252e37", 7)
            d.line((x-2,61+offset,x-2,32+offset), "#a68461", 2)
        d.line((32,36,63,31), "#2c3037", 7)
        d.line((32,33,63,28), "#b4966d", 2)
        for y in range(34,47,4):
            d.ellipse((45,y,49,y+5), None, "#98704e")
        d.polygon([(39,47),(47,42),(55,47),(53,59),(41,59)], "#382d2d", "#c8915d")
        d.rectangle((42,48,52,57), edge)
        d.rectangle((46,48,48,57), "#fffbdb")
        halo(im, 47, 50, 30, edge, 155)
        return
    if biome == "burial":
        # Burial marker, split capstone and lichen.
        d.polygon([(32,64),(36,39),(42,32),(56,29),(64,41),(66,65),(51,70)], "#394446", "#172e31")
        d.polygon([(32,64),(36,39),(42,32),(56,29),(57,62),(44,68)], "#79857a")
        d.line([(36,59),(38,39),(43,34),(55,31)], "#b6bca1", 2)
        d.line([(46,43),(40,49),(46,55),(52,49),(46,43)], "#303e3c", 2)
        d.line((46,41,46,60), edge)
        sprig(d, 37, 68, accent, edge, rnd)
        sprig(d, 58, 67, accent, edge, rnd)
    elif biome == "mine":
        for x, dy in [(27, 1), (65, -1)]:
            d.rectangle((x,35,x+8,63), "#643f2e", "#301f20")
            d.line((x+2,37,x+2,61), "#ab7851", 2)
            d.line((x+3,53,x+dy*13,39), "#905838", 4)
        d.rectangle((22,30,77,39), "#805332", "#392729")
        d.line((24,31,75,31), "#c69a6b", 2)
        d.line((49,39,49,50), "#222127", 2)
        d.rectangle((44,49,54,61), "#ffb647", "#593927", 2)
        d.rectangle((48,52,50,58), "#fff4bd")
        halo(im, 49, 55, 31, edge, 138)
    elif biome in {"frozen", "supernatural"}:
        for x, y, h in [(31,62,26), (51,65,43), (62,70,18), (41,71,16)]:
            crystal(d, x, y, h + rnd.randint(-7, 6), accent, edge)
        if biome == "supernatural":
            d.arc((27,14,75,58), 165, 375, edge, 2)
            d.line((47, 13, 47, 4), edge)
    elif biome == "flooded":
        for x in [32, 40, 61, 66]:
            y = rnd.randint(26, 40)
            d.line((x, y, x+4, 64), "#83a065", 2)
            d.line((x, y, x+1, y+9), "#ae7b52", 4)
    elif biome == "roots":
        for x, s in [(50, 1), (42, -1)]:
            bough = [(x-24*s,80), (x,62), (x+7*s,42), (x-14*s,34), (x-21*s,20)]
            d.line(bough, "#2c3025", 10, joint="curve")
            d.line(bough, "#87593b", 7, joint="curve")
            d.line(bough, "#bb8961", 2, joint="curve")
            for bx, by in bough[2:]:
                sprig(d, bx, by, accent, edge, rnd)
    elif biome == "workshop":
        cog(d, 42, 50, 20, accent, edge)
        cog(d, 66, 61, 10, accent, edge)
    elif biome in {"haunted", "citadel"}:
        d.line((31, 67, 31, 14), "#443932", 5)
        d.line((29, 64, 29, 12), "#dbb370", 2)
        d.polygon([(33,18), (54,21), (76,15), (67,29), (75,45), (50,49), (33,45)], accent, "#273348")
        d.line([(34,21), (54,24), (72,19)], edge)
        d.line([(34,42), (50,46), (72,43)], edge)
        d.line([(52,27),(46,34),(52,42),(58,34),(52,27)], edge, 2)
        d.ellipse((28,10,34,16), "#edc27b")
    elif biome == "fungal":
        for x, y, w in [(42,42,16),(58,54,12),(29,60,9),(49,65,6)]:
            d.line((x,y+2,x+2,y+w+3), "#c2ceb2", 4)
            d.ellipse((x-w,y-w//2,x+w,y+4), "#173652", "#16272c")
            d.pieslice((x-w,y-w+3,x+w,y+w-3),180,358,accent, edge)
            d.line((x-w+2, y+1, x+w-3, y+1), edge, 2)
            d.point((x-3, y-4), edge)
        halo(im, 46, 54, 33, edge, 72)
    elif biome == "volcanic":
        for x in [20, 44, 61]:
            d.line([(x,68),(x+7,77),(x,89),(x+3,102)], accent, 3)
            d.line([(x,68),(x+7,77),(x,89)], edge)
            crystal(d, x, 67, rnd.randint(15,35), (74,54,57), accent)
        halo(im, 45, 69, 37, (255,95,24), 130)
    elif biome == "observatory":
        d.line((48,66,48,33), "#805837", 5)
        d.ellipse((25,12,71,58), None, accent, 3)
        d.ellipse((39,12,57,58), None, edge, 2)
        d.ellipse((21,27,75,43), None, accent, 2)
        d.ellipse((42,29,54,41), edge, "#805426")
        d.line((36,53,61,15), edge)
        halo(im, 48, 35, 20, edge, 128)


def terrain(theme, rng_for):
    biome = theme["biome"]
    base, stone, accent, edge = map(ImageColor.getrgb, ("#"+c for c in PALETTES[biome]))
    floors, walls = empty(384, 48), empty(576, 136)
    for v in range(4):
        rnd = rng_for(f"{biome}:paving:{v}")
        tile = empty(96, 48)
        flagstones(tile, 24, base, accent, rnd)
        d = ImageDraw.Draw(tile)
        if v == 2:
            # Eroded sigil inlay rather than a raised prop.
            d.line([(26,24),(48,13),(70,24),(48,35),(26,24)], tint(base, -22))
            if biome in {"workshop", "observatory", "supernatural"}:
                d.ellipse((37,18,59,29), None, tint(base, 16))
                d.line((44,29,52,18), accent)
            elif biome in {"mine", "citadel", "haunted"}:
                for x in [42,48,54]:
                    d.line((x-5,25,x+5,20), tint(base, 18))
                    d.line((x-5,26,x+5,21), tint(base, -22))
            else:
                d.line([(38,23),(48,28),(58,23),(48,18),(38,23)], tint(base, 22))
                d.line((48,17,48,30), tint(accent, -15))
        if v == 3:
            d.line([(35,8),(39,13),(36,16),(50,23),(50,28),(67,32)], tint(base, -34))
        floors.alpha_composite(patina(tile, rnd), (v*96, 0))
    for v in range(6):
        rnd = rng_for(f"{biome}:wall:{v}")
        wall = empty(96, 136)
        center = 64 if v < 4 else 100
        masonry(wall, center, stone, rnd)
        flagstones(wall, center, tint(base, -18), accent, rnd)
        if v < 4:
            crest(wall, biome, v, accent, edge, rnd)
        else:
            # Brass-edged course on the near side: distinct from a walkable tile.
            d = ImageDraw.Draw(wall)
            d.line([(2,100), (48,77), (93,100)], tint(stone, -28), 5)
            d.line([(2,100), (48,77), (93,100)], tint(accent, 9))
        walls.alpha_composite(patina(wall, rnd), (v*96, 0))
    return floors, walls


def crossings(rng_for):
    """Four moving water frames, two ice facets, two bridge axes, stairs."""
    sheet = empty(9*96, 48)
    for v in range(9):
        tile = empty(96, 48)
        d = ImageDraw.Draw(tile)
        rnd = rng_for("crossing:" + str(max(3, v)))
        shape = diamond(48, 24, 48)
        if v < 4:
            d.polygon(shape, "#245264", "#213c4c")
            for i in range(26):
                x, y = rnd.randint(12, 82), rnd.randint(3, 44)
                if abs(x-48) + 2*abs(y-24) > 34:
                    continue
                dx = [0, 2, 0, -2][(v+i)%4]
                d.line((x-4+dx, y, x+5+dx, y), ["#326779", "#368290", "#649b9d"][i%3])
                d.line((x-6+dx, y+2, x-1+dx, y+2), "#193d51")
            d.arc((24-v*2, 15-v, 52+v*2, 29+v), 40, 180, "#78afb4" if v != 3 else "#428692")
        elif v < 6:
            d.polygon(shape, "#79a6bd", "#374c66")
            d.polygon([(4,24),(48,2),(84,21),(40,18)], "#a2cad1")
            d.polygon([(20,31),(56,21),(76,30),(51,38)], "#6996ac")
            d.line([(64,8),(50,24),(24,36)], "#c7efed", 2)
            d.line([(50,24),(63,29),(76,28)], "#c6e9e1")
            d.line((28,22,50,11), "#c2e0de")
            if v == 5:
                tile = ImageOps.mirror(tile)
        elif v < 8:
            d.polygon(shape, "#202735", "#1b2032")
            for i in range(0, 48, 8):
                c = rnd.choice(["#8b6444", "#a17649", "#916e53"])
                p = [(48+i,i//2), (55+i,i//2+3), (7+i,i//2+27), (i,i//2+24)]
                d.polygon(p, c, "#493226")
                d.line([p[0],p[-1]], "#c3965d")
                d.line((i+12,i//2+21,i+34,i//2+10), "#644334")
            for dx, dy in [(3,23),(45,2)]:
                d.line((dx,dy,dx+47,dy+23), "#473324", 4)
                d.line((dx,dy-1,dx+47,dy+22), "#ca9161", 2)
                for k in (6, 22, 38):
                    d.ellipse((dx+k-1,dy+k//2-1,dx+k+1,dy+k//2+1), "#3b3436")
            if v == 7:
                tile = ImageOps.mirror(tile)
        else:
            d.polygon(shape, "#322b2c", "#f5d890")
            d.polygon(diamond(48, 24, 41), "#151b25", "#c59b57", 2)
            for i in range(5):
                y, half = 12+i*5, 11+i*3
                d.polygon([(48-half,y), (48+half,y), (50+half,y+4), (46-half,y+4)],
                          (64+i*18,47+i*15,43+i*7))
                d.line((48-half, y,48+half,y), (149+i*23,105+i*25,64+i*19), 2)
            d.line([(39,23),(48,29),(57,23)], "#fff1b1", 2)
        sheet.alpha_composite(patina(tile, rnd, 4), (v*96, 0))
    return sheet


def relic(asset_id, frame):
    """Each interactive site has a distinct silhouette that survives the spent state."""
    im = empty(64, 80)
    d = ImageDraw.Draw(im)
    brass, light, dark = "#a16534", "#ffd681", "#262126"
    d.ellipse((9,61,55,75), (4, 11, 20, 122))
    if asset_id in {"echo", "landmark"}:
        for y, w, c in [(65,20,"#27333d"), (62,20,"#798389"), (58,15,"#434853"), (56,14,"#c8914d")]:
            d.polygon(diamond(32, y, w), c, "#222331")
        if asset_id == "echo":
            for side in [-1, 1]:
                prong = [(32,56),(32,45),(32+side*12,37),(32+side*12,14)]
                d.line(prong, dark, 8, joint="curve")
                d.line(prong, brass, 5, joint="curve")
                d.line(prong, light, 2, joint="curve")
                x = 32+side*12
                d.polygon(diamond(x, 14, 5), light, brass)
            y = 25 + [1,0,-1,0][frame]
            d.polygon([(32,y-11),(39,y),(32,y+11),(25,y)], "#23b3c9", "#ddffff")
            d.polygon([(32,y-10),(32,y+3),(26,y)], "#f6ffff")
            halo(im, 32, y, 29, (65,228,255), 120)
        else:
            d.polygon([(21,55),(18,27),(32,17),(46,27),(43,55),(32,60)], "#596370", "#1d2632", 2)
            d.polygon([(32,20),(44,28),(41,54),(32,57)], "#36404d")
            d.polygon([(16,28),(17,21),(32,9),(47,21),(48,28),(32,23)], "#93918b", "#222632", 2)
            d.line([(17,22),(32,10),(47,22)], light, 2)
            d.ellipse((23,26,41,44), "#41252c", brass, 2)
            d.polygon([(32,27),(37,36),(32,42),(27,36)], "#ffb039", light)
            d.line((32,45,32,54), light, 2)
            halo(im, 32, 35, 27, (255,173,67), 115 + frame*20)
    elif asset_id == "chest":
        d.polygon([(8,44),(24,36),(56,44),(56,61),(39,70),(8,61)], "#905537", dark, 2)
        d.polygon([(39,51),(55,44),(55,60),(39,68)], "#65352b")
        d.polygon([(8,43),(12,35),(23,30),(54,36),(56,44),(39,52)], "#ba7540", dark, 2)
        d.line([(12,36),(39,43),(53,37)], "#edb16a", 2)
        for x in [13, 32]:
            y = 36 + (x-13)//4
            d.line([(x,y+24),(x,y),(x+10,y-5)], "#4b3630", 5)
            d.line([(x,y+24),(x,y),(x+10,y-5)], "#c9914c", 2)
        d.line([(9,46),(39,54),(55,46)], light, 2)
        d.rectangle((19,46,27,55), light, dark)
        d.line((23,49,23,53), dark, 2)
    elif asset_id == "door":
        d.rounded_rectangle((11,7,53,69), 18, "#484650", "#1a1c23", 2)
        d.rectangle((11,31,53,68), "#454753", "#25262e", 2)
        d.rounded_rectangle((16,13,48,64), 15, "#32272d", "#bcb297", 2)
        for x in range(19, 48, 6):
            y = 30 - int(math.sqrt(max(0, 166 - (x-32)**2)))
            d.rectangle((x,y,x+3,63), "#734331")
        for y in (31,54):
            d.rectangle((17,y,47,y+4), "#a28c69", dark)
        d.ellipse((25,34,39,48), light, dark, 2)
        d.line((32,39,32,44), dark, 3)
        d.rectangle((12,61,51,68), "#77747a", dark, 2)
    elif asset_id == "trap":
        d.polygon(diamond(32, 60, 26), "#302236", "#cb6baa", 2)
        for x, y in [(20,61),(40,57),(32,65)]:
            d.polygon([(x-5,y),(x,y-16-frame),(x+5,y)], "#cb6baa", "#562841")
            d.line((x-3,y-2,x,y-14-frame), "#ffdef1")
    return im


def backdrop(rnd):
    """A subdued, independent ruin layer visible only outside the explored map."""
    image = empty(640, 360)
    d = ImageDraw.Draw(image)
    for y in range(360):
        k = max(0, 1-abs(160-y)/170)
        d.line((0,y,639,y),(6+int(12*k), 14+int(23*k), 24+int(25*k)))
    # Cliff silhouettes descend toward the horizon.
    for i, color in enumerate(["#12212d", "#0e1a27", "#09141f"]):
        y = 190 + i*50
        points = [(x,y+rnd.randint(-29,20)) for x in range(0,681,28)]
        d.polygon([(0,360)] + points + [(640,360)], color)
    for x, y, w in [(28,96,28),(592,80,31),(101,167,20),(530,154,15),(170,188,12),(455,178,13)]:
        d.rectangle((x,y,x+w,337), "#08131e")
        d.rectangle((x-5,y-8,x+w+5,y), "#0d1b27")
        d.rectangle((x-3,y,x+w+3,y+2), "#233340")
        d.rectangle((x+w-4,y+3,x+w,y+100), "#11202d")
        for i in range(3):
            d.rectangle((x-1,y-13-i*4,x+w//2+i*3,y-9-i*4), "#08131e")
    for x in (39,118,552,600):
        for y in range(-6,rnd.randint(39,84),7):
            d.ellipse((x,y,x+3,y+8),None,"#070f17")
    for _ in range(175):
        x, y = rnd.randrange(640), rnd.randrange(350)
        d.point((x,y), rnd.choice(["#345059", "#1a343f", "#284449"]))
    return image.filter(ImageFilter.GaussianBlur(1))
