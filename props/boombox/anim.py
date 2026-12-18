"""
The boombox carried by its handle, the right arm down, fitted on GTA's freemode bodies, a man's and a woman's:

    blender -b --python props/boombox/anim.py                   (export + previews)
    blender -b --python props/boombox/anim.py -- --no-export    (previews only)
    blender -b --python props/boombox/anim.py -- --no-render    (export only)
    blender -b --python props/boombox/anim.py -- --only=hold_m  (only the previews with this in their name)

Writes stream/boombox/tr_carradio_boombox.ycd and prints where the box goes on the hand (client/boombox.lua).

Loops for only the bones they key (flag 33), the rest does what GTA plays under them, each for a man (_m) and a woman (_f):
  hold    standing: the shoulder pulled down by the box, the back leaning a little the other way, GTA's own breathing
  walk    only the right arm: one stride, from where the right foot comes past the left one (the game keeps it there).
          It swings as GTA's own arm does there, a little less, and bends its elbow as it comes ahead
  run     the same

And the whole body once (flag 0), on GTA's own bend, cut to how high the handle is:
  down    the box swung out past the leg, turned and put on the ground with its front to the ped, the hand off it
  up      the other way round, into the hold
On both the box's bone stays where the box stands while the hand is off it, so it doesn't matter when in that time the
game changes the box on the hand for the one on the ground.

The speakers face out to the right, the box's right end ahead. The hand is closed round the handle, the arm hangs from
the shoulder almost straight, and the box goes out until it is clear of the leg all through GTA's walk. The clavicle is
keyed too, so the shoulder stays where the arm was fitted.

The ped's space: it faces +Y, its origin 1 m over the floor. Needs esx/assets/gta-assets and tr_policejob/props/body.py.
"""

import math
import runpy
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ONLY = next((a.split('=', 1)[1].split(',') for a in ARGS if a.startswith('--only=')), None)
EXPORT, RENDER = '--no-export' not in ARGS, '--no-render' not in ARGS

_argv = sys.argv
sys.argv = [_argv[0], '--', '--no-export', '--no-render']
ns = runpy.run_path(str(HERE / 'build.py'))
sys.argv = _argv
kit, NAME, W, H, D, R, ROUND, FEET = (ns[k] for k in ('kit', 'NAME', 'W', 'H', 'D', 'R', 'ROUND', 'FEET'))

sys.path.insert(0, str(HERE.parents[2] / 'tr_policejob' / 'props'))
import body  # noqa: E402
from body import FPS, PALM_AT, bones, v  # noqa: E402

DICT = 'tr_carradio_boombox'
SEXES = {'m': ('mp_m_freemode_01', 'feet_000_u'), 'f': ('mp_f_freemode_01', 'feet_001_u')}
MOVES = {'m': {'idle': 'move_m@generic', 'walk': 'move_m@generic', 'run': 'move_m@multiplayer', 'sprint': 'move_m@generic'},
         'f': {name: 'move_f@multiplayer' for name in ('idle', 'walk', 'run', 'sprint')}}      # what a freemode ped plays

BACK = ['SKEL_Spine1', 'SKEL_Spine2', 'SKEL_Spine3']
ARM = ['SKEL_R_Clavicle', 'SKEL_R_UpperArm', 'SKEL_R_Forearm', 'SKEL_R_Hand', 'PH_R_Hand'] + \
    [n for n in body.SUBTREE['SKEL_R_Hand'] if n.startswith('SKEL_R_Finger')]
KEYS = {'hold': BACK + ['SKEL_Neck_1', 'SKEL_Head'] + ARM, 'walk': ARM, 'run': ARM}
FINGERS = [n for n in ARM if n.startswith('SKEL_R_Finger')]
WHOLE = [b.name for b in bones if b.name.startswith('SKEL_')] + ['PH_R_Hand']

