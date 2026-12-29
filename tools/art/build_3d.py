#!/usr/bin/env python3
"""점토 장난감 느낌의 그림을 3D로 만들어 렌더링한다(모두 오리지널 모델).

준비: Python 3.13에서 pip install bpy==5.2.6 pillow
사용법: python tools/art/build_3d.py <대상> [--preview] [--out 폴더]
대상: map | villages | street:<마을> | street:plain | street:night | lane:<마을> | street_props | prop:<이름> | sky | room | car_map | car_big | car_side | cast | cast:<이름> | cast_run:<이름> | props | track | race_props | all
배치 좌표(data/map_layout.json)는 게임과 함께 쓴다. 자리를 바꾸면 map과 villages를 다시 만든다.
"""
import json, math, pathlib, random, sys, tempfile
import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageChops

ROOT = pathlib.Path(__file__).resolve().parents[2]
LAYOUT = json.loads((ROOT / "data/map_layout.json").read_text())
PREVIEW = "--preview" in sys.argv
OUT = pathlib.Path(sys.argv[sys.argv.index("--out") + 1]) if "--out" in sys.argv else ROOT / "assets/sprites"
SHAPES = json.loads((ROOT / "data/car_shapes.json").read_text())      # 자동차 종류별 카메라와 바퀴·스티커 자리(게임과 함께 쓴다)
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
    p.inputs["Coat Weight"].default_value = .15 if rough < 1 else 0
    if rough >= 1:             # 반사가 전혀 없는 바닥(이어 붙이는 그림의 이음매 방지)
        p.inputs["Specular IOR Level"].default_value = 0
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


def grade(im):
    """더 밝고 선명하게: 가운데 밝기를 조금 올리고 색을 진하게. 모든 그림에 똑같이 써서 화면끼리 어울리게 한다"""
    a = np.asarray(im).astype("float32") / 255
    c = a[..., :3]
    c = c ** .95
    c = c + .22 * c * (1 - c) * (2 * c - 1)                  # 어두운 곳은 더 어둡게, 밝은 곳은 더 밝게
    grey = c @ np.array([.3, .59, .11], "float32")
    c = grey[..., None] + (c - grey[..., None]) * 1.14
    out = a.copy(); out[..., :3] = np.clip(c, 0, 1)
    return Image.fromarray((out * 255 + .5).astype("uint8"), im.mode)


def save(im, name, quality=92):
    OUT.mkdir(parents=True, exist_ok=True)
    if not name.endswith("_mask"):
        im = grade(im)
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


ROLL = 0.0                     # 등장인물의 바퀴가 구른 각도(do_cast가 바꾼다)


def wheels(g, spin=None, simple=False, x=.84, ys=(-.78, .78), missing=0):
    """missing=-1이면 왼쪽 바퀴 자리를 비우고 축만 남긴다(타이어 미션)"""
    spin = ROLL if spin is None else spin
    for k in (-1, 1):
        for y in ys:
            if k == missing:
                g.cyl((k * (x - .02), y, .36), .3, .2, "4A4458", rot=(0, 90, 0), r=.05)
                g.cyl((k * (x + .08), y, .36), .1, .12, "B9B2CC", rot=(0, 90, 0), r=.03)
                continue
            w = Group((k * x, y, .33), 0, 1, g)
            w.o.rotation_euler = (spin, 0, 0)
            w.cyl((0, 0, 0), .33, .26, "35333F", rot=(0, 90, 0), r=.09)
            w.cyl((k * .1, 0, 0), .19, .12, "FFFFFF", rot=(0, 90, 0), r=.03)
            if not simple:
                for a in (0, 60, 120):
                    w.box((k * .165, 0, 0), (.02, .06, .32), "B9B2CC", r=.01, rot=(a, 0, 0))
                w.cyl((k * .165, 0, 0), .06, .05, "8F87A6", rot=(0, 90, 0), r=.02)


def face(g, happy=False, simple=False):
    """happy: False 보통, True 기쁨, "wow" 놀람, "sleepy" 졸림"""
    wow, sleepy, happy = happy == "wow", happy == "sleepy", happy is True
    for k in (-1, 1):
        ex = k * .44
        if sleepy:                   # 감은 눈: 아래로 굽은 선
            g.tube([(ex + .2 * math.cos(t), -1.38 + .12 * abs(math.cos(t)), .88 - .12 * math.sin(t)) for t in [math.pi * i / 12 for i in range(13)]], .04, "2E2836")
        elif wow:                    # 동그랗게 커진 눈과 올라간 눈썹
            g.blob((ex, -1.22, .92), (.31, .17, .35), "FFFFFF", rough=.2, bump=0)
            g.blob((ex - k * .02, -1.37, .92), (.14, .07, .165), "4A7FC0", rough=.2, bump=0)
            g.blob((ex - k * .02, -1.4, .92), (.1, .055, .12), "1D1824", rough=.2, bump=0)
            g.blob((ex - k * .02 + .045, -1.45, .98), (.045, .02, .05), "FFFFFF", glow=.8, bump=0)
            g.tube([(ex + .17 * math.cos(t), -1.24, 1.32 + .07 * math.sin(t)) for t in [math.pi * i / 8 for i in range(9)]], .032, "2E2836")
        elif happy:
            g.tube([(ex + .2 * math.cos(t), -1.38 + .12 * abs(math.cos(t)), .82 + .2 * math.sin(t)) for t in [math.pi * i / 12 for i in range(13)]], .045, "2E2836")
        else:
            g.blob((ex, -1.22, .88), (.27, .16, .3), "FFFFFF", rough=.2, bump=0)
            g.blob((ex - k * .04, -1.33, .88), (.17, .08, .2), "2C211F" if simple else "4A7FC0", rough=.2, bump=0)
            if not simple:
                g.blob((ex - k * .04, -1.365, .9), (.135, .06, .165), "1D1824", rough=.2, bump=0)
                g.blob((ex - k * .04 + .05, -1.42, .97), (.05, .02, .06), "FFFFFF", glow=.8, bump=0)
        if not simple:
            g.blob((k * .66, -1.2, .56), (.13, .09, .085), "FF8FA8", bump=0)
    if wow or sleepy:                # 동그란 입, 졸리면 작게
        k = 1 if wow else .55
        g.blob((0, -1.35, .55), (.13 * k, .06, .16 * k), "5A1F2A", bump=0)
        g.blob((0, -1.395, .55 - .07 * k), (.08 * k, .025, .05 * k), "FF7F8F", bump=0)
    elif not simple:
        pts = [(.3 * math.cos(math.pi + math.pi * i / 14), (.3 if happy else .24) * math.sin(math.pi + math.pi * i / 14)) for i in range(15)]
        g.flat(pts, (0, -1.33, .68), .025, "5A1F2A", (90, 0, 0), curved=False, bevel=.025, bump=0)
        g.blob((0, -1.37, .52 if not happy else .48), (.14, .03, .07), "FF7F8F", bump=0)


GLASS = ("BFE9FF", .15, .15, 0)


def car(g, paint, simple=False, happy=False, spin=None, missing=0):
    g.blob((0, 0, .72), (.95, 1.35, .5), paint, e=.62)
    g.blob((0, .22, 1.22), (.76, .86, .56), paint, e=.7)
    glass = mat(*GLASS)
    g.blob((0, -.36, 1.3), (.6, .3, .32), glass, e=.6, rot=(-22, 0, 0))
    g.blob((0, .82, 1.3), (.55, .27, .28), glass, e=.6, rot=(20, 0, 0))
    for k in (-1, 1):
        g.blob((k * .6, .22, 1.3), (.19, .52, .28), glass, e=.6, rot=(0, k * -10, 0))
        g.blob((k * .97, -.35, 1.08), (.13, .1, .13), paint, e=.8)
        g.blob((k * .62, 1.27, .82), (.13, .08, .1), "FF5A4F", e=.7)
    wheels(g, spin, simple, missing=missing)
    face(g, happy, simple)


# ---------------------------------------------------------------- 등장인물(안내자와 친구 자동차)

def c_guide(g, happy):
    """정비소 아저씨: 파란 모자, 콧수염, 지붕 위 공구"""
    car(g, mat("F58A2E", .3, 0, .05), happy=happy)
    h = Group((0, -.05, 1.72), 0, 1, g)
    h.blob((0, .05, .1), (.55, .55, .3), "2F6FD0", e=.8)
    h.blob((0, -.5, .02), (.46, .34, .06), "2458AE", e=.8, rot=(8, 0, 0))
    h.cyl((0, -.5, .2), .15, .06, "FFD93D", rot=(78, 0, 0))
    for k in (-1, 1):
        g.blob((k * .17, -1.44, .7), (.23, .08, .095), "6B3F24", rot=(0, k * 16, 0), bump=.4)
        g.blob((k * .36, -1.43, .66), (.1, .06, .07), "6B3F24", rot=(0, k * -30, 0), bump=.4)
        g.blob((k * .44, -1.26, 1.22), (.2, .07, .06), "6B3F24", rot=(0, k * 12, 0), bump=.4)


def c_bus(g, happy):
    paint = mat("35B57A", .3, 0, .05)
    g.blob((0, .15, 1.12), (.98, 1.5, .92), paint, e=.4)
    g.blob((0, .15, 1.98), (.84, 1.3, .12), "FFFFFF", e=.5)
    glass = mat(*GLASS)
    g.blob((0, -1.24, 1.55), (.78, .14, .3), glass, e=.45)
    for k in (-1, 1):
        for y in (-.75, .1, .95):
            g.blob((k * .93, y, 1.5), (.09, .34, .26), glass, e=.45)
        g.box((k * .97, .15, .95), (.04, 2.5, .1), "FFFFFF", r=.02)
    wheels(g, ys=(-.8, 1.0), x=.88)
    face(g, happy)


def c_fire(g, happy):
    red = mat("F0453A", .3, 0, .05)
    g.blob((0, -.45, 1.0), (.96, .9, .78), red, e=.45)
    g.blob((0, .75, .85), (.95, 1.0, .5), red, e=.4)
    glass = mat(*GLASS)
    g.blob((0, -1.18, 1.42), (.76, .16, .27), glass, e=.45)
    for k in (-1, 1):
        g.blob((k * .9, -.5, 1.38), (.1, .4, .25), glass, e=.45)
        g.box((k * .95, .4, .8), (.05, 2.1, .13), "FFFFFF", r=.02)
        g.box((k * .2, .55, 1.62), (.07, 2.3, .07), "E4E7EE", r=.03, rot=(6, 0, 0))
        g.blob((k * .3, -.5, 1.84), (.18, .16, .14), "4AA3F0", glow=.6)
    for i in range(7):
        g.box((0, -.4 + i * .32, 1.51 + i * .034), (.4, .06, .06), "E4E7EE", r=.02)
    wheels(g, ys=(-.75, 1.0), x=.88)
    face(g, happy)


