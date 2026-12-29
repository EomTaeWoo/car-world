#!/usr/bin/env python3
"""점토 장난감 느낌의 그림을 3D로 만들어 렌더링한다(모두 오리지널 모델).

준비: Python 3.13에서 pip install bpy==5.2.6 pillow
사용법: python tools/art/build_3d.py <대상> [--preview] [--out 폴더]
대상: map | villages | street:<마을> | car_map | car_big | all
배치 좌표(data/map_layout.json)는 게임과 함께 쓴다. 자리를 바꾸면 map과 villages를 다시 만든다.
"""
import json, math, pathlib, random, sys, tempfile
import bpy
from mathutils import Vector
from PIL import Image, ImageChops

ROOT = pathlib.Path(__file__).resolve().parents[2]
LAYOUT = json.loads((ROOT / "data/map_layout.json").read_text())
PREVIEW = "--preview" in sys.argv
OUT = pathlib.Path(sys.argv[sys.argv.index("--out") + 1]) if "--out" in sys.argv else ROOT / "assets/sprites"
SAMPLES = 10 if PREVIEW else 40
SIN = math.sin(math.radians(LAYOUT["elevation"]))
CANVAS = (2560, 1440)          # 월드맵 그림(화면 1920x1080의 바깥까지)
IDS = list(LAYOUT["villages"])
rng = random.Random(7)

# ---------------------------------------------------------------- 도구


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]


_mats = {}


def mat(color, rough=.55, glow=0.0, bump=.12):
    key = (color, rough, glow, bump)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb(color), 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Coat Weight"].default_value = .15
    if glow:
        p.inputs["Emission Color"].default_value = (*rgb(color), 1)
        p.inputs["Emission Strength"].default_value = glow
    if bump:                   # 손으로 빚은 듯한 잔물결
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 5
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        b.inputs["Distance"].default_value = .1
        nt.links.new(n.outputs["Fac"], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    _mats[key] = m
    return m


class Group:
    """물건을 모아 한꺼번에 옮기고 돌리는 묶음"""

    def __init__(self, at=(0, 0, 0), turn=0.0, scale=1.0, parent=None):
        self.o = bpy.data.objects.new("g", None)
        bpy.context.collection.objects.link(self.o)
        self.o.location = at
        self.o.rotation_euler = (0, 0, math.radians(turn))
        self.o.scale = (scale,) * 3
        if parent:
            self.o.parent = parent.o

    def add(self, o, at, color, rot=(0, 0, 0), smooth=True, **kw):
        o.parent = self.o
        o.location = at
        o.rotation_euler = [math.radians(a) for a in rot]
        o.data.materials.clear()
        o.data.materials.append(color if isinstance(color, bpy.types.Material) else mat(color, **kw))
        if smooth and hasattr(o.data, "polygons"):
            o.data.shade_smooth()
        return o

    def blob(self, at, half, color, e=1.0, rot=(0, 0, 0), **kw):
        """둥근 덩어리. e=1은 타원체, 작을수록 네모에 가깝다"""
        nu, nv = 40, 20
        s = lambda x: math.copysign(abs(x) ** e, x)
        verts, faces = [], []
        for j in range(nv + 1):
            v = -math.pi / 2 + math.pi * j / nv
            for i in range(nu):
                u = 2 * math.pi * i / nu
                verts.append((half[0] * s(math.cos(v)) * s(math.cos(u)), half[1] * s(math.cos(v)) * s(math.sin(u)), half[2] * s(math.sin(v))))
        for j in range(nv):
            for i in range(nu):
                k = (i + 1) % nu
                faces.append((j * nu + i, j * nu + k, (j + 1) * nu + k, (j + 1) * nu + i))
        me = bpy.data.meshes.new("blob")
        me.from_pydata(verts, [], faces)
        me.update()
        o = bpy.data.objects.new("blob", me)
        bpy.context.collection.objects.link(o)
        return self.add(o, at, color, rot, **kw)

    def _bevel(self, o, r):
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = r, 4, "ANGLE", math.radians(40)
        return o

    def box(self, at, size, color, r=.06, rot=(0, 0, 0), **kw):
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object
        o.data.transform(__import__("mathutils").Matrix.Diagonal((*size, 1)))
        return self._bevel(self.add(o, at, color, rot, **kw), min(r, min(size) * .48))

    def cyl(self, at, radius, h, color, r=.04, top=None, rot=(0, 0, 0), n=40, **kw):
        bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=radius, radius2=radius if top is None else top, depth=h)
        o = self.add(bpy.context.object, at, color, rot, **kw)
        return self._bevel(o, min(r, h * .45)) if r else o

    def ring(self, at, radius, thick, color, rot=(0, 0, 0), **kw):
        bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=thick, major_segments=48, minor_segments=16)
        return self.add(bpy.context.object, at, color, rot, **kw)

    def flat(self, points, at, h, color, rot=(0, 0, 0), curved=True, bevel=.02, **kw):
        """점들을 이은 납작한 판. curved면 부드럽게 잇는다"""
        cu = bpy.data.curves.new("flat", "CURVE")
        cu.dimensions, cu.fill_mode, cu.extrude, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u = "2D", "BOTH", h, bevel, 3, 10
        if curved:
            sp = cu.splines.new("BEZIER")
            sp.bezier_points.add(len(points) - 1)
            for b, q in zip(sp.bezier_points, points):
                b.co = (*q, 0)
                b.handle_left_type = b.handle_right_type = "AUTO"
        else:
            sp = cu.splines.new("POLY")
            sp.points.add(len(points) - 1)
            for b, q in zip(sp.points, points):
                b.co = (*q, 0, 1)
        sp.use_cyclic_u = True
        o = bpy.data.objects.new("flat", cu)
        bpy.context.collection.objects.link(o)
        return self.add(o, at, color, rot, **kw)

    def tube(self, points, thick, color, flatten=1.0, at=(0, 0, 0), **kw):
        cu = bpy.data.curves.new("tube", "CURVE")
        cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = "3D", thick, 6, True
        sp = cu.splines.new("POLY")
        sp.points.add(len(points) - 1)
        for b, q in zip(sp.points, points):
            b.co = (*q, 1)
        o = bpy.data.objects.new("tube", cu)
        bpy.context.collection.objects.link(o)
        self.add(o, at, color, **kw)
        o.scale = (1, 1, flatten)
        return o

    def star(self, at, R, color, h=.05, rot=(90, 0, 0), **kw):
        pts = [((R if i % 2 == 0 else R * .55) * math.sin(i * math.pi / 5), (R if i % 2 == 0 else R * .55) * math.cos(i * math.pi / 5)) for i in range(10)]
        return self.flat(pts, at, h, color, rot, curved=False, bevel=R * .16, **kw)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    rng.seed(7)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = SAMPLES
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 5
    s.render.use_persistent_data = True
    s.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.62, .8, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .62
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle, sun.color = 3.1, math.radians(9), (1, .93, .8)
    o = bpy.data.objects.new("sun", sun)
    o.rotation_euler = (math.radians(38), math.radians(-28), 0)
    bpy.context.collection.objects.link(o)