DROP = {'hold': 4.0, 'walk': 3.0, 'run': 3.0}           # degrees the weight pulls the shoulder down
ELBOW = {'hold': 168.0, 'walk': 155.0, 'run': 148.0}    # degrees open (GTA's jerry can: 161 to 171)
AHEAD = {'hold': 0.015, 'walk': 0.02, 'run': 0.02}      # m the handle is ahead of the shoulder
SWING = {'hold': 0.0, 'walk': 0.9, 'run': 0.75}          # how much of GTA's own swing of the empty arm is left
BENDS = {'hold': 0.0, 'walk': 0.06, 'run': 0.12}        # how much shorter the elbow makes the arm at the front of it
STEADY = v(0.4, 0.2, 0.1)   # how much of the shoulder's own way (sideways, ahead, up) the box doesn't go along with
TRAIL, LATE = 0.5, 0.1      # how much of the swing the box turns with the hand, and how much later (of one stride)
LEAN = -1.3                 # degrees each of the back's three bones leans away from the box, standing
UPRIGHT = (1.5, 1.8)        # the neck and the head, back up from that
YAW, PITCH, ROLL = 1.0, 1.5, 0.0        # degrees: the front end in to the leg, up, and the top out
CLEAR = {'hold': 0.012, 'walk': 0.015, 'run': 0.012}    # m off the leg at the nearest

# The bend, in frames of GTA's pickup_low. Both ways are made from standing with the box to standing without it, `up` is
# played backwards: (it stands, the hand is at the handle, the same on the way back, it stands).
BEND = {'down': (0, 14.5, 29.5, 55), 'up': (48, 29.5, 14.5, 0)}
LENGTH = {'down': (0, 21, 7, 28), 'up': (7, 24, 7, 18)}     # frames: standing still, to the ground, letting go, back up
# The handle's way to the ground: two points it's drawn to, the part of the way the box turns in, how late it goes.
# Searched for the most room round the legs with the arm almost straight.
WAY = {'down': ((0.416, 0.369, -0.031), (0.391, 0.776, -0.492), (0.361, 0.984), 1.021),
       'up': ((0.274, 0.549, -0.064), (0.366, 0.577, -0.388), (0.264, 0.867), 0.928)}
GROUND = Matrix.Translation((0.15, 0.62, -1.0))         # the box on the ground, clear of the toes
TUCKED = -70.0          # degrees the elbow swings to at the ground, where the wrist is straight
AJAR = 0.4              # how far the fingers open under the handle, further and they go into the box
OFF, AWAY = v(0.0, -0.085, 0.10), {'down': 6, 'up': 4}        # where the hand backs off the handle to, and in how many frames

GRIP = v(0.0, ns['HANDLE_Y'], ns['TOP'] + ns['HANDLE_H'])       # the middle of the handle's rubber, the box's space
GRIP_R = ns['HANDLE_R'] + 0.0052


# ---------------------------------------------------------------------------------------------
# The box and the hand on its handle
# ---------------------------------------------------------------------------------------------

def box_sdf(q):
    """m from points (n x 3, the box's space) to its body, < 0 inside: its front's rounded outline, its depth."""
    dx, dz = np.abs(q[:, 0]) - (W / 2 - R), np.abs(q[:, 2] - FEET - H / 2) - (H / 2 - R)
    outline = np.hypot(np.maximum(dx, 0), np.maximum(dz, 0)) + np.minimum(np.maximum(dx, dz), 0) - R + ROUND
    deep = np.abs(q[:, 1]) - D / 2 + ROUND
    return np.hypot(np.maximum(outline, 0), np.maximum(deep, 0)) + np.minimum(np.maximum(outline, deep), 0) - ROUND


def grip_sdf(q):
    """The handle's rubber, along Y (body.Grip's way round: +Z out of the palm, +Y towards the index)."""
    return np.hypot(q[:, 0], q[:, 2]) - GRIP_R


def seen_from(frame, points):
    inv = np.array(frame.inverted())
    return points @ inv[:3, :3].T + inv[:3, 3]


def on_handle(grip, turn):
    """SKEL_R_Hand in the box's space, the hand turned `turn` degrees round the handle from straight down."""
    handle = Matrix(((0, 1, 0), (0, 0, 1), (1, 0, 0))).to_4x4()         # its Y along the box, its Z in to the leg
    return Matrix.Translation(GRIP) @ Matrix.Rotation(math.radians(turn), 4, 'X') @ handle @ grip.matrix.inverted()


# ---------------------------------------------------------------------------------------------
# The bodies
# ---------------------------------------------------------------------------------------------

LOOK = {'uppr': body.SKIN_TONE, 'head': body.SKIN_TONE, 'jbib': (0.42, 0.42, 0.41), 'lowr': (0.035, 0.045, 0.075),
        'feet': (0.30, 0.30, 0.30)}