def c_police(g, happy):
    car(g, mat("F7F7FB", .3, 0, .05), happy=happy)
    g.blob((0, .1, .7), (.965, .62, .47), "3767C8", e=.6)
    g.box((0, .15, 1.8), (.8, .22, .08), "4A4458", r=.03)
    g.blob((-.24, .15, 1.9), (.19, .14, .13), "F0453A", glow=.6); g.blob((.24, .15, 1.9), (.19, .14, .13), "3C8DFF", glow=.6)
    for k in (-1, 1):
        g.star((k * .985, .1, .78), .2, "FFD93D", .02, rot=(90, 0, 90))


def c_baby(g, happy):
    """아기 자동차: 머리가 크고 짧은 분홍 자동차, 지붕에 새싹 같은 리본"""
    paint = mat("FF9EC4", .3, 0, .05)
    b = Group((0, 0, 0), 0, .72, g)
    b.blob((0, 0, .72), (.98, 1.12, .52), paint, e=.7)
    b.blob((0, .08, 1.3), (.86, .84, .66), paint, e=.8)
    glass = mat(*GLASS)
    b.blob((0, -.5, 1.42), (.62, .3, .34), glass, e=.6, rot=(-22, 0, 0))
    for k in (-1, 1):
        b.blob((k * .7, .12, 1.4), (.19, .46, .3), glass, e=.6)
        b.blob((k * .22, 0, 2.06), (.22, .1, .16), "FFD93D", rot=(0, k * 20, 0), bump=0)
    b.blob((0, -.02, 2.04), (.09, .11, .1), "FF9F2E", bump=0)
    wheels(b, ys=(-.62, .62), x=.86)
    f = Group((0, .24, .02), 0, 1, b)
    face(f, happy)


# ---------------------------------------------------------------- 상점 자동차(차체는 게임이 색을 입힌다)

def windows(g, spots, x, z, size):
    glass = mat(*GLASS)
    for k in (-1, 1):
        for y in spots:
            g.blob((k * x, y, z), size, glass, e=.45)


def s_truck(g, paint, happy, spin):
    """짐칸에 상자와 공을 실은 트럭"""
    g.blob((0, -.55, 1.02), (.95, .82, .8), paint, e=.45)
    g.blob((0, -1.2, 1.44), (.76, .16, .27), mat(*GLASS), e=.45)
    windows(g, (-.5,), .9, 1.4, (.1, .4, .25))
    g.box((0, .85, .62), (1.72, 1.7, .3), "6B6478", r=.08)
    for k in (-1, 1):
        g.box((k * .88, .87, .98), (.14, 1.66, .5), paint, r=.06)
    g.box((0, 1.68, .98), (1.86, .14, .5), paint, r=.06)
    g.box((-.38, .72, 1.18), (.72, .72, .72), "D59A5B", r=.05, bump=.3)
    g.box((-.38, .35, 1.18), (.74, .03, .14), "F3D9A2", r=.01); g.box((-.38, .72, 1.55), (.14, .74, .03), "F3D9A2", r=.01)
    g.blob((.42, .6, 1.2), (.36,) * 3, "FF8FC0"); g.blob((.35, 1.28, 1.14), (.32,) * 3, "5BC8F0"); g.blob((-.35, 1.32, 1.1), (.28,) * 3, "FFD93D")
    wheels(g, spin, ys=SHAPES["truck"]["wheels"], x=.88)
    face(g, happy)


def s_bus(g, paint, happy, spin):
    g.blob((0, .15, 1.12), (.98, 1.5, .92), paint, e=.4)
    g.blob((0, .15, 1.98), (.84, 1.3, .12), "FFFFFF", e=.5)
    g.blob((0, -1.24, 1.55), (.78, .14, .3), mat(*GLASS), e=.45)
    windows(g, (-.75, .1, .95), .93, 1.5, (.09, .34, .26))
    for k in (-1, 1):
        g.box((k * .97, .15, 1.08), (.04, 2.5, .1), "FFFFFF", r=.02)
    wheels(g, spin, ys=SHAPES["bus"]["wheels"], x=.88)
    face(g, happy)


def s_police(g, paint, happy, spin):
    car(g, paint, happy=happy, spin=spin)
    g.blob((0, .1, .5), (.965, 1.2, .26), "FFFFFF", e=.6)
    g.box((0, .15, 1.8), (.9, .24, .08), "4A4458", r=.03)
    g.blob((-.26, .15, 1.93), (.22, .16, .16), "F0453A", glow=.6); g.blob((.26, .15, 1.93), (.22, .16, .16), "3C8DFF", glow=.6)


def s_fire(g, paint, happy, spin):
    g.blob((0, -.45, 1.0), (.96, .9, .78), paint, e=.45)
    g.blob((0, .75, .85), (.95, 1.0, .5), paint, e=.4)
    g.blob((0, -1.18, 1.42), (.76, .16, .27), mat(*GLASS), e=.45)
    windows(g, (-.5,), .9, 1.38, (.1, .4, .25))
    for k in (-1, 1):
        g.box((k * .95, .4, 1.04), (.05, 2.1, .1), "FFFFFF", r=.02)
        g.box((k * .24, .5, 1.72), (.08, 2.5, .08), "F4F1EC", r=.03, rot=(6, 0, 0))
        g.blob((k * .34, -.5, 1.86), (.2, .17, .16), "4AA3F0", glow=.6)
    for i in range(8):
        g.box((0, -.55 + i * .32, 1.61 + i * .034), (.48, .07, .07), "F4F1EC", r=.02)
    wheels(g, spin, ys=SHAPES["fire"]["wheels"], x=.88)
    face(g, happy)


def s_sports(g, paint, happy, spin):
    """낮고 넓은 몸, 하얀 줄무늬, 큰 뒷날개"""
    g.blob((0, .05, .66), (1.02, 1.48, .4), paint, e=.6)
    g.blob((0, .32, 1.02), (.74, .8, .4), mat(*GLASS), e=.65)
    g.blob((0, .36, 1.36), (.6, .52, .12), paint, e=.7)
    for k in (-1, 1):
        g.box((k * .17, .4, 1.475), (.13, .7, .02), "FFFFFF", r=.01)
        g.box((k * .6, 1.3, 1.2), (.1, .16, .5), "4A4458", r=.03, rot=(-12, 0, 0))
        g.blob((k * .62, 1.45, .74), (.18, .08, .09), "FF5A4F", e=.7)
        g.cyl((k * .35, 1.5, .42), .1, .2, "8F87A6", rot=(90, 0, 0), r=.03)
        g.blob((k * .97, .85, .82), (.14, .34, .16), paint, e=.7)
    g.box((0, 1.38, 1.47), (1.95, .46, .11), paint, r=.05, rot=(-8, 0, 0))
    for k in (-1, 1):
        g.box((k * .98, 1.38, 1.5), (.09, .52, .26), "FFFFFF", r=.03)
    wheels(g, spin, ys=SHAPES["sports"]["wheels"], x=.92)
    face(Group((0, -.17, 0), 0, 1, g), happy)


def s_camper(g, paint, happy, spin):
    """지붕이 높은 집을 업은 캠핑카"""
    g.blob((0, -.6, .84), (.94, .8, .6), paint, e=.5)
    g.blob((0, -1.1, 1.28), (.74, .24, .24), mat(*GLASS), e=.5)
    g.blob((0, .42, 1.3), (.99, 1.2, .96), "FFF6E6", e=.3)
    g.blob((0, -.72, 1.88), (.9, .5, .34), "FFF6E6", e=.45)
    g.blob((0, .42, .72), (1.0, 1.21, .32), paint, e=.3)
    for k in (-1, 1):
        g.box((k * .99, .85, 1.55), (.08, .66, .56), "B97845", r=.05); g.box((k * 1.02, .85, 1.55), (.06, .5, .4), mat(*GLASS), r=.03)
        g.box((k * 1.04, .85, 1.55), (.05, .05, .4), "B97845", r=.01)
        for i in range(5):
            g.box((k * 1.16, .46 + i * .2, 1.92), (.4, .2, .05), paint if i % 2 == 0 else "FFFFFF", r=.02, rot=(0, k * 28, 0))
        g.cyl((k * .93, -.68, 1.9), .16, .1, mat(*GLASS), rot=(0, 90, 0), r=.03)
    g.box((-.4, .95, 2.36), (.24, .24, .36), "D9694A", r=.04); g.box((-.4, .95, 2.55), (.32, .32, .08), "FFFFFF", r=.02)
    g.blob((.32, .4, 2.36), (.24, 1.0, .07), "FF8FC0", e=.9); g.blob((.32, .4, 2.41), (.06, .9, .04), "FFFFFF", e=.9)
    wheels(g, spin, ys=SHAPES["camper"]["wheels"], x=.88)
    face(Group((0, -.1, 0), 0, 1, g), happy)


SHOP = {"truck": s_truck, "bus": s_bus, "police": s_police, "fire": s_fire, "sports": s_sports, "camper": s_camper}