def ortho(width, elevation, center=(0, 0, 0)):
    c = bpy.data.cameras.new("c")
    c.type, c.ortho_scale, c.clip_end = "ORTHO", width, 200
    o = bpy.data.objects.new("c", c)
    e = math.radians(elevation)
    o.location = Vector(center) + Vector((0, -math.cos(e), math.sin(e))) * 50
    o.rotation_euler = (math.pi / 2 - e, 0, 0)
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o


def render(size, transparent=False, factor=1.0):
    s = bpy.context.scene
    s.render.resolution_x, s.render.resolution_y = size
    s.render.resolution_percentage = int(100 * factor * (.5 if PREVIEW else 1))
    s.render.film_transparent = transparent
    f = tempfile.mktemp(suffix=".png")
    s.render.filepath = f
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    bpy.ops.render.render(write_still=True)
    im = Image.open(f).convert("RGBA")
    im.load()
    pathlib.Path(f).unlink()
    return im


def save(im, name, quality=92):
    OUT.mkdir(parents=True, exist_ok=True)
    im.save(OUT / f"{name}.webp", quality=quality, method=6, exact=False)
    print("저장", name, im.size, flush=True)


def ground(px, z=0.0):
    """화면 좌표(px) → 땅 위의 3D 자리"""
    return ((px[0] - 960) / 100, (540 - px[1]) / 100 / SIN, z)


# ---------------------------------------------------------------- 자연물

def tree(g, at, s=1.0, color="4FAE3F", fruit=None):
    t = Group(at, rng.uniform(0, 360), s, g)
    t.cyl((0, 0, .25), .11, .5, "9A6238", top=.08)
    for x, y, z, r in [(0, 0, .85, .42), (.26, .1, .68, .3), (-.24, .14, .7, .3), (0, -.26, .68, .3), (.05, .1, 1.1, .28)]:
        t.blob((x, y, z), (r, r, r * .92), color, bump=.5)
    if fruit:
        for i in range(7):
            a = i * 2.4
            t.blob((.4 * math.cos(a), .4 * math.sin(a), .62 + .09 * i), (.07,) * 3, fruit)


def pine(g, at, s=1.0):
    t = Group(at, 0, s, g)
    t.cyl((0, 0, .15), .09, .3, "9A6238")
    for z, r in [(.45, .42), (.78, .33), (1.08, .22)]:
        t.cyl((0, 0, z), r, .48, "3F9B4C", r=.08, top=.05, bump=.4)


def bush(g, at, s=1.0, color="55B446", dots=None):
    t = Group(at, rng.uniform(0, 360), s, g)
    for x, y, r in [(0, 0, .28), (.24, .04, .2), (-.22, .08, .21), (.03, -.2, .2)]:
        t.blob((x, y, r * .7), (r, r, r), color, bump=.5)
    if dots:
        for i in range(6):
            a = i * 1.05
            t.blob((.24 * math.cos(a), .24 * math.sin(a), .3), (.055, .055, .055), dots)


def flower(g, at, color="FFFFFF", s=1.0):
    t = Group(at, 0, s, g)
    t.cyl((0, 0, .09), .02, .18, "3F9B4C", r=0)
    for i in range(5):
        a = i * math.tau / 5
        t.blob((.085 * math.cos(a), .085 * math.sin(a), .2), (.06, .06, .035), color)
    t.blob((0, 0, .22), (.05, .05, .04), "FFD93D")


def rock(g, at, s=.2, color="C9C2BC"):
    g.blob((at[0], at[1], at[2] + s * .3), (s, s * .8, s * .65), color, e=.8, rot=(0, 0, rng.uniform(0, 180)), bump=.4)


def boat(g, at, hull="F2A93B", s=1.0):
    t = Group(at, 25, s, g)
    t.blob((0, 0, .08), (.42, .2, .14), hull, e=.8)
    t.blob((0, 0, .17), (.33, .13, .05), "C98B4E", e=.8)
    t.cyl((0, 0, .55), .025, .85, "9A6238", r=0)
    t.flat([(.04, .0), (.42, .0), (.04, .7)], (0, 0, .25), .01, "FFFFFF", (90, 0, 0), curved=False)
    t.flat([(-.04, .0), (-.26, .0), (-.04, .55)], (0, 0, .25), .01, "FFF3DC", (90, 0, 0), curved=False)


def cloud(g, at, s=1.0):
    t = Group(at, 0, s, g)
    for x, y, r in [(0, 0, .62), (.62, -.05, .46), (-.62, -.05, .48), (.28, .3, .5), (-.3, .28, .46), (1.02, -.12, .28), (-1.02, -.1, .3)]:
        t.blob((x, y, 0), (r, r, r * .8), "FFFFFF", glow=.12, bump=.15)


def tires(g, at, n=3, color="3B3945"):
    for i in range(n):
        g.ring((at[0], at[1], at[2] + .1 + i * .19), .19, .1, color)


def cone(g, at, s=1.0):
    t = Group(at, 0, s, g)
    t.box((0, 0, .03), (.32, .32, .06), "FF7A2F", r=.03)
    t.cyl((0, 0, .27), .13, .44, "FF7A2F", top=.035)
    t.cyl((0, 0, .27), .104, .13, "FFFFFF", top=.078, r=0)