WORN = {sex: [o for meshes in body.dress(body.arm, LOOK, model, feet).values() for o in meshes]
        for sex, (model, feet) in SEXES.items()}
TOP_BONE = {}
for o in [o for meshes in WORN.values() for o in meshes]:
    names = {g.index: g.name for g in o.vertex_groups}
    TOP_BONE[o.name] = [names.get(max(p.groups, key=lambda g: g.weight).group, '') if p.groups else '' for p in o.data.vertices]
HELD_BY = set(body.SUBTREE['SKEL_R_Forearm'])


def skin_of(sex, pose):
    """All of the body as posed but the right forearm and hand."""
    body.apply(pose)
    deps = bpy.context.evaluated_depsgraph_get()
    out = []
    for o in WORN[sex]:
        mesh = o.evaluated_get(deps).to_mesh()
        out += [tuple(o.matrix_world @ p.co) for p, bone in zip(mesh.vertices, TOP_BONE[o.name]) if bone not in HELD_BY]
        o.evaluated_get(deps).to_mesh_clear()
    return np.array(out)


print("[boombox] reading GTA's clips")
GTA = {sex: {name: body.clip_poses('anims', f'{file}.ycd.xml', name) for name, file in files.items()} for sex, files in MOVES.items()}

body.THUMB_RANGE = ((0.0, 60.0), (-90.0, 0.0), (-70.0, 0.0), (20.0, 60.0), (0.0, 30.0))     # further and it hooks, off the handle
HANDS = {sex: body.Grip([o for o in WORN[sex] if any(b.startswith('SKEL_R_Finger') for b in TOP_BONE[o.name])], grip_sdf,
                        thumb_at=(0.004, 0.042, GRIP_R + 0.007), hides=lambda q, d: np.zeros(len(q), dtype=bool),
                        phone=GTA[sex]['idle'][0], thetas=(0, 6, 12), us=(0.020, 0.028, 0.036), ws=(0.0,)) for sex in SEXES}


# ---------------------------------------------------------------------------------------------
# The carry
# ---------------------------------------------------------------------------------------------

def loaded(pose, label):
    """GTA's pose as the box's weight changes it."""
    p = pose.copy()
    if label == 'hold':
        for b in BACK:
            p.turn(b, (0, 1, 0), LEAN)
        for b, d in zip(('SKEL_Neck_1', 'SKEL_Head'), UPRIGHT):
            p.turn(b, (0, 1, 0), d)
    p.turn('SKEL_R_Clavicle', (0, 1, 0), DROP[label])
    return p


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


LEVEL = (Matrix.Rotation(math.radians(YAW), 4, 'Z') @ Matrix.Rotation(math.radians(PITCH), 4, 'X') @
         Matrix.Rotation(math.radians(ROLL), 4, 'Y') @ Matrix.Rotation(math.radians(90), 4, 'Z'))


def hung(at, swing=0.0):
    """The box with its handle's middle at `at`, swung `swing` degrees forward."""
    return Matrix.Translation(at) @ Matrix.Rotation(math.radians(swing), 4, 'X') @ LEVEL @ Matrix.Translation(-GRIP)


def hold_on(pose, sex, frame, turn, elbow):
    """The right arm put so its hand is on the handle of the box at `frame`. Changes `pose`; returns how far short."""
    HANDS[sex].close(pose)
    return body.swung(pose, 'R', frame @ on_handle(HANDS[sex], turn), elbow)


def arm_of(sex, base, out, label):
    """The arm hanging to a handle `out` m from the body's middle: (cost, handle from the shoulder, hand's turn on it,
    elbow's swing, pose)."""
    shoulder = base.head('SKEL_R_UpperArm')

    def at(down):
        return v(out, shoulder.y + AHEAD[label], shoulder.z - down)

    def open_(down, turn, elbow):
        p = base.copy()
        short = hold_on(p, sex, hung(at(down)), turn, elbow)
        return 180.0 if short > 1e-4 else body.elbow(p), p

    best = None
    for turn in range(-30, 31, 10):
        for elbow in range(0, 91, 15):
            lo, hi = 0.35, 0.75
            for _ in range(12):
                mid = (lo + hi) / 2
                lo, hi = (mid, hi) if open_(mid, turn, elbow)[0] < ELBOW[label] else (lo, mid)
            _, p = open_(lo, turn, elbow)
            cost = body.wrist_cost(p) + (turn / 40) ** 2 + ((elbow - 25) / 60) ** 2
            if best is None or cost < best[0]:
                best = (cost, at(lo) - shoulder, turn, elbow, p)
    return best


