"""
Builds the radio's dash display from code, exports it for the game and renders previews. Run from anywhere:

    blender -b --python props/display/build.py                                (export + previews)
    blender -b --python props/display/build.py -- --no-export                 (previews only)
    blender -b --python props/display/build.py -- --no-export --only=back,car (only the previews with these in their name)

Writes stream/display/*.ydr + tr_carradio_display.ytyp and props/display/preview/*.png. The shared tools are the TR
Scripts prop kit (tr_minigames/props/kit.py). screen.png is the radio's own page (dev/carplay-web) at twice its size,
only for the previews, as are the cars (tr_carstudio/props/car.py), which have it where the game puts it
(client/dashes.lua).

A 10" screen in the shape of the radio's window, black glass over the whole front of a slim aluminium body, on a ball
joint: its round foot lies flat on a dash of any slope while the screen still faces the seats.

All in metres, +Z up, the user at -Y, +X their right.
  tr_cr_mount        the foot and its neck. Origin under the middle of the foot; the ball's middle is at BALL.
  tr_cr_mount_low    the same reaching forward, for a short dash under a low windscreen: the screen hangs in front of
                     its edge. The ball's middle is at BALL_LOW.
  tr_cr_head         the display, its screen off. Origin in the middle of the ball, so it turns about the joint.
  tr_cr_screen1..4   the picture alone, a hair in front of the head's glass (same origin as the head), each with a
                     texture of its own (named as the model) the game draws a live screen into.
"""

import math
import re
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / 'tr_minigames' / 'props'))
sys.path.insert(0, str(HERE.parents[2] / 'tr_carstudio' / 'props'))
sys.path.insert(0, str(HERE.parent))
import car  # noqa: E402
import kit  # noqa: E402
import surface  # noqa: E402
from kit import cube, cut, material, model, place, profile  # noqa: E402

kit.init('tr_cr_', __file__, 'tr_carradio_display')
from parts import dup, finished, lathe, mesh_object, picture, slab, srgb, stacked, stadium, svg_outlines, untangled  # noqa: E402

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ONLY = next((a.split('=', 1)[1].split(',') for a in ARGS if a.startswith('--only=')), None)
LOGO_SVG = HERE.parents[2] / 'dev' / 'ui-kit' / 'assets' / 'tr-logo.svg'

MOUNT, MOUNT_LOW, HEAD = 'tr_cr_mount', 'tr_cr_mount_low', 'tr_cr_head'
SCREENS = [f'tr_cr_screen{i}' for i in range(1, 5)]


# ---------------------------------------------------------------------------------------------
# Sizes. The head's own space: its back at z 0, the screen facing +Z, +Y up.
# ---------------------------------------------------------------------------------------------

AW, AH = 0.220, 0.220 * 38 / 62     # the picture, in the shape of the radio's window (62 x 38 rem)
PIC_R = 1.75 / 62 * AW              # and its corners
BEZEL, RIM = 0.0050, 0.0010         # black round the picture, aluminium round the glass
GW, GH, GLASS_R = AW + 2 * BEZEL, AH + 2 * BEZEL, PIC_R + BEZEL
W, H, R = GW + 2 * RIM, GH + 2 * RIM, GLASS_R + RIM
T, GLASS_T = 0.0085, 0.0008
BODY_T = T - GLASS_T
BACK_ROUND, FRONT_ROUND, GLASS_ROUND = (0.0075, 0.0048), (0.0003, 0.0003), 0.00035
SENSOR_R = 0.0007                   # the light sensor, in the bezel over the picture
LIVE_LIFT = 0.0002                  # the live screens stand this far in front of the glass