def fence(g, a, b, color="B57A45"):
    d = Vector(b) - Vector(a)
    n = max(2, int(d.length / .32))
    turn = math.degrees(math.atan2(d.y, d.x))
    for i in range(n + 1):
        p = Vector(a) + d * i / n
        g.box((p.x, p.y, .18), (.07, .07, .36), color, r=.03)
    mid = (Vector(a) + Vector(b)) / 2
    for z in (.14, .27):
        g.box((mid.x, mid.y, z), (d.length, .04, .06), color, r=.02, rot=(0, 0, turn))


def wrench(g, at, s, color="FFFFFF"):
    t = Group(at, 0, s, g)
    t.o.rotation_euler = (0, math.radians(35), 0)
    t.box((0, 0, 0), (.17, .09, .75), color, r=.05)
    for z in (.42, -.42):
        for k in (-1, 1):
            t.box((k * .12, 0, z + math.copysign(.1, z)), (.12, .09, .28), color, r=.04)
        t.box((0, 0, z), (.32, .09, .15), color, r=.05)


def awning(g, at, w, a, b, n=6, turn=0):
    t = Group(at, turn, 1, g)
    for i in range(n):
        t.box(((i + .5) * w / n - w / 2, -.12, 0), (w / n * .98, .36, .07), a if i % 2 else b, r=.03, rot=(28, 0, 0))
        t.cyl(((i + .5) * w / n - w / 2, -.29, -.1), w / n / 2 * .98, .05, a if i % 2 else b, rot=(90, 0, 0), r=.02)


def mini_car(g, at, color, turn=0, s=.4):
    car(Group(at, turn, s, g), mat(color, .3), simple=True)


# ---------------------------------------------------------------- 마을 5개(원점은 마당 가운데, 앞은 -y)

def v_garage(g):
    b = Group((.15, .35, 0), 0, 1, g)
    arch = lambda w, h: [(-w, 0), (-w, h * .55), (-w * .8, h * .86), (0, h), (w * .8, h * .86), (w, h * .55), (w, 0)]
    def slab(w, h, y, d, c):
        # 아래가 평평한 둥근 지붕 모양
        pts = [(-w, 0)] + [(w * math.copysign(abs(math.cos(t)) ** .7, math.cos(t)), h * .5 + h * .5 * math.sin(t) ** .7) for t in [math.pi * (1 - i / 24) for i in range(25)]] + [(w, 0)]
        b.flat(pts, (0, y, 0), d / 2, c, (90, 0, 0), curved=False, bevel=.05)
    slab(1.08, 1.5, 0, 1.5, "F58A2E")
    slab(1.2, 1.66, .12, 1.25, "D9502B")
    slab(1.02, 1.42, -.02, 1.6, "F58A2E")
    slab(.8, 1.16, -.76, .16, "FFE3BF")
    slab(.66, 1.02, -.8, .16, "4A3A3A")
    for i in range(3):
        b.box((0, -.9, .98 - i * .1), (1.05 - .0 * i, .05, .08), "D8D2DC", r=.02)
    mini_car(b, (0, -1.0, .02), "4AA3F0", 0, .36)
    g.cyl((-1.35, -.1, .7), .07, 1.4, "A86B38")
    s = Group((-1.35, -.15, 1.65), 0, 1, g)
    s.box((0, 0, 0), (.98, .14, .98), "C4481F", r=.1)
    s.box((0, -.05, 0), (.82, .12, .82), "FF8A3C", r=.08)
    wrench(s, (0, -.15, 0), .62)
    tires(g, (-1.35, -.75, 0), 3); tires(g, (-.95, -.95, 0), 2); tires(g, (-1.6, -1.05, 0), 1)
    cone(g, (-1.85, -.7, 0), 1.0); cone(g, (1.15, -.85, 0), .8)
    g.box((1.5, .1, .16), (.36, .3, .32), "C98B4E", r=.04); g.box((1.62, -.3, .12), (.28, .2, .22), "E5432F", r=.04)
    g.cyl((1.65, .5, .45), .03, .9, "9A6238"); g.cyl((1.65, .5, .95), .46, .26, "FF9F45", top=.03, r=.02, n=10)
    fence(g, (1.2, 1.15, 0), (2.0, .85, 0))


def flag(g, at, w, h, nx=6, ny=4):
    t = Group(at, 0, 1, g)
    for i in range(nx):
        for j in range(ny):
            t.box(((i + .5) * w / nx, .06 * math.sin(i * 1.1), (j + .5) * h / ny), (w / nx * 1.02, .04, h / ny * 1.02),
                  "2E2C36" if (i + j) % 2 else "FFFFFF", r=.01, rot=(0, 0, 14 * math.cos(i * 1.1)))