def fit(sex, label):
    """Out from the leg until the box is clear of it all through GTA's clip."""
    frames = BASES[label, sex]
    base = loaded(body.mean_pose(frames), label)
    out = base.head('SKEL_R_UpperArm').x + 0.08
    for _ in range(8):
        _, hang, turn, elbow, pose = arm_of(sex, base, out, label)
        held = dict(hang=hang, turn=turn, elbow=elbow, shoulder=base.head('SKEL_R_UpperArm'))
        near = min(box_sdf(seen_from(frame, skin_of(sex, p))).min()
                   for p, frame in (carried(sex, frames[i], held, label, i / len(frames)) for i in range(0, len(frames), 10 if label == 'hold' else 2)))
        if near >= CLEAR[label] - 0.0005:
            break
        out += CLEAR[label] - near
    flex, dev, twist = body.wrist_parts(pose)
    grip = base.head('SKEL_R_UpperArm') + hang
    hand = HANDS[sex].hand.skin(pose)
    print(f'[boombox] {label}_{sex}: handle {grip.x:.3f} out, {grip.y:+.3f} ahead, {grip.z:+.3f} up (the box '
          f'{1.0 + grip.z - GRIP.z:.2f} over the floor), elbow {body.elbow(pose):.0f} deg open, swung {elbow}, hand turned {turn:+d}, '
          f'wrist {flex:+.0f}/{dev:+.0f}/{twist:+.0f}, {near * 1000:.0f} mm off the leg, hand '
          f'{box_sdf(seen_from(hung(grip), hand)).min() * 1000:.0f} mm over the box')
    return held


def between(frames, i):
    """Frame `i` of a loop, which can be between two."""
    a = int(i)
    return body.blend(frames[a % len(frames)], frames[(a + 1) % len(frames)], i - a)


def strides(frames):
    """Where each of the loop's strides starts and ends, the right foot coming past the left one: GTA's walks are two
    long, the man's run four."""
    ahead = [p.head('SKEL_R_Foot').y - p.head('SKEL_L_Foot').y for p in frames]
    at = [i - a / (b - a) for i, (a, b) in enumerate(zip(ahead, ahead[1:] + ahead[:1])) if a < 0 <= b]
    return list(zip(at, at[1:] + [at[0] + len(frames)]))


def stride(frames):
    """GTA's loop as one stride, the average of its own."""
    each = strides(frames)
    n = round(len(frames) / len(each))
    return [body.mean_pose([between(frames, a + (b - a) * k / n) for a, b in each]) for k in range(n)]


def in_stride(frames, i):
    """How far into its stride frame `i` of GTA's loop is, 0 to 1."""
    return next((f - a) / (b - a) for a, b in strides(frames) for f in (i, i + len(frames)) if a <= f < b)


def empty_swing(pose):
    """Degrees the hand of GTA's own arm is ahead of its shoulder."""
    way = pose.head('SKEL_R_Hand') - pose.head('SKEL_R_UpperArm')
    return math.degrees(math.atan2(way.y, -way.z))


def swung(sex, label, phase):
    """Degrees the arm is swung ahead `phase` into the stride, and how far that is from its back (0) to its front (1)."""
    ways = SWINGS[label, sex]
    i = phase % 1.0 * len(ways)
    a, t = int(i), i % 1.0
    way = ways[a % len(ways)] * (1 - t) + ways[(a + 1) % len(ways)] * t
    return way * SWING[label], (way - min(ways)) / (max(ways) - min(ways))


def carried(sex, base, held, label, phase):
    """`base` carrying the box, `phase` into its stride: (the pose, the box). The arm swings as GTA's own does."""
    p = loaded(base, label)
    (swing, front), (after, _) = swung(sex, label, phase), swung(sex, label, phase - LATE)
    shoulder = p.head('SKEL_R_UpperArm')
    over = shoulder + (held['shoulder'] - shoulder) * STEADY if label != 'hold' else shoulder
    hang = held['hang'] * (1 - BENDS[label] * smooth(front))
    frame = hung(over + Matrix.Rotation(math.radians(swing), 3, 'X') @ hang, TRAIL * after)
    if hold_on(p, sex, frame, held['turn'], held['elbow']) > 1e-4:
        raise SystemExit(f'[boombox] {label}_{sex}: the arm is too short at {phase:.2f}')
    return p, frame


