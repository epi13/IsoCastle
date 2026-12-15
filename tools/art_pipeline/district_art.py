"""Greywake's original timber, slate and bell-iron kit. Native 2:1 isometry."""
from __future__ import annotations

import math
from PIL import Image, ImageDraw, ImageColor

if __package__:
    from . import scenery
else:
    import scenery


# Each cell is grounded at (160, 264). Big props occupy 3×3, small ones 1×1.
SITES = ("inn", "forge", "shop", "cottage", "lodge", "tower", "gate", "market", "produce", "well",
         "boat", "lamp", "pine", "oak", "cart", "crates", "barrels", "pennant", "obelisk", "bell")
INK = "#211e29"
TIMBER = "#533d36"
EDGE = "#a57750"
GOLD = "#efc170"
LAMP = "#ffe8a4"


def rgb(color):
    return ImageColor.getrgb(color) if isinstance(color, str) else color


def tint(color, offset):
    return scenery.tint(rgb(color), offset)


def grounds(rnd):
    # Three palettes: verge, street. Use curb stones on every path corner,
    # scattered garden cover elsewhere, rather than a dungeon recolour.
    atlas = Image.new("RGBA", (384, 288))
    for row, base in enumerate(("#647a54", "#ac8c69", "#9caeb7", "#70869a", "#3d5264", "#80516a")):
        for frame in range(4):
            tile = Image.new("RGBA", (96, 48))
            d = ImageDraw.Draw(tile)
            if row % 2:
                scenery.flagstones(tile, 24, rgb(base), rgb("#ebcf8f"), rnd)
                if row == 5:
                    for x, y in [(16, 24), (80, 24)]:
                        d.polygon(scenery.diamond(x, y, 6), "#bc9461", "#745269")
                    d.polygon(scenery.diamond(48, 24, 21), None, "#b28e70")
                    d.polygon(scenery.diamond(48, 24, 9), "#61465d", "#b28e70")
            else:
                d.polygon(scenery.diamond(48, 24, 48), base)
                for n in range(108):
                    u, v = rnd.randrange(4, 44), rnd.randrange(4, 44)
                    x, y = 48 + u - v, (u + v) // 2
                    d.line((x - 1, y, x + 3, y - 2), tint(base, rnd.randint(-15, 16)), rnd.choice([1, 1, 2]))
                    if n % 16 == 0 and row == 0:
                        d.line((x, y, x + 1, y - 4), "#334a39")
                        d.line((x, y, x - 1, y - 3), "#94a864")
                        if n % 32 == 0:
                            d.point((x + 1, y - 4), "#fbdeb1")
                    if row == 2 and n % 12 == 0:
                        d.ellipse((x - 3, y - 2, x + 3, y), "#a9c6d4")
            atlas.alpha_composite(scenery.patina(tile, rnd, 5), (96 * frame, 48 * row))
    return atlas