def v_racing(g):
    t = Group((0, -.15, 0), 0, 1, g)
    ell = lambda a, b, n=48: [(a * math.cos(i * math.tau / n), b * math.sin(i * math.tau / n)) for i in range(n)]
    t.flat(ell(1.75, 1.0), (0, 0, .03), .03, "54525E")
    t.flat(ell(.72, .32), (0, 0, .06), .04, "7CC94A")
    for a, b, n in ((1.75, 1.0, 44), (.72, .32, 20)):
        for i in range(n):
            u = i * math.tau / n
            v = math.degrees(math.atan2(b * math.cos(u), -a * math.sin(u)))
            t.box((a * math.cos(u), b * math.sin(u), .1), (.235 if a > 1 else .2, .11, .12), "FFFFFF" if i % 2 else "F04A3C", r=.03, rot=(0, 0, v))
    for i in range(18):
        u = i * math.tau / 18
        t.box((1.24 * math.cos(u), .66 * math.sin(u), .068), (.18, .035, .01), "FFFFFF", r=0, rot=(0, 0, math.degrees(math.atan2(.66 * math.cos(u), -1.24 * math.sin(u)))))
    mini_car(t, (-1.12, -.32, .06), "F04A3C", 48, .27)
    mini_car(t, (1.15, .28, .06), "FFD93D", 215, .27)
    g.cyl((-1.55, .95, .95), .05, 1.9, "F4F1EC"); g.blob((-1.55, .95, 1.95), (.1,) * 3, "F04A3C")
    flag(g, (-1.5, .95, 1.1), 1.15, .75)
    h = Group((.95, 1.05, 0), 0, 1, g)
    h.box((0, 0, .35), (.85, .6, .7), "FFF1DC", r=.06)
    h.box((0, -.3, .3), (.5, .06, .4), "5A3B34", r=.03)
    for k in (-1, 1):
        h.box((k * .25, 0, .86), (.66, .8, .1), "E5432F", r=.04, rot=(0, k * 34, 0))
    awning(h, (0, -.32, .62), .8, "FFFFFF", "F04A3C")
    pts = []
    for i in range(15):
        x = -.35 + i * .165
        z = 1.6 - .1 * math.sin(i / 14 * math.pi)
        pts.append((x, 1.35, z))
        if i % 2:
            g.flat([(-.09, 0), (.09, 0), (0, -.2)], (x, 1.33, z), .008, ["F04A3C", "FFFFFF", "FFD93D"][i // 2 % 3], (90, 0, 0), curved=False, bevel=.005)
    g.tube(pts, .012, "FFFFFF")
    for x in (-.35, 1.96):
        g.cyl((x, 1.35, .8), .035, 1.6, "F4F1EC")
    tires(g, (1.75, .85, 0), 3); tires(g, (2.05, .6, 0), 2, "E5432F"); tires(g, (-1.95, .5, 0), 2, "E5432F")
    for p in ((-1.75, -.95), (1.75, -.95), (-2.05, -.2), (2.1, -.15)):
        cone(g, (*p, 0), .8)


def bolt(g, at, s, color):
    g.flat([(x * s, z * s) for x, z in ((.05, .5), (-.28, -.05), (-.04, -.05), (-.12, -.5), (.28, .1), (.03, .1), (.2, .5))], at, .03, color, (90, 0, 0), curved=False, bevel=.015)


def v_tuning(g):
    b = Group((.15, .5, 0), 0, 1, g)
    b.cyl((0, 0, .5), .82, 1.0, "D9C2F7", r=.08)
    b.blob((0, 0, 1.0), (.98, .98, .82), "9B4DE0", rough=.35)
    b.ring((0, 0, 1.02), .9, .1, "B77BF0")
    b.cyl((0, 0, 1.84), .14, .12, "B77BF0"); b.blob((0, 0, 1.95), (.12,) * 3, "C99BFF")
    b.box((0, -.78, .38), (.56, .16, .76), "F4E9FF", r=.07); b.box((0, -.84, .34), (.4, .12, .64), "5B3A78", r=.05)
    awning(b, (0, -.86, .86), .95, "FFFFFF", "9B4DE0")
    for k, c in ((-1, "FFC93D"), (1, "4AA3F0")):
        w = Group((k * 1.2, -.12, 0), 0, 1, b)
        w.box((0, 0, .4), (.62, .6, .8), "B795EA", r=.1)
        w.box((0, -.29, .38), (.42, .08, .4), "6B4A92", r=.05)
        w.blob((-.08, -.32, .28), (.09, .06, .09), "FF8FC0"); w.blob((.1, -.32, .28), (.09, .06, .09), "FFD93D")
        w.box((0, -.05, 1.12), (.92, .14, .58), "CFC9DA", r=.1); w.box((0, -.1, 1.12), (.78, .1, .45), "F3F0F8", r=.07)
        w.star((-.18, -.18, 1.12), .15, c, .02); bolt(w, (.18, -.18, 1.12), .36, "FF9F45" if k < 0 else "F0386B")
    for z, (x, y, r, c) in enumerate(((-1.0, -.85, .36, "FFC93D"), (-.25, -1.15, .42, "FF6FB0"), (.55, -1.3, .28, "35C2A0"), (1.55, -1.1, .36, "8E4BE0"))):
        pts = [(r * (1 + .28 * math.sin(i * 2.4 + x * 5)) * math.cos(i * math.tau / 11) * 1.25, r * (1 + .28 * math.sin(i * 2.4 + x * 5)) * math.sin(i * math.tau / 11)) for i in range(11)]
        g.flat(pts, (x, y, .02 + z * .012), .008, c, bevel=.015, rough=.2, bump=0)
    for x, y, c in ((-1.45, -.45, "F0386B"), (-1.15, -.3, "FFC93D"), (-.85, -.42, "2FB6C9"), (1.9, -.75, "8E4BE0")):
        g.cyl((x, y, .15), .12, .3, "F4F1EC", top=.14); g.cyl((x, y, .27), .143, .1, c, top=.147, r=.02)
    mini_car(g, (.95, -.95, 0), "A974F5", 28, .42)
    g.cyl((-1.75, .1, .45), .03, .9, "F4F1EC"); g.cyl((-1.75, .1, .95), .48, .28, "B77BF0", top=.03, r=.02, n=10)
    for x, y in ((-.7, 1.35), (.5, 1.5), (1.3, 1.3), (1.95, .9), (2.1, .3)):
        bush(g, (x, y, 0), 1.2, "9A62D8", "D7B0FF")


def bulbs(g, a, b, n=9):
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, i / n) - Vector((0, 0, .22 * math.sin(math.pi * i / n))) for i in range(n + 1)]
    g.tube([tuple(p) for p in pts], .012, "4A4458")
    for p in pts[1:-1]:
        g.blob((p.x, p.y, p.z - .05), (.05, .05, .06), "FFE27A", glow=1.6)
    for p in (a, b):
        g.cyl((p.x, p.y, p.z / 2), .04, p.z, "8C8494")