BASES = {(label, sex): GTA[sex]['idle'] if label == 'hold' else stride(GTA[sex][label]) for label in KEYS for sex in SEXES}
SWINGS = {key: [empty_swing(p) for p in frames] for key, frames in BASES.items()}
HELD = {(label, sex): fit(sex, label) for label in KEYS for sex in SEXES}

# Where the box goes on PH_R_Hand. One place for all the clips: each keys the bone itself to where its box is.
_pose, _frame = carried('m', body.mean_pose(GTA['m']['idle']), HELD['hold', 'm'], 'hold', 0.0)
ATTACH = (_pose.m['SKEL_R_Hand'] @ body.rest_rel('PH_R_Hand')).inverted() @ _frame


def clip_frames(label, sex):
    """One turn of the loop: GTA's idle, or one stride."""
    frames, out = BASES[label, sex], []
    for i, base in enumerate(frames):
        p, frame = carried(sex, base, HELD[label, sex], label, i / len(frames))
        p.place('PH_R_Hand', frame @ ATTACH.inverted())
        out.append(p)
    return out


CLIPS = {f'{label}_{sex}': clip_frames(label, sex) for label in KEYS for sex in SEXES}
KEYED = {label: [b.name for b in bones if b.name in names] for label, names in KEYS.items()}       # parents first


# ---------------------------------------------------------------------------------------------
# Putting it down and picking it up
# ---------------------------------------------------------------------------------------------

LOW = body.clip_poses('anims', 'pickup_object.ycd.xml', 'pickup_low')


def low_at(i):
    return between(LOW, i)


def opened(pose, t):
    """The fingers opened `t` of the way to GTA's reaching hand."""
    for b in FINGERS:
        pose.set_local(b, pose.local(b).to_quaternion().slerp(LOW[12].local(b).to_quaternion(), t).to_matrix().to_4x4())


def bent(way, sex):
    """The clip: [(the pose, the box)]."""
    stands, touches, leaves, back = BEND[way]
    still, going, letting_go, rising = LENGTH[way]
    near, far, (turns, turned), late = WAY[way]
    held, hand = HELD['hold', sex], HANDS[sex]
    hang, swing, out, end = held['hang'], held['elbow'], [], len(LOW) - 1

    def hold(p, frame, t, open_=0.0, off=v(0, 0, 0)):
        nonlocal swing
        hand.close(p)
        opened(p, open_)
        _, swing = body.arm_track(p, 'R', Matrix.Translation(off) @ frame @ on_handle(hand, held['turn'] * (1 - t)), swing,
                                  swivel=(-120.0, 150.0), prefer=held['elbow'] + (TUCKED - held['elbow']) * t)
        out.append((p, frame))

    def standing(i):
        p = low_at(i)
        p.turn('SKEL_R_Clavicle', (0, 1, 0), DROP['hold'])
        return p, p.head('SKEL_R_UpperArm') + hang

    for k in range(still):
        p, at = standing(end + (stands - end) * k / still)
        hold(p, hung(at), 0.0)
    at, down = standing(stands)[1], GROUND @ GRIP
    for k in range(going + 1):
        t = k / going
        u = smooth(t ** late)
        p = low_at(stands + (touches - stands) * math.sin(math.pi / 2 * t))
        p.turn('SKEL_R_Clavicle', (0, 1, 0), DROP['hold'] * (1 - u))
        handle = at * (1 - u) ** 3 + v(*near) * 3 * (1 - u) ** 2 * u + v(*far) * 3 * (1 - u) * u ** 2 + down * u ** 3
        tilt = LEVEL.to_quaternion().slerp(GROUND.to_quaternion(), smooth((t - turns) / (turned - turns)))
        hold(p, Matrix.Translation(handle) @ tilt.to_matrix().to_4x4() @ Matrix.Translation(-GRIP), u)
    for k in range(1, letting_go + 1):
        hold(body.blend(low_at(touches), low_at(leaves), smooth(k / letting_go)), GROUND, 1.0, AJAR * smooth((k - 1) / (letting_go - 1)))
    for k in range(1, rising + 1):
        free = low_at(leaves + (back - leaves) * (1 - math.cos(math.pi / 2 * k / rising)))
        off = smooth(k / AWAY[way])
        if k <= AWAY[way]:
            hold(free.copy(), GROUND, 1.0, AJAR + (1 - AJAR) * off, OFF * off)
            last = out[-1][0]
        else:
            p = free.copy()
            for b in ARM:
                p.set_local(b, last.local(b))
            out.append((body.blend(p, free, smooth((k - AWAY[way]) / 11)), GROUND))
    for p, frame in out:
        p.place('PH_R_Hand', frame @ ATTACH.inverted())
    return out[::-1] if way == 'up' else out