CAST = {"guide": (c_guide, -30), "friend_bus": (c_bus, -36), "friend_fire": (c_fire, -36), "friend_police": (c_police, -36), "friend_baby": (c_baby, -36)}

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
    clear = lambda x, y, d: min(math.hypot(x - q[0], y - q[1]) for r in LAYOUT["roads"] for q in bezier(r)) > d and min(max(abs(x - v["at"][0]) / 230, abs(y - v["at"][1]) / 150) for v in LAYOUT["villages"].values()) > 1
    for i in range(300):               # 잔디 포기: 밝은 풀과 짙은 풀이 무늬를 만든다
        x, y = rng.uniform(130, 1790), rng.uniform(210, 1000)
        if clear(x, y, 62):
            for k in (-1, 0, 1):
                g.blob((*ground((x + k * 5, y))[:2], .03), (.018, .018, .075), ("A9E35F", "6DB83A")[i % 2], rot=(0, k * 28, 0), bump=0)
    for (x, y), cs in zip(((700, 470), (1130, 420), (930, 560), (470, 640), (1480, 640), (780, 860), (1130, 880), (1010, 260), (330, 560), (1600, 560)), (("FF8FC0", "FFFFFF"), ("FFD93D", "FF9F45"), ("C99BFF", "FFFFFF"), ("FF7A6B", "FFD93D"), ("FFFFFF", "9FC8FF")) * 2):
        for i in range(12):            # 줄지어 심은 꽃밭
            px, py = x + (i % 4 - 1.5) * 20 + (i // 4) * 8, y + (i // 4 - 1) * 17
            if clear(px, py, 66):
                flower(g, ground((px, py)), cs[i // 4 % 2], 1.25)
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


THEME = {"garage": ("FF8A2E", "FFF1D6"), "racing": ("F04A3C", "FFFFFF"), "tuning": ("9B4DE0", "FFD1F0"), "cinema": ("3D55C8", "FFD93D"), "study": ("2F9A45", "FFF3B8")}


NIGHT = ("cinema", "night")


def night(s, sun=.42, sky=.6):
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            o.data.energy *= sun
            o.data.color = (.62, .7, 1)
    b = s.world.node_tree.nodes["Background"]
    b.inputs[1].default_value *= sky
    b.inputs[0].default_value = (.32, .38, .95, 1)


def gear(g, at, s, color):
    t = Group(at, 0, s, g)
    t.cyl((0, 0, 0), .3, .14, color, rot=(90, 0, 0), r=.03)
    for i in range(8):
        a = i * math.pi / 4
        t.box((.32 * math.cos(a), 0, .32 * math.sin(a)), (.15, .13, .13), color, r=.03, rot=(0, -math.degrees(a), 0))
    t.cyl((0, -.05, 0), .13, .1, "FFFFFF", rot=(90, 0, 0), r=.02)


def heart(g, at, s, color):
    pts = [(.062 * s * 16 * math.sin(t) ** 3, .062 * s * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))) for t in [math.tau * i / 28 for i in range(28) if i != 14]]
    g.flat(pts, at, .05, color, (90, 0, 0), curved=False, bevel=.12 * s)


def planter(g, at, w=1.0, colors=("FF8FC0", "FFD93D", "FFFFFF")):
    """꽃이 가득한 나무 화분"""
    t = Group(at, 0, 1, g)
    t.box((0, 0, .13), (w, .34, .26), "C98B4E", r=.04); t.box((0, 0, .25), (w + .06, .4, .06), "E0A868", r=.02)
    for i in range(int(w / .2)):
        x = -w / 2 + .12 + i * .2
        t.blob((x, .02, .33), (.13, .15, .11), "55B446", bump=.4)
        flower(t, (x, -.07 if i % 2 else .06, .3), colors[i % len(colors)], 1.35)


def bench(g, at, turn=0, color="F2A65A", s=1.0):
    t = Group(at, turn, s, g)
    for i in range(3):
        t.box((0, -.17 + i * .17, .42), (1.5, .14, .07), color, r=.03)
        t.box((0, .27 + i * .03, .62 + i * .17), (1.5, .07, .13), color, r=.03, rot=(-10, 0, 0))
    for k in (-1, 1):
        t.box((k * .6, .02, .2), (.1, .48, .4), "FFFFFF", r=.04); t.box((k * .6, .3, .62), (.09, .08, .8), "FFFFFF", r=.03, rot=(-10, 0, 0))


HOUSES = {                         # 산책길 집 세 채: (벽, 지붕, 지붕 모양, 간판)
    "garage": (("FFE3BF", "FF8A3C", "gable", "gear"), ("BFE4FF", "3F86D8", "round", "wrench"), ("FFF1D6", "E5432F", "gable", "tire")),
    "racing": (("FFFFFF", "F04A3C", "gable", "flag"), ("FFE58A", "F2762E", "round", "star"), ("D9ECFF", "3767C8", "gable", "tire")),
    "tuning": (("FFD1F0", "9B4DE0", "dome", "heart"), ("D9F6E4", "FF7FB6", "dome", "star"), ("E9DBFF", "4FB8D8", "dome", "bolt")),
    "cinema": (("C9B8FF", "3D55C8", "gable", "star"), ("FFD9A0", "7A4AC0", "round", "moon"), ("BFD2FF", "C23F6A", "gable", "heart")),
    "study": (("FFF3B8", "2F9A45", "gable", "book"), ("FFDCC8", "F2762E", "round", "flower"), ("D6F0FF", "2F86C8", "gable", "star")),
}


def sign(g, at, kind, s=1.0):
    """글자 없이 그림으로 된 간판"""
    t = Group(at, 0, s, g)
    t.cyl((0, .08, 0), .42, .1, "FFFFFF", rot=(90, 0, 0), r=.04)
    if kind == "gear":
        gear(t, (0, -.04, 0), .8, "8F87A6")
    elif kind == "wrench":
        wrench(t, (0, -.06, 0), .55, "8F87A6")
    elif kind == "tire":
        t.ring((0, -.03, 0), .2, .09, "35333F", rot=(90, 0, 0))
    elif kind == "flag":
        for i in range(4):
            for j in range(3):
                t.box((-.21 + i * .14, -.02, -.14 + j * .14), (.14, .06, .14), "35333F" if (i + j) % 2 else "FFFFFF", r=0)
    elif kind == "star":
        t.star((0, -.02, 0), .3, "FFC92E", .04)
    elif kind == "heart":
        heart(t, (0, -.02, 0), .27, "FF6FA0")
    elif kind == "bolt":
        t.flat([(.05, .3), (-.18, -.04), (-.02, -.04), (-.06, -.3), (.18, .06), (.02, .06)], (0, -.02, 0), .04, "FF9F2E", (90, 0, 0), curved=False, bevel=.03)
    elif kind == "moon":
        t.blob((0, -.02, 0), (.27, .07, .27), "FFE08A", bump=0); t.blob((.13, -.06, .06), (.22, .07, .22), "FFFFFF", bump=0)
    elif kind == "book":
        for k in (-1, 1):
            t.box((k * .13, -.02, 0), (.26, .06, .36), "4AA3F0", r=.02, rot=(0, 0, k * -14)); t.box((k * .13, -.06, 0), (.22, .05, .3), "FFFFFF", r=.02, rot=(0, 0, k * -14))
    else:
        for i in range(5):
            a = i * math.tau / 5
            t.blob((.17 * math.cos(a), -.02, .17 * math.sin(a)), (.12, .06, .12), "FF7FA6", bump=0)
        t.blob((0, -.05, 0), (.1, .06, .1), "FFD93D", bump=0)


def house(g, at, spec, lit, w=2.3):
    """산책길의 작은 집: 불 켜진 창문 둘, 둥근 문, 그림 간판, 창가 꽃"""
    wall, roof, shape, kind = spec
    t = Group(at, 0, 1, g)
    t.box((0, 0, .85 if shape == "gable" else .76), (w, 1.7, 1.7 if shape == "gable" else 1.52), wall, r=.16 if shape == "gable" else .04)
    t.box((0, 0, .1), (w + .1, 1.8, .2), "FFFFFF", r=.06)
    if shape == "gable":
        t.flat([(-w / 2 - .22, 0), (w / 2 + .22, 0), (0, 1.15)], (0, 0, 1.62), .98, roof, (90, 0, 0), curved=False, bevel=.09)
        t.box((w * .27, .2, 2.45), (.28, .28, .7), "FFFFFF", r=.05); t.box((w * .27, .2, 2.82), (.36, .36, .1), roof, r=.04)
    elif shape == "round":
        t.box((0, 0, 1.52), (w + .34, 2.0, .24), roof, r=.1); t.blob((0, 0, 1.6), (w / 2 + .14, .82, .95), roof, e=.8)
    else:
        t.box((0, 0, 1.52), (w + .34, 2.0, .24), "FFFFFF", r=.1); t.blob((0, 0, 1.58), (w / 2 + .1, .82, 1.2), roof); t.blob((0, 0, 2.8), (.14, .14, .16), "FFFFFF", bump=0)
    sign(t, (0, -1.12 if shape == "gable" else -.92, 2.02), kind)
    t.flat([(-.27, 0), (.27, 0), (.27, .62), (.19, .82), (0, .9), (-.19, .82), (-.27, .62)], (0, -.86, .2), .05, roof, (90, 0, 0), curved=False, bevel=.03)
    t.blob((.15, -.96, .6), (.045, .04, .045), "FFD93D", bump=0)
    for k in (-1, 1):
        x = k * w * .325
        t.box((x, -.85, 1.0), (.6, .1, .62), "FFFFFF", r=.06)
        t.box((x, -.89, 1.0), (.46, .06, .48), "FFE9A0" if lit else "BFE9FF", r=.04, rough=.2, glow=1.5 if lit else .25, bump=0)
        t.box((x, -.93, 1.0), (.04, .04, .5), "FFFFFF", r=.01); t.box((x, -.93, 1.0), (.48, .04, .04), "FFFFFF", r=.01)
        planter(Group((x, -1.0, .52), 0, .62, t), (0, 0, 0), .95)


def spot_px(at):
    """마을 카메라에서 이 자리가 화면(1920x1080) 어디에 보이는지. 불빛 자리를 게임에 적을 때 쓴다"""
    from bpy_extras.object_utils import world_to_camera_view
    bpy.context.view_layer.update()
    v = world_to_camera_view(bpy.context.scene, bpy.context.scene.camera, Vector(at))
    return round(v.x * CANVAS[0] - 320), round((1 - v.y) * CANVAS[1] - 180)


def lane(g, vid):
    """산책길: 큰 건물 대신 집 세 채와 울타리, 벤치"""
    a, b = THEME[vid]
    xs = (-3.75, 0, 3.75)
    for x, spec in zip(xs, HOUSES[vid]):
        house(g, (x, 2.6, 0), spec, vid in NIGHT)
        g.box((x, .55, .02), (.75, 2.6, .05), "F7E3B5", r=.02)
        print("창문", vid, [spot_px((x + k * 2.3 * .325, 1.7, 1.0)) for k in (-1, 1)], flush=True)
    for x0, x1 in ((-9.5, -4.7), (-2.75, -1.0), (1.0, 2.75), (4.7, 9.5)):
        fence(g, (x0, .95, 0), (x1, .95, 0), "FFFFFF")
    for x in (-1.9, 1.9):
        tree(g, (x, 2.7, 0), 1.7, "5DBB45", a if vid != "cinema" else None)
        bush(g, (x, 1.5, 0), 1.3, "55B446", b)


def do_street(vid, walk=False):
    """마을 화면 배경: 낮은 눈높이의 거리. 길은 화면 아래쪽을 가로지른다. walk면 그 마을의 산책길.
    하늘은 비워 두고, 게임(scripts/scenery.gd)이 그 뒤에 하늘과 움직이는 구름을 그린다"""
    reset()
    s = bpy.context.scene
    sun = bpy.data.lights["sun"]      # 햇빛은 더 세게, 그늘은 더 또렷하게
    sun.energy, sun.angle = 3.7, math.radians(4)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = .54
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
    if walk:
        lane(g, vid)
    elif vid in VILLAGES:           # plain은 건물 없는 거리(시작 의식)
        VILLAGES[vid](Group((0, 2.3, 0), 0, 1.4, g))
    if vid in THEME:                # 마을 대표색: 길가 턱, 가로등, 꽃과 깃발 줄
        a, b = THEME[vid]
        for i in range(-16, 17):
            g.box((i * .62, -1.62, .1), (.6, .2, .2), a if i % 2 else b, r=.05)
        for x in (-5.35, -3.0, 3.0, 5.35):
            g.cyl((x, .55, 1.35), .05, 2.7, "FFFFFF", r=.02); g.cyl((x, .55, .08), .15, .16, a)
            g.blob((x, .55, 2.82), (.2, .2, .2), "FFF1C2", glow=1.4 if vid in NIGHT else .35, bump=0); g.blob((x, .55, 3.0), (.24, .24, .1), a)
        for x0, x1 in ((-5.35, -3.0), (3.0, 5.35)):
            pts = [(x0 + (x1 - x0) * t / 12, .55, 2.55 - 1.5 * (t / 12) * (1 - t / 12)) for t in range(13)]
            g.tube(pts, .015, "FFFFFF")
            for t in range(1, 12, 2):
                x, y, z = pts[t]
                g.flat([(-.14, 0), (.14, 0), (0, -.28)], (x, y - .03, z), .01, a if t % 4 == 1 else b, (90, 0, 0), curved=False, bevel=.012)
    if vid == "study" and not walk:      # 학교: 둥근 시계와 깃발, 등교하는 자동차들
        h = Group((-.49, 3.42, 0), 0, 1.4, g)
        h.cyl((0, -.86, 1.12), .27, .1, "FFFFFF", rot=(80, 0, 0), r=.04); h.cyl((0, -.92, 1.13), .21, .06, "FFF6DC", rot=(80, 0, 0), r=.01)
        h.box((0, -.97, 1.2), (.035, .03, .15), "4A4458", r=.01, rot=(-10, 0, 0)); h.box((.05, -.97, 1.14), (.12, .03, .035), "F04A3C", r=.01, rot=(-10, 0, 0))
        for k in (-1, 1):
            h.cyl((k * .5, -.68, 1.02), .13, .1, "FFFFFF", rot=(76, 0, k * 34), r=.03); h.cyl((k * .515, -.72, 1.03), .095, .08, "9FE0FF", rot=(76, 0, k * 34), r=.01, glow=.3)
        for x, y, c, t in ((-3.9, 3.7, "FF8FC0", 28), (-5.3, 3.2, "FFC93D", 34), (4.0, 3.8, "4AA3F0", -26), (5.4, 3.3, "FF7A6B", -34)):
            car(Group((x, y, 0), t, .5, g), mat(c, .3), happy=True)
    for x, y, k in ((-6.2, 2.5, 1.9), (6.4, 2.8, 2.0), (-8.5, 5, 2.2), (9, 5.5, 2.2), (-4.8, 6, 1.8), (5, 6.5, 1.8), (-11, 3, 2), (11.5, 3, 2)):
        tree(g, (x, y, 0), k, rng.choice(("4FAE3F", "5DBB45")), rng.choice((None, "F04A3C")))
    for i in range(26):
        x = rng.uniform(-9, 9)
        flower(g, (x, rng.uniform(-6.3, -5.4) if i % 2 else rng.uniform(-1.2, -.6), 0), rng.choice((*THEME[vid], "FFFFFF") if vid in THEME else ("FFFFFF", "FF8FC0", "FFB347", "C99BFF")), 1.6)
    for x in (-6.6, -5.1, 5.2, 6.8) if not walk else ():
        bush(g, (x, .2, 0), 1.6, "55B446", rng.choice(("FFFFFF", "FF8FC0")))
    if vid in NIGHT:                # 밤: 달빛만 남기고, 하늘에 별을 띄운다
        night(s)
        for x, y, z, k in [(rng.uniform(-19, 19), 28, rng.uniform(5.2, 9.6), rng.uniform(.07, .16)) for _ in range(60)]:
            g.star((x, y, z), k, "FFF3C4", .01, glow=3, bump=0)
        g.blob((-6.2, 27, 8.1), (.95, .3, .95), "FFF1C2", glow=1.6, bump=0); g.blob((-5.75, 26.6, 8.35), (.8, .3, .8), "232A6B", glow=.9, bump=0)
    save(render(CANVAS, True), f"{'lane' if walk else 'street'}_{vid}", 88)


def car_frame(size, elevation, turn, width, lift, build=None, **kw):
    """자동차 한 장과, 색을 입힐 자리(차체)만 흰 마스크 한 장"""
    reset()
    bpy.context.scene.cycles.samples = 8 if PREVIEW else 32
    ortho(width, elevation, (0, 0, lift))
    paint = mat("F2F2F2", .3, 0, .05)
    (build or car)(Group((0, 0, 0), turn), paint, **kw)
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


def do_car_side():
    """타이어 미션용: 옆에서 본 모습, 앞쪽(왼편) 바퀴 두 자리가 비어 있다. 보통 얼굴과 기쁜 얼굴"""
    atlas([car_frame(640, 8, 60, 3.7, .85, missing=-1, happy=h) for h in (False, True)], 2, "car_side")


def do_cast(only=None):
    """안내자와 친구 자동차: 왼쪽 앞을 본다. 보통 얼굴과 기쁜 얼굴"""
    for name, (build, turn) in CAST.items():
        if only and name != only:
            continue
        sheet = Image.new("RGBA", (1280, 640))
        for i in (0, 1):
            reset()
            ortho(4.2, 14, (0, 0, 1.05))
            build(Group((0, 0, 0), turn), bool(i))
            f = render((640, 640), True)
            sheet = sheet.resize((f.width * 2, f.height)) if i == 0 else sheet
            sheet.paste(f, (i * f.width, 0))
        save(sheet, name)


def do_cast_run(name):
    """달리는 등장인물: 바퀴가 15도씩 구른 네 칸"""
    global ROLL
    build, turn = CAST[name]
    sheet = Image.new("RGBA", (1280, 1280))
    for i in range(4):
        reset()
        bpy.context.scene.cycles.samples = 8 if PREVIEW else 32
        ortho(4.2, 14, (0, 0, 1.05))
        ROLL = math.radians(15 * i)
        build(Group((0, 0, 0), turn), False)
        f = render((640, 640), True)
        sheet.paste(f, (i % 2 * f.width, i // 2 * f.height))
    ROLL = 0.0
    save(sheet, f"{name}_run", 90)


def do_sky():
    """거리와 월드맵 위를 지나는 구름과, 날갯짓 네 칸짜리 새"""
    reset(); ortho(3.4, 12, (0, 0, .05))
    cloud(Group(), (0, 0, 0), 1.0)
    save(render((640, 360), True), "cloud", 90)
    sheet = Image.new("RGBA", (1024, 256))
    for i, lift in enumerate((38, 8, -24, 8)):
        reset(); ortho(2.6, 14, (0, 0, .1))
        g = Group((0, 0, 0), 62)
        g.blob((0, 0, 0), (.3, .52, .28), "FFFFFF", bump=.1)
        g.blob((0, -.45, .2), (.24, .25, .23), "FFFFFF", bump=.1)
        g.blob((0, -.72, .16), (.07, .14, .06), "FF9F45", bump=0)
        g.blob((0, .62, .06), (.2, .26, .05), "DCEBFF", bump=0)
        for k in (-1, 1):
            g.blob((k * .1, -.62, .28), (.045, .045, .05), "2E2836", bump=0)
            a = math.radians(lift)
            g.blob((k * (.2 + .42 * math.cos(a)), .02, .08 + .42 * math.sin(a)), (.5, .22, .055), "BFE0FF", rot=(0, -k * lift, 0), bump=0)
        f = render((256, 256), True)
        sheet.paste(f, (i * f.width, 0))
    save(sheet, "bird", 90)


def r_lamp(g):
    g.cyl((0, 0, 1.35), .07, 2.7, "FFFFFF", r=.02); g.cyl((0, 0, .1), .22, .2, "5B6BD0"); g.cyl((0, 0, .28), .12, .2, "5B6BD0")
    g.blob((0, 0, 2.86), (.3, .3, .3), "FFF6D8", glow=.25, bump=0); g.blob((0, 0, 3.14), (.34, .34, .12), "5B6BD0")


def r_flag(g):
    g.cyl((-.55, 0, 1.4), .06, 2.8, "FFFFFF", r=.02); g.cyl((-.55, 0, .08), .25, .16, "F04A3C"); g.blob((-.55, 0, 2.86), (.11,) * 3, "FFD93D", bump=0)
    g.flat([(-.5, 0), (.2, .1), (.85, 0), (.6, .42), (.85, .85), (.2, .93), (-.5, .85)], (0, 0, 1.85), .03, "FF6F61", (90, 0, 0), curved=False, bevel=.03)
    g.star((.02, -.08, 2.32), .24, "FFD93D", .03)


def r_mailbox(g):
    g.cyl((0, 0, .5), .09, 1.0, "FFFFFF", r=.02); g.cyl((0, 0, .06), .26, .12, "4AA3F0")
    g.blob((0, 0, 1.3), (.5, .36, .42), "F04A3C", e=.6); g.box((0, -.36, 1.38), (.5, .06, .08), "5A1F2A", r=.02)
    heart(g, (0, -.38, 1.12), .11, "FFFFFF"); g.box((.52, 0, 1.55), (.05, .06, .45), "FFD93D", r=.02); g.box((.52, -.1, 1.72), (.05, .22, .14), "FFD93D", r=.02)


def r_balloons(g):
    for x, z, c in ((-.42, 1.95, "FF6F61"), (.42, 2.05, "4AA3F0"), (0, 2.55, "FFD93D"), (0, 1.6, "7ED957")):
        g.blob((x, .05 if z != 1.6 else -.25, z), (.38, .36, .45), c, rough=.2, bump=0)
        g.tube([(x, 0, z - .42), (x * .4, 0, .9), (0, 0, .3)], .015, "FFFFFF")
    g.box((0, 0, .16), (.42, .42, .32), "FF9EC4", r=.05); g.box((0, -.01, .16), (.1, .44, .34), "FFFFFF", r=.02)


def r_fountain(g):
    g.cyl((0, 0, .22), 1.15, .44, "E8E2F2", r=.1); g.cyl((0, 0, .4), 1.0, .12, "5CC8F0", r=.02, rough=.15)
    g.cyl((0, 0, .8), .16, .9, "FFFFFF", r=.04); g.cyl((0, 0, 1.2), .56, .16, "E8E2F2", r=.06); g.cyl((0, 0, 1.28), .46, .06, "5CC8F0", r=.01, rough=.15)
    for i in range(10):
        a = i * math.tau / 10
        g.tube([((.1 + .75 * t) * math.cos(a), (.1 + .75 * t) * math.sin(a), 1.3 + 1.5 * t - 2.35 * t * t) for t in [k / 8 for k in range(9)]], .035, "D8F4FF", glow=.2, bump=0)
    g.blob((0, 0, 1.6), (.09, .09, .3), "D8F4FF", glow=.3, bump=0)


def r_can(g):
    g.cyl((0, 0, .5), .5, .8, "4FB8F0", r=.08, top=.44); g.ring((.42, 0, .62), .3, .055, "2F86C8", rot=(90, 0, 0))
    g.tube([(-.4, 0, .35), (-.75, 0, .62), (-1.0, 0, .98)], .085, "4FB8F0"); g.cyl((-1.05, 0, 1.03), .2, .12, "FFD93D", rot=(0, -45, 0), r=.03)
    heart(g, (0, -.5, .5), .14, "FFFFFF")


def r_bloom(g, up=True):
    """물을 기다리는 꽃과 활짝 핀 꽃"""
    if up:
        g.tube([(0, 0, 0), (.04, 0, .5), (0, 0, .95)], .05, "3F9B4C")
        for i in range(7):
            a = i * math.tau / 7
            g.blob((.3 * math.cos(a), -.02, 1.2 + .3 * math.sin(a)), (.19, .1, .19), "FF7FA6", bump=0)
        g.blob((0, -.1, 1.2), (.19, .1, .19), "FFD93D", bump=0)
        for k in (-1, 1):
            g.blob((k * .26, 0, .4), (.27, .1, .1), "55B446", rot=(0, k * -28, 0), bump=0)
    else:
        g.tube([(0, 0, 0), (.02, 0, .4), (.14, 0, .62), (.32, 0, .62), (.42, 0, .45)], .05, "9DB35A")
        for i in range(5):
            g.blob((.36 + i * .05, -.03 + (i % 2) * .06, .32 - abs(i - 2) * .02), (.09, .08, .17), "D9A8B8", rot=(0, 20 - i * 10, 0), bump=0)
        g.blob((.45, 0, .43), (.13, .1, .09), "C9AE5A", bump=0)
        for k in (-1, 1):
            g.blob((k * .2, 0, .14), (.22, .09, .07), "9DB35A", rot=(0, k * 24, 0), bump=0)
    g.blob((0, 0, 0), (.42, .3, .13), "8A5A34", bump=.4)


def r_duck(g, big=1.0, lift=0):
    t = Group((0, 0, 0), 0, big, g)
    color = "FFFFFF" if big == 1 else "FFE15A"
    t.blob((0, 0, .55), (.34, .52, .32), color, bump=.1); t.blob((0, .5, .72), (.14, .16, .13), color, rot=(30, 0, 0), bump=.1)
    t.blob((0, -.4, 1.0), (.26, .27, .26), color, bump=.1); t.blob((0, -.68, .94), (.15, .16, .06), "FF9F2E", bump=0)
    for k in (-1, 1):
        t.blob((k * .15, -.6, 1.08), (.05, .04, .06), "2E2836", bump=0); t.blob((k * .33, .06, .58), (.08, .32, .2), "EDF3FF" if big == 1 else "FFD23A", bump=0)
        z = .06 + (.14 if k == lift else 0)
        t.cyl((k * .14, -.02, .2 + z / 2), .035, .3, "FF9F2E", r=0); t.blob((k * .14, -.12, z), (.12, .19, .05), "FF9F2E", bump=0)


def r_book(g):
    g.box((0, 0, .1), (1.3, .95, .08), "F04A3C", r=.03); g.box((.03, 0, .22), (1.2, .85, .2), "FFFFFF", r=.03); g.box((0, 0, .34), (1.3, .95, .08), "F04A3C", r=.03)
    g.box((-.62, 0, .22), (.08, .95, .3), "D43A30", r=.03); g.star((.03, 0, .41), .27, "FFD93D", .02, rot=(0, 0, 0))


def r_kite(g):
    g.flat([(0, .75), (.55, .1), (0, -.75), (-.55, .1)], (0, 0, 1.3), .03, "FF7FB6", (90, 0, 0), curved=False, bevel=.04)
    g.flat([(0, .75), (.55, .1), (0, .1)], (0, -.05, 1.3), .02, "FFD93D", (90, 0, 0), curved=False, bevel=.02); g.flat([(0, -.75), (-.55, .1), (0, .1)], (0, -.05, 1.3), .02, "5CB8FF", (90, 0, 0), curved=False, bevel=.02)
    g.tube([(0, 0, .55), (.12, 0, .35), (-.08, 0, .18), (.06, 0, 0)], .02, "FFFFFF")
    for x, z, c in ((.12, .35, "7ED957"), (-.08, .18, "FFD93D")):
        for k in (-1, 1):
            g.blob((x + k * .09, 0, z), (.09, .04, .06), c, bump=0)


def r_ball(g):
    g.blob((0, 0, .5), (.5, .5, .5), "FFFFFF", rough=.25, bump=0)
    for i in range(6):
        a = i * math.tau / 6
        g.blob((.27 * math.cos(a), .27 * math.sin(a) - .04, .5 + (.12 if i % 2 else -.12)), (.27, .27, .3), ("F04A3C", "FFD93D", "4AA3F0")[i % 3], rough=.25, bump=0)


## 거리 소품: 만드는 법, 그림 크기, 화면 폭(모델 단위), 카메라 높이각, 가운데 높이, 돌린 각도
PROPS = {
    "bench": (lambda g: bench(g, (0, 0, 0)), (420, 300), 2.0, 14, .55, 16), "lamp": (r_lamp, (200, 640), 1.06, 10, 1.6, 0), "flag": (r_flag, (360, 600), 1.86, 10, 1.45, 0),
    "mailbox": (r_mailbox, (280, 400), 1.5, 12, .92, 14), "balloons": (r_balloons, (300, 560), 1.72, 8, 1.52, 0), "fountain": (r_fountain, (520, 440), 2.7, 16, .9, 0),
    "planter": (lambda g: planter(g, (0, 0, 0), 1.5), (400, 220), 1.8, 18, .28, 0), "tree": (lambda g: tree(g, (0, 0, 0), 2.0, "5DBB45", "F04A3C"), (480, 600), 2.45, 10, 1.4, 0),
    "bush": (lambda g: bush(g, (0, 0, 0), 2.0, "55B446", "FFFFFF"), (400, 300), 2.1, 14, .45, 0), "can": (r_can, (360, 280), 2.2, 10, .62, 0),
    "bloom": (r_bloom, (300, 360), 1.375, 8, .78, 0), "wilt": (lambda g: r_bloom(g, False), (300, 360), 1.375, 8, .78, 0),
    "gear": (lambda g: gear(g, (0, 0, .5), 1.0, "F2A93B"), (240, 240), 1.1, 0, .5, 0), "book": (r_book, (300, 240), 1.6, 34, .22, 18),
    "ball": (r_ball, (240, 240), 1.12, 12, .5, 0), "kite": (r_kite, (260, 400), 1.25, 0, 1.02, 14),
    "duck": (lambda g: r_duck(g, 1, 1), (300, 300), 1.6, 10, .62, 66), "duck2": (lambda g: r_duck(g, 1, -1), (300, 300), 1.6, 10, .62, 66),
    "duckling": (lambda g: r_duck(g, .999, 1), (240, 240), 1.6, 10, .62, 66), "duckling2": (lambda g: r_duck(g, .999, -1), (240, 240), 1.6, 10, .62, 66),
}


def do_street_props(only=None):
    for name, (build, size, width, elevation, z, turn) in PROPS.items():
        if only and name != only:
            continue
        reset(); ortho(width, elevation, (0, 0, z))
        bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), turn))
        save(render(size, True), f"prop_{name}")