def v_cinema(g):
    g.box((-.1, -.55, .02), (3.3, 1.7, .05), "5A5866", r=.02)
    for x in (-1.55, -.9, -.25, .4, 1.05):
        g.box((x, -.35, .05), (.03, .75, .01), "F4F1EC", r=0)
    s = Group((0, .75, 0), 0, 1, g)
    s.box((0, 0, .85), (2.3, .3, 1.7), "2A3E9A", r=.14)
    s.blob((0, 0, 1.62), (.95, .15, .32), "2A3E9A", e=.7)
    for k in (-1, 1):
        s.box((k * 1.35, .02, .5), (.62, .28, 1.0), "22327F", r=.13)
        s.star((k * 1.35, -.18, .78), .17, "FFC93D")
    s.box((0, -.14, .85), (1.86, .1, 1.2), "D9DCEE", r=.05)
    s.box((0, -.18, .85), (1.68, .08, 1.02), "1E2C78", r=.03, glow=.25, bump=0)
    s.blob((.42, -.23, .85), (.22, .03, .22), "FFF4CF", glow=.5, bump=0)
    for x in (.35, .49):
        s.blob((x, -.265, .89), (.022, .01, .03), "4A4458")
    s.blob((.42, -.265, .8), (.05, .01, .02), "E8788A")
    s.star((-.42, -.24, .98), .17, "FFD93D", .015, glow=.4)
    for x, z in ((-.65, .6), (-.1, .62), (-.05, 1.15), (.72, 1.22), (.72, .5)):
        s.star((x, -.24, z), .045, "FFFFFF", .006, glow=.6)
    s.star((0, -.2, 1.86), .32, "FFC93D")
    for x in (-.95, -.62, .62, .95):
        s.blob((x, -.17, 1.58 if abs(x) < .8 else 1.5), (.055,) * 3, "FFE9A0", glow=1.5)
    p = Group((1.55, -.15, 0), 0, 1, g)
    p.cyl((0, 0, .36), .28, .72, "FFFFFF", top=.36)
    for i in range(8):
        a = i * math.tau / 8
        p.box((.325 * math.cos(a), .325 * math.sin(a), .36), (.03, .13, .7), "F04A3C", r=.01, rot=(0, 6.4, math.degrees(a)))
    for i in range(26):
        a, q = i * 2.4, .33 * math.sqrt(i / 26)
        p.blob((q * math.cos(a), q * math.sin(a), .88 - q * .55 + rng.uniform(-.03, .03)), (.095, .095, .085), "FFF3C4" if i % 3 else "FFE08A", bump=.6)
    for i, c in enumerate(("FF8FC0", "A974F5", "FFC93D", "4AA3F0")):
        mini_car(g, (-1.22 + i * .65, -.45, .04), c, 180, .27)
    k = Group((1.35, -1.25, 0), 0, 1, g)
    k.box((0, 0, .22), (.6, .4, .44), "C98B4E", r=.04)
    for x in (-.26, .26):
        k.cyl((x, -.15, .5), .025, .7, "F4F1EC")
    awning(k, (0, .02, .86), .78, "FFFFFF", "F04A3C")
    bulbs(g, (-1.95, .4, 1.15), (-1.95, -1.35, 1.0)); bulbs(g, (1.95, -1.35, 1.0), (2.15, .4, 1.15))


def v_study(g):
    h = Group((-.35, .8, 0), 0, 1, g)
    h.cyl((0, 0, .45), .72, .9, "FFF1D6", r=.08)
    h.blob((0, 0, .9), (.9, .9, .72), "3FA84A", rough=.45)
    h.ring((0, 0, .92), .82, .09, "2F8F3E")
    for k in (-1, 1):
        h.blob((k * .16, 0, 1.78), (.2, .1, .06), "7EDC5A", rot=(0, -k * 25, 0))
    h.cyl((0, 0, 1.66), .035, .2, "5CBF45")
    h.box((0, -.68, .34), (.46, .14, .68), "7CC94A", r=.12); h.box((0, -.73, .3), (.32, .12, .54), "8A4F2C", r=.08)
    h.blob((.1, -.8, .3), (.025,) * 3, "FFD93D")
    for k in (-1, 1):
        h.box((k * .46, -.53, .5), (.24, .08, .28), "FFD36B", r=.06, rot=(0, 0, k * 40), glow=.3)
    bk = Group((0, -.74, 1.2), 0, 1, h)
    for k in (-1, 1):
        bk.box((k * .12, 0, 0), (.25, .05, .24), "FFFFFF", r=.02, rot=(-28, k * 8, 0))
    b = Group((.35, -.7, 0), 0, 1, g)
    b.box((0, 0, .05), (2.7, 1.25, .1), "2F9A45", r=.05)
    for k in (-1, 1):
        b.blob((k * .63, 0, .1), (.62, .56, .22), "FFF6E2", e=.35, bump=.05)
        for i in range(4):
            b.box((k * .63, .3 - i * .2, .325), (.8, .035, .008), "C9BFAE", r=0)
    b.box((0, 0, .2), (.05, 1.1, .2), "E9DCC0", r=.02)
    for x, y, cs in ((-.95, .3, ("4AA3F0", "FFC93D", "FF6FA0")), (.95, .32, ("35C2A0", "4AA3F0", "FFC93D", "FF6FA0"))):
        for i, c in enumerate(cs):
            b.box((x, y, .38 + i * .1), (.38, .27, .09), c, r=.03, rot=(0, 0, i * 9 - 8))
    pc = Group((-1.5, .25, .82), 0, 1, g)
    pc.o.rotation_euler = (math.radians(-6), math.radians(-14), 0)
    pc.cyl((0, 0, .1), .15, 1.1, "FFC21F", n=6, r=.02); pc.cyl((0, 0, -.58), .03, .28, "F3D3A0", top=.15, r=0); pc.cyl((0, 0, -.7), .01, .08, "4A4458", top=.045, r=0)
    pc.cyl((0, 0, .7), .16, .14, "C9CCD6"); pc.cyl((0, 0, .85), .155, .22, "FF8FA8", r=.06)
    tree(g, (.95, .95, 0), 1.15, "4FAE3F", "E5432F")
    for i, (c, x) in enumerate((("FF8A7A", 1.35), ("4AA3F0", 1.72), ("A974F5", 1.53))):
        g.box((x, .15, .15 if i < 2 else .45), (.3, .3, .3), c, r=.05, rot=(0, 0, 8 * i))
        g.star((x, .15 - .17, .15 if i < 2 else .45), .08, "FFFFFF", .008)


