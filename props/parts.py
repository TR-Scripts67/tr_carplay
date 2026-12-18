"""
Shapes the props share (display/build.py, boombox/build.py), on top of the TR Scripts prop kit. Import it after
kit.init().
"""

import math
import re

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import kit
from kit import rounded_rect


def mesh_object(name, bm, mat):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(kit.M[mat])
    return kit.link(bpy.data.objects.new(name, mesh))


def stacked(rings, mat, name, flat_ends=False):
    """A closed shape through rings of points, its ends filled. flat_ends: sharp edges round the two ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(rings, rings[1:]):
        for j in range(len(a)):
            k = (j + 1) % len(a)
            bm.faces.new((a[j], a[k], b[k], b[j]))
    for cap in (bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])):
        for e in cap.edges:
            e.smooth = not flat_ends
    return mesh_object(name, bm, mat)


def slab(w, h, r, z0, z1, bottom, top, mat, steps=14, arc=6, name='slab'):
    """A plate with rounded corners seen from above, from z0 to z1, the edges round its two flat faces rounded over.
    bottom, top: how far each round reaches (in from the side, along the side)."""
    angles = [math.pi / 2 * k / arc for k in range(arc + 1)]
    section = [(bottom[0] * (1 - math.sin(a)), z0 + bottom[1] * (1 - math.cos(a))) for a in angles]
    section += [(top[0] * (1 - math.cos(a)), z1 - top[1] * (1 - math.sin(a))) for a in angles]
    section = [p for i, p in enumerate(section) if i == 0 or math.dist(p, section[i - 1]) > 1e-9]
    return stacked([[(x, y, z) for x, y in rounded_rect(w - 2 * i, h - 2 * i, r - i, steps=steps)] for i, z in section],
                   mat, name, flat_ends=True)


def lathe(section, mat, at=(0.0, 0.0), verts=64, name='lathe'):
    """(r, z) points turned round the upright axis through `at`."""
    turn = [math.tau * k / verts for k in range(verts)]
    return stacked([[(at[0] + r * math.cos(a), at[1] + r * math.sin(a), z) for a in turn] for r, z in section], mat, name)


def stadium(w, h, cx=0.0, cy=0.0, steps=8):
    """A slot's outline: a rounded rectangle with round ends (a hair short of meeting, so no two points fall together)."""
    return rounded_rect(w, h, h / 2 * 0.999, cx=cx, cy=cy, steps=steps)


def dup(obj):
    copy = obj.copy()
    copy.data = obj.data.copy()
    return kit.link(copy)


def box_uvs(obj):
    """UVs in metres for the faces without their own, each projected along its normal's main axis."""
    mesh = obj.data
    if 'UVMap' not in mesh.uv_layers:
        mesh.uv_layers.new(name='UVMap')
    uv = mesh.uv_layers['UVMap']
    kept = mesh.attributes.get('keep_uv') or mesh.attributes.new('keep_uv', 'BOOLEAN', 'FACE')
    for poly in mesh.polygons:
        if kept.data[poly.index].value:
            continue
        a, b = ((1, 2), (0, 2), (0, 1))[max(range(3), key=lambda i: abs(poly.normal[i]))]
        for i in poly.loop_indices:
            co = mesh.vertices[mesh.loops[i].vertex_index].co
            uv.data[i].uv = (co[a] / kit.SURFACE_TILE, co[b] / kit.SURFACE_TILE)
        kept.data[poly.index].value = True
    return obj


def finished(parts):
    """The parts as join() wants them: one material each, big faces as triangles (it welds, and a big n-gon goes whole
    if two of its corners merge), with UVs."""
    out = []
    for o in [piece for p in parts for piece in (kit.separate(p) if len(p.data.materials) > 1 else [p])]:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(o.data)
        bm.free()
        out.append(box_uvs(o))
    return out


def picture(w, h, r, z, mat, steps=14):
    """A flat rounded rectangle facing +Z with a picture laid over it once."""
    mesh = bpy.data.meshes.new(mat)
    outline = rounded_rect(w, h, r, steps=steps)
    mesh.from_pydata([(x, y, z) for x, y in outline], [], [tuple(range(len(outline)))])
    mesh.update()
    o = kit.paint(kit.link(bpy.data.objects.new(mat, mesh)), mat)
    return kit.keep_uvs(o, lambda co: ((co.x / w + 0.5) * kit.SURFACE_TILE, (co.y / h + 0.5) * kit.SURFACE_TILE))


def svg_outlines(path, n=12):
    """The closed outlines of an SVG's paths (absolute M, L, C and Z, all the TR logo uses), y up, (0, 0) in the middle
    of its viewBox, and the viewBox's width."""
    text = path.read_text(encoding='utf-8')
    w, h = (float(v) for v in re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', text).groups())
    outlines = []
    for d in re.findall(r'\sd="([^"]+)"', text):
        for path_d in d.split('Z'):
            pts = []
            for command, numbers in re.findall(r'([MLC])([^MLC]*)', path_d):
                v = [float(x) for x in re.findall(r'-?\d*\.?\d+', numbers)]
                points = [Vector(p) for p in zip(v[::2], v[1::2])]
                if command != 'C':
                    pts += points
                    continue
                for c1, c2, end in zip(points[::3], points[1::3], points[2::3]):
                    start = pts[-1]
                    for t in (k / n for k in range(1, n + 1)):
                        pts.append((1 - t) ** 3 * start + 3 * (1 - t) ** 2 * t * c1 + 3 * (1 - t) * t * t * c2 + t ** 3 * end)
            pts = [p for i, p in enumerate(pts) if (p - pts[i - 1]).length > 1e-6]
            if pts:
                outlines.append([(p.x - w / 2, h / 2 - p.y) for p in pts])
    return outlines, w


def crossing(p1, p2, p3, p4):
    """Where segment p1-p2 crosses p3-p4, or None."""
    d = (p2[0] - p1[0]) * (p4[1] - p3[1]) - (p2[1] - p1[1]) * (p4[0] - p3[0])
    if abs(d) < 1e-12:
        return None
    t = ((p3[0] - p1[0]) * (p4[1] - p3[1]) - (p3[1] - p1[1]) * (p4[0] - p3[0])) / d
    u = ((p3[0] - p1[0]) * (p2[1] - p1[1]) - (p3[1] - p1[1]) * (p2[0] - p1[0])) / d
    return (p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1])) if 0 < t < 1 and 0 < u < 1 else None


def area(points):
    return sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1])) / 2


def untangled(pts):
    """An outline that crosses itself, cut at the crossing to the bigger of the two loops. The R's bowl dips over the
    top of its leg: the small loop that makes lies inside the rest, so the SVG fills the same shape without it."""
    n = len(pts)
    for i in range(n):
        for j in range(i + 2, n - (i == 0)):
            x = crossing(pts[i], pts[i + 1], pts[j], pts[(j + 1) % n])
            if x:
                return untangled(max((pts[:i + 1] + [x] + pts[j + 1:], [x] + pts[i + 1:j + 1]), key=lambda p: abs(area(p))))
    return pts


def srgb(color):
    return kit._to_srgb(np.array(color))