TIRES = (("star", "FFC93D"), ("heart", "FF6FA0"), ("circle", "4AA3F0"), ("square", "7CC94A"), ("triangle", "FF8A2E"), ("flower", "A974F5"))


def p_tire(g, shape, color):
    """정면에서 본 타이어. 테 색과 가운데 모양이 저마다 다르다"""
    g.ring((0, 0, 0), .8, .21, "35333F", rot=(90, 0, 0))
    g.cyl((0, 0, 0), .66, .3, color, rot=(90, 0, 0), r=.08)
    white = lambda pts, bevel=.05: g.flat(pts, (0, -.17, 0), .04, "FFFFFF", (90, 0, 0), curved=False, bevel=bevel, bump=0)
    if shape == "star":
        g.star((0, -.17, 0), .45, "FFFFFF", .03)
    elif shape == "heart":
        white([(.027 * 16 * math.sin(t) ** 3, .027 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))) for t in [math.tau * (i + .5) / 40 for i in range(40)]], .004)
    elif shape == "circle":
        g.cyl((0, -.17, 0), .4, .1, "FFFFFF", rot=(90, 0, 0), r=.04)
    elif shape == "square":
        g.box((0, -.17, 0), (.68, .1, .68), "FFFFFF", r=.05)
    elif shape == "triangle":
        white([(0, .42), (-.4, -.27), (.4, -.27)])
    else:
        for i in range(5):
            g.blob((.25 * math.sin(i * math.tau / 5), -.17, .25 * math.cos(i * math.tau / 5)), (.2, .06, .2), "FFFFFF", bump=0)
        g.blob((0, -.22, 0), (.14, .06, .14), "FFD93D", bump=0)


