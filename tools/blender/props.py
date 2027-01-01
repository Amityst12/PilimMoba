"""Things that a hero carries and that also fly about on their own (see build_champions.py and build_fx.py)."""
from common import *


def garden_chair(b, M, col, bone=None, mat="leather", fine=1.0):
    """The white plastic chair of every garden: one piece, arms that run down into the front legs, slots in the back.
    It stands on z = 0 and looks along +Y; .56 wide and .88 high."""
    kw = dict(mat=mat, bone=bone, angle=60)
    n = lambda k: max(4, int(round(k * fine)))
    dark = mix(col, BLUE_SHADE, .22)
    shade = lambda p, q: col
    def seat(u, v):
        x, y = (u - .5) * (.44 + .06 * v), -.205 + .445 * v
        return Vector((x, y, .435 - .020 * math.cos((u - .5) * math.pi) * (1 - .4 * v) - .045 * smooth(.86, 1.0, v)))
    b.add(sheet(seat, n(6), n(6), .020), M, shade, **kw)
    b.add(sheet(lambda u, v: Vector(((u - .5) * .48, .236 + .012 * v, .400 - .055 * v - .030 * (2 * u - 1) ** 2 * v)), n(6), 1, .016), M, dark, **kw)
    lean = lambda z: -.205 - .125 * (z - .43) / .45 - .020 * smooth(.6, .9, z)
    arch = [(.215, .44), (.238, .60), (.235, .74), (.175, .852), (0, .885), (-.175, .852), (-.235, .74), (-.238, .60), (-.215, .44)]
    b.add(limb([(x, lean(z), z) for x, z in arch], [.030, .028, .030, .034, .036, .034, .030, .028, .030], n(7), n(20), flat=.55, ref=(0, 1, 0)), M, shade, **kw)
    for i in range(5):
        x = (i - 2) * .074
        top = .862 - 1.1 * x * x
        b.add(limb([(x * .92, lean(.43), .43), (x, lean(.62) - .008, .62), (x * 1.05, lean(top), top)], [.024, .021, .024], 6, n(5), flat=.42, ref=(0, 1, 0)), M, shade, **kw)
    for k in (-1, 1):
        b.add(limb([(.236 * k, lean(.70), .70), (.262 * k, -.14, .668), (.274 * k, .04, .655), (.276 * k, .165, .640), (.272 * k, .232, .560), (.268 * k, .240, .40), (.282 * k, .285, .012)],
                   [.026, .030, .036, .036, .032, .032, .024], n(7), n(20), flat=.60, ref=(k, 0, .4)), M, shade, **kw)
        b.add(limb([(.205 * k, -.19, .44), (.226 * k, -.245, .24), (.246 * k, -.318, .012)], [.036, .032, .024], n(7), n(7), flat=.62, ref=(k, .5, 0)), M, shade, **kw)
    return b


BLUE_SHADE = hexc("#8fa3c4")


def pocket_knife(b, M, bone=None, metal="armor", grip="leather"):
    """A folding knife, open: the grip around the origin, the blade along +Z, the edge towards +X."""
    b.add(plate([(-.022, -.085), (.022, -.085), (.026, .06), (-.022, .065)], .034, .010), M, hexc("#23252e"), grip, bone, angle=50)
    b.add(plate([(-.024, .045), (.026, .045), (.024, .075), (-.022, .078)], .040, .006), M, hexc("#c9a24a"), metal, bone, angle=50)
    b.add(plate([(-.018, .07), (.022, .07), (.030, .15), (.026, .22), (-.014, .30), (-.018, .22)], .012, .004), M, hexc("#dfe8f4"), metal, bone, angle=25)
    for z in (-.055, .025):
        b.add(ball(.007, .020, .007, 8, 5), M @ T(0, 0, z), hexc("#c9a24a"), metal, bone)
    return b
