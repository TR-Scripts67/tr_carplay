"""
Builds the boombox from code, exports it for the game and renders previews. Run from anywhere:

    blender -b --python props/boombox/build.py                          (export + previews)
    blender -b --python props/boombox/build.py -- --no-export           (previews only)
    blender -b --python props/boombox/build.py -- --no-render           (export only)
    blender -b --python props/boombox/build.py -- --no-export --only=front,top   (only these previews)

Writes stream/boombox/tr_bb_boombox.ydr + tr_carradio_boombox.ytyp, props/boombox/preview/*.png and the item's
install/images/boombox.png.

Two 16 cm woofers with a tweeter over each, the radio's own screen between them in black glass, keys and knobs under it,
a bent tube handle and a folded antenna on top; bass ports, battery door and sockets on the back; a ribbed rubber pad on
each end, where the hand holds it on the shoulder (anim.py).

All in metres, +Z up, its front at -Y, +X to the right of who looks at it. Origin in the middle of its underside, at the
bottom of its feet.
"""

import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / 'tr_minigames' / 'props'))
sys.path.insert(0, str(HERE.parent))
import kit  # noqa: E402
import surface  # noqa: E402
from kit import cube, cut, cylinder, material, model, place, profile, rounded_rect, text, tube  # noqa: E402

kit.init('tr_bb_', __file__, 'tr_carradio_boombox')
from parts import finished, lathe, picture, slab, srgb, stacked, svg_outlines, untangled  # noqa: E402

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ONLY = next((a.split('=', 1)[1].split(',') for a in ARGS if a.startswith('--only=')), None)
LOGO_SVG = HERE.parents[2] / 'dev' / 'ui-kit' / 'assets' / 'tr-logo.svg'
NAME = 'tr_bb_boombox'
DYNAMIC = 131072 + 536870912        # a script moves it, and it is lit for where it stands

# ---------------------------------------------------------------------------------------------
# Sizes. The front's own space: the middle of the body at 0, x to the right, y up, z out of the front.
# ---------------------------------------------------------------------------------------------

W, H, D, R = 0.600, 0.270, 0.142, 0.032
ROUND = 0.011                           # the body's edges, front and back
FEET = 0.007
FRONT = D / 2
PANEL_W, PANEL_H, PANEL_R = W - 0.026, H - 0.026, R - 0.013
PANEL_Z = FRONT - 0.0030                # the metal front, sunk into the body
SEAM = 0.012                            # where its two halves meet

WOOFER, WOOFER_R = (0.193, -0.028), 0.088
TWEETER, TWEETER_R = (0.193, 0.0905), 0.0205
AW, AH = 0.160, 0.160 * 38 / 62         # the picture, in the shape of the radio's window (62 x 38 rem)
PIC_R, BEZEL = 1.75 / 62 * AW, 0.0050
GW, GH, GLASS_R = AW + 2 * BEZEL, AH + 2 * BEZEL, PIC_R + BEZEL
SCREEN_Y = 0.0620
KEYS_Y, KNOBS_Y = -0.0165, -0.0720
PAD = (0.104, 0.176)                    # the rubber on the ends: deep, high

HANDLE_X, HANDLE_H, HANDLE_R = 0.225, 0.066, 0.0075
TOP = H + FEET

# The model's space from the front's.
TO_MODEL = Matrix.Translation((0.0, 0.0, H / 2 + FEET)) @ Matrix.Rotation(math.radians(90), 4, 'X')


# ---------------------------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------------------------

def even_brushed(size, rng, color):
    """A new metal front: fine even brushing along it, no wear."""
    lines, fine = surface.streaks(size, rng, along=1, stretch=40), surface.streaks(size, rng, along=1, stretch=12)
    return dict(albedo=surface.tint(color, 0.94 + 0.09 * lines + 0.05 * fine), height=lines * 0.5 + fine * 0.4,
                spec=np.clip(0.75 + 0.2 * fine, 0, 1), gloss=np.clip(0.7 + 0.2 * lines, 0, 1), strength=0.28)


def woven(size, rng, color, threads=32):
    """A woofer's woven cone: flat strands two over, two under."""
    y, x = np.mgrid[0:size, 0:size] / size * threads
    over = (np.floor(x) + np.floor(y)) % 4 < 2
    across, along = np.where(over, y % 1, x % 1), np.where(over, x % 1, y % 1)
    strand = np.sin(np.pi * across) ** 0.6
    fibres = np.where(over, surface.streaks(size, rng, along=1, stretch=16), surface.streaks(size, rng, along=0, stretch=16))
    return dict(albedo=surface.tint(color, np.where(over, 1.12, 0.82) * (0.55 + 0.45 * strand) * (0.9 + 0.2 * fibres)),
                height=strand * (0.75 + 0.25 * np.sin(np.pi * along)), spec=np.clip(0.35 + 0.5 * strand * np.where(over, 1.0, 0.7), 0, 1),
                gloss=np.clip(0.5 + 0.3 * fibres, 0, 1), strength=1.1)