BALL_R, BALL_BACK = 0.0080, 0.0105  # the ball, its middle this far behind the back
SOCKET_R, LIP_R = 0.0200, 0.0118    # the socket on the back: where it leaves it, and round the ball
LOGO_W, LOGO_Y, LOGO_DEEP = 0.034, 0.043, 0.0004
USB, USB_Y = (0.0084, 0.0026), -0.052
KEY_X, KEY_W, KEY_H = W / 2 - 0.034, 0.0150, 0.0018    # the power key, in the top edge

FOOT_R, FOOT_H, PAD = 0.0340, 0.0075, 0.0012
NECK_Y, NECK_R, NECK_END, FILLET = 0.0070, 0.0072, 0.0046, 0.0090
# The sizes dev/tools/carplay/dashes.ps1 and client/screen.lua go by.
BALL, BALL_LOW = Vector((0.0, -0.0150, 0.0840)), Vector((0.0, -0.0800, 0.0300))

# The model's space from the head's own: the middle of the ball to the origin, the screen to -Y, its top to +Z.
TO_MODEL = Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Translation((0.0, 0.0, BALL_BACK))
CABIN = 0.15                        # the ambient light it gets: a car's cabin's own shade


# ---------------------------------------------------------------------------------------------
# The TR logo
# ---------------------------------------------------------------------------------------------

def logo(z0, z1, side_mat=None):
    """The logo as upright prisms, read from behind (the head's -X to the right). side_mat: what lines their walls."""
    outlines, w = svg_outlines(LOGO_SVG)
    s = LOGO_W / w
    bm = bmesh.new()
    for pts in outlines:
        low, high = ([bm.verts.new((-x * s, y * s + LOGO_Y, z)) for x, y in untangled(pts)] for z in (z0, z1))
        bm.faces.new(low[::-1])
        bm.faces.new(high)
        for j in range(len(low)):
            k = (j + 1) % len(low)
            bm.faces.new((low[j], low[k], high[k], high[j])).material_index = 1 if side_mat else 0
    bmesh.ops.triangulate(bm, faces=bm.faces)
    o = mesh_object('logo', bm, 'logo')
    if side_mat:
        o.data.materials.append(kit.M[side_mat])
    return o


# ---------------------------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------------------------

def glass_picture(w=1024, h=512):
    """The glass with the screen off (bottom row first): the picture a deep grey, the border round it a shade darker,
    the light sensor in the border over the picture."""
    v, u = np.mgrid[0:h, 0:w]
    x, y = (u + 0.5) / w * GW - GW / 2, (v + 0.5) / h * GH - GH / 2
    out = np.hypot(np.maximum(np.abs(x) - (AW / 2 - PIC_R), 0), np.maximum(np.abs(y) - (AH / 2 - PIC_R), 0))
    rgb = np.where((out <= PIC_R)[..., None], srgb((0.0058, 0.0061, 0.0068)), srgb((0.0022, 0.0022, 0.0025)))
    return np.where((np.hypot(x, y - AH / 2 - BEZEL / 2) < SENSOR_R)[..., None], srgb((0.012, 0.012, 0.014)), rgb)


def screen_picture():
    """The radio's page (screen.png) squeezed to 2048 x 1024: the screen's UVs stretch it back."""
    img = bpy.data.images.load(str(HERE / 'screen.png'))
    img.scale(2048, 1024)
    px = np.array(img.pixels[:], dtype=np.float64).reshape(1024, 2048, 4)[..., :3]
    bpy.data.images.remove(img)
    return px