BENT = {f'{way}_{sex}': bent(way, sex) for way in BEND for sex in SEXES}


def in_game(sex, name, i):
    """What the game shows at frame `i` of GTA's clip: its pose with our clip's keyed bones on it, and the box where its
    hand bone puts it."""
    poses, clip = GTA[sex][name], clip_for(name, sex)
    p = poses[i].copy()
    q = CLIPS[clip][i] if name == 'idle' else between(CLIPS[clip], in_stride(poses, i) * len(CLIPS[clip]))
    for b in KEYED[clip.split('_')[0]]:
        p.set_local(b, q.local(b))
    twist = p.local('SKEL_R_Hand').to_3x3().to_euler('XYZ').x       # the game turns the forearm's skin half the hand's way
    p.set_local('RB_R_ForeArmRoll', Matrix.Rotation(0.5 * twist, 4, 'X'))
    return p, p.m['PH_R_Hand'] @ ATTACH


def clip_for(name, sex):
    return {'idle': 'hold', 'sprint': 'run'}.get(name, name) + '_' + sex


for sex in SEXES:
    for name, poses in GTA[sex].items():
        near, level, low, hands, elbows, ahead = [], [], [], [], [], []
        for i in range(0, len(poses), 10 if name == 'idle' else 2):
            p, frame = in_game(sex, name, i)
            elbows.append(body.elbow(p))
            ahead.append(p.head('SKEL_R_Hand').y - p.head('SKEL_R_UpperArm').y)
            near.append(box_sdf(seen_from(frame, skin_of(sex, p))).min())
            level.append(math.degrees(math.asin((frame.to_3x3() @ v(1, 0, 0)).z)))
            low.append(1.0 + min((frame @ v(x, y, 0)).z for x in (-W / 2, W / 2) for y in (-D / 2, D / 2)))
            hands.append((frame @ GRIP - p.m['SKEL_R_Hand'] @ HANDS[sex].matrix.translation).length)
        print(f'[check] {name}_{sex}: leg {min(near) * 1000:.0f} mm off at the nearest, front end '
              f'{min(level):+.0f} .. {max(level):+.0f} deg up, {min(low):.2f} m over the floor at the lowest, handle moves '
              f'{max(hands) * 1000:.1f} mm in the hand, elbow {min(elbows):.0f} .. {max(elbows):.0f} deg open, the hand '
              f'{min(ahead) * 100:+.0f} .. {max(ahead) * 100:+.0f} cm ahead of the shoulder')

for clip, frames in BENT.items():
    way, sex = clip.split('_')
    still, going, letting_go, rising = LENGTH[way]
    holding = (frames[::-1] if way == 'up' else frames)[:still + going + 1]
    gone = (frames[::-1] if way == 'up' else frames)[still + going + letting_go:]
    poses = [p for p, _ in frames]
    print(f'[check] {clip}: {len(frames) / FPS:.2f} s, body '
          f'{min(box_sdf(seen_from(frame, skin_of(sex, p))).min() for p, frame in frames[::2]) * 1000:.0f} mm off at the nearest, '
          f'{min(1.0 + min((frame @ v(x, y, 0)).z for x in (-W / 2, W / 2) for y in (-D / 2, D / 2)) for _, frame in frames) * 1000:.0f} mm '
          f'over the floor at the lowest, handle moves '
          f'{max((frame @ GRIP - p.m["SKEL_R_Hand"] @ HANDS[sex].matrix.translation).length for p, frame in holding) * 1000:.1f} mm in the hand, '
          f'elbow {min(body.elbow(p) for p, _ in holding):.0f} .. {max(body.elbow(p) for p, _ in holding):.0f} deg open, moves '
          f'{body.elbow_steps(poses) * 100:.1f} cm a frame at most, wrist at most {max(body.wrist_cost(p) for p, _ in holding):.2f}, the open hand '
          f'{min(box_sdf(seen_from(GROUND, HANDS[sex].hand.skin(p))).min() for p, _ in gone) * 1000:.0f} mm off the box')