def p_pump(g):
    g.box((0, 0, .1), (1.5, .9, .2), "D8D2DC", r=.08)
    g.box((0, 0, 1.25), (1.15, .7, 2.2), "F04A3C", r=.18)
    g.box((0, -.33, 1.7), (.82, .12, .62), "FFFFFF", r=.08)
    g.box((0, -.38, 1.7), (.68, .08, .48), "BFE9FF", r=.05, bump=0)
    g.blob((0, -.44, 1.66), (.13, .04, .15), "FF9F45", bump=0); g.cyl((0, -.44, 1.84), .1, .16, "FF9F45", top=.005, r=0, bump=0)
    g.box((0, -.36, .8), (1.17, .05, .22), "FFFFFF", r=.02)
    g.blob((0, 0, 2.5), (.42, .3, .3), "FFD93D"); g.star((0, -.3, 2.55), .16, "FFFFFF", .02)
    g.box((.66, -.1, 1.35), (.2, .3, .6), "4A4458", r=.06)


def p_sponge(g):
    g.blob((0, 0, .32), (.85, .5, .32), "FFD23D", e=.5, bump=1.0)
    for i in range(9):
        g.blob((-.6 + (i % 5) * .3, -.47, .2 + (i % 3) * .13), (.06, .03, .05), "E0A91E")
    for x, y, z, k in ((-.5, -.1, .72, .28), (0, -.15, .82, .36), (.45, -.05, .7, .27), (.78, -.25, .5, .18), (-.82, -.25, .45, .17), (.2, -.4, .62, .16)):
        g.blob((x, y, z), (k, k, k), mat("EAF8FF", .1, .15, 0))