VILLAGES = {"garage": v_garage, "racing": v_racing, "tuning": v_tuning, "cinema": v_cinema, "study": v_study}

# ---------------------------------------------------------------- 자동차(앞은 -y)


def car(g, paint, simple=False, happy=False, spin=0.0):
    g.blob((0, 0, .72), (.95, 1.35, .5), paint, e=.62)
    g.blob((0, .22, 1.22), (.76, .86, .56), paint, e=.7)
    glass = mat("BFE9FF", .15, .15, 0)
    g.blob((0, -.36, 1.3), (.6, .3, .32), glass, e=.6, rot=(-22, 0, 0))
    g.blob((0, .82, 1.3), (.55, .27, .28), glass, e=.6, rot=(20, 0, 0))
    for k in (-1, 1):
        g.blob((k * .6, .22, 1.3), (.19, .52, .28), glass, e=.6, rot=(0, k * -10, 0))
        g.blob((k * .97, -.35, 1.08), (.13, .1, .13), paint, e=.8)
        g.blob((k * .62, 1.27, .82), (.13, .08, .1), "FF5A4F", e=.7)
        for y in (-.78, .78):
            w = Group((k * .84, y, .33), 0, 1, g)
            w.o.rotation_euler = (spin, 0, 0)
            w.cyl((0, 0, 0), .33, .26, "35333F", rot=(0, 90, 0), r=.09)
            w.cyl((k * .1, 0, 0), .19, .12, "FFFFFF", rot=(0, 90, 0), r=.03)
            if not simple:
                for a in (0, 60, 120):
                    w.box((k * .165, 0, 0), (.02, .06, .32), "B9B2CC", r=.01, rot=(a, 0, 0))
                w.cyl((k * .165, 0, 0), .06, .05, "8F87A6", rot=(0, 90, 0), r=.02)
        # 얼굴
        ex = k * .44
        if happy:
            g.tube([(ex + .2 * math.cos(t), -1.38 + .12 * abs(math.cos(t)), .82 + .2 * math.sin(t)) for t in [math.pi * i / 12 for i in range(13)]], .045, "2E2836")
        else:
            g.blob((ex, -1.22, .88), (.27, .16, .3), "FFFFFF", rough=.2, bump=0)
            g.blob((ex - k * .04, -1.33, .88), (.17, .08, .2), "2C211F" if simple else "4A7FC0", rough=.2, bump=0)
            if not simple:
                g.blob((ex - k * .04, -1.365, .9), (.135, .06, .165), "1D1824", rough=.2, bump=0)
                g.blob((ex - k * .04 + .05, -1.42, .97), (.05, .02, .06), "FFFFFF", glow=.8, bump=0)
        if not simple:
            g.blob((k * .66, -1.2, .56), (.13, .09, .085), "FF8FA8", bump=0)
    if not simple:
        pts = [(.3 * math.cos(math.pi + math.pi * i / 14), (.3 if happy else .24) * math.sin(math.pi + math.pi * i / 14)) for i in range(15)]
        g.flat(pts, (0, -1.33, .68), .025, "5A1F2A", (90, 0, 0), curved=False, bevel=.025, bump=0)
        g.blob((0, -1.37, .52 if not happy else .48), (.14, .03, .07), "FF7F8F", bump=0)


# ---------------------------------------------------------------- 장면

SAND = [(40, 430), (70, 260), (230, 160), (480, 110), (700, 130), (840, 60), (1120, 50), (1290, 130), (1540, 90), (1790, 190), (1890, 370),
        (1870, 540), (1760, 610), (1850, 740), (1850, 930), (1700, 1030), (1420, 1060), (1230, 1110), (1190, 1400), (780, 1400), (770, 1110), (560, 1060), (260, 1050), (70, 960), (30, 790), (120, 640)]


def bezier(road, n=24):
    p = [LAYOUT["nodes"][road["from"]], *road["bend"], LAYOUT["nodes"][road["to"]]]
    out = []
    for i in range(n + 1):
        t = i / n
        w = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
        out.append(tuple(sum(w[k] * p[k][a] for k in range(4)) for a in (0, 1)))
    return out