def soft_plastic(size, rng, color):
    """The body and the rubber: an even fine grain as it came out of the mould, the same all over."""
    f1, _ = surface.worley(size, size // 3, rng)
    grain = surface.smoothstep(0, 0.7, f1)
    return dict(albedo=surface.tint(color, 0.97 + 0.05 * surface.fbm(size, rng, base=8, octaves=2)), height=grain,
                spec=np.clip(0.8 - 0.2 * grain, 0, 1), gloss=np.clip(0.65 - 0.2 * grain, 0, 1), strength=0.30)


surface.RECIPES.update(even_brushed=even_brushed, woven=woven, soft_plastic=soft_plastic)


def glass_picture(w=1024, h=512):
    """The glass with the screen off (bottom row first): the picture a deep grey, the border round it a shade darker."""
    y, x = np.mgrid[0:h, 0:w]
    x, y = (x + 0.5) / w * GW - GW / 2, (y + 0.5) / h * GH - GH / 2
    out = np.hypot(np.maximum(np.abs(x) - (AW / 2 - PIC_R), 0), np.maximum(np.abs(y) - (AH / 2 - PIC_R), 0))
    return np.where((out <= PIC_R)[..., None], srgb((0.0058, 0.0061, 0.0068)), srgb((0.0022, 0.0022, 0.0025)))


# Dark plastics shine as GTA's own black trims do (0.15 / 180 / 0.97): with less gloss they read flat grey in the game.
material('body', (0.020, 0.0205, 0.022), rough=0.48, spec=0.15, gloss=180, fresnel=0.97, surface='soft_plastic', size=256,
         game_tone=0.7)
material('panel', (0.115, 0.118, 0.125), rough=0.36, metal=1.0, spec=0.55, gloss=70, fresnel=0.75, surface='even_brushed',
         size=512, game_tone=0.42)
material('alu', (0.60, 0.61, 0.63), rough=0.24, metal=1.0, spec=0.7, gloss=110, fresnel=0.6, surface='polished_chrome',
         size=256, game_tone=0.28)
material('cone', (0.030, 0.031, 0.034), rough=0.42, spec=0.35, gloss=60, fresnel=0.9, surface='woven', size=512, game_tone=0.9)
material('cap', (0.010, 0.010, 0.011), rough=0.16, spec=0.4, gloss=260, fresnel=0.95, grain=0.0)
material('dome', (0.028, 0.028, 0.030), rough=0.55, spec=0.15, gloss=60, fresnel=0.95, grain=0.03)
material('rubber', (0.0125, 0.0125, 0.0130), rough=0.75, spec=0.08, gloss=30, fresnel=0.97, surface='soft_plastic', size=256,
         bumpiness=1.6)
material('well', (0.004, 0.004, 0.0045), rough=0.85, grain=0.02)
material('glass', (0.004, 0.004, 0.005), rough=0.3, grain=0.0, spec=0.3, gloss=300, fresnel=0.97)
material('front', (1.0, 1.0, 1.0), rough=0.05, spec=0.9, gloss=400, grain=0.0, fresnel=0.97, image=glass_picture())
material('print', (0.62, 0.63, 0.65), rough=0.5, grain=0.0, spec=0.1, gloss=40, game_tone=0.55)
material('key', (0.030, 0.031, 0.033), rough=0.34, spec=0.2, gloss=180, fresnel=0.97, grain=0.02, game_tone=0.8)
material('led', (0.80, 0.86, 1.0), rough=0.3, grain=0.0, emissive=0.35)
material('nickel', (0.50, 0.50, 0.51), rough=0.32, metal=1.0, spec=0.6, gloss=80, fresnel=0.7, grain=0.02, game_tone=0.25)
material('desk', (0.30, 0.29, 0.27), rough=0.55, grain=0.1, streaks=0.3)       # the previews only


# ---------------------------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------------------------

def arc(x0, z0, x1, z1, steps, outward=True):
    """Points of a quarter round from (x0, z0) to (x1, z1), leaving the first point straight along z (or along x)."""
    out = []
    for k in range(1, steps + 1):
        a = math.pi / 2 * k / steps
        s, c = math.sin(a), 1 - math.cos(a)
        out.append((x0 + (x1 - x0) * (c if outward else s), z0 + (z1 - z0) * (s if outward else c)))
    return out


def outline_body(steps, rounds, seam=True):
    """The body: its edges rounded over front and back, a thin groove round it where the halves meet."""
    section = [(ROUND, -D / 2)] + arc(ROUND, -D / 2, 0.0, -D / 2 + ROUND, rounds, outward=False)
    if seam:
        section += [(0.0, SEAM - 0.0005), (0.0011, SEAM - 0.0004), (0.0011, SEAM + 0.0004), (0.0, SEAM + 0.0005)]
    section += [(0.0, D / 2 - ROUND)] + arc(0.0, D / 2 - ROUND, ROUND, D / 2, rounds)
    return stacked([[(x, y, z) for x, y in rounded_rect(W - 2 * i, H - 2 * i, R - i, steps=steps)] for i, z in section],
                   'body', 'body', flat_ends=True)


def hole(at, r, deep, mat='well', z=FRONT, verts=48):
    """What cut() takes out for something round let into the front (or the back, with z = -D/2)."""
    inward = -1 if z > 0 else 1
    return cylinder(r, deep + 0.02, loc=(*at, z + inward * (deep / 2 - 0.01)), mat=mat, verts=verts)


def screw(at, z, r=0.0026, verts=16):
    """A socket head screw standing on z, its hexagon a real hole."""
    head = lathe([(r, 0.0), (r, 0.0011), (r - 0.0004, 0.0015)], 'nickel', verts=verts, name='screw')
    cut(head, cylinder(r * 0.52, 0.004, loc=(0, 0, 0.0023), mat='well', verts=6), line=True)
    return kit.transform(head, Matrix.Translation((*at, z)))


def woofer(x, detail):
    """Trim ring, rubber surround, woven cone and cap, all turned about its middle."""
    n = (72, 36, 16)[detail]
    at, z = (x, WOOFER[1]), PANEL_Z
    r = WOOFER_R
    ring = [(r, z - 0.001), (r, z + 0.0022)] + arc(r, z + 0.0022, r - 0.0016, z + 0.0038, 4) + \
           [(r - 0.0076, z + 0.0038)] + arc(r - 0.0076, z + 0.0038, r - 0.0090, z + 0.0024, 3, outward=False) + \
           [(r - 0.0092, z - 0.0075)]
    roll = [(r - 0.0085 - 0.0145 * (1 - math.cos(a)) / 2, z - 0.0040 + 0.0062 * math.sin(a))
            for a in (math.pi * k / (8, 6, 3)[detail] for k in range((8, 6, 3)[detail] + 1))]
    rim, base = r - 0.0230, 0.0255
    cone = [(rim + (base - rim) * t, z - 0.0042 - 0.0235 * t ** 0.86) for t in (k / (5, 4, 2)[detail] for k in range((5, 4, 2)[detail] + 1))]
    foot = cone[-1][1]
    cap = [(base + 0.0012, foot + 0.0004)] + [(base * math.cos(a), foot + 0.0015 + 0.0105 * math.sin(a))
                                              for a in (math.pi / 2 * k / (6, 4, 2)[detail] for k in range((6, 4, 2)[detail]))] + \
          [(0.0004, foot + 0.0120)]
    parts = [open_lathe(ring, 'alu', at, n), open_lathe(roll, 'rubber', at, n), open_lathe(cone, 'cone', at, n),
             open_lathe(cap, 'cap', at, n)]
    if detail == 0:
        for k in range(6):
            a = math.tau * k / 6 + math.pi / 6
            parts.append(screw((at[0] + (r - 0.0046) * math.cos(a), at[1] + (r - 0.0046) * math.sin(a)), z + 0.0034, r=0.0021, verts=12))
    return parts


def tweeter(x, detail):
    n = (48, 24, 12)[detail]
    at, z, r = (x, TWEETER[1]), PANEL_Z, TWEETER_R
    ring = [(r, z - 0.001), (r, z + 0.0016)] + arc(r, z + 0.0016, r - 0.0010, z + 0.0026, 3) + [(r - 0.0028, z + 0.0026)]
    horn = [(r - 0.0028 - 0.0082 * t, z + 0.0026 - 0.0072 * math.sin(t * math.pi / 2)) for t in (k / 6 for k in range(7))]
    foot = horn[-1][1]
    dome = [(0.0094, foot)] + [(0.0088 * math.cos(a), foot + 0.0006 + 0.0050 * math.sin(a))
                               for a in (math.pi / 2 * k / 6 for k in range(6))] + [(0.0003, foot + 0.0056)]
    return [open_lathe(ring, 'alu', at, n), open_lathe(horn, 'key', at, n), open_lathe(dome, 'dome', at, n)]


def open_lathe(section, mat, at, verts):
    """(r, z) points turned about the axis through `at`: a skin seen from the front, its ends left open."""
    bm = bmesh.new()
    rings = [[bm.verts.new((at[0] + r * math.cos(math.tau * k / verts), at[1] + r * math.sin(math.tau * k / verts), z))
              for k in range(verts)] for r, z in section]
    for a, b in zip(rings, rings[1:]):
        for j in range(verts):
            k = (j + 1) % verts
            bm.faces.new((a[j], a[k], b[k], b[j]))
    mesh = bpy.data.meshes.new(mat)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(kit.M[mat])
    return kit.link(bpy.data.objects.new(mat, mesh))


def knob(at, r, high, detail, mat='alu'):
    """A knob with a grooved side, a smooth turned cap and a line to read it by, pointing up and a little left."""
    n = (int(r * 6400) // 4 * 4, 24, 10)[detail]
    z = PANEL_Z + 0.0006
    if detail:
        return [lathe([(r, z), (r, z + high - 0.001), (r - 0.001, z + high)], mat, at=at, verts=n)]
    side = [r - (0.0008 if k % 4 in (2, 3) else 0.0) for k in range(n)]
    turn = [math.tau * k / n for k in range(n)]

    def ring(z_):
        return [(at[0] + s * math.cos(a), at[1] + s * math.sin(a), z_) for s, a in zip(side, turn)]
    out = [lathe([(r + 0.0022, PANEL_Z - 0.0005), (r + 0.0022, z), (r + 0.0016, z + 0.0005)], 'key', at=at, verts=48),
           stacked([ring(z + 0.0004), ring(z + high - 0.0030)], mat, 'knob'),
           lathe([(r + 0.0002, z + high - 0.0031), (r + 0.0002, z + high - 0.0010), (r - 0.0008, z + high)], mat, at=at, verts=48)]
    line = cube((0.0012, r * 0.52, 0.0012), loc=(0, r * 0.60, 0), mat='well')
    out.append(kit.transform(line, Matrix.Translation((*at, z + high - 0.0004)) @ Matrix.Rotation(math.radians(28), 4, 'Z')))
    return out


def printed(points, z):
    """A printed shape: one face, facing the front."""
    mesh = bpy.data.meshes.new('print')
    mesh.from_pydata([(x, y, z) for x, y in points], [], [tuple(range(len(points)))])
    return kit.paint(kit.link(bpy.data.objects.new('print', mesh)), 'print')


def word(body, size, x, y, z, align='CENTER'):
    return text(body, size, (x, y, z), 'print', align=align, bold=True, depth=0.0)


def ticks(at, r, count, long):
    """The scale round a knob, open at the bottom."""
    out = []
    for k in range(count):
        size = long * (1.5 if k in (0, count // 2, count - 1) else 1.0)
        line = printed([(r, -0.0003), (r + size, -0.0003), (r + size, 0.0003), (r, 0.0003)], PANEL_Z + 0.00015)
        out.append(kit.transform(line, Matrix.Translation((*at, 0)) @ Matrix.Rotation(math.radians(225 - 270 * k / (count - 1)), 4, 'Z')))
    return out


KEY_SIGNS = {       # on the keys, in millimetres
    'previous': [[(2.2, -2.0), (2.2, 2.0), (-1.2, 0.0)], [(-2.2, -2.0), (-1.4, -2.0), (-1.4, 2.0), (-2.2, 2.0)]],
    'play': [[(-1.8, -2.2), (2.2, 0.0), (-1.8, 2.2)]],
    'stop': [[(-1.8, -1.8), (1.8, -1.8), (1.8, 1.8), (-1.8, 1.8)]],
    'next': [[(-2.2, -2.0), (1.2, 0.0), (-2.2, 2.0)], [(1.4, -2.0), (2.2, -2.0), (2.2, 2.0), (1.4, 2.0)]],
    'list': [[(-2.4, y - 0.35), (2.4, y - 0.35), (2.4, y + 0.35), (-2.4, y + 0.35)] for y in (-1.5, 0.0, 1.5)],
}
KEY_W, KEY_H, KEY_GAP = 0.0262, 0.0128, 0.0010


def keys():
    """Five keys side by side in one slot, pressed in at their lower edge as a tape deck's are."""
    out, n = [], len(KEY_SIGNS)
    for i, shapes in enumerate(KEY_SIGNS.values()):
        x = (i - (n - 1) / 2) * (KEY_W + KEY_GAP)
        o = slab(KEY_W, KEY_H, 0.0016, -0.006, 0.0034, (0.0, 0.0), (0.0008, 0.0008), 'key', steps=4, arc=3, name='key')
        lean = Matrix.Translation((x, KEYS_Y, PANEL_Z)) @ Matrix.Rotation(math.radians(-5), 4, 'X')
        out.append(kit.transform(o, lean))
        for points in shapes:
            out.append(kit.transform(printed([(a / 1000, b / 1000) for a, b in points], 0.0035), lean))
    return out


def logo(width, at, z, mat='alu'):
    outlines, w = svg_outlines(LOGO_SVG)
    s = width / w
    out = []
    for pts in outlines:
        out.append(profile([(x * s + at[0], y * s + at[1]) for x, y in untangled(pts)], 0.0008, mat, axis='Z', offset=z))
    return out


# ---------------------------------------------------------------------------------------------
# Front, back, ends
# ---------------------------------------------------------------------------------------------

def front_side():
    parts = []
    shell = outline_body(14, 6)
    cut(shell, slab(PANEL_W + 0.0012, PANEL_H + 0.0012, PANEL_R + 0.0006, PANEL_Z - 0.0016, FRONT + 0.01, (0, 0), (0, 0), 'well'), line=True)
    panel = slab(PANEL_W, PANEL_H, PANEL_R, PANEL_Z - 0.0014, PANEL_Z, (0, 0), (0.0004, 0.0004), 'panel', arc=2)
    slot = ((KEY_W + KEY_GAP) * len(KEY_SIGNS) + 0.0008, KEY_H + 0.0018)
    for x in (-1, 1):
        for obj in (shell, panel):
            cut(obj, hole((x * WOOFER[0], WOOFER[1]), WOOFER_R - 0.004, 0.044, z=PANEL_Z, verts=72), line=True)
            cut(obj, hole((x * TWEETER[0], TWEETER[1]), TWEETER_R - 0.0015, 0.014, z=PANEL_Z), line=True)
    for obj in (shell, panel):
        cut(obj, profile(rounded_rect(*slot, 0.0022, cy=KEYS_Y), 0.030, 'well', axis='Z', offset=PANEL_Z), line=True)
    cut(panel, profile(rounded_rect(GW + 0.0012, GH + 0.0012, GLASS_R + 0.0006, cy=SCREEN_Y, steps=10), 0.01, 'well', axis='Z', offset=PANEL_Z), line=True)
    parts += [shell, panel]

    pane = slab(GW, GH, GLASS_R, PANEL_Z - 0.001, PANEL_Z + 0.0008, (0, 0), (0.0005, 0.0005), 'glass', arc=3, name='glass')
    face = picture(GW - 0.0010, GH - 0.0010, GLASS_R - 0.0005, PANEL_Z + 0.00082, 'front')
    parts += [kit.transform(o, Matrix.Translation((0, SCREEN_Y, 0))) for o in (pane, face)]
    for x in (-1, 1):
        parts += woofer(x * WOOFER[0], 0) + tweeter(x * TWEETER[0], 0)
        parts += [screw((x * (PANEL_W / 2 - 0.0105), y * (PANEL_H / 2 - 0.0105)), PANEL_Z - 0.0002) for y in (-1, 1)]
    parts += keys()

    parts += knob((0.0, KNOBS_Y), 0.0205, 0.0150, 0) + ticks((0.0, KNOBS_Y), 0.0250, 21, 0.0022)
    for x, name in ((-0.058, 'BASS'), (0.058, 'TREBLE')):
        parts += knob((x, KNOBS_Y), 0.0115, 0.0115, 0) + ticks((x, KNOBS_Y), 0.0150, 11, 0.0016)
        parts.append(word(name, 0.0056, x, KNOBS_Y - 0.0225, PANEL_Z + 0.00015))
    parts.append(word('VOLUME', 0.0056, 0.0, KNOBS_Y - 0.0340, PANEL_Z + 0.00015))
    parts += logo(0.036, (-0.2500, 0.0925), PANEL_Z + 0.0003)
    parts.append(word('2 x 60 W', 0.0068, 0.2755, 0.0965, PANEL_Z + 0.00015, align='RIGHT'))
    parts.append(word('BASS REFLEX', 0.0046, 0.2755, 0.0870, PANEL_Z + 0.00015, align='RIGHT'))
    return parts, shell


def turned(obj):
    """Something made to face the front, on the back instead (read from behind)."""
    return kit.transform(obj, Matrix.Rotation(math.pi, 4, 'Y'))


PORT, PORT_R = (0.205, 0.052), 0.0265
DOOR, DOOR_W, DOOR_H = (0.0, -0.066), 0.270, 0.084
SOCKETS, SOCKETS_W, SOCKETS_H = (0.0, 0.066), 0.134, 0.040


def back_side(shell):
    """Made facing the front at z = D/2 and turned round, as the body's back is flat too."""
    z = D / 2
    parts = []

    def cut_back(cutter):
        cut(shell, turned(cutter), line=True)

    for x in (-1, 1):
        at = (x * PORT[0], PORT[1])
        cut_back(hole(at, PORT_R - 0.0005, 0.062, verts=48))
        flare = [(PORT_R + 0.0040, z - 0.0002), (PORT_R + 0.0038, z + 0.0010), (PORT_R + 0.0020, z + 0.0016)] + \
            arc(PORT_R + 0.0020, z + 0.0016, PORT_R - 0.0075, z - 0.0100, 7, outward=False)
        parts.append(open_lathe(flare + [(PORT_R - 0.0078, z - 0.050)], 'key', at, 48))

    cut_back(kit.transform(slab(DOOR_W + 0.0012, DOOR_H + 0.0012, 0.0066, z - 0.0035, z + 0.01, (0, 0), (0, 0), 'well'),
                           Matrix.Translation((*DOOR, 0))))
    door = slab(DOOR_W, DOOR_H, 0.0060, z - 0.0034, z - 0.0002, (0, 0), (0.0006, 0.0006), 'body', steps=6, arc=2, name='door')
    for x in (-1, 1):
        cut(door, profile(rounded_rect(0.026, 0.011, 0.003, cx=x * 0.085, cy=DOOR_H / 2 - 0.0085), 0.004, 'well', axis='Z', offset=z), line=True)
        parts.append(kit.transform(cube((0.018, 0.0046, 0.0024), loc=(x * 0.085, DOOR_H / 2 - 0.0085, z - 0.0010), mat='key', bevel=0.0006),
                                   Matrix.Translation((*DOOR, 0))))
    parts.append(kit.transform(door, Matrix.Translation((*DOOR, 0))))

    cut_back(kit.transform(slab(SOCKETS_W, SOCKETS_H, 0.006, z - 0.0040, z + 0.01, (0, 0), (0, 0), 'key'),
                           Matrix.Translation((*SOCKETS, 0))))
    floor = z - 0.0040
    y = SOCKETS[1] - 0.0045
    for x, name in ((-0.050, 'DC IN'), (-0.022, 'AUX'), (0.010, 'USB'), (0.046, 'ANT')):
        parts.append(word(name, 0.0048, x, y + 0.0155, floor + 0.00015))
    for x, r, rim in ((-0.050, 0.0030, 0.0046), (-0.022, 0.0019, 0.0040)):
        cut_back(hole((x, y), r + 0.0002, 0.012, z=floor, verts=24))
        parts.append(open_lathe([(rim, floor - 0.0002), (rim, floor + 0.0012), (rim - 0.0004, floor + 0.0016), (r + 0.0003, floor + 0.0016), (r, floor - 0.006)],
                                'nickel' if rim < 0.0045 else 'key', (x, y), 24))
    parts.append(cylinder(0.0010, 0.007, loc=(-0.050, y, floor - 0.0035), mat='nickel', verts=10))
    cut_back(profile(rounded_rect(0.0135, 0.0062, 0.0006, cx=0.010, cy=y), 0.020, 'nickel', axis='Z', offset=floor))
    parts.append(cube((0.0118, 0.0021, 0.008), loc=(0.010, y + 0.0011, floor - 0.0052), mat='well'))
    parts.append(open_lathe([(0.0048, floor - 0.0002), (0.0048, floor + 0.0040), (0.0042, floor + 0.0046), (0.0016, floor + 0.0046), (0.0014, floor - 0.0002)],
                            'nickel', (0.046, y), 24))
    parts.append(word('MODEL BB-60   DC 15 V 4 A', 0.0052, 0.0, SOCKETS[1] - 0.0300, z + 0.00015))
    for x in (-1, 1):
        for sy in (-1, 1):
            at = (x * (W / 2 - 0.0200), sy * (H / 2 - 0.0200))
            cut_back(hole(at, 0.0046, 0.0050, verts=24))
            parts.append(screw(at, z - 0.0049, r=0.0034))
    for o in parts:
        turned(o)
    return parts


def end_pads(shell):
    """A sheet of rubber with ribs let into each end."""
    out = []
    for side in (-1, 1):
        to_end = Matrix.Rotation(math.radians(90 * side), 4, 'Y')       # its z out of the end, its x along the depth
        z = W / 2
        cut(shell, kit.transform(slab(PAD[0] + 0.0010, PAD[1] + 0.0010, 0.0125, z - 0.0020, z + 0.01, (0, 0), (0, 0), 'well'), to_end), line=True)
        out.append(kit.transform(slab(PAD[0], PAD[1], 0.0120, z - 0.0022, z + 0.0004, (0, 0), (0.0010, 0.0010), 'rubber', steps=6, arc=3), to_end))
        for k in range(13):
            y = (k - 6) * 0.0120
            rib = slab(PAD[0] - 0.018, 0.0052, 0.0025, 0.0, 0.0016, (0, 0), (0.0010, 0.0010), 'rubber', steps=2, arc=2)
            out.append(kit.transform(rib, to_end @ Matrix.Translation((0.0, y, z + 0.0003))))
    return out


# ---------------------------------------------------------------------------------------------
# The top, in the model's own space
# ---------------------------------------------------------------------------------------------

HANDLE_Y = 0.006
ANTENNA_Y, ANTENNA_R = 0.0475, 0.0034


def handle(detail):
    """A bent tube on two pivots, with a rubber grip in the middle."""
    z, up, bend = TOP + 0.0100, TOP + HANDLE_H, 0.026
    corner = [(HANDLE_X - bend * (1 - math.cos(a)), up - bend * (1 - math.sin(a)))
              for a in (math.pi / 2 * k / (9, 4, 2)[detail] for k in range((9, 4, 2)[detail] + 1))]
    half = [(HANDLE_X, z)] + corner
    path = [(x, HANDLE_Y, h) for x, h in half] + [(-x, HANDLE_Y, h) for x, h in reversed(half)]
    parts = [tube(path, HANDLE_R, 'alu', resolution=(5, 2, 1)[detail])]
    r = HANDLE_R + 0.0052
    along = Matrix.Translation((0.0, HANDLE_Y, up)) @ Matrix.Rotation(math.radians(90), 4, 'Y')
    half_grip = 0.094
    if detail:
        section = [(r - 0.002, -half_grip), (r, -half_grip + 0.003), (r, half_grip - 0.003), (r - 0.002, half_grip)]
    else:
        section = [(HANDLE_R + 0.0004, -half_grip), (r - 0.0014, -half_grip), (r, -half_grip + 0.0020)]
        for k in range(15):
            at = (k - 7) * 0.0110
            section += [(r, at - 0.0030), (r - 0.0012, at - 0.0022), (r - 0.0012, at + 0.0022), (r, at + 0.0030)]
        section += [(r, half_grip - 0.0020), (r - 0.0014, half_grip), (HANDLE_R + 0.0004, half_grip)]
    parts.append(kit.transform(lathe(section, 'rubber', verts=(24, 14, 8)[detail], name='grip'), along))
    for side in (-1, 1):
        foot = slab(0.044, 0.034, 0.012, 0.0, 0.0042, (0, 0), (0.0018, 0.0018), 'key', steps=(6, 3, 2)[detail], arc=(3, 2, 1)[detail])
        parts.append(kit.transform(foot, Matrix.Translation((side * HANDLE_X, HANDLE_Y, TOP - 0.0002))))
        if detail < 2:
            block = slab(0.0230, 0.0150, 0.0070, 0.0, 0.0150, (0, 0), (0.0030, 0.0030), 'key', steps=5, arc=4)
            parts.append(kit.transform(block, Matrix.Translation((side * HANDLE_X, HANDLE_Y, TOP + 0.0035))))
        if detail == 0:
            for y in (-1, 1):
                o = lathe([(0.0040, 0.0), (0.0040, 0.0012), (0.0032, 0.0018)], 'nickel', verts=24)
                cut(o, cylinder(0.0019, 0.004, loc=(0, 0, 0.0028), mat='well', verts=6), line=True)
                parts.append(kit.transform(o, Matrix.Translation((side * HANDLE_X, HANDLE_Y + y * 0.0074, TOP + 0.0112)) @
                                           Matrix.Rotation(math.radians(-90 * y), 4, 'X')))
    return parts


def antenna(detail):
    """Folded down along the back edge, its thinner lengths pushed in, the ball at its end."""
    z = TOP + 0.0052
    x = 0.246
    parts = []
    n = (16, 8, 6)[detail]
    along = Matrix.Translation((x, ANTENNA_Y, z)) @ Matrix.Rotation(math.radians(-90), 4, 'Y')
    at = 0.0
    for r, long in ((ANTENNA_R, 0.205), (0.0027, 0.013), (0.0021, 0.011), (0.0015, 0.009)):
        parts.append(kit.transform(lathe([(r, at), (r, at + long - 0.0003), (r - 0.0003, at + long)], 'alu', verts=n, name='antenna'), along))
        at += long
    if detail < 2:
        tip = [(0.0031 * math.sin(a), at + 0.0026 - 0.0031 * math.cos(a)) for a in (math.pi * (k + 0.5) / 8 for k in range(8))]
        parts.append(kit.transform(lathe(tip, 'alu', verts=n, name='tip'), along))
    parts.append(cylinder(0.0062, 0.0115, loc=(x + 0.0040, ANTENNA_Y, TOP + 0.0050), mat='key', verts=(28, 12, 8)[detail], bevel=0.0010 if detail == 0 else 0))
    if detail == 0:
        clip = cube((0.0100, 0.0110, 0.0080), loc=(x - 0.160, ANTENNA_Y, TOP + 0.0036), mat='key', bevel=0.0012)
        cut(clip, cylinder(ANTENNA_R + 0.0001, 0.03, loc=(x - 0.160, ANTENNA_Y, z), rot=(0, math.radians(90), 0), mat='key', verts=20))
        cut(clip, cube((0.03, 0.0052, 0.010), loc=(x - 0.160, ANTENNA_Y, z + 0.0055), mat='key'))
        parts.append(clip)
    return parts


TOP_KEYS, TOP_KEYS_Y = (0.168, 0.0200), -0.0420


def top_keys(shell):
    """A dark strip in front of the handle: the power key with its light, and four smaller ones."""
    strip = Matrix.Translation((0.0, TOP_KEYS_Y, 0.0))
    cut(shell, kit.transform(slab(TOP_KEYS[0] + 0.0010, TOP_KEYS[1] + 0.0010, 0.0105, TOP - 0.0022, TOP + 0.01, (0, 0), (0, 0), 'well'), strip), line=True)
    parts = [kit.transform(slab(*TOP_KEYS, 0.0100, TOP - 0.0024, TOP - 0.0008, (0, 0), (0.0003, 0.0003), 'glass', steps=8, arc=2), strip)]
    for k, name in enumerate(('POWER', 'SOURCE', 'MIC', 'LIGHT', 'LINK')):
        x = (k - 2) * 0.0320
        parts.append(kit.transform(lathe([(0.0054, TOP - 0.0012), (0.0054, TOP + 0.0006), (0.0046, TOP + 0.0012)], 'alu' if k == 0 else 'key', verts=32),
                                   Matrix.Translation((x, TOP_KEYS_Y + 0.0022, 0.0))))
        parts.append(word(name, 0.0034, x, TOP_KEYS_Y - 0.0066, TOP - 0.00065))
    parts.append(cylinder(0.0009, 0.0008, loc=(-2 * 0.0320 - 0.0092, TOP_KEYS_Y + 0.0022, TOP - 0.0006), mat='led', verts=12))
    return parts


def feet(verts):
    return [lathe([(0.0125, 0.0), (0.0140, 0.0015), (0.0140, FEET + 0.0002)], 'rubber', at=(x * 0.235, y * 0.044), verts=verts, name='foot')
            for x in (-1, 1) for y in (-1, 1)]


# ---------------------------------------------------------------------------------------------
# The models
# ---------------------------------------------------------------------------------------------

def full():
    parts, shell = front_side()
    parts += back_side(shell) + end_pads(shell)
    for o in parts:
        kit.transform(o, TO_MODEL)
    parts += top_keys(shell) + handle(0) + antenna(0) + feet(32)
    return parts


def simpler(detail):
    """What the game draws from further away."""
    body = outline_body((5, 3)[detail - 1], (3, 1)[detail - 1], seam=False)
    z = FRONT + 0.0001
    panel = slab(PANEL_W, PANEL_H, PANEL_R, PANEL_Z - 0.001, z, (0, 0), (0, 0), 'panel', steps=(5, 3)[detail - 1], arc=1)
    face = kit.transform(picture(GW, GH, GLASS_R, z + 0.0004, 'front', steps=(5, 3)[detail - 1]), Matrix.Translation((0, SCREEN_Y, 0)))
    parts = [body, panel, face]
    lift = Matrix.Translation((0, 0, FRONT - PANEL_Z + 0.0004))
    for x in (-1, 1):
        # The holes aren't cut from this far: what lies deep in them is pressed flat in front of the panel.
        for o in woofer(x * WOOFER[0], detail) + (tweeter(x * TWEETER[0], detail)):
            press = Matrix.Translation((0, 0, z + 0.0010)) @ Matrix.Diagonal((1, 1, 0.08, 1)) @ Matrix.Translation((0, 0, -PANEL_Z + 0.028))
            parts.append(kit.transform(o, press))
        if detail == 1:
            parts += [kit.transform(o, lift) for o in knob((x * 0.058, KNOBS_Y), 0.0115, 0.0115, 1)]
    if detail == 1:
        parts += [kit.transform(o, lift) for o in knob((0.0, KNOBS_Y), 0.0205, 0.0150, 1)]
        parts.append(cube(((KEY_W + KEY_GAP) * 5, KEY_H, 0.004), loc=(0.0, KEYS_Y, z + 0.0014), mat='key'))
        parts += [kit.transform(slab(PAD[0], PAD[1], 0.012, W / 2 - 0.001, W / 2 + 0.0016, (0, 0), (0, 0), 'rubber', steps=3, arc=1),
                                Matrix.Rotation(math.radians(90 * side), 4, 'Y')) for side in (-1, 1)]
    for o in parts:
        kit.transform(o, TO_MODEL)
    return parts + handle(detail) + antenna(detail) + (feet(12) if detail == 1 else [])


COLLISION = [((-W / 2, -D / 2, 0.0), (W / 2, D / 2, TOP), 'PLASTIC'),
             ((-HANDLE_X - 0.012, HANDLE_Y - 0.013, TOP), (HANDLE_X + 0.012, HANDLE_Y + 0.013, TOP + HANDLE_H + 0.013), 'PLASTIC')]

model(NAME, finished(full()), collision=COLLISION, lods=[finished(simpler(1)), finished(simpler(2))], flags=DYNAMIC)


# ---------------------------------------------------------------------------------------------
# Previews
# ---------------------------------------------------------------------------------------------

def shot(name, cam, target, lens=50, lights=(), size=(1600, 900), made=None, **kw):
    if not ONLY or any(word in name for word in ONLY):
        setup = made() if made else [place(NAME, Matrix()), cube((3.0, 2.0, 0.03), loc=(0, 0.3, -0.015), mat='desk')]
        kit.render(name, setup, cam, target, lens=lens, lights=lights, size=size, **kw)


if kit.RENDER:
    kit.render_setup(background=(0.30, 0.31, 0.33))
    for look in ('AgX - Punchy', 'Punchy'):
        try:
            kit.scene.view_settings.look = look
            break
        except TypeError:
            pass
    mid = (0.0, 0.0, 0.15)
    ahead = [('AREA', (-0.9, -1.3, 1.5), 55, 1.2, mid), ('AREA', (1.3, -0.6, 0.9), 22, 0.9, mid), ('AREA', (0.2, 1.0, 1.2), 25, 0.8, mid)]
    behind = [('AREA', (0.9, 1.3, 1.5), 55, 1.2, mid), ('AREA', (-1.2, 0.8, 0.8), 22, 0.9, mid)]
    shot('1_front', (-0.46, -1.28, 0.42), (0.0, 0.0, 0.155), lens=52, lights=ahead)
    shot('2_straight', (0.0, -2.2, 0.17), (0.0, 0.0, 0.17), lens=105, lights=ahead)
    shot('3_back', (0.50, 1.22, 0.46), (0.0, 0.0, 0.15), lens=52, lights=behind)
    shot('4_top', (-0.28, -0.62, 0.78), (0.0, 0.0, 0.25), lens=45, lights=ahead)
    shot('5_woofer', (0.06, -0.34, 0.24), (0.185, -0.05, 0.135), lens=42, lights=ahead)
    shot('6_controls', (-0.05, -0.36, 0.20), (0.0, -0.06, 0.125), lens=50, lights=ahead)
    shot('7_end', (0.80, -0.48, 0.30), (0.28, 0.0, 0.14), lens=55, lights=ahead)
    shot('8_sockets', (0.10, 0.42, 0.28), (0.0, 0.06, 0.19), lens=50, lights=behind)

    def far():
        out = []
        for i, o in enumerate([kit.MODELS[NAME]] + kit.LODS[NAME]):
            copy = kit.link(bpy.data.objects.new('lod', o.data))
            copy.location = ((i - 1) * 0.72, 0, 0)
            out.append(copy)
        return out
    shot('9_lods', (0.0, -3.0, 0.5), (0.0, 0.0, 0.17), lens=50, lights=ahead, made=far)
    bright = [(kind, at, 2.2 * power, size, aim) for kind, at, power, size, aim in ahead]
    shot('boombox', (-0.95, -2.35, 0.95), (0.0, 0.0, 0.168), lens=132, lights=bright, size=(512, 512), transparent=True,
         item_icon=True, made=lambda: [place(NAME, Matrix())])

o = kit.MODELS[NAME]
print(f'[boombox] {kit.triangles(o)} triangles, lods {[kit.triangles(x) for x in kit.LODS[NAME]]}, '
      f'size {tuple(round(d * 1000) for d in o.dimensions)} mm')

kit.export(lod_dist=80.0, lod_steps=(5.0, 16.0))