turn = ATTACH.to_euler('YXZ')
print('[boombox] on bone 28422: ' + ', '.join(f'{x:.4f}' for x in ATTACH.translation) + ', ' +
      ', '.join(f'{math.degrees(x):.2f}' for x in (turn.x, turn.y, turn.z)) + ', rotation order 2')


# ---------------------------------------------------------------------------------------------
# Previews
# ---------------------------------------------------------------------------------------------

def wanted(name):
    return RENDER and (not ONLY or any(word in name for word in ONLY))


def shot(name, sex, pose, frame, cam, target, lens=50, size=(900, 1100)):
    for s in SEXES:
        for o in WORN[s]:
            o.hide_render = s != sex
    body.apply(pose)
    BOX.matrix_world = frame
    lights = [('AREA', (2.2, 2.4, 1.6), 130, 1.6, (0.1, 0, 0.2)), ('AREA', (-2.4, 1.6, 1.0), 60, 1.6, (0, 0, 0.1)),
              ('AREA', (0.6, -2.6, 1.8), 90, 1.4, (0, 0, 0.2))]
    kit.render(name, [], cam, target, lens=lens, lights=lights, size=size)


if RENDER:
    kit.render_setup(background=(0.30, 0.31, 0.33))
    BOX = kit.place(NAME, Matrix())
    BOX.hide_render = False
    kit.cube((8, 8, 0.02), loc=(0, 0, -1.01), mat='desk')
    for sex in SEXES:
        p, frame = in_game(sex, 'idle', 0)
        hand = p.m['SKEL_R_Hand'] @ PALM_AT
        for view, cam, target, lens in (('front', (1.5, 3.4, 0.25), (0.10, 0, -0.10), 50), ('right', (3.7, 0.6, 0.2), (0, 0.02, -0.10), 50),
                                        ('back', (-1.4, -3.4, 0.5), (0.10, 0, -0.10), 50), ('close', (1.5, 0.95, 0.10), (0.30, 0.02, -0.22), 50),
                                        ('hand', tuple(hand + v(0.40, 0.30, 0.16)), tuple(hand + v(0, 0, -0.02)), 50),
                                        ('inside', tuple(hand + v(-0.16, 0.52, 0.10)), tuple(hand + v(0, 0, -0.02)), 50)):
            if wanted(f'hold_{sex}_{view}'):
                shot(f'hold_{sex}_{view}', sex, p, frame, cam, target, lens)
        for name, poses in GTA[sex].items():
            for i in range(4) if name != 'idle' else ():
                label = f'{name}_{sex}_{i + 1}'
                if wanted(label):
                    f = round(i * len(poses) / 4)
                    p, frame = in_game(sex, name, f)
                    shot(label, sex, p, frame, (3.1, 1.9, 0.15), (0.10, 0.02, -0.10), 50, size=(620, 800))

    for clip, frames in BENT.items():
        for i in range(0, len(frames), 4):
            if wanted(f'{clip}_{i:02d}'):
                shot(f'{clip}_{i:02d}', clip[-1], *frames[i], (2.6, 2.9, 0.35), (0.10, 0.30, -0.25), 45, size=(620, 800))

# ---------------------------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------------------------

if EXPORT:
    from bl_ext.user_default.sollumz.ycd import ycdexport

    def fine_steps(values):
        """Sollumz rounds a track to its smallest step from frame to frame: breathing would stand still, then jump."""
        low = min(values)
        return low, (max(values) - low) / 65535

    ycdexport.get_quantum_and_min_val = fine_steps
    actions = {clip: body.key_action(clip, frames + frames[:1], KEYED[clip.split('_')[0]]) for clip, frames in CLIPS.items()}
    actions.update({clip: body.key_action(clip, [p for p, _ in frames], WHOLE) for clip, frames in BENT.items()})
    body.export_clips(kit, DICT, 'boombox_', actions, HERE.parents[1] / 'stream' / 'boombox')
    print(f'[boombox] wrote stream/boombox/{DICT}.ycd')