def p_home(g):
    """시작 의식에서 받는 내 차고"""
    slab = lambda w, h, y, d, c: g.flat([(-w, 0)] + [(w * math.copysign(abs(math.cos(t)) ** .7, math.cos(t)), h * .5 + h * .5 * math.sin(t) ** .7) for t in [math.pi * (1 - i / 24) for i in range(25)]] + [(w, 0)],
                                         (0, y, 0), d / 2, c, (90, 0, 0), curved=False, bevel=.05)
    slab(1.75, 2.35, 0, 1.9, "6EC6FF"); slab(1.95, 2.6, .12, 1.6, "FF7FA6"); slab(1.35, 1.8, -.96, .16, "FFFFFF"); slab(1.15, 1.6, -1.02, .16, "3F5E86")
    for i in range(3):
        g.box((0, -1.13, 1.5 - i * .13), (1.7 + i * .16, .05, .1), "FFE9A8", r=.03)
    g.star((0, -1.05, 2.4), .42, "FFD93D")
    for k in (-1, 1):
        g.blob((k * 1.62, -1.05, .22), (.3, .28, .24), "55B446", bump=.5)
        for i in range(3):
            flower(g, (k * (1.45 + i * .2), -1.25 - (i % 2) * .1, .15), ("FFFFFF", "FF8FC0", "FFB347")[i], 1.5)


MOODS = ("wow", "sleepy")


def do_moods(name):
    """놀란 얼굴과 졸린 얼굴 두 칸. 등장인물과 상점 자동차 모두"""
    if name in CAST:
        build, turn = CAST[name]
        f = []
        for m in MOODS:
            reset(); ortho(4.2, 14, (0, 0, 1.05))
            build(Group((0, 0, 0), turn), m)
            f.append(render((640, 640), True))
        sheet = Image.new("RGBA", (1280, 640))
        for i, im in enumerate(f):
            sheet.paste(im, (i * 640, 0))
        save(sheet, f"{name}_mood")
    elif name == "car":
        atlas([car_frame(640, 14, 38, 3.7, .85, happy=m) for m in MOODS], 2, "car_mood")
    else:
        v = SHAPES[name]
        atlas([car_frame(640, 14, 38, v["view"], v["lift"], SHOP[name], happy=m, spin=0) for m in MOODS], 2, f"{name}_mood")


def do_props():
    for shape, color in TIRES:
        reset(); ortho(2.2, 0)
        p_tire(Group(), shape, color)
        save(render((360, 360), True), f"tire_{shape}")
    for name, build, size, width, elevation, z, turn in (("pump", p_pump, (480, 720), 2.2, 10, 1.4, 12), ("sponge", p_sponge, (360, 300), 2.3, 25, .5, 12), ("home", p_home, (960, 720), 4.9, 10, 1.45, 0)):
        reset(); ortho(width, elevation, (0, 0, z))
        if size[1] > size[0]:
            bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), turn))
        save(render(size, True), name)


def do_room():
    """미션 화면 배경: 정비소 안. 바닥 앞쪽에 자동차가 선다"""
    reset()
    c = bpy.data.cameras.new("c")
    c.lens = 42
    o = bpy.data.objects.new("c", c)
    o.location, o.rotation_euler = (0, -11.5, 1.95), (math.radians(85), 0, 0)
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o
    g = Group()
    g.box((0, 0, -.3), (60, 14, .6), "E9D3B0", r=0)
    for i in range(-12, 13):
        g.box((i * 1.6, -2, .004), (.04, 14, .01), "D5B98E", r=0)
    g.box((0, 3.2, 4), (60, .4, 9), "FFE7C4", r=0)
    g.box((0, 2.95, .55), (60, .12, 1.1), "FF9F45", r=.03); g.box((0, 2.9, 1.14), (60, .16, .1), "FFFFFF", r=.03)
    for x in (-4.9, 4.9):              # 둥근 창문
        g.cyl((x, 2.95, 3.1), .95, .2, "FFFFFF", rot=(90, 0, 0), r=.06); g.cyl((x, 2.88, 3.1), .78, .2, "9FE0FF", rot=(90, 0, 0), r=.02, glow=.35, bump=0)
        g.box((x, 2.75, 3.1), (1.6, .06, .09), "FFFFFF", r=.02); g.box((x, 2.75, 3.1), (.09, .06, 1.6), "FFFFFF", r=.02)
    g.box((0, 2.6, 2.35), (4.6, .7, .12), "B57A45", r=.04)       # 선반
    for x, c1, w in ((-1.9, "F04A3C", .6), (-1.1, "4AA3F0", .5), (.1, "FFC93D", .7), (1.0, "7CC94A", .5), (1.8, "A974F5", .55)):
        g.box((x, 2.55, 2.4 + w * .4), (w, .45, w * .75), c1, r=.07); g.box((x, 2.3, 2.42 + w * .45), (w * .4, .04, w * .16), "FFFFFF", r=.02)
    for i, x in enumerate((-1.5, -.5, .5, 1.5)):
        t = Group((x, 2.7, 3.55), 0, .75, g)
        wrench(t, (0, 0, 0), .8, ("8FA3C8", "FF8A7A", "8FA3C8", "FFD36B")[i])
    for x in (-8.2, 8.2):
        for i in range(4):
            g.ring((x, 1.9, .25 + i * .4), .5, .24, "3B3945")
    for x in (-6.8, 6.8):
        g.box((x, 2.0, .6), (1.1, .8, 1.2), "E5432F", r=.1)
        for z in (.35, .7, 1.0):
            g.box((x, 1.58, z), (.85, .05, .22), "FFB3A8", r=.03)
    cone(g, (-5.6, 1.4, 0), 1.6); cone(g, (5.6, 1.4, 0), 1.6)
    g.blob((0, -3.3, .0), (7.5, 1.5, .02), "F6E6CB", e=.6)
    save(render(CANVAS).convert("RGB"), "room", 88)


def do_classroom():
    """공부마을 미션 배경: 교실. 칠판 자리는 scripts/quiz.gd의 BOARD와 맞춘다"""
    reset()
    c = bpy.data.cameras.new("c")
    c.lens = 42
    o = bpy.data.objects.new("c", c)
    o.location, o.rotation_euler = (0, -11.5, 1.95), (math.radians(85), 0, 0)
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o
    g = Group()
    g.box((0, 0, -.3), (60, 14, .6), "EBCB98", r=0)
    for i in range(-12, 13):
        g.box((i * 1.6, -2, .004), (.04, 14, .01), "D6B27C", r=0)
    g.box((0, 3.2, 4), (60, .4, 9), "E4F6DA", r=0)
    g.box((0, 2.95, .4), (60, .12, .8), "7CC94A", r=.03); g.box((0, 2.9, .84), (60, .16, .1), "FFFFFF", r=.03)
    g.box((-1.48, 2.86, 1.82), (7.95, .16, 3.3), "C98A4B", r=.1); g.box((-1.48, 2.76, 1.82), (7.55, .06, 2.9), "2E7D55", r=.05, bump=.03)
    g.box((-1.48, 2.6, .2), (7.6, .4, .1), "B57A45", r=.04)
    for x, k in ((-4.6, "FFFFFF"), (-4.2, "FFD36B"), (-3.85, "FF9EC4")):
        g.cyl((x, 2.5, .29), .045, .3, k, rot=(0, 90, 0), r=.02)
    g.box((1.5, 2.5, .31), (.45, .2, .14), "4AA3F0", r=.04)
    g.cyl((4.2, 2.95, 2.3), .98, .2, "FFFFFF", rot=(90, 0, 0), r=.06); g.cyl((4.2, 2.88, 2.3), .8, .2, "9FE0FF", rot=(90, 0, 0), r=.02, glow=.35, bump=0)
    g.box((4.2, 2.75, 2.3), (1.64, .06, .09), "FFFFFF", r=.02); g.box((4.2, 2.74, 2.3), (.09, .06, 1.64), "FFFFFF", r=.02)
    g.box((5.0, 2.2, .45), (2.6, .8, .9), "B57A45", r=.06)       # 낮은 책장
    for i, k in enumerate(("F04A3C", "FFC93D", "4AA3F0", "7CC94A", "A974F5", "FF8FC0", "35C2A0")):
        g.box((4.0 + i * .33, 1.78, .45), (.24, .1, .55 + .06 * (i % 3)), k, r=.03)
    for x, z, k in ((-5.3, .3, "FF8A7A"), (-5.95, .3, "4AA3F0"), (-5.6, .88, "FFC93D")):
        g.box((x, 1.2, z), (.58, .58, .58), k, r=.08, rot=(0, 0, 8 if z < .5 else -10)); g.star((x, .88, z), .15, "FFFFFF", .01)
    g.blob((-1.5, -3.3, .0), (6.2, 1.5, .02), "FFE3A8", e=.6)
    save(render(CANVAS).convert("RGB"), "classroom", 88)