def shrink(points, d):
    cx, cy = 960, 600
    out = []
    for i, (x, y) in enumerate(points):
        a, b = points[i - 1], points[(i + 1) % len(points)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        n = math.hypot(tx, ty)
        out.append((x - ty / n * d, y + tx / n * d))
    return out


def plan(points):
    return [ground(p)[:2] for p in points]


def water_pool(g, px, rx, ry):
    p = [(px[0] + rx * (1 + .1 * math.sin(i * 2.1)) * math.cos(i * math.tau / 12), px[1] + ry * (1 + .1 * math.sin(i * 2.1)) * math.sin(i * math.tau / 12)) for i in range(12)]
    g.flat(plan([(px[0] + (x - px[0]) * 1.12, px[1] + (y - px[1]) * 1.16) for x, y in p]), (0, 0, .0), .01, "E9CF97", bevel=.03)
    g.flat(plan(p), (0, 0, .02), .015, "4FC3E8", bevel=.01, rough=.12, bump=.4)
    for i in range(0, 12, 2):
        q = ground((px[0] + (p[i][0] - px[0]) * 1.1, px[1] + (p[i][1] - px[1]) * 1.13), .0)
        rock(g, q, rng.uniform(.09, .14))


def do_map():
    reset()
    ortho(CANVAS[0] / 100, LAYOUT["elevation"])
    g = Group()
    g.box((0, 0, -.62), (60, 60, .1), "35B5DC", r=0, rough=.2, bump=.8)
    g.flat(plan(shrink(SAND, -46)), (0, 0, -.56), .0, "6FD3EA", bevel=.0, rough=.3)
    g.flat(plan(shrink(SAND, -20)), (0, 0, -.54), .0, "D8F6FB", bevel=.0, rough=.4)
    g.flat(plan(SAND), (0, 0, -.42), .1, "F3D9A2", bevel=.14, bump=.3)
    g.flat(plan(shrink(SAND, 42)), (0, 0, -.2), .1, "86C940", bevel=.1, bump=.45)
    for x, y, k in ((420, 560, 2.0), (1300, 420, 1.8), (1600, 640, 1.9), (350, 300, 1.4), (820, 330, 1.5), (640, 780, 1.7), (1240, 800, 1.5), (1660, 310, 1.2)):
        g.blob(ground((x, y), -.03), (k, k * .8, .05), "9AD552", bump=.4)
    for i, road in enumerate(LAYOUT["roads"]):       # 겹치는 곳이 얼룩지지 않게 조금씩 높인다
        pts = [ground(p, i * .003) for p in bezier(road)]
        w = LAYOUT["road_width"] / 200
        g.tube(pts, w + .07, "D9B877", .10, (0, 0, -.02)); g.tube(pts, w, "F7E3B5", .13)
        for q in (pts[0], pts[-1]):
            g.blob((q[0], q[1], -.02), (w + .07, w + .07, .046), "D9B877"); g.blob(q, (w, w, .0563), "F7E3B5")
    for road in LAYOUT["roads"]:       # 가운데 점선
        pts = [Vector(ground(p, .06)) for p in bezier(road, 200)]
        run, on = 0.0, False
        for a, b in zip(pts, pts[1:]):
            run += (b - a).length
            if run > .56:
                run = 0
                far = all((Vector(ground(LAYOUT["nodes"][n], .06)) - a).length > .55 for n in LAYOUT["nodes"])
                if far:
                    g.box(tuple(a), (.26, .07, .02), "FFFFFF", r=.01, rot=(0, 0, math.degrees(math.atan2(b.y - a.y, b.x - a.x))))
    water_pool(g, (760, 660), 90, 46)
    water_pool(g, (1190, 700), 84, 42)
    boat(g, ground((1200, 700), .05), "F04A3C", .7)
    for x, y in ((735, 650), (785, 672)):
        g.blob(ground((x, y), .06), (.12, .12, .015), "5CBF45")
    for x, y, s in ((600, 290, 1.0), (650, 350, .8), (150, 330, 1.0), (690, 225, .9), (1240, 250, 1.0), (1290, 330, .8), (1800, 330, .9), (170, 660, 1.0), (590, 640, .95), (1330, 640, 1.0), (1680, 620, 1.0), (1790, 860, 1.0), (640, 1010, .9), (1280, 1010, .9), (130, 880, .95)):
        tree(g, ground((x, y)), s, rng.choice(("4FAE3F", "5DBB45", "3F9F45")), rng.choice((None, None, "F04A3C")))
    for x, y, s in ((110, 390, 1.0), (545, 240, 1.0), (735, 300, .8), (1390, 210, 1.0), (1850, 480, .9), (1740, 690, .9), (110, 760, .9)):
        pine(g, ground((x, y)), s)
    for x, y in ((700, 420), (820, 480), (1110, 470), (840, 740), (1070, 760), (520, 590), (250, 620), (1420, 590), (1560, 590), (840, 1010), (1090, 1000), (560, 980), (1330, 960), (210, 1000), (1650, 1000)):
        bush(g, ground((x, y)), rng.uniform(.7, 1.1), rng.choice(("55B446", "6CC24A")), rng.choice((None, "FFFFFF", "FF8FC0", "FFD93D")))
    for i in range(46):
        x, y = rng.uniform(130, 1790), rng.uniform(210, 1000)
        near = min(math.hypot(x - q[0], y - q[1]) for r in LAYOUT["roads"] for q in bezier(r))
        home = min(max(abs(x - v["at"][0]) / 230, abs(y - v["at"][1]) / 150) for v in LAYOUT["villages"].values())
        if near > 75 and home > 1:
            flower(g, ground((x, y)), rng.choice(("FFFFFF", "FF8FC0", "FFB347", "C99BFF", "FF7A6B")), rng.uniform(.9, 1.3))
    for x, y, c in ((60, 610, "FF8A80"), (25, 700, "C9C2BC"), (1880, 640, "FF8A80"), (1910, 700, "C9C2BC"), (330, 1075, "FF8A80"), (1880, 1010, "C9C2BC"), (520, 85, "C9C2BC"), (1330, 70, "FF8A80")):
        rock(g, ground((x, y + 35), -.55), rng.uniform(.24, .36), c)
    boat(g, ground((-90, 480), -.5), "F2A93B", 1.2); boat(g, ground((2010, 800), -.5), "2F6FC0", 1.2); boat(g, ground((1880, 110), -.5), "FF8FC0", .8)
    for x, y, s in ((-160, 90, 1.5), (2080, 260, 1.4), (-130, 1130, 1.6), (2080, 1180, 1.6), (380, -70, 1.2), (1500, -90, 1.2)):
        cloud(g, ground((x, y + 130), 2.0), s)
    im = render(CANVAS)
    print("바다색", im.resize((1, 1), box=(0, im.height * .55, 40, im.height * .8)).getpixel((0, 0)))
    save(im.convert("RGB"), "map", 90)


def do_villages():
    for vid in IDS:
        reset()
        v = LAYOUT["villages"][vid]
        ortho(6.4, LAYOUT["elevation"], (0, 0, .55 / math.cos(math.radians(LAYOUT["elevation"]))))   # 그림 가운데 = 마당에서 55px 위
        bpy.ops.mesh.primitive_plane_add(size=30)
        bpy.context.object.is_shadow_catcher = True
        bpy.context.object.data.materials.append(mat("86C940"))
        VILLAGES[vid](Group((0, 0, 0), v["turn"]))
        save(render((1280, 1100), True), f"village_{vid}")


SKY = {"garage": ("FFD9A0", "FFF3DC"), "racing": ("8FD6FF", "E8F8FF"), "tuning": ("C9A8FF", "F6EAFF"), "cinema": ("4B55B8", "C9A0E0"), "study": ("9BE0D0", "F2FFE8")}


def do_street(vid):
    """마을 화면 배경: 낮은 눈높이의 거리. 길은 화면 아래쪽을 가로지른다"""
    reset()
    s = bpy.context.scene
    c = bpy.data.cameras.new("c")
    c.lens, c.clip_end = 42, 300
    o = bpy.data.objects.new("c", c)
    o.location, o.rotation_euler = (0, -11.5, 1.95), (math.radians(85), 0, 0)
    bpy.context.collection.objects.link(o)
    s.camera = o
    g = Group()
    g.box((0, 10, -.3), (120, 60, .6), "86C940", r=0, bump=.5)
    g.box((0, -3.3, .02), (80, 3.5, .06), "D9B877", r=.02); g.box((0, -3.3, .05), (80, 3.2, .06), "F7E3B5", r=.02)
    for i in range(-14, 15):
        g.box((i * 1.3, -3.3, .085), (.65, .13, .01), "FFFFFF", r=0)
    for x, y, r in ((-14, 26, 9), (0, 32, 10), (15, 27, 9.5), (-28, 30, 11), (30, 30, 11)):
        g.blob((x, y, -2), (r, r * .6, r * .42), "9AD84F", bump=.2)
    VILLAGES[vid](Group((0, 2.3, 0), 0, 1.4, g))
    for x, y, k in ((-6.2, 2.5, 1.9), (6.4, 2.8, 2.0), (-8.5, 5, 2.2), (9, 5.5, 2.2), (-4.8, 6, 1.8), (5, 6.5, 1.8), (-11, 3, 2), (11.5, 3, 2)):
        tree(g, (x, y, 0), k, rng.choice(("4FAE3F", "5DBB45")), rng.choice((None, "F04A3C")))
    for i in range(26):
        x = rng.uniform(-9, 9)
        flower(g, (x, rng.uniform(-6.3, -5.4) if i % 2 else rng.uniform(-1.2, -.6), 0), rng.choice(("FFFFFF", "FF8FC0", "FFB347", "C99BFF")), 1.6)
    for x in (-6.6, -5.1, 5.2, 6.8):
        bush(g, (x, .2, 0), 1.6, "55B446", rng.choice(("FFFFFF", "FF8FC0")))
    for x, y, z, k in ((-8, 24, 7.0, 1.3), (7.5, 24, 7.6, 1.5), (17, 26, 6.4, 1.3), (-18, 26, 7.4, 1.4)):
        cloud(g, (x, y, z), k)
    w = s.world.node_tree           # 하늘은 카메라에만 보이는 그러데이션
    out = w.nodes["World Output"]; base = w.nodes["Background"]
    top, low = SKY[vid]
    co = w.nodes.new("ShaderNodeTexCoord"); sep = w.nodes.new("ShaderNodeSeparateXYZ"); ramp = w.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*rgb(low), 1); ramp.color_ramp.elements[1].color = (*rgb(top), 1); ramp.color_ramp.elements[1].position = .38
    sky = w.nodes.new("ShaderNodeBackground"); mix = w.nodes.new("ShaderNodeMixShader"); lp = w.nodes.new("ShaderNodeLightPath")
    w.links.new(co.outputs["Generated"], sep.inputs[0]); w.links.new(sep.outputs[2], ramp.inputs[0]); w.links.new(ramp.outputs[0], sky.inputs[0])
    w.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0]); w.links.new(base.outputs[0], mix.inputs[1]); w.links.new(sky.outputs[0], mix.inputs[2]); w.links.new(mix.outputs[0], out.inputs[0])
    save(render(CANVAS).convert("RGB"), f"street_{vid}", 88)