def display_anodized(size, rng, color):
    """Anodised aluminium as it leaves the factory: a fine even blast, the colour all but even."""
    f1, f2 = surface.worley(size, size // 2, rng)
    grain = surface.smoothstep(0.0, 0.4, f2 - f1)
    fine = surface.fbm(size, rng, base=size // 2, octaves=1)
    return dict(albedo=surface.tint(color, 0.98 + 0.03 * grain + 0.015 * fine), height=grain * 0.25 + fine * 0.1,
                spec=np.clip(0.55 + 0.15 * grain, 0, 1), gloss=np.clip(0.45 + 0.1 * grain, 0, 1), strength=0.05)


surface.RECIPES.update(display_anodized=display_anodized)

material('alu', (0.055, 0.057, 0.062), rough=0.45, metal=1.0, spec=0.55, gloss=60, surface='display_anodized', size=256,
         game_tone=0.5)
material('ball', (0.10, 0.10, 0.11), rough=0.22, metal=1.0, spec=0.8, gloss=120, grain=0.0, game_tone=0.4)
material('logo', (0.34, 0.35, 0.37), rough=0.6, metal=1.0, spec=0.35, gloss=30, grain=0.04, game_tone=0.45)
material('cut', (0.42, 0.43, 0.45), rough=0.2, metal=1.0, spec=0.8, gloss=120, grain=0.02, game_tone=0.35)
# Only the glass's edge shows, under the front. Matte: the sun on an edge this thin breaks up into dots in the game.
material('glass', (0.004, 0.004, 0.005), rough=0.7, grain=0.0)
material('front', (1.0, 1.0, 1.0), rough=0.05, spec=0.9, gloss=400, grain=0.0, fresnel=0.97, image=glass_picture())
material('well', (0.006, 0.006, 0.007), rough=0.8, grain=0.03)
material('nickel', (0.55, 0.55, 0.56), rough=0.35, metal=1.0, spec=0.6, gloss=80, grain=0.02, game_tone=0.25)
material('rubber', (0.018, 0.018, 0.019), rough=0.9, spec=0.05, gloss=10, grain=0.05)
# The live screens, bright enough for daylight: their page dims itself when it is dark (client/screen.lua). Dark until
# the game swaps their texture.
for name in SCREENS:
    material(name[len(kit.PREFIX):], (1.0, 1.0, 1.0), rough=0.3, grain=0.0, emissive=0.75,
             image=np.full((16, 32, 3), 0.01))

# The previews only.
material('screen_on', (1.0, 1.0, 1.0), rough=0.3, grain=0.0, emissive=0.12, image=screen_picture())
material('desk', (0.30, 0.29, 0.27), rough=0.55, grain=0.1, streaks=0.3)


# ---------------------------------------------------------------------------------------------
# The head
# ---------------------------------------------------------------------------------------------

def socket(verts=48):
    """The round socket the body grows on its back, closing just past the widest part of the ball."""
    deep = BALL_BACK + 0.0010
    sweep = [(SOCKET_R - (SOCKET_R - LIP_R) * math.sin(a), -(deep - 0.0010) * (1 - math.cos(a)))
             for a in (math.pi / 2 * k / 12 for k in range(13))]
    lip = [(LIP_R - 0.0010 * (1 - math.cos(a)), -deep + 0.0010 * (1 - math.sin(a)))
           for a in (math.pi / 2 * k / 4 for k in range(1, 5))]
    inner = [(BALL_R + 0.0003, -deep), (BALL_R + 0.0003, -deep + 0.0040)]
    return lathe([(SOCKET_R, 0.0005)] + sweep + lip + inner, 'alu', verts=verts, name='socket')


def head():
    shell = slab(W, H, R, 0.0, BODY_T, BACK_ROUND, FRONT_ROUND, 'alu', name='body')
    side_z = (BACK_ROUND[1] + BODY_T - FRONT_ROUND[1]) / 2
    cut(shell, profile(stadium(KEY_W + 0.0003, KEY_H + 0.0003, KEY_X, side_z), 0.0016, 'well', axis='Y', offset=H / 2), line=True)
    cut(shell, profile(stadium(*USB, cy=USB_Y), 0.0016, 'nickel', axis='Z'), line=True)
    cut(shell, profile(stadium(USB[0] - 0.0005, USB[1] - 0.0005, cy=USB_Y), 0.0100, 'well', axis='Z'), line=True)
    cut(shell, logo(-0.002, LOGO_DEEP, 'cut'), line=True)
    key = profile(stadium(KEY_W, KEY_H, KEY_X, side_z), 0.0012, 'alu', axis='Y', offset=H / 2 - 0.0002, bevel=0.0002)
    tongue = cube((0.0066, 0.0007, 0.0040), loc=(0.0, USB_Y, 0.0025), mat='well')
    pane = slab(GW, GH, GLASS_R, BODY_T - 0.0001, T, (0.0, 0.0), (GLASS_ROUND, GLASS_ROUND), 'glass', name='glass')
    front = picture(GW - 2 * GLASS_ROUND, GH - 2 * GLASS_ROUND, GLASS_R - GLASS_ROUND, T + 0.00002, 'front')
    joint = socket()

    medium = [slab(W, H, R, 0.0, BODY_T, BACK_ROUND, FRONT_ROUND, 'alu', steps=6, arc=3, name='medium'), dup(front),
              slab(GW, GH, GLASS_R, BODY_T - 0.0001, T, (0.0, 0.0), (GLASS_ROUND, GLASS_ROUND), 'glass', steps=6, arc=1),
              socket(20), logo(-0.00005, 0.0001)]
    low = [slab(W, H, R, 0.0, BODY_T, BACK_ROUND, (0.0, 0.0), 'alu', steps=4, arc=2, name='low'),
           picture(GW, GH, GLASS_R, T, 'front', steps=4)]
    parts = [shell, key, tongue, pane, front, joint]
    for o in parts + medium + low:
        kit.transform(o, TO_MODEL)
    return model(HEAD, finished(parts), lods=[finished(medium), finished(low)], ambient=CABIN)


def live_picture(mat):
    return kit.transform(picture(AW, AH, PIC_R, T + LIVE_LIFT, mat), TO_MODEL)


# ---------------------------------------------------------------------------------------------
# The mount
# ---------------------------------------------------------------------------------------------

def neck(end, steps, verts):
    """Straight up out of the foot with a fillet, then forward to the ball at `end`, thinner on the way."""
    start = Vector((0.0, NECK_Y, FOOT_H - 0.0001))
    up, reach, angle = (0.048, 0.030, math.radians(35)) if end is BALL else (0.026, 0.050, math.radians(5))
    into = Vector((0.0, -math.cos(angle), math.sin(angle)))
    a, b, c, d = start, start + Vector((0.0, 0.0, up)), end - into * reach, end
    rings, along = [], 0.0
    last = a
    for k in range(steps + 1):
        t = (k / steps) ** 1.6      # closer together in the fillet
        at = (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
        tangent = ((1 - t) ** 2 * (b - a) + 2 * (1 - t) * t * (c - b) + t * t * (d - c)).normalized()
        along += (at - last).length
        last = at
        flare = max(0.0, 1 - along / FILLET)
        r = NECK_R + (NECK_END - NECK_R) * t + FILLET * (1 - math.sqrt(1 - flare * flare))
        side, across = Vector((1.0, 0.0, 0.0)), tangent.cross(Vector((1.0, 0.0, 0.0)))
        rings.append([at + (side * math.cos(v) + across * math.sin(v)) * r
                      for v in (math.tau * n / verts for n in range(verts))])
    return stacked(rings, 'alu', 'neck')


def foot(verts, arc):
    """A low disc on a rubber pad, its top edge rounded over wide."""
    reach, high = 0.0060, FOOT_H - PAD - 0.0012
    edge = [(FOOT_R - reach * (1 - math.cos(a)), FOOT_H - high * (1 - math.sin(a)))
            for a in (math.pi / 2 * k / arc for k in range(arc + 1))]
    return [lathe([(FOOT_R - 0.0006, PAD)] + [(FOOT_R, PAD + 0.0006)] + edge, 'alu', verts=verts, name='foot'),
            lathe([(FOOT_R - 0.0022, 0.0), (FOOT_R - 0.0022, PAD + 0.0002)], 'rubber', verts=verts, name='pad')]


def ball(at, segments, rings):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=BALL_R, location=at)
    return kit.paint(kit.bake(kit.active()), 'ball')


def mount(name, at):
    parts = foot(64, 6) + [neck(at, 26, 24), ball(at, 32, 16)]
    medium = foot(32, 4) + [neck(at, 14, 16), ball(at, 16, 8)]
    low = [foot(16, 2)[0], neck(at, 6, 8)]
    return model(name, finished(parts), lods=[finished(medium), finished(low)], ambient=CABIN)


head()
mount(MOUNT, BALL)
mount(MOUNT_LOW, BALL_LOW)
for name in SCREENS:
    mesh = model(name, finished([live_picture(name[len(kit.PREFIX):])]), ambient=CABIN).data
    # Lit as if it faced the floor, or the sun and the street lights wash the picture out.
    mesh.normals_split_custom_set([(0.0, 0.0, -1.0)] * len(mesh.loops))


# ---------------------------------------------------------------------------------------------
# Previews
# ---------------------------------------------------------------------------------------------

def wanted(name):
    return not ONLY or any(word in name for word in ONLY)


def standing(at=Matrix.Identity(4), tilt=12.0, turn=0.0, low=False, on=True):
    """The whole display with its foot at `at`. tilt: degrees the screen leans back, turn: degrees it faces to its own
    right, both from upright."""
    joint = (at @ Matrix.Translation(BALL_LOW if low else BALL)).translation
    turned = Matrix.Translation(joint) @ Matrix.Rotation(math.radians(turn), 4, 'Z') @ \
        Matrix.Rotation(math.radians(-tilt), 4, 'X')
    made = [place(MOUNT_LOW if low else MOUNT, at), place(HEAD, turned)]
    if on:
        live = live_picture('screen_on')
        live.matrix_world = turned
        made.append(live)
    return made


def shot(name, setup, cam, target, lens=50, lights=(), size=(1600, 900), **kw):
    if wanted(name):
        kit.render(name, setup(), cam, target, lens=lens, lights=lights, size=size, **kw)


def studio(cam, target, normal, energy=1.0):
    """Product lights: a big soft box the face towards the camera mirrors, one overhead, a small fill by the camera."""
    t, n = Vector(target), Vector(normal).normalized()
    d = (t - Vector(cam)).normalized()
    mirror = d - 2 * d.dot(n) * n
    side = mirror.cross(Vector((0.0, 0.0, 1.0))).normalized()
    return [('AREA', t + (mirror + 0.6 * side).normalized(), 10 * energy, 0.6, tuple(t)),
            ('AREA', t + Vector((0.0, 0.0, 1.3)), 25 * energy, 1.2, tuple(t)),
            ('AREA', Vector(cam) + Vector((0.3, 0.0, 0.2)), 4 * energy, 0.4, tuple(t))]


def on_desk(**kw):
    return standing(**kw) + [cube((1.4, 0.9, 0.03), loc=(0.0, 0.1, -0.015), mat='desk')]


def dashes():
    """Where the game puts it in each car (client/dashes.lua)."""
    found = {}
    for name, values in re.findall(r"\[joaat\('(\w+)'\)\] = \{(.+)\}", (kit.ROOT / 'client' / 'dashes.lua').read_text()):
        spot = dict(re.findall(r'(\w+) = ([\w.-]+)', values))
        found[name] = {k: v == 'true' if k == 'low' else float(v) for k, v in spot.items()}
    return found


def in_car(name, spot):
    """In one of GTA's own cars: as the driver sees it, closer up, and through the windscreen."""
    if not any(wanted(f'car_{name}_{view}') for view in ('driver', 'close', 'outside')):
        return
    before = set(kit.scene.objects)
    car.load(name, (0.5, 0.5, 0.52))
    glass = bpy.data.materials['car_glass']
    glass.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.04
    glass.surface_render_method = 'BLENDED'
    new = [o for o in kit.scene.objects if o not in before]
    rig = next(o for o in new if o.type == 'ARMATURE')
    eye = rig.matrix_world @ rig.data.bones['seat_dside_f'].head_local + Vector((0.0, 0.05, 0.62))
    foot_at = rig.matrix_world @ Matrix.Translation((spot['x'], spot['y'], spot['z'])) @ \
        Matrix.Rotation(math.radians(spot['slope']), 4, 'X')
    head_at = foot_at @ (BALL_LOW if spot.get('low') else BALL)
    light = [('AREA', (0.0, eye.y - 0.1, eye.z + 0.9), 40, 1.5, None), ('SUN', (3.0, 4.0, 6.0), 2.5, 0.1, (0, 0, 0))]
    for view, cam, target, lens in (
            ('driver', eye, Vector((0.0, eye.y + 0.75, eye.z - 0.22)), 20),
            ('close', head_at + Vector((-0.16, -0.52, 0.16)), head_at, 35),
            ('outside', head_at + Vector((0.55, 1.75, 0.45)), head_at, 45)):
        shot(f'car_{name}_{view}', lambda: standing(foot_at, spot['tilt'], spot['turn'], spot.get('low')), cam, target,
             lens=lens, lights=light, clip_start=0.02)
    for o in new:
        bpy.data.objects.remove(o)


if kit.RENDER:
    kit.render_setup(background=(0.36, 0.37, 0.39))
    for look in ('AgX - Punchy', 'Punchy'):
        try:
            kit.scene.view_settings.look = look
            break
        except TypeError:
            pass
    middle = BALL + Vector((0.0, -0.01, 0.0))
    room = [('AREA', (-0.5, -0.7, 1.1), 70, 1.0, tuple(middle)), ('AREA', (0.9, 0.2, 0.7), 28, 0.8, tuple(middle))]
    behind = [('AREA', (0.6, 0.8, 0.9), 70, 0.9, tuple(middle)), ('AREA', (-0.8, 0.4, 0.5), 24, 0.7, tuple(middle))]
    shot('1_front', lambda: on_desk(), (-0.17, -0.50, 0.19), middle, lens=50, lights=room)
    shot('2_off', lambda: on_desk(on=False), (0.17, -0.50, 0.19), middle, lens=50, lights=room)
    shot('3_back', lambda: on_desk(), (0.21, 0.46, 0.19), middle, lens=50, lights=behind)
    shot('4_side', lambda: on_desk(), (0.62, 0.0, 0.11), (0.0, 0.0, 0.080), lens=60, lights=behind + room[:1])
    shot('5_joint', lambda: on_desk(tilt=20), (0.15, 0.17, 0.13), (0.0, 0.005, 0.062), lens=50,
         lights=studio((0.15, 0.17, 0.13), (0.0, 0.005, 0.062), (0, 1, 0.3)))
    shot('6_low', lambda: on_desk(low=True), (0.36, 0.30, 0.13), (0.0, -0.03, 0.03), lens=50, lights=behind)
    shot('7_corner', lambda: on_desk(), (0.17, -0.17, 0.19), (0.075, -0.02, 0.125), lens=50, lights=room)
    kit.set_background((0.6, 0.65, 0.7))
    spots = dashes()
    for name in ('police3', 'tailgater', 'elegy2', 'zentorno', 'sandking'):
        in_car(name, spots[name])

for name in (MOUNT, MOUNT_LOW, HEAD, SCREENS[0]):
    print(f'[display] {name}: {kit.triangles(kit.MODELS[name])} triangles, '
          f'lods {[kit.triangles(o) for o in kit.LODS.get(name, [])]}, size {tuple(round(d * 1000) for d in kit.MODELS[name].dimensions)} mm')

kit.export(lod_dist=40.0, lod_steps=(4.0, 12.0))