PERIOD = 24                    # 경주 트랙 그림 한 장의 폭(단위). 양옆에 같은 것을 되풀이해 이음매가 없다


def level(im):
    """햇빛이 한쪽으로 치우쳐 왼쪽 끝과 오른쪽 끝의 밝기가 다르다. 이어 붙여도 표가 나지 않게 고르게 맞춘다.
    양 끝의 색이 다른 줄(빨간 연석과 흰 연석)은 재지 않고 이웃 줄에서 어림한다. 색은 건드리지 않고 밝기만 바꾼다"""
    a = np.asarray(im).astype("float32")
    c, h, w = a[..., :3], a.shape[0], a.shape[1]
    left, right = c[:, 4:16].mean(1) + 4, c[:, -16:-4].mean(1) + 4
    ratio = right.sum(1) / left.sum(1)
    hue = np.abs(right / right.sum(1, keepdims=True) - left / left.sum(1, keepdims=True)).max(1)
    solid = (a[:, 4:16, 3].min(1) > 250) & (a[:, -16:-4, 3].min(1) > 250)
    good = np.flatnonzero(solid & (hue < .03) & (np.abs(ratio - 1) < .25))
    ratio = np.interp(np.arange(h), good, ratio[good])
    pad = np.pad(ratio, 40, "edge")
    ratio = np.array([np.median(pad[y:y + 81]) for y in range(h)])
    ratio = np.convolve(np.pad(ratio, 30, "edge"), np.ones(61) / 61, "valid")
    x = np.linspace(-.5, .5, w)[None, :, None]
    a[..., :3] = np.clip(c * ratio[:, None, None] ** -x, 0, 255)
    return Image.fromarray((a + .5).clip(0, 255).astype("uint8"), im.mode)


def do_track():
    """경주 화면: 옆으로 끝없이 이어 붙이는 트랙(track)과 먼 언덕(track_hills). 하늘은 게임이 칠한다.
    화면 760px 높이가 y=0, 1단위가 100px이다"""
    tilt = math.radians(14)
    up = (760 - 540) / 100 / math.cos(tilt)          # 카메라 가운데가 화면 540px에 오도록
    row = lambda px: (760 - px) / 100 / math.sin(tilt)   # 화면 높이(px) → 땅의 y
    reset()
    ortho(PERIOD, 14, (0, 0, up))
    g = Group()
    g.box((0, (row(430) + row(1200)) / 2, -.3), (PERIOD * 4, row(430) - row(1200), .6), "86C940", r=0, bump=0, rough=1)
    g.box((0, (row(655) + row(1035)) / 2, .02), (PERIOD * 4, row(655) - row(1035), .06), "6A6874", r=0, bump=0, rough=1)
    for px in (655, 1035):
        for i in range(-24, 24):
            g.box((i * 1.5 + .75, row(px), .1), (1.46, .8, .24), "FFFFFF" if i % 2 else "F04A3C", r=.06, bump=0)
    for px in (782, 908):
        for i in range(-12, 12):
            g.box((i * 3 + 1.5, row(px), .06), (1.5, .4, .02), "FFFFFF", r=0, bump=0)
    for k in (-1, 0, 1):
        rng.seed(11)
        t = Group((k * PERIOD, 0, 0), 0, 1, g)
        for x, px, z in ((-11, 520, 2.0), (-8.6, 480, 1.7), (-1.2, 470, 1.9), (.8, 510, 1.6), (5.6, 480, 2.0), (10.4, 500, 1.8)):
            tree(t, (x, row(px), 0), z, rng.choice(("4FAE3F", "5DBB45")), rng.choice((None, "F04A3C")))
        for x, px in ((-9.6, 600), (-6.7, 590), (1.6, 600), (7.5, 595), (11.4, 610)):
            bush(t, (x, row(px), 0), 1.5, "55B446", rng.choice(("FFFFFF", "FF8FC0", "FFD93D")))
        st = Group((-4.1, row(545), 0), 0, 1, t)     # 관중석: 꼬마 자동차들이 응원한다
        for i in range(3):
            st.box((0, i * .9, .3 + i * .45), (4.4, .95, .6 + i * .9), ("FF8A7A", "FFD0C9", "FF8A7A")[i], r=.05)
            for j in range(4):
                mini_car(st, (-1.6 + j * 1.05 + (i % 2) * .2, i * .9 - .05, .6 + i * .9), rng.choice(("4AA3F0", "FFC93D", "7CC94A", "A974F5", "FF8FC0")), 0, .3)
        awning(st, (0, 1.6, 4.0), 4.8, "FFFFFF", "F04A3C", n=10)
        for x in (-2.2, 2.2):
            st.cyl((x, 1.7, 2.0), .08, 4.0, "F4F1EC")
        for x in (3.0, 9.0):
            t.cyl((x, row(600), 1.1), .07, 2.2, "F4F1EC"); flag(t, (x + .05, row(600), 1.35), 1.2, .8)
        tires(t, (4.4, row(615), 0), 3); tires(t, (5.2, row(618), 0), 2, "E5432F"); tires(t, (-11.8, row(615), 0), 2, "E5432F")
        for x in (2.3, 6.4, -.4):
            cone(t, (x, row(622), 0), 1.4)
    save(level(render((2400, 1080), True)), "track", 88)
    reset()
    ortho(PERIOD, 14, (0, 0, 0))
    g = Group()
    for k in (-1, 0, 1):
        for x, w, h in ((-9, 5.5, 2.6), (-2.5, 6, 3.3), (4, 5, 2.4), (10, 5.5, 3.0)):
            g.blob((x + k * PERIOD, 4, -3.2), (w, 2, h + .6), "A9DE63", bump=0)
        for x, z, c in ((-7, 1.7, .9), (1, 2.0, 1.1), (8, 1.5, .8)):
            cloud(g, (x + k * PERIOD, 0, z), c)
    save(level(render((2400, 600), True)), "track_hills", 88)


def p_gate(g):
    """결승선 문"""
    for x in (-1.9, 1.9):
        g.cyl((x, 0, 1.5), .13, 3.0, "F04A3C"); g.blob((x, 0, 3.75), (.2,) * 3, "FFD93D")
    g.box((0, 0, 3.05), (4.3, .3, 1.15), "F04A3C", r=.12)
    for i in range(10):
        for j in range(3):
            g.box((-1.8 + i * .4, -.17, 2.75 + j * .3), (.4, .06, .3), "2E2C36" if (i + j) % 2 else "FFFFFF", r=0, bump=0)


def p_signal(g):
    """신호등. 불은 게임이 켠다(아래에서부터 초록, 노랑, 빨강)"""
    g.cyl((0, 0, .1), .55, .2, "8F8A9E", r=.06); g.cyl((0, 0, .9), .12, 1.7, "8F8A9E")
    g.box((0, 0, 2.75), (1.2, .7, 2.7), "4A4458", r=.25)
    for z, c in ((1.95, "3C5F45"), (2.75, "6B5F38"), (3.55, "6B3A3C")):
        g.cyl((0, -.34, z), .37, .1, c, rot=(90, 0, 0), r=.03, bump=0)
        g.blob((0, -.45, z + .36), (.42, .26, .06), "35333F", rot=(12, 0, 0))
    g.blob((0, 0, 4.15), (.3, .3, .16), "FFD93D")


def trophy(cup, sign):
    def build(g):
        g.box((0, 0, .14), (1.2, .9, .28), "9A5F38", r=.07); g.box((0, 0, .38), (.85, .65, .24), "B97845", r=.06)
        g.cyl((0, 0, .72), .22, .5, cup, top=.12, rough=.25)
        g.blob((0, 0, .98), (.26, .26, .09), cup, rough=.25)
        g.cyl((0, 0, 1.55), .38, 1.05, cup, top=.74, r=.12, rough=.25, n=48)
        g.ring((0, 0, 2.08), .7, .08, cup, rough=.25)
        for k in (-1, 1):
            g.ring((k * .78, 0, 1.62), .28, .075, cup, rot=(90, 0, 0), rough=.25)
        if sign == "star":
            g.star((0, -.66, 1.58), .32, "FFFFFF", .03)
        else:
            for z, c in ((1.86, "F04A3C"), (1.58, "FFC93D"), (1.3, "4CC35A")):
                g.blob((0, -.62 + (1.86 - z) * .22, z), (.15, .1, .15), c, bump=0)
    return build


def do_race_props():
    for name, build, size, width, elevation, z, turn in (("gate", p_gate, (960, 860), 4.8, 14, 2.0, 0), ("signal", p_signal, (360, 720), 2.35, 6, 2.15, 0),
                                                         ("trophy_run", trophy("FFC421", "star"), (480, 520), 2.5, 12, 1.15, 0), ("trophy_signal", trophy("5BC8F0", "signal"), (480, 520), 2.5, 12, 1.15, 0)):
        reset(); ortho(width, elevation, (0, 0, z))
        bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), turn))
        save(render(size, True), name)


def do_snackbar():
    """간식 가게 안: 남색 벽, 별 전구, 빨간 커튼"""
    reset()
    c = bpy.data.cameras.new("c")
    c.lens = 42
    o = bpy.data.objects.new("c", c)
    o.location, o.rotation_euler = (0, -11.5, 1.95), (math.radians(85), 0, 0)
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o
    g = Group()
    g.box((0, 0, -.3), (60, 14, .6), "8C7BD0", r=0)
    for i in range(-14, 15):
        for j in range(-4, 3):
            if (i + j) % 2:
                g.box((i * 1.5, j * 1.5, .003), (1.5, 1.5, .01), "A797E4", r=0, bump=0)
    g.box((0, 3.2, 4), (60, .4, 9), "35439C", r=0)
    g.box((0, 2.95, .55), (60, .12, 1.1), "26317F", r=.03); g.box((0, 2.9, 1.14), (60, .16, .1), "FFC93D", r=.03)
    for i in range(34):
        g.star((rng.uniform(-8, 8), 2.98, rng.uniform(1.6, 5.6)), rng.uniform(.05, .13), rng.choice(("FFE9A0", "FFFFFF", "8FB4FF")), .01, glow=.6, bump=0)
    for k in (-1, 1):
        for i in range(7):
            g.cyl((k * (5.5 + i * .5), 2.5, 3), .3, 6.4, "D8453C" if i % 2 else "EE5A4E", r=0)
        g.ring((k * 5.5, 2.5, 1.7), .34, .07, "FFC93D")
    for a, b in ((-5.3, -1.8), (-1.8, 1.8), (1.8, 5.3)):
        for i in range(11):
            t = i / 10
            g.blob((a + (b - a) * t, 2.7, 4.6 - 1.9 * t * (1 - t)), (.09,) * 3, ("FFE9A0", "FF9EC4", "8FD6FF")[i % 3], glow=1.3, bump=0)
    save(render(CANVAS).convert("RGB"), "snackbar", 88)