def car_frame(size, elevation, turn, width, lift, **kw):
    """자동차 한 장과, 색을 입힐 자리(차체)만 흰 마스크 한 장"""
    reset()
    bpy.context.scene.cycles.samples = 8 if PREVIEW else 32
    ortho(width, elevation, (0, 0, lift))
    paint = mat("F2F2F2", .3, 0, .05)
    car(Group((0, 0, 0), turn), paint, **kw)
    color = render((size, size), True)
    for m in bpy.data.materials:       # 마스크: 차체는 흰빛, 나머지는 검정
        nt = m.node_tree
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (1, 1, 1, 1) if m == paint else (0, 0, 0, 1)
        nt.links.new(e.outputs[0], nt.nodes["Material Output"].inputs[0])
    bpy.context.scene.cycles.use_denoising = False
    mask = render((size, size), True)
    return color, mask


def atlas(frames, columns, name):
    w, h = frames[0][0].size
    rows = math.ceil(len(frames) / columns)
    for k, suffix in ((0, ""), (1, "_mask")):
        sheet = Image.new("RGBA", (w * columns, h * rows))
        for i, f in enumerate(frames):
            sheet.paste(f[k], (i % columns * w, i // columns * h))
        if k:
            sheet = sheet.convert("RGB")
        save(sheet, name + suffix, 90)


def do_car_map():
    """월드맵용: 16방향(0=화면 아래쪽을 봄, 반시계로 22.5도씩)"""
    atlas([car_frame(256, LAYOUT["elevation"], i * 22.5, 3.6, .7, spin=i) for i in range(16)], 4, "car_map")


def do_car_big():
    """마을 화면용(오른쪽 앞 3/4): 달리는 바퀴 4장, 기쁜 얼굴 1장, 앞모습 1장"""
    f = [car_frame(640, 14, 38, 3.7, .85, spin=math.radians(15 * i)) for i in range(4)]
    f.append(car_frame(640, 14, 38, 3.7, .85, happy=True))
    f.append(car_frame(640, 14, 24, 3.7, .85))
    body, mask = f[-1]               # 앱 아이콘: 노란 자동차
    tint = Image.composite(ImageChops.multiply(body, Image.new("RGBA", body.size, (255, 217, 61, 255))), body, mask.convert("L"))
    icon = Image.new("RGBA", body.size, (111, 211, 234, 255))
    icon.alpha_composite(tint)
    icon.convert("RGB").resize((256, 256)).save(OUT / "icon.png")
    atlas(f, 3, "car_big")


if __name__ == "__main__":
    for target in [a for a in sys.argv[1:] if a in ("map", "villages", "car_map", "car_big", "all") or a.startswith("street:")]:
        if target == "all":
            do_map(); do_villages(); do_car_map(); do_car_big()
            for v in IDS:
                do_street(v)
        elif target.startswith("street:"):
            do_street(target[7:])
        else:
            {"map": do_map, "villages": do_villages, "car_map": do_car_map, "car_big": do_car_big}[target]()