def site_sheet(rnd):
    atlas = Image.new("RGBA", (1280, 1760))
    for index, kind in enumerate(SITES):
        tile = Image.new("RGBA", (320, 352))
        if index < 7:
            _architecture(tile, kind, rnd)
        else:
            _street(tile, kind, rnd)
        assert all(a > 0 for a in tile.getbbox()[:2]) and tile.getbbox()[2] < 320 and tile.getbbox()[3] < 352, kind
        atlas.alpha_composite(scenery.patina(tile, rnd, 6), ((index % 4) * 320, (index // 4) * 352))
    return atlas


def pt(x, y, z):
    return round(160 + x - y), round(264 + (x + y) * .5 - z)


def _architecture(tile, kind, rnd):
    d = ImageDraw.Draw(tile)
    tower = kind in ("tower", "gate")
    wall, roof, trim = {
        "inn": ("#d2aa74", "#a34d39", "#c59954"),
        "cottage": ("#af9868", "#527775", "#74949a"),
        "shop": ("#d7b782", "#546986", "#a97c42"),
        "forge": ("#8e7560", "#73594d", "#cb693b"),
        "lodge": ("#988684", "#7b9fb7", "#cddde5"),
        "tower": ("#76869c", "#434b6a", "#c9a968"),
        "gate": ("#8993a1", "#414e6c", "#e0bc76"),
    }[kind]
    h = {"tower": 155, "gate": 128, "inn": 95, "shop": 90}.get(kind, 78)
    b = 52 if kind == "tower" else 66
    # The footing, aligned with neighbouring projected diamonds.
    d.polygon(scenery.diamond(160, 266, b * 2 + 9), (18, 26, 31, 136))
    for side in (-1, 1):
        def point(u, z):
            return pt(u, b, z) if side == -1 else pt(b, -u, z)

        def poly(uvs, fill, outline=None):
            d.polygon([point(*pair) for pair in uvs], fill, outline)

        def rect(left, bottom, right, top, fill, stroke=None):
            poly([(left, bottom), (left, top), (right, top), (right, bottom)], fill, stroke)

        def rule(u1, z1, u2, z2, fill, w=1):
            d.line([point(u1, z1), point(u2, z2)], fill, w)

        shade = 0 if side == -1 else -31
        rect(-b, 0, b, h, tint(wall, shade), INK)
        # Staggered mortar, beveled courses, alternating bond.
        for j, z in enumerate(range(1, h if tower or kind == "forge" else 21, 10)):
            for u in range(-b - 11 * (j % 2), b, 22):
                a, c = max(-b, u), min(b, u + 21)
                rect(a, z, c, z + 9, tint(wall, shade - 23 + rnd.randrange(-15, 8)))
                rule(a, z + 9, c, z + 9, tint(wall, shade + 9))
        if not tower:
            for u in (-b + 2, -22, 22, b - 2):
                rule(u, 2, u, h, TIMBER, 6)
                rule(u + 2, 3, u + 2, h, EDGE)
            for u in (-b + 3, 22):
                rule(u, 23, u + 39, h - 3, TIMBER, 4)
                rule(u, h - 4, u + 39, 22, TIMBER, 4)
            for z in (19, h - 7):
                rule(-b, z, b, z, TIMBER, 6)
                rule(-b, z + 3, b, z + 3, EDGE, 2)
        if side == 1 and kind != "tower":
            r = 33 if kind == "gate" else 19
            arc = [(math.cos(i * math.pi / 12) * r, 42 + math.sin(i * math.pi / 12) * r) for i in range(13)]
            poly([(-r, 0), (r, 0)] + arc, tint(TIMBER, -21) if kind != "gate" else "#162131", INK)
            for u in range(-r + 3, r, 6):
                top = 40 + math.sqrt(r ** 2 - u ** 2)
                if kind == "gate":
                    rule(u, top, u, top - rnd.randint(5, 12), trim, 2)
                else:
                    rule(u, 1, u, top, "#805339", 4)
            for n in range(12):
                d.line([point(*arc[n]), point(*arc[n + 1])], trim, 4)
            if kind != "gate":
                for z in (9, 34):
                    rule(-r, z, r, z, INK, 3)
                rule(-r + 6, 25, -r + 6, 23, GOLD, 4)
            for sign in (-1, 1):
                rule(r * sign, 0, r * sign, 41, trim, 4)
        for u in ((-39, 39) if not tower else (-b + 17, b - 17)):
            for z in ([34, 96] if tower else [31]):
                r = 5 if tower else 10
                rect(u - r - 3, z - 4, u + r + 3, z + 27, TIMBER, INK)
                rect(u - r, z, u + r, z + 23, "#f69e46")
                rect(u - r + 1, z + 2, u + r - 2, z + 20, LAMP if not tower else "#f5c079")
                rule(u, z - 2, u, z + 25, TIMBER, 2)
                rule(u - r, z + 10, u + r, z + 10, TIMBER, 2)
                rule(u - r - 4, z - 3, u + r + 4, z - 3, trim, 3)
        if tower:
            for z in (15, h - 21, h - 4):
                rule(-b, z, b, z, "#384153", 7)
                rule(-b, z + 3, b, z + 3, "#b6b9b6", 2)
            poly([(-14, h - 6), (14, h - 6), (14, h - 62), (0, h - 76), (-14, h - 62)], "#933a47", INK)
            poly([(-8, h - 34), (0, h - 22), (8, h - 34), (0, h - 49)], trim, INK)
            rule(-14, h - 9, 14, h - 9, trim, 4)
        elif side == -1:
            poly([(-b, h), (0, h + 53), (b, h)], tint(wall, shade - 9), TIMBER)
            rule(0, h, 0, h + 50, TIMBER, 6)
            rule(-34, h, 0, h + 41, TIMBER, 4)
            rule(34, h, 0, h + 41, TIMBER, 4)
            center = point(0, h + 13)
            a, c = center
            d.ellipse((a - 10, c - 11, a + 10, c + 11), TIMBER, INK)
            d.ellipse((a - 6, c - 7, a + 6, c + 7), LAMP)
            d.line((a - 6, c, a + 6, c), TIMBER, 2)
            d.line((a, c - 7, a, c + 7), TIMBER, 2)
    if tower:
        top = pt(0, 0, h)
        d.polygon(scenery.diamond(top[0], top[1], b * 2 + 2), "#44516a", INK)
        d.polygon(scenery.diamond(top[0], top[1], b * 2 - 16), "#28354b", trim)
        for side in (-1, 1):
            for u in range(-b, b, 25):
                x, y = pt(b, u + 8, h) if side == 1 else pt(u + 8, b, h)
                d.polygon([(x-8,y-12),(x,y-16),(x+8,y-12),(x+8,y),(x,y+4),(x-8,y)], wall, INK)
                d.polygon(scenery.diamond(x, y-12, 8), "#a7b2bc", "#3a4051")
        y = top[1] - 83
        d.line((160, y, 160, top[1] - 2), GOLD, 3)
        d.polygon([(161,y+2),(185,y+5),(208,y+1),(198,y+12),(211,y+25),(181,y+27),(161,y+22)], "#a54550", INK)
        d.line((173,y+4,173,y+24), trim, 3)
        d.ellipse((157,y-4,163,y+2), GOLD)
    else:
        # A pitched, overhanging roof, tiled by hand in isometric space.
        def shingle(u, v):
            return pt(u, v, h + 59 - abs(u) * .9)
        for side in (-1, 1):
            for j in range(8):
                a = j * 9 * side
                c = (j * 9 + 9) * side
                for k in range(-73 - 9 * (j % 2), 73, 18):
                    l, r = max(-73, k), min(73, k + 18)
                    col = tint(roof, (12 if side == -1 else -11) + rnd.randint(-11, 12))
                    d.polygon([shingle(a,l),shingle(c,l),shingle(c,r),shingle(a,r)], col, tint(col,-19))
                    d.line([shingle(c,l),shingle(c,r)], tint(col, 16))
            d.line([shingle(0,73),shingle(side*72,73)], TIMBER, 7)
            d.line([shingle(0,73),shingle(side*72,73)], trim, 3)
        d.line([shingle(0,-73),shingle(0,73)], TIMBER, 6)
        d.line([shingle(0,-73),shingle(0,73)], trim, 3)
        a, c = shingle(17, -24)
        d.rectangle((a - 11,c - 48,a + 11,c + 2), "#6f5751", INK)
        for z in range(0, 41, 9):
            d.line((a - 10,c - z,a + 10,c - z), "#9d8270", 2)
        d.rectangle((a - 14,c - 48,a + 14,c - 40), "#b99a7a", TIMBER, 2)
        if kind == "forge":
            # Banked coals and a cast-iron brazier beneath the forge window.
            d.ellipse((65,253,113,275), "#392937", "#170f18", 3)
            d.ellipse((69,251,109,267), "#df5531", "#f1a847", 2)
            for _ in range(13):
                x = rnd.randint(75, 101)
                y = rnd.randint(255, 264)
                d.polygon([(x-3,y),(x+1,y-rnd.randint(7,22)),(x+4,y)], rnd.choice(["#ffb642","#ffe8a4"]))
        elif kind in ("shop", "inn"):
            # Lantern sign on a projecting wrought-iron bracket.
            d.line((148,255,148,224,107,231), INK, 4)
            d.line((113,232,113,246), INK, 2)
            d.polygon([(95,244),(112,237),(130,244),(130,270),(112,277),(95,270)], "#294b55" if kind == "inn" else "#785142", GOLD, 2)
            if kind == "inn":
                d.rectangle((104,250,116,264), GOLD)
                d.arc((113,251,123,261), -90,90,GOLD,2)
                d.line((104,249,116,249), LAMP, 3)
            else:
                d.polygon(scenery.diamond(112,257,11), GOLD, INK)
                d.line((112,247,112,266), LAMP, 2)


def _street(tile, kind, rnd):
    d = ImageDraw.Draw(tile)
    d.ellipse((120,248,200,282), (22,23,32,100))
    if kind in ("market", "produce"):
        accent = "#a64441" if kind == "market" else "#227679"
        for dx in (-46, 46):
            d.line((160+dx,195,160+dx,264), TIMBER, 5)
            d.line((159+dx,195,159+dx,264), EDGE, 2)
        for i in range(8):
            a = 100 + i * 15
            color = accent if i % 2 == 0 else "#f6dba4"
            d.polygon([(a+20,175),(a+35,175),(a+15,204),(a,204)], color, tint(color,-47))
            d.rounded_rectangle((a,203,a+15,214), 4, tint(color,-12), TIMBER)
        d.polygon([(106,234),(207,234),(216,247),(207,275),(115,275)], "#715035", TIMBER)
        for x in range(111,207,10):
            d.line((x+5,248,x+8,274), EDGE, 3)
            for y in (233,241):
                d.ellipse((x,y-3,x+9,y+5), rnd.choice(["#d55434","#d29741","#91aa59"]), TIMBER)
        d.line((109,248,215,248), GOLD, 3)
    elif kind in ("lamp", "pennant"):
        d.polygon([(149,264),(157,249),(164,249),(171,264),(160,270)], "#525661", INK)
        d.line((160,256,160,168 if kind == "lamp" else 147), TIMBER, 5)
        d.line((158,256,158,168 if kind == "lamp" else 147), EDGE, 2)
        if kind == "pennant":
            d.polygon([(161,149),(192,152),(207,149),(196,166),(207,181),(182,185),(161,181)], "#8d3640", GOLD, 2)
            d.polygon([(169,168),(177,158),(185,168),(177,177)], GOLD)
        else:
            d.line((156,176,184,171,184,181), INK, 4)
            d.polygon([(172,187),(184,177),(196,187),(191,208),(177,208)], "#473a35", INK, 2)
            d.polygon([(176,188),(192,188),(189,203),(179,203)], LAMP, "#e09c48", 2)
            d.line((184,188,184,203), EDGE, 2)
            scenery.halo(tile,184,194,39,(253,183,68),113)
    elif kind in ("pine","oak"):
        d.line((159,265,159,178),TIMBER,14)
        d.line((155,263,155,179),EDGE,3)
        if kind == "oak":
            for y in (211,178):
                for s in (-1,1):
                    d.line((160,y,160+s*35,y-30), TIMBER, 6)
            for n in range(180):
                x = rnd.randint(104,216)
                y = int(160 + rnd.randint(-35,30) + abs(x-160) * .36)
                r = rnd.randint(6,18)
                color = tint("#ad713d", rnd.randint(-32,31) - (y-154) * .25)
                d.ellipse((x-r,y-r,x+r,y+r),color,tint(color,-15))
                d.arc((x-r,y-r,x+r,y+r),190,285,tint(color,34),3)
        else:
            for j in range(6):
                y = 222 - j * 16
                w = 53 - j * 6
                d.polygon([(160-w,y),(159,y-52),(160+w,y),(160,y+8)], tint("#25534d",j*3), "#213a3a")
                for x in range(160-w+3,159+w,6):
                    y1 = y + rnd.randint(-7,6)
                    d.line((x,y1,x+round((160-x)*.4),y1-15), tint("#628774",rnd.randint(-16,16)),3)
    elif kind == "boat":
        d.polygon([(91,271),(117,244),(195,241),(235,254),(203,273),(135,283)], "#85553b", TIMBER, 4)
        d.polygon([(101,268),(124,248),(194,245),(225,253),(191,268),(136,277)], "#3f3130", EDGE, 2)
        for x in [130,160,190]:
            d.line((x,248,x+7,268), "#b88e61", 6)
        d.line((128,226,186,284),GOLD,3)
        d.ellipse((178,279,196,296),EDGE,TIMBER,2)
    elif kind in ("well", "obelisk", "bell"):
        for i in range(3):
            d.ellipse((117+i*4,249-7*i,203-i*4,282-7*i), tint("#526273",i*12), INK,2)
        if kind == "well":
            d.ellipse((132,240,188,261), "#2a4b5e", INK)
            for dx in (-27,27):
                d.line((160+dx,249,160+dx,189),TIMBER,5)
            d.line((133,206,187,206), EDGE, 6)
            d.line((160,206,160,246), GOLD,2)
            d.polygon([(112,195),(163,166),(205,195),(167,200)],"#814735",TIMBER,3)
        elif kind == "bell":
            d.polygon([(122,224),(135,211),(139,180),(149,168),(170,168),(181,180),(185,211),(199,224)],"#d39c54",TIMBER,3)
            d.ellipse((122,214,199,233), "#705038", GOLD, 3)
            d.ellipse((154,217,166,237), GOLD, TIMBER)
            d.line((145,179,143,207,137,214),LAMP,5)
        else:
            d.polygon([(141,245),(149,185),(171,185),(179,245),(160,256)], "#6b7786", INK, 3)
            d.polygon([(160,190),(171,185),(179,245),(160,256)], "#3d4862", INK)
            d.polygon([(132,171),(188,171),(178,193),(144,193)], "#714536",GOLD,2)
            d.ellipse((132,160,188,180),"#182132",GOLD,2)
    else:
        for offset in (-17,15):
            x, y = 160+offset, 260+offset//3
            if kind == "barrels":
                d.ellipse((x-17,y-13,x+17,y+4),TIMBER,INK)
                d.rectangle((x-17,y-46,x+17,y-3), EDGE,INK)
                for n in (9,35):
                    d.line((x-16,y-n,x+16,y-n), "#494959",4)
                d.ellipse((x-17,y-54,x+17,y-39), "#ac8157", TIMBER,2)
            else:
                d.rectangle((x-20,y-35,x+16,y), "#825b3b", TIMBER,2)
                for sign in (-1,1):
                    d.line((x-18,y-18-sign*14,x+14,y-18+sign*14), "#ac8253",4)
        if kind == "cart":
            for x in (134,190):
                d.ellipse((x-14,245,x+14,273), TIMBER,INK,2)
                d.ellipse((x-10,249,x+10,269), "#7d5537",EDGE,2)
                d.line((x-9,259,x+9,259),INK,2)
                d.line((x,250,x,268),INK,2)