def do_audience():
    """영상을 보는 자동차들의 뒷모습"""
    reset(); ortho(12, 14, (0, 0, .85)); night(bpy.context.scene, .4, .7)
    g = Group()
    for x, c in ((-4.5, "FF8FC0"), (-1.5, "FFC93D"), (1.5, "7CC94A"), (4.5, "4AA3F0")):
        car(Group((x, 0, 0), 180, 1, g), mat(c, .3, 0, .05))
    save(render((1920, 400), True), "audience")


# ---------------------------------------------------------------- 간식

def n_popcorn(g):
    g.cyl((0, 0, .75), .5, 1.5, "FFFFFF", top=.72, n=48)
    for i in range(10):
        a = i * math.tau / 10
        g.box((.615 * math.cos(a), .615 * math.sin(a), .75), (.05, .2, 1.42), "F04A3C", r=.02, rot=(0, 8.4, math.degrees(a)))
    for i in range(46):
        a, q = i * 2.4, .68 * math.sqrt(i / 46)
        g.blob((q * math.cos(a), q * math.sin(a), 1.92 - q * .6 + rng.uniform(-.05, .05)), (.17, .17, .15), "FFF3C4" if i % 3 else "FFE08A", bump=.6)


def n_juice(g):
    g.cyl((0, 0, .9), .46, 1.8, "FFA53D", top=.62, rough=.15, n=48); g.cyl((0, 0, 1.83), .66, .1, "FFFFFF", n=48)
    g.cyl((.2, 0, 2.3), .07, 1.2, "FF6FA0", rot=(0, 14, 0)); g.cyl((.47, 0, 2.93), .07, .4, "FF6FA0", rot=(0, 70, 0))
    g.cyl((-.48, -.1, 2.02), .42, .12, "FF8A2E", rot=(90, 20, 0)); g.cyl((-.48, -.17, 2.02), .33, .06, "FFD36B", rot=(90, 20, 0), r=.01)
    for k in (-1, 1):
        g.blob((k * .18, -.55, 1.05), (.06, .04, .08), "4A4458")
    g.tube([(.16 * math.cos(t), -.55, .86 + .1 * math.sin(t)) for t in [math.pi + math.pi * i / 8 for i in range(9)]], .03, "4A4458")


def n_hotdog(g):
    g.blob((0, .2, .5), (1.2, .5, .42), "E9A85A", e=.7); g.blob((0, -.32, .42), (1.2, .36, .34), "F2BD74", e=.7)
    g.blob((0, -.06, .78), (1.42, .28, .28), "D9503C", rough=.25, e=.85)
    g.tube([(-1.05 + i * .1, -.14 + .13 * math.sin(i * 1.25), 1.04 - .1 * abs(i - 10.5) / 10.5) for i in range(22)], .06, "FFD93D")


def n_icecream(g):
    g.cyl((0, 0, .65), .06, 1.3, "E3A254", top=.5, n=40)
    for z in (.45, .75, 1.05):
        g.ring((0, 0, z), .06 + .44 * z / 1.3, .03, "C98440")
    g.blob((0, 0, 1.55), (.62, .62, .5), "FF9EC4"); g.blob((0, 0, 2.15), (.5, .5, .43), "FFF6E6"); g.blob((0, 0, 2.62), (.36, .36, .3), "8FE0C8")
    g.blob((0, 0, 2.96), (.14,) * 3, "F04A3C", rough=.2)
    for i in range(12):
        a = i * 2.4
        g.box((.5 * math.cos(a), .5 * math.sin(a) - .05, 1.72 + .1 * (i % 3)), (.05, .05, .16), ("FFD93D", "4AA3F0", "FFFFFF")[i % 3], r=.02, rot=(40, 30 * i, 0))


def n_cookie(g):
    k = Group((0, 0, 1.0), 0, 1, g)
    k.o.rotation_euler = (math.radians(72), 0, 0)
    k.cyl((0, 0, 0), 1.0, .34, "D99A52", r=.15, n=48, bump=.5)
    for x, y in ((-.5, .4), (.1, .62), (.55, .25), (-.15, .05), (-.6, -.25), (.3, -.25), (-.1, -.62), (.6, -.5)):
        k.blob((x, y, .18), (.14, .13, .08), "6B3F24")


def n_candy(g):
    g.cyl((0, 0, .55), .07, 1.3, "FFFFFF")
    k = Group((0, 0, 1.85), 0, 1, g)
    k.cyl((0, 0, 0), .85, .32, "FF6FA0", rot=(90, 0, 0), r=.14, n=48, rough=.2)
    k.tube([(.085 * t * math.cos(t), -.17, .085 * t * math.sin(t)) for t in [i * .2 for i in range(44)]], .07, "FFFFFF", rough=.2)
    for s in (-1, 1):
        g.blob((s * .24, -.08, .92), (.24, .1, .16), "FFD93D", rot=(0, s * 20, 0))
    g.blob((0, -.12, .92), (.1,) * 3, "FFB52E")


def n_donut(g):
    k = Group((0, 0, 1.0), 0, 1, g)
    k.o.rotation_euler = (math.radians(68), 0, 0)
    k.ring((0, 0, 0), .68, .36, "E0A05A"); k.ring((0, 0, .08), .68, .345, "A974F5", rough=.2)
    for i in range(26):
        a, q = i * 2.4, .5 + .36 * ((i * 7) % 10) / 10
        k.box((q * math.cos(a), q * math.sin(a), .43 - 1.1 * (q - .68) ** 2), (.05, .15, .05), ("FFD93D", "FFFFFF", "5BC8F0", "FF8FC0")[i % 4], r=.02, rot=(0, 0, i * 50))


def n_cake(g):
    g.cyl((0, 0, .06), 1.1, .1, "FFFFFF", n=48)
    g.cyl((0, 0, .45), .88, .7, "FFE2A8", r=.06, n=48); g.cyl((0, 0, .48), .895, .16, "FF8FC0", r=.02, n=48)
    g.cyl((0, 0, .92), .92, .28, "FFFFFF", r=.1, n=48)
    for i in range(9):
        a = i * math.tau / 9
        g.blob((.9 * math.cos(a), .9 * math.sin(a), .8), (.17, .17, .22), "FFFFFF")
    for i in range(6):
        a = i * math.tau / 6 + .3
        g.blob((.6 * math.cos(a), .6 * math.sin(a), 1.18), (.17, .17, .2), "F04A3C", rough=.25); g.blob((.6 * math.cos(a), .6 * math.sin(a), 1.36), (.1, .1, .03), "5DBB45")
    g.cyl((0, 0, 1.45), .07, .75, "5BC8F0"); g.blob((0, 0, 1.98), (.1, .1, .18), "FFC93D", glow=1.2)


SNACKS = {"popcorn": (n_popcorn, 1.05, 16), "candy": (n_candy, 1.3, 4), "cookie": (n_cookie, 1.0, 6), "juice": (n_juice, 1.5, 10), "icecream": (n_icecream, 1.5, 6),
          "hotdog": (n_hotdog, .6, 24), "donut": (n_donut, 1.0, 6), "cake": (n_cake, .95, 20)}


def do_snacks():
    for name, (build, z, elevation) in SNACKS.items():
        reset(); ortho(3.3, elevation, (0, 0, z))
        build(Group((0, 0, 0), -14 if name == "hotdog" else 0))
        save(render((400, 400), True), f"snack_{name}")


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


def do_shop_car(name):
    """상점 자동차 한 종류: 마을용(달리는 바퀴 4장, 기쁜 얼굴)과 월드맵용 16방향"""
    b, v = SHOP[name], SHAPES[name]
    f = [car_frame(640, 14, 38, v["view"], v["lift"], b, happy=False, spin=math.radians(15 * i)) for i in range(4)]
    f.append(car_frame(640, 14, 38, v["view"], v["lift"], b, happy=True, spin=0))
    atlas(f, 3, f"{name}_big")
    atlas([car_frame(256, LAYOUT["elevation"], i * 22.5, v["map_view"], v["map_lift"], b, happy=False, spin=i) for i in range(16)], 4, f"{name}_map")


if __name__ == "__main__":
    for target in [a for a in sys.argv[1:] if a in ("map", "villages", "car_map", "car_big", "car_side", "cast", "props", "room", "classroom", "track", "race_props", "snackbar", "audience", "snacks", "sky", "street_props", "all") or a.startswith(("street:", "lane:", "prop:", "cast:", "cast_run:", "shop_car:", "moods:"))]:
        if target == "all":
            do_map(); do_villages(); do_car_map(); do_car_big(); do_car_side(); do_cast(); do_props(); do_room(); do_classroom(); do_track(); do_race_props(); do_snackbar(); do_audience(); do_snacks(); do_sky(); do_street_props()
            for name in CAST:
                do_cast_run(name)
            for v in (*IDS, "plain", "night"):
                do_street(v)
            for v in IDS:
                do_street(v, True)
            for name in SHOP:
                do_shop_car(name)
            for name in ("car", *SHOP, *CAST):
                do_moods(name)
        elif target.startswith("street:"):
            do_street(target[7:])
        elif target.startswith("lane:"):
            do_street(target[5:], True)
        elif target.startswith("prop:"):
            do_street_props(target[5:])
        elif target.startswith("cast:"):
            do_cast(target[5:])
        elif target.startswith("cast_run:"):
            do_cast_run(target[9:])
        elif target.startswith("moods:"):
            do_moods(target[6:])
        elif target.startswith("shop_car:"):
            do_shop_car(target[9:])
        else:
            {"map": do_map, "villages": do_villages, "car_map": do_car_map, "car_big": do_car_big, "car_side": do_car_side, "cast": do_cast, "props": do_props, "room": do_room, "classroom": do_classroom, "track": do_track, "race_props": do_race_props, "snackbar": do_snackbar, "audience": do_audience, "snacks": do_snacks, "sky": do_sky, "street_props": do_street_props}[target]()
