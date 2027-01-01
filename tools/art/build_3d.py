#!/usr/bin/env python3
"""점토 장난감 느낌의 그림을 3D로 만들어 렌더링한다(모두 오리지널 모델).

준비: Python 3.13에서 pip install bpy==5.2.6 pillow
사용법: python tools/art/build_3d.py <대상> [--preview] [--out 폴더]
대상: map | villages | street:<마을> | street:plain | street:night | lane:<마을> | houses:<마을> | car_dir:<자동차> | cast_dir:<이름> | street_props | prop:<이름> | sky | room | car_map | car_big | car_side | cast | cast:<이름> | cast_run:<이름> | props | track | rush(:props, :sky, :gates) | race_props | all
배치 좌표(data/map_layout.json)와 소품 크기(data/prop_shapes.json)는 게임과 함께 쓴다. 자리를 바꾸면 map, street, lane을 다시 만든다.
시점은 모두 아이소메트릭: 카메라 30°, 물체는 45° 돌리고, 바닥 타일은 화면에서 2:1 마름모가 된다.
"""
import json, math, pathlib, random, sys, tempfile
import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageChops, ImageFilter, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
LAYOUT = json.loads((ROOT / "data/map_layout.json").read_text())
PREVIEW = "--preview" in sys.argv
OUT = pathlib.Path(sys.argv[sys.argv.index("--out") + 1]) if "--out" in sys.argv else ROOT / "assets/sprites"
SHAPES = json.loads((ROOT / "data/car_shapes.json").read_text())      # 자동차 종류별 카메라와 바퀴·스티커 자리(게임과 함께 쓴다)
SAMPLES = 10 if PREVIEW else 20
SIN = math.sin(math.radians(LAYOUT["elevation"]))
ISO = LAYOUT["elevation"]      # 모든 화면이 함께 쓰는 아이소메트릭 카메라: 30도 내려다보면 네모 바닥이 가로:세로 2:1 마름모가 된다
FRONT = 45                     # 자동차와 건물은 마름모의 변을 따라 오른쪽 아래(45) 또는 왼쪽 아래(-45)를 본다
SCENE = LAYOUT["scene"]        # 마을·산책길 바닥 타일(게임의 scripts/iso.gd와 함께 쓴다)
CANVAS = (2560, 1440)          # 월드맵 그림(화면 1920x1080의 바깥까지)
IDS = list(LAYOUT["villages"])
rng = random.Random(7)

# ---------------------------------------------------------------- 도구


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]


_mats = {}


def mat(color, rough=.55, glow=0.0, bump=.12, coat=None, metal=0.0, tex=None):
    """coat는 투명한 겉칠(자동차 페인트의 광택), metal은 크롬, tex는 무늬(TEXTURES의 이름)"""
    key = (color, rough, glow, bump, coat, metal, tex)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(color)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb(color), 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat if coat is not None else .15 if rough < 1 else 0
    if coat:
        p.inputs["Coat Roughness"].default_value = .04
        p.inputs["Coat IOR"].default_value = 2.1
    if rough >= 1:             # 반사가 전혀 없는 바닥(이어 붙이는 그림의 이음매 방지)
        p.inputs["Specular IOR Level"].default_value = 0
    if glow:
        p.inputs["Emission Color"].default_value = (*rgb(color), 1)
        p.inputs["Emission Strength"].default_value = glow
    if tex:
        pattern(nt, p, color, *TEXTURES[tex])
    elif bump:                 # 손으로 빚은 듯한 잔물결
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 5
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        b.inputs["Distance"].default_value = .1
        nt.links.new(n.outputs["Fac"], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    _mats[key] = m
    return m


TEXTURES = {                   # 이름: (종류, 크기, 어두운 쪽, 밝은 쪽, 울퉁불퉁한 정도). 밝기는 제 색에 곱한다
    "brick": ("brick", (.34, .15), 1.0, 1.28, .5),
    "shingle": ("brick", (.3, .2), 1.0, .72, .8),
    "shingle_top": ("roof", (.3, 2.0), 1.0, .72, .8),
    "plank": ("brick", (1.3, .19), 1.0, .74, .6),
    "plaster": ("noise", 9, .9, 1.06, .25),
    "grass": ("noise", 7, .8, 1.14, .5),
    "road": ("stone", 3.2, .88, 1.05, .35),
    "tile": ("noise", 5, .93, 1.05, .08),
    "lawn_loop": ("loop", 5, .82, 1.13, .0),
    "asphalt_loop": ("loop", 14, .86, 1.12, .0),
}


def pattern(nt, p, color, kind, size, dark, light, bump):
    """무늬 하나를 재질에 잇는다. 물건의 좌표를 써서, 벽은 옆으로 이어지고 바닥은 타일을 넘어 이어진다"""
    new, link = nt.nodes.new, nt.links.new
    at = new("ShaderNodeTexCoord").outputs["Object"]
    ramp = new("ShaderNodeValToRGB")
    for e, k in zip(ramp.color_ramp.elements, (dark, light)):
        e.color = (*[min(1, c * k) for c in rgb(color)], 1)
    if kind in ("brick", "loop", "roof"):
        sep, com = new("ShaderNodeSeparateXYZ"), new("ShaderNodeCombineXYZ")
        link(at, sep.inputs[0])
        num = lambda op, a, b=None: _math(nt, op, a, b)
        if kind == "brick":    # 네 벽 모두 가로로 이어지게 x+y를 가로로 쓰고, 윗면만 x와 y를 그대로 쓴다
            up = new("ShaderNodeSeparateXYZ")
            link(new("ShaderNodeTexCoord").outputs["Normal"], up.inputs[0])
            top = num("GREATER_THAN", up.outputs[2], .7)
            wall = num("SUBTRACT", 1, top)
            link(num("ADD", sep.outputs[0], num("MULTIPLY", sep.outputs[1], wall)), com.inputs[0])
            link(num("ADD", num("MULTIPLY", sep.outputs[2], wall), num("MULTIPLY", sep.outputs[1], top)), com.inputs[1])
        elif kind == "roof":   # 지붕면: 앞뒤로 기왓장이 이어진다
            link(sep.outputs[1], com.inputs[0]); link(sep.outputs[0], com.inputs[1])
        else:                  # 옆으로 이어 붙이는 그림: x를 원에 감아 양 끝의 무늬를 맞춘다
            turn = num("MULTIPLY", sep.outputs[0], math.tau / PERIOD)
            link(num("MULTIPLY", num("SINE", turn), PERIOD / math.tau), com.inputs[0]); link(num("MULTIPLY", num("COSINE", turn), PERIOD / math.tau), com.inputs[1]); link(sep.outputs[1], com.inputs[2])
        at = com.outputs[0]
    if kind in ("brick", "roof"):
        n = new("ShaderNodeTexBrick")
        for name, v in (("Scale", 1), ("Mortar Size", .012), ("Mortar Smooth", .3), ("Brick Width", size[0]), ("Row Height", size[1])):
            n.inputs[name].default_value = v
        out = n.outputs["Fac"]
    elif kind == "stone":      # 자갈을 깔아 다진 길
        n = new("ShaderNodeTexVoronoi")
        n.feature = "DISTANCE_TO_EDGE"
        n.inputs["Scale"].default_value = size
        ramp.color_ramp.elements[1].position = .12
        out = n.outputs["Distance"]
    else:
        n = new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = size
        n.inputs["Detail"].default_value = 6
        ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = .32, .68
        out = n.outputs[0]
    link(at, n.inputs["Vector"])
    link(out, ramp.inputs["Fac"])
    link(ramp.outputs[0], p.inputs["Base Color"])
    if bump:
        b = new("ShaderNodeBump")
        b.invert = kind in ("brick", "roof")
        b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = bump, .04
        link(out, b.inputs["Height"])
        link(b.outputs["Normal"], p.inputs["Normal"])


def _math(nt, op, a, b=None):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    for k, v in enumerate((a, b)):
        if isinstance(v, (int, float)):
            n.inputs[k].default_value = v
        elif v is not None:
            nt.links.new(v, n.inputs[k])
    return n.outputs[0]


def gloss(color):
    """자동차 페인트: 장난감처럼 매끈한 플라스틱에 하늘이 비친다"""
    return mat(color, .2, 0, 0, coat=1.0)


def chrome():
    return mat("E3E8EF", .12, 0, 0, metal=1.0)


def mesh(verts, faces):
    """점과 면으로 물건을 바로 만든다(bpy.ops는 물건이 많아질수록 느려진다)"""
    me = bpy.data.meshes.new("m")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("m", me)
    bpy.context.collection.objects.link(o)
    return o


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

    def shift(self, x, y, z=0.0):
        """같은 묶음 안에서 자리만 옮긴 새 묶음"""
        return Group((x, y, z), 0, 1, self)

    def _bevel(self, o, r):
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = r, 4, "ANGLE", math.radians(40)
        return o

    def box(self, at, size, color, r=.06, rot=(0, 0, 0), **kw):
        a, b, c = (v / 2 for v in size)
        o = mesh([(x, y, z) for z in (-c, c) for x, y in ((-a, -b), (a, -b), (a, b), (-a, b))],
                 [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
        return self._bevel(self.add(o, at, color, rot, **kw), min(r, min(size) * .48))

    def cyl(self, at, radius, h, color, r=.04, top=None, rot=(0, 0, 0), n=40, **kw):
        spin = [(math.sin(i * math.tau / n), math.cos(i * math.tau / n)) for i in range(n)]
        up = radius if top is None else top
        o = mesh([(x * q, y * q, z) for q, z in ((radius, -h / 2), (up, h / 2)) for x, y in spin],
                 [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)])
        self.add(o, at, color, rot, **kw)
        return self._bevel(o, min(r, h * .45)) if r else o

    def ring(self, at, radius, thick, color, rot=(0, 0, 0), **kw):
        A, B = 48, 16
        ring = [((radius + thick * math.cos(v)) * math.cos(u), (radius + thick * math.cos(v)) * math.sin(u), thick * math.sin(v))
                for u in [i * math.tau / A for i in range(A)] for v in [j * math.tau / B for j in range(B)]]
        o = mesh(ring, [(i * B + j, (i + 1) % A * B + j, (i + 1) % A * B + (j + 1) % B, i * B + (j + 1) % B) for i in range(A) for j in range(B)])
        return self.add(o, at, color, rot, **kw)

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
    studio(w.node_tree)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle, sun.color = 3.1, math.radians(9), (1, .93, .8)
    o = bpy.data.objects.new("sun", sun)
    o.rotation_euler = (math.radians(38), math.radians(-28), 0)
    bpy.context.collection.objects.link(o)


def studio(nt):
    """광택에만 비치는 하늘: 땅은 풀빛, 지평선은 환하고, 위에는 커다란 흰 구름이 있다. 전체 밝기는 바꾸지 않는다"""
    new, link = nt.nodes.new, nt.links.new
    sep = new("ShaderNodeSeparateXYZ")
    link(new("ShaderNodeTexCoord").outputs["Generated"], sep.inputs[0])
    ramp = new("ShaderNodeValToRGB")
    link(_math(nt, "ADD", _math(nt, "MULTIPLY", sep.outputs[2], .5), .5), ramp.inputs["Fac"])
    e = ramp.color_ramp.elements
    e[0].color, e[1].color = (.2, .34, .16, 1), (.3, .58, 1, 1)
    for at, c in ((.47, (.35, .45, .3, 1)), (.51, (1, 1, 1, 1)), (.58, (.8, .92, 1, 1)), (.74, (.42, .68, 1, 1)), (.77, (1, 1, 1, 1)), (.86, (1, 1, 1, 1)), (.89, (.36, .62, 1, 1))):
        e.new(at).color = c
    sky = new("ShaderNodeBackground")
    link(ramp.outputs[0], sky.inputs[0])
    sky.inputs[1].default_value = 1.15
    mix = new("ShaderNodeMixShader")
    link(new("ShaderNodeLightPath").outputs["Is Glossy Ray"], mix.inputs[0])
    link(nt.nodes["Background"].outputs[0], mix.inputs[1]); link(sky.outputs[0], mix.inputs[2])
    link(mix.outputs[0], nt.nodes["World Output"].inputs[0])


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
    if size[0] >= 2000 and not PREVIEW:      # 넓은 배경은 잡음 제거만으로 충분하다
        s.cycles.samples = min(s.cycles.samples, 12)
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


# ---------------------------------------------------------------- 자연물

def tree(g, at, s=1.0, color="4FAE3F", fruit=None):
    """네모난 블록을 쌓은 나무"""
    t = Group(at, FRONT, s, g)
    t.box((0, 0, .22), (.2, .2, .46), "9A6238", r=.04)
    for x, y, z, w, h in [(0, 0, .72, .8, .56), (.05, -.04, 1.12, .56, .36), (-.34, .22, .56, .32, .32), (.36, .26, .62, .3, .3)]:
        t.box((x, y, z), (w, w, h), color, r=.09, bump=.35)
    t.box((-.1, -.1, 1.31), (.22, .22, .1), "8FDB62", r=.04)
    if fruit:
        for x, y, z in ((-.2, -.41, .8), (.18, -.41, .62), (.41, -.12, .84), (.41, .2, .6), (.08, -.33, 1.14)):
            t.box((x, y, z), (.12, .12, .12), fruit, r=.05, bump=0)


def pine(g, at, s=1.0):
    t = Group(at, FRONT, s, g)
    t.box((0, 0, .14), (.17, .17, .28), "9A6238", r=.03)
    for z, w in [(.42, .74), (.74, .54), (1.03, .34)]:
        t.box((0, 0, z), (w, w, .3), "3F9B4C", r=.07, bump=.3)
        t.box((0, 0, z + .15), (w * .8, w * .8, .05), "63BF62", r=.02, bump=.2)


def bush(g, at, s=1.0, color="55B446", dots=None):
    t = Group(at, FRONT, s, g)
    for x, y, w, h in [(0, 0, .46, .4), (.27, .06, .3, .26), (-.28, .08, .32, .28), (.05, -.27, .28, .22)]:
        t.box((x, y, h / 2), (w, w, h), color, r=.08, bump=.35)
    if dots:
        for x, y, z in ((-.12, -.12, .41), (.13, .08, .41), (.28, .02, .27), (-.28, 0, .29), (.05, -.28, .23), (-.1, -.24, .22)):
            t.box((x, y, z), (.1, .1, .08), dots, r=.035, bump=0)


def flower(g, at, color="FFFFFF", s=1.0):
    t = Group(at, 0, s, g)
    t.cyl((0, 0, .09), .02, .18, "3F9B4C", r=0)
    for i in range(5):
        a = i * math.tau / 5
        t.blob((.085 * math.cos(a), .085 * math.sin(a), .2), (.06, .06, .035), color)
    t.blob((0, 0, .22), (.05, .05, .04), "FFD93D")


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
    b.box((0, .05, .62), (2.1, 1.55, 1.24), "F58A2E", r=.05, tex="brick")          # 네모난 몸통에 계단 지붕
    b.box((0, .05, 1.3), (2.34, 1.78, .16), "D9502B", r=.05, tex="shingle"); b.box((0, .1, 1.5), (1.8, 1.3, .28), "E8602F", r=.06, tex="shingle"); b.box((0, .14, 1.74), (1.2, .85, .22), "D9502B", r=.06, tex="shingle")
    b.box((.62, .3, 1.98), (.24, .24, .5), "FFE3BF", r=.04); b.box((.62, .3, 2.24), (.32, .32, .08), "D9502B", r=.03)
    for k in (-1, 1):              # 벽등, 옆 창문, 물받이
        b.box((k * .92, -.76, 1.0), (.1, .1, .12), "4A4458", r=.02); b.blob((k * .92, -.84, .93), (.07, .07, .09), "FFE9A0", glow=1.4, bump=0)
        b.box((k * 1.07, .1, .75), (.06, .6, .5), "FFE3BF", r=.03); b.box((k * 1.09, .1, .75), (.05, .46, .36), mat(*GLASS), r=.02)
        b.cyl((k * 1.0, -.76, .6), .035, 1.2, "FFE3BF", r=.01)
    b.ring((-.55, -.9, 1.5), .12, .05, "35333F", rot=(90, 0, 0)); b.box((.35, -.6, 1.7), (.3, .3, .2), "C9CCD6", r=.03); b.cyl((.35, -.6, 1.82), .1, .05, "8F87A6", r=.01)
    b.box((0, -.74, .5), (1.56, .14, 1.0), "FFE3BF", r=.05)
    b.box((0, -.79, .45), (1.3, .12, .9), "4A3A3A", r=.04)
    for i in range(3):
        b.box((0, -.86, .86 - i * .1), (1.26, .05, .08), "D8D2DC", r=.02)
    mini_car(b, (0, -1.1, .02), "4AA3F0", 0, .4)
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
    t.flat(ell(1.75, 1.0), (0, 0, .03), .03, "54525E", tex="asphalt_loop")
    for x, y in ((-2.0, 1.25), (2.1, -1.3)):      # 조명탑
        g.cyl((x, y, .9), .035, 1.8, chrome()); g.box((x, y - .04, 1.85), (.42, .1, .24), "4A4458", r=.03)
        for i in range(6):
            g.blob((x - .13 + i % 3 * .13, y - .1, 1.8 + i // 3 * .11), (.045, .03, .045), "FFF6D8", glow=1.2, bump=0)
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
    h.box((0, 0, .35), (.85, .6, .7), "FFF1DC", r=.04, tex="plank")
    h.box((0, -.3, .3), (.5, .06, .4), "5A3B34", r=.03)
    for k in (-1, 1):
        h.box((k * .25, 0, .86), (.66, .8, .1), "E5432F", r=.03, tex="shingle_top", rot=(0, k * 34, 0))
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
    b.box((0, 0, .5), (1.6, 1.5, 1.0), "D9C2F7", r=.05, tex="brick")              # 네모 상자를 쌓은 지붕
    for i, (w, c) in enumerate(((1.84, "9B4DE0"), (1.44, "B77BF0"), (1.04, "9B4DE0"), (.6, "B77BF0"))):
        b.box((0, 0, 1.1 + i * .25), (w, w * .95, .27), c, r=.08, tex="shingle")
    b.star((0, -.1, 2.24), .26, "FFC93D", .05)
    for i in range(9):             # 처마의 색 전구
        b.blob((-.8 + i * .2, -.9, 1.0), (.045,) * 3, ("FF6FB0", "FFD93D", "5BC8F0")[i % 3], glow=1.3, bump=0)
    for k in (-1, 1):
        b.box((k * .56, -.77, .55), (.34, .06, .36), "FFFFFF", r=.04); b.box((k * .56, -.8, .55), (.26, .05, .28), "FFE9A0", r=.03, glow=.7, bump=0)
        b.tube([(k * .75, .3, 2.0), (k * .75, .3, 1.5)], .05, chrome()); b.cyl((k * .75, .3, 2.02), .09, .05, chrome(), r=.01)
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
    g.box((-.1, -.55, .02), (3.3, 1.7, .05), "5A5866", r=.02, tex="asphalt_loop")
    for i in range(14):            # 화면 둘레의 작은 전구
        g.blob((-1.04 + i * .16, .53, .2), (.035,) * 3, "FFE27A", glow=2.0, bump=0)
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
    k.box((0, 0, .22), (.6, .4, .44), "C98B4E", r=.03, tex="plank")
    for x in (-.26, .26):
        k.cyl((x, -.15, .5), .025, .7, "F4F1EC")
    awning(k, (0, .02, .86), .78, "FFFFFF", "F04A3C")
    bulbs(g, (-1.95, .4, 1.15), (-1.95, -1.35, 1.0)); bulbs(g, (1.95, -1.35, 1.0), (2.15, .4, 1.15))


def v_study(g):
    h = Group((-.35, .8, 0), 0, 1, g)
    h.box((0, 0, .45), (1.36, 1.3, .9), "FFF1D6", r=.05, tex="plank")
    for i, (w, c) in enumerate(((1.66, "3FA84A"), (1.26, "57BE57"), (.84, "3FA84A"))):
        h.box((0, 0, 1.0 + i * .25), (w, w * .95, .27), c, r=.08, tex="shingle")
    for k in (-1, 1):
        h.box((k * .16, 0, 1.84), (.3, .16, .1), "7EDC5A", r=.04, rot=(0, -k * 25, 0))
    h.box((0, 0, 1.7), (.07, .07, .2), "5CBF45", r=.02)
    h.box((0, -.68, .34), (.46, .14, .68), "7CC94A", r=.12); h.box((0, -.73, .3), (.32, .12, .54), "8A4F2C", r=.08)
    h.blob((.1, -.8, .3), (.025,) * 3, "FFD93D")
    h.box((.45, .3, 1.75), (.22, .22, .5), "F2B48C", r=.03, tex="brick"); h.box((.45, .3, 2.0), (.3, .3, .07), "FFFFFF", r=.02)
    for k in (-1, 1):
        h.box((k * .46, -.67, .5), (.36, .05, .38), "FFFFFF", r=.03); h.box((k * .46, -.73, .28), (.38, .12, .1), "C98B4E", r=.02)
        for i in range(3):
            flower(h, (k * .46 - .12 + i * .12, -.75, .28), ("FF8FC0", "FFD93D", "FFFFFF")[i], .9)
        h.box((k * .46, -.71, .5), (.03, .03, .28), "FFFFFF", r=.005); h.box((k * .46, -.71, .5), (.26, .03, .03), "FFFFFF", r=.005)
        h.box((k * .46, -.65, .5), (.26, .08, .28), "FFD36B", r=.05, glow=.3)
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


ROLL = 0.0                     # 등장인물의 바퀴가 구른 각도(cast_frame이 바꾼다)
STEER = 0.0                    # 앞바퀴를 꺾은 각도(도)
BARE = False                   # 왼쪽 앞바퀴를 뺀 모습(타이어 미션)
ROLES = {}                     # 재질 → 마스크 색: 빨강은 색을 입힐 차체, 초록은 눈과 눈썹 자리, 파랑은 입 자리


def wheels(g, spin=None, simple=False, x=.84, ys=(-.78, .78)):
    spin = ROLL if spin is None else spin
    for k in (-1, 1):
        for y in ys:
            if BARE and k < 0 and y == ys[0]:      # 바퀴를 뺀 자리에는 축만 남는다
                g.cyl((k * (x - .1), y, .36), .27, .12, "4A4458", rot=(0, 90, 0), r=.05)
                g.cyl((k * (x + .02), y, .36), .2, .1, "B9B2CC", rot=(0, 90, 0), r=.03)
                g.cyl((k * (x + .1), y, .36), .07, .12, chrome(), rot=(0, 90, 0), r=.02)
                continue
            w = Group((k * x, y, .33), 0, 1, g)
            w.o.rotation_euler = (spin, 0, math.radians(STEER) if y == ys[0] else 0)
            w.cyl((0, 0, 0), .33, .28, "35333F", rot=(0, 90, 0), r=.11)
            w.cyl((k * .1, 0, 0), .19, .12, "FFFFFF", rot=(0, 90, 0), r=.03)
            if not simple:
                for a in (0, 60, 120):
                    w.box((k * .165, 0, 0), (.02, .06, .32), "B9B2CC", r=.01, rot=(a, 0, 0))
                w.ring((k * .14, 0, 0), .2, .022, chrome(), rot=(0, 90, 0))
                for a in range(6):       # 너트
                    w.blob((k * .165, .1 * math.cos(a * math.pi / 3 + .5), .1 * math.sin(a * math.pi / 3 + .5)), (.016, .018, .018), "7D7594", bump=0)
                w.cyl((k * .165, 0, 0), .06, .05, chrome(), rot=(0, 90, 0), r=.02)
                for a in range(20):      # 타이어 홈
                    t = a * math.tau / 20
                    w.box((0, .318 * math.cos(t), .318 * math.sin(t)), (.235, .03, .03), "232129", r=.008, rot=(math.degrees(t) - 90, 0, 0), bump=0)


def role(m, name, color):
    """차체와 똑같아 보이지만 마스크에서는 따로 칠해지는 재질"""
    c = m.copy()
    c.name = name
    ROLES[c] = color
    return c


def face(g, name, paint, tinted=True):
    """얼굴 자리: 앞유리(눈), 그 위 챙(눈썹), 앞 그릴(입). 눈과 입은 게임이 그린다(scripts/car_paint.gdshader).
    자리는 data/car_shapes.json에 있어 게임과 함께 쓴다. tinted는 게임이 차체 색을 입히는 자동차"""
    v, red = SHAPES[name], 1 if tinted else 0
    y, z, tilt, w, h = v["eyes"]
    t = math.radians(tilt)
    g.blob((0, y, z), (w, .08, h), role(mat("8FD0F7", .06, .1, 0, 1.0), "screen", (0, 1, 0)), e=.55, rot=(-tilt, 0, 0))
    up = h + .06
    g.blob((0, y + math.sin(t) * up - .02, z + math.cos(t) * up), (w - .02, .07, .105), role(paint, "visor", (red, 1, 0)), e=.55, rot=(-tilt, 0, 0))
    y, z, tilt, w, h = v["mouth"]
    g.blob((0, y + .02, z), (w, .07, h), role(paint, "muzzle", (red, 0, 1)), e=.55, rot=(-tilt, 0, 0))
    x, y, z = v["cheek"]
    for k in (-1, 1):
        g.blob((k * x, y - .04, z - .05), (.13, .08, .085), "FF8FA8", bump=0)                      # 볼터치
        g.blob((k * x, y + .05, z + .19), (.15, .09, .11), chrome(), e=.9)                         # 작은 전조등
        g.blob((k * x, y, z + .19), (.12, .08, .085), "FFF3C4", rough=.1, glow=.3, bump=0, coat=1.0)
    x, y, z, tall = v["antenna"]
    if tall > .1:
        g.tube([(x, y, z), (x + .01, y + .08, z + tall)], .02, chrome()); g.blob((x + .01, y + .08, z + tall), (.05,) * 3, "FF6B5E", bump=0)


def mirrors(g, name, paint):
    x, y, z = SHAPES[name]["mirror"]
    for k in (-1, 1):
        g.blob((k * x, y, z), (.15, .1, .13), paint, e=.75); g.blob((k * x, y + .08, z), (.11, .04, .095), mat(*GLASS), e=.75)


PAINT_GREY = .72                # 회색 차체가 가장 밝게 그려지는 값. car_paint.gdshader의 base와 같다
GLASS = ("93D2FA", .05, .08, 0, 1.0)


def side(half, up, e, y, z):
    """둥근 차체(blob)의 옆면이 가운데에서 얼마나 나와 있는가"""
    return half[0] * max(1 - abs(y / half[1]) ** (2 / e) - abs((z - up) / half[2]) ** (2 / e), 0) ** (e / 2)


def panes(g, half, up, e, spots, z, size):
    """둥근 옆면에 볼록하게 끼운 창문"""
    for k in (-1, 1):
        for y in spots:
            g.blob((k * (side(half, up, e, y, z) - .02), y, z), size, mat(*GLASS), e=.6, rot=(0, k * -8, 0))


def stripe(g, half, up, e, y0, y1, z, color, thick=.05):
    """둥근 옆면을 따라가는 도톰한 띠"""
    for k in (-1, 1):
        ys = [y0 + (y1 - y0) * i / 16 for i in range(17)]
        g.tube([(k * (side(half, up, e, y, z) - thick * .6), y, z) for y in ys], thick, color, bump=0)


def fenders(g, paint, x, ys):
    """바퀴를 감싸는 통통한 흙받기"""
    for k in (-1, 1):
        for y in ys:
            g.blob((k * (x - .04), y, .52), (.13, .46, .3), paint, e=.85)


def bumper(g, y, z=.33, w=.78, back=False):
    """둥글게 휜 크롬 범퍼. 앞은 y가 음수"""
    k = 1 if back else -1
    g.tube([(w * i / 6, y - k * .16 * (i / 6) ** 2, z) for i in range(-6, 7)], .055, chrome())
    if back:                       # 번호판과 배기관
        g.box((0, y + .05, z + .17), (.42, .04, .16), "FFFFFF", r=.02, bump=0); g.box((0, y + .075, z + .17), (.28, .02, .05), "4A7FC0", r=.01, bump=0)
        g.cyl((-w * .62, y - .02, z - .1), .05, .22, chrome(), rot=(90, 0, 0), r=.015)


def door(g, half, up, e, y0, y1, z0, z1, handle=True):
    """둥근 차체(blob) 옆면에 붙는 문 선과 손잡이"""
    for k in (-1, 1):
        line = [(y0, z1), (y0, z0), (y1, z0), (y1, z1)]
        pts = []
        for a, b in zip(line, line[1:]):
            pts += [(a[0] + (b[0] - a[0]) * i / 8, a[1] + (b[1] - a[1]) * i / 8) for i in range(8)]
        g.tube([(k * side(half, up, e, y, z), y, z) for y, z in pts + [line[-1]]], .011, "8C879A", bump=0)
        if handle:
            y, z = y1 - .16, z1 - .08
            g.blob((k * (side(half, up, e, y, z) + .012), y, z), (.022, .09, .026), chrome())


def car(g, paint, simple=False, spin=None, name="basic", tinted=True):
    g.blob((0, 0, .73), (.98, 1.37, .54), paint, e=.76)
    g.blob((0, .2, 1.24), (.84, .95, .64), paint, e=.86)
    fenders(g, paint, .84, (-.78, .78))
    glass = mat(*GLASS)
    g.blob((0, .94, 1.36), (.58, .3, .3), glass, e=.72, rot=(20, 0, 0))
    for k in (-1, 1):
        g.blob((k * .66, .26, 1.36), (.2, .5, .3), glass, e=.72, rot=(0, k * -10, 0))
        g.blob((k * .62, 1.27, .82), (.13, .08, .1), "FF5A4F", e=.7, rough=.1, glow=.35, coat=1.0)
    wheels(g, spin, simple)
    if simple:                         # 멀리 있는 꼬마 자동차: 앞유리에 점 눈
        g.blob((0, -.66, 1.34), (.68, .12, .34), "FFFFFF", e=.6, rot=(-27, 0, 0))
        for k in (-1, 1):
            g.blob((k * .27, -.8, 1.33), (.13, .06, .2), "2C211F", rot=(-27, 0, 0), bump=0)
        return
    bumper(g, -1.24); bumper(g, 1.24, back=True)
    door(g, (.98, 1.37, .54), .73, .76, -.42, .5, .5, 1.0)
    mirrors(g, name, paint)
    face(g, name, paint, tinted)


def big_trim(g, back):
    """버스·소방차·트럭: 범퍼와 뒷등"""
    bumper(g, -1.38, .36, .82); bumper(g, back, .36, .8, back=True)
    for k in (-1, 1):
        g.blob((k * .68, back - .04, .72), (.13, .06, .1), "FF5A4F", e=.7, rough=.1, glow=.35, coat=1.0)


# ---------------------------------------------------------------- 등장인물(안내자와 친구 자동차)

def c_guide(g):
    """정비소 아저씨: 파란 모자, 콧수염, 지붕 위 공구"""
    car(g, gloss("F58A2E"), name="guide", tinted=False)
    h = Group((0, .32, 1.86), 0, 1, g)
    h.blob((0, .05, .1), (.6, .58, .3), "2F6FD0", e=.8)
    h.blob((0, -.5, .02), (.46, .3, .06), "2458AE", e=.8, rot=(8, 0, 0))
    h.cyl((0, -.5, .2), .15, .06, "FFD93D", rot=(78, 0, 0))
    for k in (-1, 1):
        g.blob((k * .19, -1.49, .76), (.25, .08, .09), "6B3F24", rot=(0, k * 14, 0), bump=.4)
        g.blob((k * .4, -1.46, .73), (.11, .06, .07), "6B3F24", rot=(0, k * -30, 0), bump=.4)


def c_bus(g):
    paint = gloss("35B57A")
    g.blob((0, .15, 1.14), (1.0, 1.54, .96), paint, e=.6)
    fenders(g, paint, .9, (-.8, 1.0))
    g.blob((0, .15, 1.99), (.8, 1.24, .14), "FFFFFF", e=.75)
    glass = mat(*GLASS)
    panes(g, (1.0, 1.54, .96), 1.14, .6, (-.72, .1, .92), 1.5, (.08, .34, .27))
    stripe(g, (1.0, 1.54, .96), 1.14, .6, -.95, 1.22, 1.08, "FFFFFF")
    big_trim(g, 1.62)
    door(g, (1.0, 1.54, .96), 1.14, .6, -1.02, -.45, .52, 1.75)
    for y in (-.4, .7):              # 지붕 창과 난간
        g.box((0, y, 2.09), (.7, .5, .05), "DDE6F2", r=.02)
    for k in (-1, 1):
        g.tube([(k * .55, -.62, 2.0), (k * .55, -.55, 2.13), (k * .55, .85, 2.13), (k * .55, .92, 2.0)], .022, chrome())
    wheels(g, ys=(-.8, 1.0), x=.88)
    mirrors(g, "friend_bus", paint); face(g, "friend_bus", paint, False)


def c_fire(g):
    red = gloss("F0453A")
    g.blob((0, -.45, 1.02), (.98, .94, .82), red, e=.66)
    g.blob((0, .72, .88), (.97, 1.08, .56), red, e=.6)
    fenders(g, red, .9, (-.75, 1.0))
    glass = mat(*GLASS)
    for k in (-1, 1):
        g.box((k * .2, .62, 1.56), (.08, 1.9, .08), "E4E7EE", r=.035, rot=(-3, 0, 0))
        g.blob((k * .3, -.5, 1.84), (.18, .16, .14), "4AA3F0", glow=.6)
    for i in range(6):
        g.box((0, -.18 + i * .32, 1.6 - i * .017), (.4, .06, .06), "E4E7EE", r=.02)
    panes(g.shift(0, -.45), (.98, .94, .82), 1.02, .66, (-.02,), 1.38, (.09, .4, .26))
    stripe(g.shift(0, .72), (.97, 1.08, .56), .88, .6, -.5, .7, 1.0, "FFFFFF")
    big_trim(g, 1.74)
    door(g.shift(0, -.45), (.98, .94, .82), 1.02, .66, -.38, .32, .5, 1.6)
    wheels(g, ys=(-.75, 1.0), x=.88)
    mirrors(g, "friend_fire", red); face(g, "friend_fire", red, False)


def c_police(g):
    car(g, gloss("F7F7FB"), name="friend_police", tinted=False)
    g.blob((0, .1, .72), (1.0, .64, .51), "3767C8", e=.76)
    g.box((0, .15, 1.8), (.8, .22, .08), "4A4458", r=.03)
    g.blob((-.24, .15, 1.9), (.19, .14, .13), "F0453A", glow=.6); g.blob((.24, .15, 1.9), (.19, .14, .13), "3C8DFF", glow=.6)
    for k in (-1, 1):
        g.star((k * 1.02, .1, .78), .2, "FFD93D", .02, rot=(90, 0, 90))


def c_baby(g):
    """아기 자동차: 머리가 크고 짧은 분홍 자동차, 지붕에 새싹 같은 리본"""
    paint = gloss("FF9EC4")
    b = Group((0, 0, 0), 0, .72, g)
    b.blob((0, 0, .73), (1.0, 1.14, .56), paint, e=.86)
    fenders(b, paint, .86, (-.62, .62))
    b.blob((0, .08, 1.3), (.88, .87, .69), paint, e=.95)
    glass = mat(*GLASS)
    for k in (-1, 1):
        b.blob((k * .7, .12, 1.4), (.19, .46, .3), glass, e=.6)
        b.blob((k * .22, 0, 2.06), (.22, .1, .16), "FFD93D", rot=(0, k * 20, 0), bump=0)
    b.blob((0, -.02, 2.04), (.09, .11, .1), "FF9F2E", bump=0)
    wheels(b, ys=(-.62, .62), x=.86)
    mirrors(g, "friend_baby", paint); face(g, "friend_baby", paint, False)


# ---------------------------------------------------------------- 상점 자동차(차체는 게임이 색을 입힌다)

def s_truck(g, paint, spin):
    """짐칸에 상자와 공을 실은 트럭"""
    g.blob((0, -.55, 1.04), (.98, .88, .84), paint, e=.68)
    fenders(g, paint, .9, (-.75, 1.0))
    panes(g.shift(0, -.55), (.98, .88, .84), 1.04, .68, (.04,), 1.4, (.09, .37, .26))
    g.box((0, .85, .62), (1.72, 1.7, .3), "6B6478", r=.08)
    for k in (-1, 1):
        g.box((k * .87, .87, .98), (.24, 1.72, .52), paint, r=.115)
    g.box((0, 1.64, .98), (1.94, .24, .52), paint, r=.115)
    g.box((-.38, .72, 1.18), (.72, .72, .72), "D59A5B", r=.05, bump=.3)
    g.box((-.38, .35, 1.18), (.74, .03, .14), "F3D9A2", r=.01); g.box((-.38, .72, 1.55), (.14, .74, .03), "F3D9A2", r=.01)
    g.blob((.42, .6, 1.2), (.36,) * 3, "FF8FC0"); g.blob((.35, 1.28, 1.14), (.32,) * 3, "5BC8F0"); g.blob((-.35, 1.32, 1.1), (.28,) * 3, "FFD93D")
    big_trim(g, 1.74)
    door(g.shift(0, -.55), (.98, .88, .84), 1.04, .68, -.38, .32, .5, 1.6)
    wheels(g, spin, ys=SHAPES["truck"]["wheels"], x=.88)
    mirrors(g, "truck", paint); face(g, "truck", paint)


def s_bus(g, paint, spin):
    g.blob((0, .15, 1.14), (1.0, 1.54, .96), paint, e=.6)
    fenders(g, paint, .9, (-.8, 1.0))
    g.blob((0, .15, 1.99), (.8, 1.24, .14), "FFFFFF", e=.75)
    panes(g, (1.0, 1.54, .96), 1.14, .6, (-.72, .1, .92), 1.5, (.08, .34, .27))
    stripe(g, (1.0, 1.54, .96), 1.14, .6, -.95, 1.22, 1.08, "FFFFFF")
    big_trim(g, 1.62)
    door(g, (1.0, 1.54, .96), 1.14, .6, -1.02, -.45, .52, 1.75)
    for y in (-.4, .7):              # 지붕 창과 난간
        g.box((0, y, 2.09), (.7, .5, .05), "DDE6F2", r=.02)
    for k in (-1, 1):
        g.tube([(k * .55, -.62, 2.0), (k * .55, -.55, 2.13), (k * .55, .85, 2.13), (k * .55, .92, 2.0)], .022, chrome())
    wheels(g, spin, ys=SHAPES["bus"]["wheels"], x=.88)
    mirrors(g, "bus", paint); face(g, "bus", paint)


def s_police(g, paint, spin):
    car(g, paint, spin=spin, name="police")
    g.blob((0, .1, .52), (.995, 1.2, .28), "FFFFFF", e=.72)
    g.box((0, .15, 1.8), (.9, .24, .08), "4A4458", r=.03)
    g.blob((-.26, .15, 1.93), (.22, .16, .16), "F0453A", glow=.6); g.blob((.26, .15, 1.93), (.22, .16, .16), "3C8DFF", glow=.6)


def s_fire(g, paint, spin):
    g.blob((0, -.45, 1.02), (.98, .94, .82), paint, e=.66)
    g.blob((0, .72, .88), (.97, 1.08, .56), paint, e=.6)
    fenders(g, paint, .9, (-.75, 1.0))
    for k in (-1, 1):
        g.box((k * .24, .62, 1.56), (.09, 1.9, .09), "F4F1EC", r=.04, rot=(-3, 0, 0))
        g.blob((k * .34, -.5, 1.86), (.2, .17, .16), "4AA3F0", glow=.6)
    for i in range(6):
        g.box((0, -.18 + i * .32, 1.6 - i * .017), (.48, .07, .07), "F4F1EC", r=.02)
    panes(g.shift(0, -.45), (.98, .94, .82), 1.02, .66, (-.02,), 1.38, (.09, .4, .26))
    stripe(g.shift(0, .72), (.97, 1.08, .56), .88, .6, -.5, .7, 1.0, "FFFFFF")
    big_trim(g, 1.74)
    door(g.shift(0, -.45), (.98, .94, .82), 1.02, .66, -.38, .32, .5, 1.6)
    wheels(g, spin, ys=SHAPES["fire"]["wheels"], x=.88)
    mirrors(g, "fire", paint); face(g, "fire", paint)


def s_sports(g, paint, spin):
    """낮고 넓은 몸, 하얀 줄무늬, 큰 뒷날개"""
    g.blob((0, .05, .67), (1.05, 1.5, .44), paint, e=.76)
    fenders(g, paint, .94, (-.82, .9))
    g.blob((0, .32, 1.02), (.76, .84, .42), mat(*GLASS), e=.85)
    g.blob((0, .36, 1.36), (.6, .54, .14), paint, e=.9)
    bumper(g, -1.36, .3, .86); bumper(g, 1.42, .3, .82, back=True)
    door(g, (1.05, 1.5, .44), .67, .76, -.35, .5, .48, .88)
    g.box((0, -.72, 1.0), (.42, .3, .06), "35333F", r=.03)              # 보닛 공기 구멍
    for k in (-1, 1):
        g.blob((k * .17, .36, 1.45), (.07, .47, .065), "FFFFFF", e=.9, bump=0)
        g.box((k * .6, 1.3, 1.2), (.1, .16, .5), "4A4458", r=.03, rot=(-12, 0, 0))
        g.blob((k * .62, 1.45, .74), (.18, .08, .09), "FF5A4F", e=.7)
        g.cyl((k * .35, 1.5, .42), .1, .2, "8F87A6", rot=(90, 0, 0), r=.03)
        g.blob((k * .97, .85, .82), (.14, .34, .16), paint, e=.7)
    g.box((0, 1.38, 1.47), (1.95, .46, .16), paint, r=.075, rot=(-8, 0, 0))
    for k in (-1, 1):
        g.box((k * .98, 1.38, 1.5), (.13, .54, .3), "FFFFFF", r=.06)
    wheels(g, spin, ys=SHAPES["sports"]["wheels"], x=.92)
    mirrors(g, "sports", paint); face(g, "sports", paint)


def s_camper(g, paint, spin):
    """지붕이 높은 집을 업은 캠핑카"""
    g.blob((0, -.5, .98), (.97, .86, .78), paint, e=.7)
    fenders(g, paint, .9, (-.75, 1.0))
    g.blob((0, .42, 1.3), (1.02, 1.24, 1.0), "FFF6E6", e=.48)
    g.blob((0, -.66, 2.0), (.92, .54, .32), "FFF6E6", e=.7)
    g.blob((0, .42, .72), (1.03, 1.25, .36), paint, e=.5)
    for k in (-1, 1):
        g.box((k * .99, .85, 1.55), (.08, .66, .56), "B97845", r=.05); g.box((k * 1.02, .85, 1.55), (.06, .5, .4), mat(*GLASS), r=.03)
        g.box((k * 1.04, .85, 1.55), (.05, .05, .4), "B97845", r=.01)
        for i in range(5):
            g.box((k * 1.16, .46 + i * .2, 1.92), (.4, .2, .05), paint if i % 2 == 0 else "FFFFFF", r=.02, rot=(0, k * 28, 0))
        g.cyl((k * .93, -.68, 1.9), .16, .1, mat(*GLASS), rot=(0, 90, 0), r=.03)
    g.box((-.4, .95, 2.36), (.24, .24, .36), "D9694A", r=.04); g.box((-.4, .95, 2.55), (.32, .32, .08), "FFFFFF", r=.02)
    g.blob((.32, .4, 2.36), (.24, 1.0, .07), "FF8FC0", e=.9); g.blob((.32, .4, 2.41), (.06, .9, .04), "FFFFFF", e=.9)
    bumper(g, -1.34, .34, .8); bumper(g, 1.62, .34, .8, back=True)
    for k in (-1, 1):
        g.blob((k * .72, 1.6, .74), (.12, .06, .1), "FF5A4F", e=.7, rough=.1, glow=.35, coat=1.0)
    door(g.shift(0, -.6), (.97, .85, .64), .86, .7, -.36, .3, .5, 1.12)
    g.tube([(-.62, .95, 2.32), (.62, .95, 2.32)], .02, chrome())
    wheels(g, spin, ys=SHAPES["camper"]["wheels"], x=.88)
    mirrors(g, "camper", paint); face(g, "camper", paint)


SHOP = {"truck": s_truck, "bus": s_bus, "police": s_police, "fire": s_fire, "sports": s_sports, "camper": s_camper}

CAST = {"guide": c_guide, "friend_bus": c_bus, "friend_fire": c_fire, "friend_police": c_police, "friend_baby": c_baby}      # 왼쪽 아래를 본다

# ---------------------------------------------------------------- 장면

TILE = LAYOUT["tile"]          # 지도 타일 한 장의 화면 크기(가로, 세로)
SIDE = TILE[0] / 100 / math.sqrt(2)      # 타일 한 변의 길이(3D 단위. 지도는 1단위가 100px)


def cell(i, j, z=0.0, side=SIDE):
    """타일 (i, j)의 가운데. i가 늘면 화면 오른쪽 아래로, j가 늘면 왼쪽 아래로 간다"""
    k = side / math.sqrt(2)
    return ((i - j) * k, -(i + j) * k, z)


def tiles(g, cells, side, top, thick, color, gap=.0, r=.03, **kw):
    """같은 색 타일을 한 덩어리로 만든다(그리는 물건 수를 줄인다)"""
    cells = list(cells)
    if not cells:
        return
    h, verts, faces = (side - gap) / math.sqrt(2), [], []
    for i, j in cells:
        x, y, _ = cell(i, j, 0, side)
        n = len(verts)
        for z in (top - thick, top):
            verts += [(x, y - h, z), (x + h, y, z), (x, y + h, z), (x - h, y, z)]
        faces += [(n + 4, n + 5, n + 6, n + 7), (n, n + 1, n + 5, n + 4), (n + 1, n + 2, n + 6, n + 5), (n + 2, n + 3, n + 7, n + 6), (n + 3, n, n + 4, n + 7)]
    me = bpy.data.meshes.new("tiles")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("tiles", me)
    bpy.context.collection.objects.link(o)
    g.add(o, (0, 0, 0), color, smooth=False, **kw)
    if r:
        g._bevel(o, r)


def checker(g, cells, side, top, thick, a, b, **kw):
    """두 색이 번갈아 놓인 바닥"""
    cells = list(cells)
    tiles(g, [c for c in cells if sum(c) % 2 == 0], side, top, thick, a, **kw)
    tiles(g, [c for c in cells if sum(c) % 2], side, top, thick, b, **kw)


def noise(x, y, seed=0):
    """0~1 사이의 부드러운 잡음. 언덕의 높이와 숲의 자리를 정한다. seed가 같으면 늘 같은 땅이 나온다"""
    def at(i, j):
        n = math.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
        return n - math.floor(n)
    out = 0
    for size, share in ((3.4, .68), (1.6, .32)):
        u, v = x / size, y / size
        i, j = math.floor(u), math.floor(v)
        a, b = (w * w * (3 - 2 * w) for w in (u - i, v - j))
        out += share * ((at(i, j) * (1 - a) + at(i + 1, j) * a) * (1 - b) + (at(i, j + 1) * (1 - a) + at(i + 1, j + 1) * a) * b)
    return out


def terrain(g, lift, side, step, seed=0, base=0.0, colors=None, woods=.5, size=(.9, 1.3), accent=None, tex="grass"):
    """계단 언덕과 숲. lift는 {타일: 0~1}(그 타일이 얼마나 솟을 수 있는지)이고 실제 높이는 잡음이 정한다.
    높은 층일수록 밝은 풀빛이라 높낮이가 보인다. 숲은 다른 잡음이 짙은 곳에 모여 난다"""
    colors = colors or ("86CC46", "93D650", "A3DF60", "B6E878")
    level = {c: round(k * (.35 + .9 * noise(*c, seed)) * len(colors)) for c, k in lift.items()}
    for n, color in enumerate(colors, 1):
        top = [c for c, l in level.items() if min(l, len(colors)) == n]
        tiles(g, top, side, base + n * step, n * step + .02, color, r=.05, tex=tex)
    for (i, j), l in sorted(level.items()):
        z = base + min(l, len(colors)) * step
        k = noise(i * 1.3 + 40, j * 1.3 - 17, seed + 5)
        if k > 1 - woods:
            build = pine if noise(i, j, seed + 9) > .55 else tree
            at = cell(i + rng.uniform(-.15, .15), j + rng.uniform(-.15, .15), z, side)
            if build is tree:
                tree(g, at, rng.uniform(*size), rng.choice(("4FAE3F", "5DBB45", "3F9F45")), accent if rng.random() < .4 else None)
            else:
                pine(g, at, rng.uniform(*size) * 1.1)
        elif k < .3 and l:
            bush(g, cell(i, j, z, side), rng.uniform(.6, .9), "6CC24A", accent if rng.random() < .5 else None)


def miniature(im, sharp=(.36, .8), most=5.0):
    """틸트시프트: 화면 위아래로 갈수록 살짝 흐려져 작은 모형을 들여다보는 느낌을 낸다. 마을이 있는 가운데는 또렷하다"""
    h = im.height
    y0, y1 = (h / 2 + (k - .5) * h * .75 for k in sharp)          # 그림의 가운데 4분의 3이 화면이다
    edge = h * .125
    y = np.arange(h)[:, None]
    far = np.clip(np.maximum((y0 - y) / (y0 - edge), (y - y1) / (h - edge - y1)), 0, 1.15)
    out, k = np.asarray(im).astype("float32"), im.width / CANVAS[0]
    for part in (.5, 1.0):
        soft = np.asarray(im.filter(ImageFilter.GaussianBlur(most * part * k))).astype("float32")
        a = np.clip(far * 2 - (part * 2 - 1), 0, 1)[..., None]
        out = out * (1 - a) + soft * a
    return Image.fromarray((out + .5).clip(0, 255).astype("uint8"), im.mode)


GRASS = ("8ED14A", "82C740")
ROAD = ("F7E3B5", "F1D9A4")


def ground_cells(px):
    """화면 좌표 → 지도 타일 번호(소수)"""
    u, v = (px[0] - 960) / TILE[0] * 2, (px[1] - 540) / TILE[1] * 2
    return (u + v) / 2, (v - u) / 2


def road_cells(road):
    """길이 지나는 타일. 길은 타일 줄을 따라 곧게만 간다"""
    (i, j), (k, l) = ([round(c) for c in ground_cells(LAYOUT["nodes"][road[e]])] for e in ("from", "to"))
    di, dj = (k > i) - (k < i), (l > j) - (l < j)
    out = [(i, j)]
    while (i, j) != (k, l):
        i, j = i + di, j + dj
        out.append((i, j))
    return out


def do_map():
    reset()
    ortho(CANVAS[0] / 100, ISO)
    g = Group()
    g.box((0, 0, -.72), (80, 80, .1), "35B5DC", r=0, rough=.2, bump=.8)
    homes = {v: tuple(round(c) for c in ground_cells(LAYOUT["villages"][v]["at"])) for v in IDS}
    yard = {(a + di, b + dj) for a, b in homes.values() for di in range(-2, 3) for dj in range(-2, 3)}
    roads = {c for r in LAYOUT["roads"] for c in road_cells(r)}
    wide = lambda cells, n: {(i + a, j + b) for i, j in cells for a in range(-n, n + 1) for b in range(-n, n + 1) if abs(a) + abs(b) <= n + 1}
    land = wide(yard, 1) | wide(roads, 2)
    land |= {(i, j) for i in range(-9, 13) for j in range(-9, 13) if abs(i - j) <= 11 and -6 <= i + j <= 11}
    pond = {(-4, 8), (-5, 8), (-4, 7), (-5, 7), (-3, 7), (8, -4), (8, -5), (7, -4), (7, -5), (7, -3)}
    land |= wide(pond, 1)
    ridge = {(i, j) for i in range(-14, 6) for j in range(-14, 6) if -11 <= i + j <= -7 and abs(i - j) <= 9 + (i + j + 11) * .6} - wide(yard, 1)
    islets = {(a + di, b + dj) for a, b, n in ((0, 16, 1), (16, 0, 1), (-14, -2, 1), (-2, -14, 1)) for di in range(-n, n + 1) for dj in range(-n, n + 1) if abs(di) + abs(dj) <= n}
    land |= ridge
    sand = wide(land | islets, 1) - land - islets
    ground, land = land, land | islets
    for d, z, c in ((2, -.66, "62CCE8"), (1, -.63, "A9EAF6")):
        tiles(g, wide(sand | land, d), SIDE, z, .02, c, r=0, rough=.3, bump=0)
    checker(g, sand, SIDE, -.2, .6, "F6DFAA", "F1D79C", tex="plaster")
    tiles(g, land, SIDE, -.13, .6, "B98452", bump=.3)
    checker(g, land - roads - yard - pond, SIDE, 0, .16, *GRASS, tex="grass")
    checker(g, yard, SIDE, 0, .16, "9BDB5A", "93D452", tex="grass")
    checker(g, roads - yard, SIDE, .01, .17, *ROAD, r=.02, tex="road")
    tiles(g, pond, SIDE, -.07, .06, "4FC3E8", r=0, rough=.1, bump=.5)
    boat(g, cell(-4.4, 7.6, -.04), "F04A3C", .6); boat(g, cell(7.4, -4.4, -.04), "FFD93D", .6)
    for r in LAYOUT["roads"]:          # 가운데 점선
        cells = road_cells(r)
        for (i, j), (k, l) in zip(cells, cells[1:]):
            if {(i, j), (k, l)} <= roads - yard:
                g.box(cell((i + k) / 2, (j + l) / 2, .03), (.3, .07, .02), "FFFFFF", r=.01, rot=(0, 0, -45 if j == l else 45))
    full = yard | roads | pond
    free = sorted(land - full)
    edge = [c for c in free if any((c[0] + a, c[1] + b) not in land for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    # 자동차와 마을을 가리지 않게, 큰 나무는 길 바로 앞(아래쪽) 타일에 두지 않는다
    front = {(i + a, j + b) for i, j in yard for a in (0, 1, 2) for b in (0, 1, 2)}      # 마을 판 바로 앞도 비운다
    hides = front | wide(pond, 1) | {(i + a, j + a) for i, j in roads for a in (1, 2)} | {(i + a + b, j + a) for i, j in roads for a in (1,) for b in (0, 1)} | {(i, j + 1) for i, j in roads}
    near = lambda c: min(max(abs(c[0] - a), abs(c[1] - b)) for a, b in full)
    hills = {c: min(1, (near(c) - 1) / 2.5) * .55 for c in land - full - hides - ridge - islets if near(c) > 1}
    hills |= {c: .45 + .11 * (-7 - c[0] - c[1]) for c in ridge - hides}
    terrain(g, {c: .3 for c in islets}, SIDE, .3, seed=11, woods=.95, size=(.7, .95), accent="FF9F45")
    terrain(g, hills, SIDE, .36, seed=3, woods=.42, size=(.65, .9), accent="FF9F45")
    free = [c for c in free if c not in hills and c not in islets]
    rng.shuffle(free)
    for n, (i, j) in enumerate(free):
        at = cell(i, j)
        if (i, j) not in hides and ((i, j) in edge and n % 3 or n % 5 == 0):
            if n % 4 == 0:
                pine(g, at, rng.uniform(.8, 1.05))
            else:
                tree(g, at, rng.uniform(.7, .95), rng.choice(("4FAE3F", "5DBB45", "3F9F45")), rng.choice((None, None, "F04A3C", "FF9F45")))
        elif (i, j) in wide(pond, 1):          # 물가는 비워서 연못이 보이게
            continue
        elif n % 3 == 1:
            for a, b in ((-.22, -.2), (.2, -.22), (0, .2)):
                flower(g, cell(i + a, j + b), rng.choice(("FFFFFF", "FF8FC0", "FFD93D", "C99BFF", "FF7A6B")), 1.35)
        elif n % 3 == 2:
            bush(g, at, rng.uniform(.6, .85), rng.choice(("55B446", "6CC24A")), rng.choice((None, "FFFFFF", "FF8FC0", "FFD93D")))
    for i, j, c in ((-14, 3, "FF8A80"), (3, -14, "C9C2BC"), (15, 3, "FF8A80"), (3, 15, "C9C2BC"), (-11, -1, "C9C2BC"), (-1, -11, "FF8A80")):
        g.box(cell(i, j, -.5), (.6, .5, .4), c, r=.1, rot=(0, 0, 20), bump=.4); g.box(cell(i + .5, j, -.55), (.32, .3, .25), c, r=.08, bump=.4)
    boat(g, cell(-13, 1, -.6), "F2A93B", 1.2); boat(g, cell(13, -7, -.6), "2F6FC0", 1.2); boat(g, cell(1, -13, -.6), "FF8FC0", .8)
    im = render(CANVAS)
    print("바다색", im.resize((1, 1), box=(0, im.height * .55, 40, im.height * .8)).getpixel((0, 0)))
    save(miniature(im.convert("RGB")), "map", 90)


VILLAGE_VIEW = 6.9             # 마을 그림의 폭(단위). 게임은 scripts/iso.gd의 VILLAGE_UNIT으로 크기를 맞춘다
VILLAGE_UP = .8                # 그림 가운데의 높이


def unveil(im, least=12):
    """그림자 받이가 빈 곳에 남기는 옅은 막을 걷어 낸다. 그래야 빈 둘레를 잘라 낼 수 있다(tools/art/trims.py)"""
    im.putalpha(im.getchannel("A").point(lambda v: max(0, round((v - least) * 255 / (255 - least)))))
    return im


def do_villages(only=None):
    """마을 건물 묶음: 두꺼운 마름모 판 위에 올린 모형. 월드맵과 마을 화면이 함께 쓴다"""
    for vid in [only] if only else IDS:
        reset()
        ortho(VILLAGE_VIEW, ISO, (0, 0, VILLAGE_UP))
        bpy.ops.mesh.primitive_plane_add(size=30)
        bpy.context.object.is_shadow_catcher = True
        bpy.context.object.data.materials.append(mat("86C940"))
        g, (a, b) = Group(), THEME[vid]
        g.box((0, 0, .03), (4.5, 4.5, .1), a, r=.05, rot=(0, 0, 45))
        n = 5
        checker(Group((0, 0, 0), 0, 1, g), [(i - n // 2, j - n // 2) for i in range(n) for j in range(n)], 4.24 / n, .12, .1, *PLAZA[vid], r=.015, tex="grass" if vid in ("racing", "study") else "tile")
        turn = LAYOUT["villages"][vid]["turn"]
        k = math.radians(turn)
        VILLAGES[vid](Group((.12 * math.sin(k), -.12 * math.cos(k), .12), turn, 1.06, g))
        for x, y, z in ((0, 1.95, .8), (-1.95, .1, .62) if turn > 0 else (1.95, .1, .62), (0, -1.98, .5)):      # 판 모서리의 나무와 꽃
            if vid != "cinema" or y < 0:
                (tree if z > .55 else bush)(g, (x * 1.32, y * 1.32, .12), z, "4FAE3F", b if b != "FFFFFF" else "FF8FC0")
        save(unveil(render((1380, 1200), True)), f"village_{vid}")


PLAZA = {"garage": ("FFE9C9", "FBDDB0"), "racing": ("8FD155", "84C74A"), "tuning": ("F0E2FF", "E4D0FB"), "cinema": ("6B6FA8", "61659C"), "study": ("A5DE66", "98D458")}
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
    t.box((0, 0, .85 if shape == "gable" else .76), (w, 1.7, 1.7 if shape == "gable" else 1.52), wall, r=.16 if shape == "gable" else .04, tex="plank" if shape == "round" else "plaster")
    for k in (-1, 1):              # 벽돌 모서리 기둥과 처마 물받이
        t.box((k * (w / 2 - .06), -.8, .82), (.2, .2, 1.5), "F2B48C", r=.02, tex="brick")
    t.box((0, 0, .1), (w + .1, 1.8, .2), "FFFFFF", r=.06)
    if shape == "gable":
        t.flat([(-w / 2 - .22, 0), (w / 2 + .22, 0), (0, 1.15)], (0, 0, 1.62), .98, roof, (90, 0, 0), curved=False, bevel=.09)
        q = Group((0, 0, 0), 0, 1, t)      # 기왓장: 두 지붕면에 줄줄이 올린다
        slope = math.atan2(1.15, w / 2 + .22)
        for k in (-1, 1):
            for i in range(5):
                u = (i + .5) / 5
                q.box((k * (w / 2 + .26) * (1 - u), 0, 1.66 + 1.17 * u + .07), ((w / 2 + .22) / math.cos(slope) / 5 * 1.12, 2.06, .06), roof, r=.02, rot=(0, k * (math.degrees(slope) + 4), 0), tex="shingle_top")
            t.tube([(k * (w / 2 + .27), -1.02, 1.62), (k * (w / 2 + .27), 1.02, 1.62)], .05, "F4F1EC", bump=0)
            t.cyl((k * (w / 2 + .08), -.9, .85), .035, 1.5, "F4F1EC", r=.01)
        t.box((w * .27, .2, 2.45), (.28, .28, .7), "F2B48C", r=.03, tex="brick"); t.box((w * .27, .2, 2.82), (.36, .36, .1), roof, r=.04)
    else:                          # 상자를 쌓은 지붕: round는 세 단, dome은 네 단
        for k in range(3 if shape == "round" else 4):
            q = 1 - k * (.26 if shape == "round" else .22)
            t.box((0, 0, 1.6 + k * .27), ((w + .3) * q, 2.0 * q, .29), roof if k % 2 == 0 else "FFFFFF" if shape == "dome" else roof, r=.07, tex="shingle")
    sign(t, (0, -1.12 if shape == "gable" else -1.08, 2.02 if shape == "gable" else 1.86), kind)
    t.flat([(-.27, 0), (.27, 0), (.27, .62), (.19, .82), (0, .9), (-.19, .82), (-.27, .62)], (0, -.86, .2), .05, roof, (90, 0, 0), curved=False, bevel=.03)
    t.blob((.15, -.96, .6), (.045, .04, .045), chrome())
    t.box((0, -1.02, .06), (.8, .4, .12), "D9D3E2", r=.03, tex="road"); t.box((0, -.93, .8), (.26, .03, .2), "FFF3C4" if lit else "BFE9FF", r=.04, rough=.1, glow=1.2 if lit else .1, bump=0)
    awning(t, (0, -.94, 1.2), .74, "FFFFFF", roof)
    for k in (-1, 1):              # 문 옆 벽등
        t.box((k * .4, -.88, .98), (.07, .08, .1), "4A4458", r=.02); t.blob((k * .4, -.94, .92), (.05, .05, .07), "FFE9A0", glow=2.2 if lit else .4, bump=0)
    for k in (-1, 1):
        x = k * w * .325
        t.box((x, -.85, 1.0), (.6, .1, .62), "FFFFFF", r=.06)
        t.box((x, -.89, 1.0), (.46, .06, .48), "FFE9A0" if lit else "BFE9FF", r=.04, rough=.2, glow=1.5 if lit else .25, bump=0)
        t.box((x, -.93, 1.0), (.04, .04, .5), "FFFFFF", r=.01); t.box((x, -.93, 1.0), (.48, .04, .04), "FFFFFF", r=.01)
        for q in (-1, 1):          # 덧창
            t.box((x + q * .36, -.89, 1.0), (.13, .06, .6), roof, r=.02)
            for i in range(4):
                t.box((x + q * .36, -.925, .8 + i * .13), (.09, .02, .03), "FFFFFF", r=.005, bump=0)
        planter(Group((x, -1.0, .52), 0, .62, t), (0, 0, 0), .95)


def do_street(vid, walk=False):
    """마을 화면(walk면 산책길)의 땅. 건물과 나무는 따로 그려 게임이 앞뒤 순서대로 놓는다. 1단위가 100px이다.
    마을 땅은 뒤쪽 모서리에서 끝나고, 그 너머 하늘은 비워 둔다(scripts/scenery.gd가 하늘과 구름을 그린다)"""
    reset()
    s = bpy.context.scene
    spec = SCENE["lane" if walk else "village"]
    side = SCENE["tile"][0] / 100 / math.sqrt(2)
    ox, oy = spec["origin"]
    ortho(CANVAS[0] / 100, ISO, ((960 - ox) / 100, -(540 - oy) / 100 / SIN, 0))
    a, b = THEME.get(vid, ("FF8FC0", "FFFFFF"))
    g = Group()
    at = lambda i, j, z=0.0: cell(i, j, z, side)
    seen = {(i, j) for i in range(-30, 31) for j in range(-30, 31)
            if -470 < ox + (i - j) * SCENE["tile"][0] / 2 < 2390 and -320 < oy + (i + j) * SCENE["tile"][1] / 2 < 1500}
    if not walk:                       # 뒤쪽 두 변에서 땅이 끝난다(길이 나가는 쪽은 이어진다)
        seen = {(i, j) for i, j in seen if (i >= -8 or j >= 3) and (j >= -8 or i >= 3)}
    if vid in ("plain", "night"):      # 시작 의식과 축하: 넓은 네모 광장
        road = {(i, j) for i, j in seen if i + j >= 3}
        curb = {(i, j) for i, j in seen if i + j == 2}
    elif walk:
        road = {(i, j) for i, j in seen if abs(i) <= 1 or abs(j) <= 1}
        curb = {(i, j) for i, j in seen - road if min(abs(i), abs(j)) == 2}
    else:                              # 건물 둘레를 도는 길과, 화면 밖으로 나가는 길
        ring = lambda i, j: max(i if i >= 0 else -i - 1, j if j >= 0 else -j - 1)
        road = {(i, j) for i, j in seen if ring(i, j) in (4, 5) or (j in (4, 5) and i < 0) or (i in (4, 5) and j < 0)}
        curb = set()
    grass = seen - road
    checker(g, grass, side, 0, 1.0, *GRASS, tex="grass")
    checker(g, road, side, -.04, 1.0, *ROAD, r=.02, tex="road")
    if vid not in ("plain", "night"):
        for i, j in sorted(road):      # 길 가운데 점선
            if walk:
                ok = (j == 0 and abs(i) > 1 and i % 2 == 0, i == 0 and abs(j) > 1 and j % 2 == 0)
                if any(ok):
                    g.box(at(i, j, -.03), (.62, .13, .02), "FFFFFF", r=.01, rot=(0, 0, -45 if ok[0] else 45), bump=0)
            elif (j == 4 and -40 < i <= 3 or j == -6 and -4 <= i <= 3) and i % 2 == 0:
                g.box(at(i, j + .5, -.03), (.62, .13, .02), "FFFFFF", r=.01, rot=(0, 0, -45), bump=0)
            elif (i == 4 and -40 < j <= 3 or i == -6 and -4 <= j <= 3) and j % 2 == 0:
                g.box(at(i + .5, j, -.03), (.62, .13, .02), "FFFFFF", r=.01, rot=(0, 0, 45), bump=0)
        for i, j in sorted(grass):     # 마을 대표색 길턱
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if (i + di, j + dj) in road:
                    for k in (-.25, .25):
                        x, y = i + di * .44 + abs(dj) * k, j + dj * .44 + abs(di) * k
                        g.box(at(x, y, .03), (side * .5, .14, .14), a if (round(2 * (x + y)) % 2) else b, r=.03, rot=(0, 0, 45 if di else -45))
        for i, j in sorted(grass):     # 길턱의 모서리
            for di in (1, -1):
                for dj in (1, -1):
                    if (i + di, j) in road and (i, j + dj) in road or (i + di, j + dj) in road and (i + di, j) in grass and (i, j + dj) in grass:
                        g.box(at(i + di * .44, j + dj * .44, .05), (.2, .2, .2), "FFFFFF", r=.04, rot=(0, 0, 45))
    else:
        for i, j in sorted(curb):
            g.box(at(i, j, .0), (.5, .5, .1), a if i % 2 else b, r=.06, rot=(0, 0, 45))
    keep = {tuple(c) for c in spec.get("solid", [])}
    for i, j in sorted(grass):         # 낮은 꽃과 풀(자동차를 가리지 않는다)
        if (i, j) in keep or not walk and vid in THEME and -4 <= i <= 3 and -4 <= j <= 3:
            continue
        k = rng.random()
        if k < .12:
            for x, y in ((-.2, -.16), (.18, -.2), (.02, .2)):
                flower(g, at(i + x, j + y), rng.choice((a, b, "FFFFFF")), 1.5)
        elif k < .4:
            for x in (-.12, 0, .12):
                g.box(at(i + x, j - x * .4, .07), (.05, .05, .18), "A9E35F" if k < .26 else "6DB83A", r=.015, rot=(0, x * 160, 0), bump=0)
    if walk:                           # 산책길 맨 뒤의 언덕과 숲. 길이 나가는 자리는 골짜기로 비워 둔다
        hills = {(i, j): min(1, (min(abs(i), abs(j)) - 2) / 3) * min(1, (-i - j - 11) / 2.5) for i, j in seen if i + j <= -12 and min(abs(i), abs(j)) > 2 and (i < 0 or j < 0)}
        terrain(g, {c: k for c, k in hills.items() if c in grass and c not in spec["solid"]}, side, .42, seed=IDS.index(vid) + 1, woods=.42, size=(.8, 1.15), accent=a)
    elif vid in THEME:                 # 마을 땅 너머로 솟은 언덕. 멀수록 하늘빛이 돈다
        far = Group((0, 0, 0), 0, 1, g)
        for turn, seed in ((0, 2), (1, 7)):
            band = {(i, j) for i in range(-15, -8) for j in range(-9, 3) if -9 <= i + j}
            for back, colors in ((1, ("93D08A", "A0D996", "AEE2A3", "BEEBB2")), (0, ("8FD25C", "9BDA68", "A9E278", "BAEA8C"))):
                part = {c: (1.0 if back else .6) for c in band if (c[0] + c[1] <= -8) == bool(back)}
                terrain(far, {(j, i) if turn else (i, j): k for (i, j), k in part.items()}, side, .42, seed=seed + IDS.index(vid) + back * 20, base=-.45, colors=colors, woods=.25 if back else .4, size=(.8, 1.1), accent=a)
    if not walk:                       # 뒤쪽 모서리의 나무숲
        for n in range(-8, 24):
            for i, j in ((-8, n), (n, -8)):
                if (i, j) in grass and (n < 3) and rng.random() < .5:
                    (pine if rng.random() < .35 else tree)(g, at(i, j), rng.uniform(1.0, 1.35))
    if vid in NIGHT:
        night(s, .5, .72)
    save(render(CANVAS, True), f"{'lane' if walk else 'street'}_{vid}", 88)


def do_bits():
    """풀밭에 수백 포기씩 심는 작은 꽃과 풀 네 칸(scripts/meadow.gd가 한 번에 그린다): 데이지, 튤립, 풀, 방울꽃"""
    sheet = Image.new("RGBA", (512, 128))
    for i in range(4):
        reset(); ortho(1.28, ISO, (0, 0, .35))
        g = Group()
        blade = lambda x, y, lean, h, c="5DB83C": g.tube([(x, y, 0), (x + lean * .4, y, h * .6), (x + lean, y, h)], .02, c, bump=0)
        if i == 0:
            for x, y, s in ((-.17, .05, 1.5), (.16, .1, 1.3), (.02, -.14, 1.7)):
                flower(g, (x, y, 0), "FFFFFF", s)
        elif i == 1:
            for x, y, h, c in ((-.18, .06, .42, "FF7FA6"), (.17, .1, .36, "FFC93D"), (.0, -.12, .46, "FF9EC4")):
                blade(x, y, 0, h); blade(x + .02, y, .12, .2)
                for a in range(3):
                    t = a * math.tau / 3 + .6
                    g.blob((x + .035 * math.cos(t), y + .035 * math.sin(t), h + .06), (.06, .06, .1), c, bump=0)
        elif i == 2:
            for k in range(11):
                blade(rng.uniform(-.2, .2), rng.uniform(-.14, .14), rng.uniform(-.13, .13), rng.uniform(.18, .36), ("6CC442", "5DB83C", "8FDB62")[k % 3])
        else:
            for x, y, h in ((-.16, .08, .34), (.16, .06, .4), (.0, -.12, .32)):
                blade(x, y, 0, h)
                for k in range(3):
                    g.blob((x + (k - 1) * .055, y, h - abs(k - 1) * .04), (.045, .045, .055), ("8E9BFF", "B98AF7", "7FB4FF")[k], bump=0)
        bpy.ops.mesh.primitive_plane_add(size=30)
        bpy.context.object.is_shadow_catcher = True
        f = soften(render((128, 128), True), 60)
        sheet = sheet.resize((f.width * 4, f.height)) if i == 0 else sheet
        sheet.paste(f, (i * f.width, 0))
    save(sheet, "bits", 90)


def soften(im, edge=42):
    """그림 칸을 벗어나는 그림자가 네모나게 잘려 보이지 않게, 가장자리로 갈수록 옅게 한다"""
    a = np.array(im)
    h, w = a.shape[:2]
    far = np.minimum.outer(np.minimum(np.arange(h), np.arange(h)[::-1]), np.minimum(np.arange(w), np.arange(w)[::-1]))
    a[..., 3] = (a[..., 3] * np.clip(far / (edge * w / 520), 0, 1)).astype(a.dtype)
    return Image.fromarray(a)


def do_houses(vid):
    """산책길의 집 세 채. 왼쪽 두 채는 오른쪽 아래를, 마지막 한 채는 왼쪽 아래를 본다"""
    sheet = Image.new("RGBA", (1560, 520))
    for i, spec in enumerate(HOUSES[vid]):
        reset()
        ortho(5.2, ISO, (0, 0, 1.45))
        bpy.ops.mesh.primitive_plane_add(size=30)
        bpy.context.object.is_shadow_catcher = True
        bpy.context.object.data.materials.append(mat("86C940"))
        house(Group((0, 0, 0), -FRONT if i == 2 else FRONT, 1.18), (0, 0, 0), spec, vid in NIGHT)
        if vid in NIGHT:
            night(bpy.context.scene, .5, .72)
        f = soften(render((520, 520), True))
        sheet.paste(f, (i * f.width, 0))
    save(sheet, f"houses_{vid}")


def masked(size):
    """그림 한 장과, 재질의 구실(ROLES)로 칠한 마스크 한 장"""
    color = render((size, size), True)
    for m in bpy.data.materials:
        nt = m.node_tree
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (*ROLES.get(m, (0, 0, 0)), 1)
        nt.links.new(e.outputs[0], nt.nodes["Material Output"].inputs[0])
    s = bpy.context.scene
    s.cycles.use_denoising = False
    return color, render((size, size), True)


def car_frame(size, elevation, turn, width, lift, build=None, **kw):
    """자동차 한 장과, 색을 입힐 자리와 얼굴 자리를 칠한 마스크 한 장"""
    reset(); ROLES.clear()
    bpy.context.scene.cycles.samples = 8 if PREVIEW else 16
    ortho(width, elevation, (0, 0, lift))
    paint = gloss("ABABAB")            # 회색으로 그려 두면 색을 입힐 때 흰 광택이 색과 구분된다(car_paint.gdshader)
    ROLES[paint] = (1, 0, 0)
    (build or car)(Group((0, 0, 0), turn), paint, **kw)
    return masked(size)


def cast_frame(name, size, turn, roll=0.0, steer=0.0):
    """등장인물 한 장. 차체 색이 정해져 있어 마스크에는 얼굴 자리만 있다"""
    global ROLL, STEER
    reset(); ROLES.clear()
    bpy.context.scene.cycles.samples = 8 if PREVIEW else 16
    ortho(4.2, ISO, (0, 0, 1.05))
    ROLL, STEER = math.radians(roll), steer
    CAST[name](Group((0, 0, 0), turn))
    ROLL = STEER = 0.0
    return masked(size)


def atlas(frames, columns, name):
    w, h = frames[0][0].size
    rows = math.ceil(len(frames) / columns)
    for k, suffix in ((0, ""), (1, "_mask")):
        sheet = Image.new("RGBA", (w * columns, h * rows))
        for i, f in enumerate(frames):
            sheet.paste(f[k], (i % columns * w, i // columns * h))
        if k:                          # 얼굴 자리가 번지지 않게 마스크는 손실 없이 담는다
            back = Image.new("RGB", sheet.size)
            back.paste(sheet, mask=sheet.getchannel("A"))
            back.save(OUT / f"{name}{suffix}.webp", lossless=True, method=6)
            print("저장", name + suffix, back.size, flush=True)
        else:
            save(sheet, name, 90)


STEERS = (-24, 24)             # 멈춰 서서 앞바퀴를 꺾은 두 장(도)


def do_cast(only=None):
    """안내자와 친구 자동차(왼쪽 앞): 바퀴가 15도씩 구른 네 장과 앞바퀴를 꺾은 두 장"""
    for name in [only] if only else CAST:
        atlas([cast_frame(name, 640, -FRONT, 15 * i) for i in range(4)] + [cast_frame(name, 640, -FRONT, 0, a) for a in STEERS], 3, f"{name}_big")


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
    g.blob((0, 0, 2.86), (.3, .3, .3), "FFF6D8", glow=.6, bump=0); g.blob((0, 0, 3.14), (.34, .34, .12), "5B6BD0"); g.blob((0, 0, 3.28), (.06,) * 3, "FFD93D", bump=0)
    g.ring((0, 0, 2.6), .1, .035, chrome()); g.ring((0, 0, 1.0), .08, .03, chrome())
    for k in (-1, 1):              # 꽃바구니
        g.tube([(0, 0, 2.1), (k * .3, 0, 2.16), (k * .42, 0, 2.02)], .022, "5B6BD0", bump=0); g.blob((k * .42, 0, 1.86), (.17, .15, .13), "55B446", bump=.4)
        for i in range(4):
            g.blob((k * .42 + .11 * math.cos(i * 1.6), -.1, 1.88 + .07 * math.sin(i * 1.6)), (.05, .04, .05), ("FF8FC0", "FFFFFF")[i % 2], bump=0)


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


## 거리 소품 만드는 법. 그림 크기, 화면 폭(모델 단위), 가운데 높이, 돌린 각도는 data/prop_shapes.json(게임과 함께 쓴다)
PROP_SHAPES = json.loads((ROOT / "data/prop_shapes.json").read_text())
PROPS = {
    "bench": lambda g: bench(g, (0, 0, 0)), "lamp": r_lamp, "flag": r_flag, "mailbox": r_mailbox, "balloons": r_balloons, "fountain": r_fountain,
    "planter": lambda g: planter(g, (0, 0, 0), 1.5), "tree": lambda g: tree(g, (0, 0, 0), 1.6, "5DBB45", "F04A3C"), "bush": lambda g: bush(g, (0, 0, 0), 1.7, "55B446", "FFFFFF"),
    "can": r_can, "bloom": r_bloom, "wilt": lambda g: r_bloom(g, False), "gear": lambda g: gear(g, (0, 0, .5), 1.0, "F2A93B"), "book": r_book, "ball": r_ball, "kite": r_kite,
    "duck": lambda g: r_duck(g, 1, 1), "duck2": lambda g: r_duck(g, 1, -1), "duckling": lambda g: r_duck(g, .999, 1), "duckling2": lambda g: r_duck(g, .999, -1),
}


def do_street_props(only=None):
    for name, build in PROPS.items():
        if only and name != only:
            continue
        v = PROP_SHAPES[name]
        reset(); ortho(v["view"], ISO, (0, 0, v["lift"]))
        bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), v["turn"]))
        save(render(v["size"], True), f"prop_{name}")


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
    """주유기: 위에 불 켜진 간판, 숫자판 자리(숫자는 게임이 그린다), 옆에 주유건 걸이. 주유건은 따로 있다"""
    g.box((0, 0, .1), (1.6, 1.0, .2), "D8D2DC", r=.08)
    g.box((0, 0, 1.35), (1.2, .74, 2.4), "F04A3C", r=.16)
    g.box((0, -.02, .62), (1.24, .78, .5), "FFFFFF", r=.08)
    g.box((0, -.36, 1.95), (.98, .1, .74), "FFFFFF", r=.07); g.box((0, -.42, 1.95), (.86, .06, .6), "22324A", r=.04, bump=0)
    for k, c in enumerate(("FFC93D", "7CC94A", "4AA3F0")):
        g.cyl((-.3 + k * .3, -.4, 1.32), .1, .08, c, rot=(90, 0, 0), r=.03, glow=.2)
    g.box((0, 0, 2.75), (1.3, .5, .42), "FFFFFF", r=.12, glow=.25); g.star((0, -.28, 2.76), .16, "FF9F2E", .02)
    g.box((-.68, -.12, 1.5), (.18, .34, .7), "4A4458", r=.06); g.box((-.78, -.12, 1.3), (.1, .26, .12), "8F8A9E", r=.03)


def p_nozzle(g):
    """주유건: 오른쪽으로 꽂는다"""
    g.tube([(-.1, 0, .5), (.45, 0, .62), (.8, 0, .5), (.98, 0, .3)], .085, chrome())
    g.blob((-.12, 0, .48), (.36, .15, .2), "3DAE5B", e=.6)
    g.tube([(-.3, 0, .5), (-.52, 0, .2), (-.6, 0, -.25)], .12, "35333F", bump=0)
    g.tube([(.05, 0, .3), (-.05, 0, .02), (-.38, 0, -.12)], .035, "E9EDF6", bump=0)
    g.cyl((.2, 0, .57), .15, .1, "FFC93D", rot=(0, 78, 0), r=.03)


def p_old_tire(g):
    """닳은 헌 타이어: 테가 바랬고 반창고가 붙었다"""
    g.ring((0, 0, 0), .8, .19, "6E6A73", rot=(90, 0, 0))
    g.cyl((0, 0, 0), .66, .3, "B9B2BC", rot=(90, 0, 0), r=.08); g.cyl((0, -.17, 0), .36, .06, "8D8794", rot=(90, 0, 0), r=.03)
    for a in (20, -70):
        t = math.radians(a)
        g.box((.8 * math.sin(t), -.2, .8 * math.cos(t)), (.5, .06, .2), "F7D9A8", r=.05, rot=(0, a + 40, 0), bump=0)


def p_lift(g):
    """자동차를 들어 올리는 발판. 기둥은 게임이 그린다"""
    for k in (-1, 1):
        g.box((k * .78, 0, 0), (.62, 3.5, .16), "4AA3F0", r=.05)
        for i in range(6):
            g.box((k * .78, -1.5 + i * .6, .085), (.5, .1, .03), "FFFFFF" if i % 2 else "2F6FD0", r=.01, bump=0)
        for y in (-1.72, 1.72):
            g.box((k * .78, y, .1), (.62, .1, .16), "FFC93D", r=.03)
    g.box((0, 0, -.06), (1.2, .7, .12), "2F6FD0", r=.04)


def p_brush(g):
    """손에 쥐는 도는 솔을 앞에서 본 모습"""
    for i in range(18):
        a = i * math.tau / 18
        g.blob((.62 * math.sin(a), 0, .62 * math.cos(a)), (.2, .22, .2), ("4AA3F0", "FFFFFF", "7ED0FF")[i % 3], bump=.5)
    for i in range(10):
        a = i * math.tau / 10
        g.blob((.34 * math.sin(a), -.08, .34 * math.cos(a)), (.16, .2, .16), ("FFFFFF", "4AA3F0")[i % 2], bump=.5)
    g.blob((0, -.2, 0), (.16, .12, .16), "FFC93D")


def p_arch(front):
    """세차기: 자동차를 앞뒤로 훑는 문. 자동차 뒤에 그릴 것(먼 기둥과 지붕)과 앞에 그릴 것(가까운 기둥)으로 나눈다"""
    def build(g):
        k = -1 if front else 1
        g.box((k * 1.6, 0, 1.5), (.5, .8, 3.0), "4AA3F0", r=.1); g.box((k * 1.6, 0, .12), (.66, 1.0, .24), "2F6FD0", r=.05)
        for i in range(5):                 # 서 있는 큰 솔
            g.cyl((k * 1.24, 0, .5 + i * .46), .27, .4, ("FF8FC0", "FFFFFF")[i % 2], r=.12, bump=.8)
        g.box((k * 1.6, -.42, 2.2), (.3, .06, .5), "FFFFFF", r=.03)
        if not front:
            g.box((0, 0, 3.14), (3.76, .9, .44), "2F6FD0", r=.12)
            g.box((0, -.46, 3.14), (3.0, .06, .26), "FFFFFF", r=.03, glow=.3)
            for i in range(7):
                g.cyl((-1.2 + i * .4, 0, 2.86), .07, .14, "FFC93D", top=.04, r=.01)
                g.blob((-1.2 + i * .4, -.5, 3.14), (.06, .03, .06), ("4AA3F0", "FF8FC0", "FFC93D")[i % 3], bump=0)
    return build


def p_podium(g):
    """시상대: 순위 숫자 없이 모두 별"""
    for x, h, c in ((0, 1.05, "FFC93D"), (-2.5, .7, "4AA3F0"), (2.5, .7, "FF7A6A")):
        g.box((x, 0, h / 2), (2.46, 2.5, h), c, r=.08); g.box((x, 0, h), (2.5, 2.56, .1), {"FFC93D": "F2D98C", "4AA3F0": "A9CDF0", "FF7A6A": "F2B8AE"}[c], r=.04)
        g.star((x, -1.27, h * .5), .3 if x else .4, "FFFFFF", .02)


def p_sponge(g):
    g.blob((0, 0, .32), (.85, .5, .32), "FFD23D", e=.5, bump=1.0)
    for i in range(9):
        g.blob((-.6 + (i % 5) * .3, -.47, .2 + (i % 3) * .13), (.06, .03, .05), "E0A91E")
    for x, y, z, k in ((-.5, -.1, .72, .28), (0, -.15, .82, .36), (.45, -.05, .7, .27), (.78, -.25, .5, .18), (-.82, -.25, .45, .17), (.2, -.4, .62, .16)):
        g.blob((x, y, z), (k, k, k), mat("EAF8FF", .1, .15, 0))


def p_home(g):
    """시작 의식에서 받는 내 차고"""
    g.box((0, 0, .95), (3.3, 2.0, 1.9), "6EC6FF", r=.06, tex="plank")            # 네모난 몸통과 계단 지붕
    for i, (w, c) in enumerate(((3.7, "FF7FA6"), (2.9, "FF9DBB"), (2.0, "FF7FA6"))):
        g.box((0, 0, 2.02 + i * .27), (w, 2.4 - i * .5, .29), c, r=.08, tex="shingle")
    g.box((0, -.98, .86), (2.5, .14, 1.72), "FFFFFF", r=.05); g.box((0, -1.03, .78), (2.2, .12, 1.56), "3F5E86", r=.04)
    for i in range(3):
        g.box((0, -1.1, 1.48 - i * .13), (2.14, .05, .1), "FFE9A8", r=.03)
    g.star((0, -1.24, 2.16), .4, "FFD93D")
    for k in (-1, 1):
        g.blob((k * 1.62, -1.05, .22), (.3, .28, .24), "55B446", bump=.5)
        for i in range(3):
            flower(g, (k * (1.45 + i * .2), -1.25 - (i % 2) * .1, .15), ("FFFFFF", "FF8FC0", "FFB347")[i], 1.5)


def do_props(only=None):
    for shape, color in () if only else TIRES:
        reset(); ortho(2.2, 0)
        p_tire(Group(), shape, color)
        save(render((360, 360), True), f"tire_{shape}")
    for name, build, size, width, elevation, z, turn in (("pump", p_pump, (480, 720), 2.4, ISO, 1.4, FRONT), ("nozzle", p_nozzle, (300, 260), 2.0, 8, .15, 0), ("tire_old", p_old_tire, (360, 360), 2.2, 0, 0, 0), ("lift", p_lift, (900, 560), 4.5, ISO, 0, FRONT), ("brush", p_brush, (320, 320), 1.8, 0, 0, 0), ("arch_back", p_arch(False), (900, 900), 4.8, ISO, 1.6, FRONT), ("arch_front", p_arch(True), (900, 900), 4.8, ISO, 1.6, FRONT), ("podium", p_podium, (1200, 620), 8.0, ISO, .5, 0), ("sponge", p_sponge, (360, 300), 2.3, ISO, .5, 12), ("home", p_home, (960, 920), 4.9, ISO, 1.2, FRONT)):
        if only and name not in only.split(","):
            continue
        reset(); ortho(width, elevation, (0, 0, z))
        if size[1] > size[0]:
            bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), turn))
        im = render(size, True)
        save(toon(im, thick=7) if name == "podium" else im, name)


def iso_room(name, wall, trim, floor, furnish):
    """비스듬히 내려다본 방: 두 벽이 화면 위쪽 가운데에서 만나고, 바닥은 마름모 타일. 1단위가 100px이다.
    furnish(왼쪽 벽, 오른쪽 벽)이 벽 앞을 꾸민다. 벽을 따라 x가 늘고(왼쪽 벽은 음수, 오른쪽 벽은 양수), 방 안쪽이 -y다"""
    reset()
    ortho(CANVAS[0] / 100, ISO)
    corner = (0, (540 - 330) / 100 / SIN, 0)
    side = SCENE["tile"][0] / 100 / math.sqrt(2)
    f = Group(tuple(a + b for a, b in zip(corner, cell(.5, .5, 0, side))))
    checker(f, [(i, j) for i in range(24) for j in range(24)], side, 0, .3, *floor, r=.015, tex="tile")
    walls = []
    for k, turn in ((-1, 45), (1, -45)):
        w = Group(corner, turn)
        w.box((k * 13, .15, 8), (26, .3, 17), wall[k > 0], r=0, smooth=False, rough=.9, tex="plaster")
        w.box((k * 12.9, -.05, .5), (26.2, .14, 1.0), trim, r=.03); w.box((k * 12.9, -.09, 1.04 + (k > 0) * .01), (26.2, .2, .1), "FFFFFF", r=.03)      # 겹친 윗면이 까맣게 되지 않게 조금 어긋나게
        walls.append(w)
    furnish(*walls)
    save(render(CANVAS).convert("RGB"), name, 88)


def window(g, x, z):
    g.box((x, -.03, z), (1.7, .14, 1.5), "FFFFFF", r=.06); g.box((x, -.08, z), (1.44, .1, 1.24), "9FE0FF", r=.04, glow=.35, bump=0)
    g.box((x, -.14, z), (1.44, .05, .08), "FFFFFF", r=.02); g.box((x, -.14, z), (.08, .05, 1.24), "FFFFFF", r=.02)


def ground(px, py):
    """화면 자리(px) → 바닥 자리. 배경에 물건을 놓을 때 쓴다"""
    return ((px - 960) / 100, (540 - py) / 100 / SIN, 0)


def do_room():
    """바퀴 미션의 배경: 정비소 안. 공구함, 타이어 선반, 작업등"""
    def furnish(l, r):
        window(l, -7.6, 2.7)
        l.box((-3.4, -.12, 2.9), (4.6, .1, 2.0), "F7C98B", r=.05)          # 공구 걸이판
        for i in range(5):
            wrench(l, (-5.1 + i * .85, -.2, 2.9), .7, ("8FA3C8", "FF8A7A", "FFD36B", "7CC94A", "8FA3C8")[i])
        chest = Group((-2.6, -.75, 0), 0, 1, l)                              # 바퀴 달린 공구함
        chest.box((0, 0, .85), (1.7, 1.0, 1.3), "E5432F", r=.08); chest.box((0, 0, 1.54), (1.78, 1.08, .1), "4A4458", r=.03)
        for z in (.45, .82, 1.19):
            chest.box((0, -.52, z), (1.45, .06, .28), "FF7A6B", r=.03); chest.box((0, -.57, z + .05), (.6, .05, .06), "FFFFFF", r=.02)
        for x in (-.65, .65):
            chest.blob((x, -.2, .12), (.12, .12, .12), "35333F")
        wrench(chest, (-.3, 0, 1.75), .4); chest.box((.45, 0, 1.72), (.4, .3, .24), "4AA3F0", r=.05)
        for z in (.9, 2.25, 3.6):                                           # 타이어 선반
            r.box((4.9, -.55, z), (5.6, 1.0, .12), "8FA3C8", r=.03)
        for x in (2.15, 7.65):
            r.box((x, -.55, 1.85), (.14, 1.0, 3.7), "6E7FA6", r=.03)
        for z, xs in ((.96, (3.0, 4.2, 5.4, 6.6)), (2.31, (6.9,)), (3.66, (2.9, 4.1, 5.3, 6.5))):
            for i, x in enumerate(xs):
                r.ring((x, -.6, z + .5), .36, .15, "35333F", rot=(78, 0, 0)); r.cyl((x, -.55, z + .5), .26, .16, ("FFC93D", "FF6FA0", "4AA3F0", "7CC94A", "A974F5")[(i + int(z)) % 5], rot=(78, 0, 0), r=.03)
        for px, py in ((380, 700), (1500, 700)):                            # 세워 둔 작업등
            at = ground(px, py)
            g = Group(at)
            for a in (0, 120, 240):
                g.tube([(0, 0, .9), (.5 * math.cos(math.radians(a)), .5 * math.sin(math.radians(a)), 0)], .04, "4A4458", bump=0)
            g.cyl((0, 0, 1.9), .045, 2.2, "8F8A9E"); g.box((0, -.05, 3.0), (.95, .3, .6), "FFC93D", r=.08); g.box((0, -.22, 3.0), (.8, .06, .46), "FFF8DC", r=.03, glow=1.4, bump=0)
        cone(Group(), ground(1290, 600), 1.4)
    iso_room("room", ("FFE7C4", "FFDDB0"), "FF9F45", ("E3E0E6", "D3CFD9"), furnish)


def do_showroom():
    """튜닝마을 가게의 배경: 전시장. 천장 조명, 색상 견본판"""
    def furnish(l, r):
        for w, k in ((l, -1), (r, 1)):
            w.box((k * 6.2, -.05, 2.9), (11, .1, .1), "FF9ED6", r=.04, glow=.9, bump=0)
            w.box((k * 6.2, -.9, 5.0), (12, .12, .12), "4A4458", r=.03)      # 조명 레일
            for i in range(6):
                w.cyl((k * (1.6 + i * 1.8), -1.0, 4.62), .2, .5, "5A5470", top=.13, rot=(-24, 0, 0), r=.05)
                w.blob((k * (1.6 + i * 1.8), -1.11, 4.38), (.17, .17, .06), "FFF6D0", glow=2.2, rot=(-24, 0, 0), bump=0)
        board = Group((-5.6, -.14, 2.15), 0, 1, l)                          # 색상 견본판
        board.box((0, 0, 0), (4.3, .16, 2.3), "FFFFFF", r=.1)
        for i, c in enumerate(("FFD93D", "F0453A", "3D9BF0", "5CC94A", "FF8FC0", "A066EE", "FF9F45", "5FDCC4", "F4F2EE", "35333F")):
            board.box((-1.6 + i % 5 * .8, -.1, .5 - i // 5 * 1.0), (.66, .1, .82), c, r=.06, rough=.25); board.box((-1.6 + i % 5 * .8, -.16, .2 - i // 5 * 1.0), (.5, .03, .1), "FFFFFF", r=.01, bump=0)
        for i, c in enumerate(("F0453A", "4AA3F0", "FFD93D")):              # 페인트 통
            at = ground(90 + i * 105, 590 + (i % 2) * 40)
            g = Group(at); g.cyl((0, 0, .35), .36, .7, "F4F1EC", r=.04); g.cyl((0, 0, .71), .3, .04, c, r=.01, bump=0); g.blob((.12, -.35, .5), (.12, .05, .2), c, bump=0)
        for x in (1.0, 3.2):
            r.star((x + 5, -.05, 2.2), .5, "FFD93D", .04, glow=.4)
        planter(Group(), ground(760, 500), 1.4)
    iso_room("showroom", ("F1E3FF", "E6D3FB"), "9B4DE0", ("E9DDF6", "D8C6EC"), furnish)


def yard(name, floor, build, line="FFFFFF"):
    """바깥 장소의 배경: 뒤는 풀밭과 나무, 앞은 포장한 마당. 하늘은 언덕 위에 보인다"""
    reset()
    ortho(CANVAS[0] / 100, ISO)
    g = Group()
    g.box((0, 23, -.3), (80, 39.4, .5), "97DA55", r=0, rough=1, smooth=False, tex="lawn_loop")
    side = 1.6
    checker(g, [(i, j) for i in range(-20, 21) for j in range(-20, 21) if -18 < cell(i, j, 0, side)[1] < 4.3], side, 0, .3, *floor, r=.02, tex="tile")
    for i in range(-16, 17):
        g.box((i * 1.5, 3.9, .12), (1.46, .5, .4), line if i % 2 else "FFC93D", r=.06, bump=0)
    build(g)
    im = render(CANVAS, True)
    sky = np.zeros((im.height, im.width, 4), "uint8")
    t = np.linspace(0, 1, im.height)[:, None]
    sky[..., :3] = (np.array([[120, 200, 250]]) * (1 - t) + np.array([[215, 240, 255]]) * t)[:, None, :]; sky[..., 3] = 255
    base = Image.fromarray(sky, "RGBA"); base.alpha_composite(im)
    save(base.convert("RGB"), name, 88)


def do_gas():
    """주유 미션의 배경: 주유소. 지붕(캐노피), 가격 표시판, 작은 가게"""
    def build(g):
        for x, z in ((-12.4, 1.9), (-10.4, 1.6), (-3.2, 1.5), (8.9, 1.7), (10.9, 1.9), (4.9, 1.5)):
            tree(g, (x, 6.6, 0), z)
        shop = Group((-6.6, 5.6, 0), 0, .82, g)                               # 가게
        shop.box((0, 0, 1.5), (5.2, 3.0, 3.0), "FFF1D6", r=.08, tex="plaster"); shop.box((0, 0, 3.1), (5.6, 3.4, .5), "F04A3C", r=.12)
        shop.box((-.9, -1.52, 1.45), (2.8, .12, 1.7), "FFFFFF", r=.05); shop.box((-.9, -1.58, 1.45), (2.5, .1, 1.45), "9FE0FF", r=.04, glow=.3, bump=0)
        shop.box((1.6, -1.52, 1.15), (1.1, .12, 2.1), "FF9F45", r=.05); shop.box((1.6, -1.6, 1.5), (.7, .08, .9), "9FE0FF", r=.04, glow=.3, bump=0)
        for i in range(6):
            shop.box((-1.9 + i * .4, -1.66, .95), (.3, .06, .4), ("F04A3C", "FFC93D", "4AA3F0", "7CC94A")[i % 4], r=.05)
        for x in (-2.6, 5.6):                                               # 지붕 기둥
            g.cyl((x, 2.3, 2.0), .2, 4.0, "FFFFFF"); g.box((x, 2.3, .35), (.8, .8, .7), "FFC93D", r=.08)
        top = Group((1.5, 2.2, 4.05), 0, 1, g)                              # 지붕
        top.box((0, 0, 0), (10.0, 2.6, .8), "F04A3C", r=.14); top.box((0, -1.32, 0), (9.6, .08, .36), "FFFFFF", r=.03, glow=.3)
        top.box((0, 0, .42), (9.4, 2.0, .12), "FF8A7A", r=.05)
        for i in range(3):
            top.star((-3.4 + i * 3.4, -1.4, 0), .28, "FFD93D", .03)
        sign = Group((7.6, 2.4, 0), 0, .88, g)                                # 가격 표시판
        sign.cyl((0, 0, 1.0), .16, 2.0, "8F8A9E"); sign.box((0, 0, 3.4), (2.5, .5, 3.3), "2F6FD0", r=.14); sign.box((0, -.27, 4.45), (2.2, .06, .8), "FFFFFF", r=.06)
        sign.blob((0, -.33, 4.36), (.2, .05, .22), "FF9F45", bump=0); sign.cyl((0, -.33, 4.66), .15, .24, "FF9F45", top=.01, r=0, bump=0)
        for i, c in enumerate(("FFC93D", "7CC94A", "FF8FC0")):
            sign.box((0, -.27, 3.55 - i * .68), (2.1, .06, .54), "1F3358", r=.05); sign.blob((-.75, -.32, 3.55 - i * .68), (.17, .05, .17), c, bump=0, glow=.3)
            for k in range(3):
                sign.box((-.2 + k * .4, -.32, 3.55 - i * .68), (.24, .04, .34), "FFE9A8", r=.05, glow=.6, bump=0)
        Group(ground(500, 800), 45, 1, g).box((0, 0, .07), (3.0, 2.4, .14), "FFD36B", r=.06)          # 주유기가 서는 섬
        for x in (-8.2, 4.2, 7.0):
            bush(g, (x, 4.9, 0), 1.2, dots="FFFFFF")
        cone(g, (8.6, -1.2, 0), 1.6)
    yard("gas", ("DAD8DF", "CFCCD6"), build)


def do_carwash():
    """세차 미션의 배경: 세차장. 물결무늬 벽, 큰 거품, 물 빠지는 바닥"""
    def furnish(l, r):
        for w, k in ((l, -1), (r, 1)):
            for i in range(22):
                w.box((k * (.4 + i * .6), -.06, 1.9 + .16 * math.sin(i * 1.1)), (.56, .06, 1.1), ("8FE0F5", "5BC8F0")[i % 2], r=.05)
            w.box((k * 7, -.12, 4.1), (13, .14, .16), "FF8FC0", r=.05)
            for i in range(9):
                w.blob((k * (1.0 + i * 1.3), -.12, 3.2 + .35 * math.sin(i * 2.1)), (.3 + .1 * (i % 3), .08, .3 + .1 * (i % 3)), mat("F4FCFF", .1, .2, 0))
            for i in range(3):                                              # 걸어 둔 수건
                w.box((k * (3.0 + i * 1.1), -.3, 2.35), (.8, .12, 1.0), ("FFD93D", "FF8FC0", "7CC94A")[i], r=.05, bump=.5)
            w.box((k * 4.1, -.3, 2.9), (3.6, .08, .08), chrome(), r=.03)
        lane = Group(ground(830, 840), 45)                                   # 물이 빠지는 젖은 길. 가운데가 자동차 자리다
        lane.box((0, 0, .02), (3.0, 40, .04), "7FC4DC", r=.01, rough=.25, bump=0)
        for i in range(-12, 13):
            lane.box((0, i * 1.1, .05), (2.2, .12, .03), "4F9FBE", r=.01, bump=0)
        for k in (-1, 1):
            lane.box((k * 1.56, 0, .06), (.16, 40, .12), "FFC93D", r=.03, bump=0)
        g = Group(ground(1500, 660)); g.cyl((0, 0, .5), .5, 1.0, "FF8FC0", r=.06); g.cyl((0, 0, 1.2), .16, .5, "FFFFFF"); g.box((-.2, 0, 1.5), (.6, .2, .16), "FFFFFF", r=.05)      # 비누 통
        for x, z, s in ((-.6, .2, .3), (.65, .15, .24), (.2, 1.0, .2)):
            g.blob((x, -.3, z), (s, s, s), mat("F4FCFF", .1, .2, 0))
    iso_room("carwash", ("CFF3FF", "BDEBFB"), "2F9FD0", ("D6E9F0", "BCDCE8"), furnish)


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
    for x in (-2.36, -1.14, .08, 1.3):                                       # 보기 카드가 놓이는 책상 줄
        d = Group((x, -4.5, 0), 0, .74, g)
        d.box((0, 0, .82), (1.5, .8, .1), "F2C27A", r=.04); d.box((0, .1, .62), (1.3, .6, .26), "E0A65A", r=.04)
        for a in (-.62, .62):
            for b in (-.3, .3):
                d.cyl((a, b, .4), .045, .8, "7FA3C8")
    m = Group((2.95, 1.9, 0), 0, 1, g)                                       # 신호등 모형
    m.cyl((0, 0, .06), .34, .12, "8F8A9E", r=.03); m.cyl((0, 0, .7), .06, 1.3, "8F8A9E"); m.box((0, 0, 1.75), (.5, .34, 1.2), "4A4458", r=.1)
    for z, c in ((2.1, "FF5A4D"), (1.75, "FFCF3D"), (1.4, "5CE06A")):
        m.blob((0, -.17, z), (.15, .06, .15), c, glow=.7, bump=0)
    m = Group((3.8, 1.2, 0), 0, .9, g)                                       # 표지판 모형: 멈춤과 건널목
    m.cyl((0, 0, .06), .3, .12, "8F8A9E", r=.03); m.cyl((0, 0, .8), .05, 1.6, "D8D2DC")
    m.cyl((0, -.05, 1.75), .42, .08, "E5432F", rot=(90, 22.5, 0), n=8, r=.02); m.cyl((0, -.08, 1.75), .36, .05, "FFFFFF", rot=(90, 22.5, 0), n=8, r=.01); m.cyl((0, -.1, 1.75), .33, .05, "E5432F", rot=(90, 22.5, 0), n=8, r=.01); m.box((0, -.14, 1.75), (.42, .04, .11), "FFFFFF", r=.02, bump=0)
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


def streak(im, wide=56):
    """옆으로만 흐린 그림(달리기의 모션 블러). 끝과 끝이 이어지고, 가로로는 뭉개졌으니 폭을 4분의 1로 줄인다"""
    a = np.asarray(im).astype("float32")
    c = np.concatenate([a[..., :3] * a[..., 3:] / 255, a[..., 3:]], 2)
    n = wide // 2
    c = np.cumsum(np.concatenate([np.zeros_like(c[:, :1]), c[:, -n:], c, c[:, :n]], 1, dtype="float64"), 1)
    c = (c[:, 2 * n:] - c[:, :-2 * n])[:, :a.shape[1]] / (2 * n)
    out = np.concatenate([c[..., :3] * 255 / np.maximum(c[..., 3:], 1), c[..., 3:]], 2)
    return Image.fromarray((out + .5).clip(0, 255).astype("uint8"), "RGBA").resize((a.shape[1] // 4, a.shape[0]))


ROAD_ROWS = (638, 1018)       # 길의 위와 아래 끝(화면 px)
INK = (92, 62, 84)             # 만화 윤곽선의 색. 까맣지 않은 부드러운 자두색


def toon(im, marks=None, thick=6):
    """만화풍의 굵고 부드러운 윤곽선(레이싱마을). marks는 물건마다 다른 색으로 칠한 그림. 없으면 그림의 바깥 둘레만 두른다"""
    thick = thick * im.width / (marks.width if marks else im.width)
    big = np.asarray(marks or im).astype("int16")
    if marks:
        near = np.zeros(big.shape[:2], bool)
        for axis in (0, 1):
            other = np.roll(big, 1, axis)
            near |= (np.abs(other[..., :3] * (other[..., 3:] > 127) - big[..., :3] * (big[..., 3:] > 127)).max(2) > 24) | ((other[..., 3] > 127) != (big[..., 3] > 127))
        near[0] = near[:, 0] = False
    else:
        near = big[..., 3] > 127
    wide = np.tile(near, (1, 3)) if marks else near       # 옆으로 이어 붙이는 그림은 끝과 끝이 이어지게 두른다
    line = Image.fromarray(wide.astype("uint8") * 255)
    n = max(1, round(thick / (2 if marks else 1)))
    for _ in range(n):         # 십자와 네모를 번갈아 넓히면 둥글게 번진다
        line = line.filter(ImageFilter.MaxFilter(3)) if _ % 2 else ImageChops.lighter(ImageChops.lighter(ImageChops.offset(line, 1, 0), ImageChops.offset(line, -1, 0)), ImageChops.lighter(ImageChops.lighter(ImageChops.offset(line, 0, 1), ImageChops.offset(line, 0, -1)), line))
    line = line.filter(ImageFilter.GaussianBlur(1.1))
    if marks:
        w = near.shape[1]
        line = line.crop((w, 0, 2 * w, near.shape[0])).resize(im.size, Image.LANCZOS)
    ink = Image.new("RGBA", im.size, (*INK, 0)); ink.putalpha(line)
    if marks:
        return Image.alpha_composite(im, ink)
    return Image.alpha_composite(ink, im)


def marks(size, ids):
    """물건(ids: 이름 → 번호)마다 한 가지 색으로만 칠해 다시 그린다. 윤곽선을 찾는 데 쓴다"""
    for m in bpy.data.materials:
        nt = m.node_tree
        e, o = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeObjectInfo")
        nt.links.new(o.outputs["Color"], e.inputs[0]); nt.links.new(e.outputs[0], nt.nodes["Material Output"].inputs[0])
    for o in bpy.data.objects:
        k = ids.get(o.name)
        if o.type in ("MESH", "CURVE"):
            o.hide_render = k is None
            o.color = ((k or 0) % 5 / 4, (k or 0) // 5 % 5 / 4, .3 + (k or 0) // 25 % 5 / 6, 1)
    s = bpy.context.scene
    s.cycles.use_denoising, s.cycles.samples = False, 1
    return render(size, True)


class Parts(dict):
    """만드는 것마다 번호를 붙인다: with 대신 part(함수)로 부른다. 같은 번호끼리는 사이에 선이 없다"""

    def __call__(self, build, *a, **kw):
        before = set(bpy.data.objects.keys())
        out = build(*a, **kw)
        k = self.next = getattr(self, "next", 0) + 7
        for name in set(bpy.data.objects.keys()) - before:
            self[name] = k % 124 + 1
        return out


def puff_tree(g, at, s=1.0, color="5CC94A", fruit=None):
    """만화 나무: 동글동글한 구름 모양 잎"""
    t = Group(at, 0, s, g)
    t.cyl((0, 0, .3), .13, .7, "A9683A", top=.1, r=.05)
    for x, y, z, r in ((0, 0, 1.12, .52), (-.4, .02, .86, .34), (.4, .02, .88, .36), (-.2, .05, 1.42, .34), (.24, .05, 1.4, .32)):
        t.blob((x, y, z), (r, r * .8, r * .92), color, bump=0)
    t.blob((-.16, -.3, 1.42), (.2, .1, .12), "B9F08A", bump=0)
    if fruit:
        for x, z in ((-.36, .86), (.34, .8), (.02, 1.0), (.3, 1.3), (-.12, 1.26)):
            t.blob((x, -.44 + abs(x) * .2, z), (.085,) * 3, fruit, bump=0)


def puff_bush(g, at, s=1.0, color="4FBF48", dots="FFFFFF"):
    t = Group(at, 0, s, g)
    for x, z, r in ((-.32, .16, .26), (.32, .16, .27), (0, .24, .36)):
        t.blob((x, 0, z), (r, r * .7, r * .9), color, bump=0)
    for x, z in ((-.34, .22), (-.08, .34), (.16, .2), (.38, .24)):
        t.blob((x, -.26, z), (.065,) * 3, dots, bump=0)


def do_track():
    """경주 화면(유아 만화풍): 옆으로 끝없이 이어 붙이는 풀밭(track), 게임이 휘어 그리는 길 띠(track_road), 먼 언덕(track_hills). 하늘은 게임이 칠한다.
    화면 760px 높이가 y=0, 1단위가 100px이다. 길의 자리는 게임의 race_track.gd와 함께 쓴다"""
    tilt = math.radians(ISO)
    up = (760 - 540) / 100 / math.cos(tilt)          # 카메라 가운데가 화면 540px에 오도록
    row = lambda px: (760 - px) / 100 / math.sin(tilt)   # 화면 높이(px) → 땅의 y

    def scene():
        reset()
        ortho(PERIOD, ISO, (0, 0, up))
        return Group(), Parts()

    def finish(ids, transparent):
        im = level(render((2400, 1080), transparent))
        return toon(im, marks((4800, 2160), ids), 6)

    g, part = scene()
    g.box((0, (row(430) + row(1200)) / 2, -.3), (PERIOD * 4, row(430) - row(1200), .6), "8FE04F", r=0, rough=1, smooth=False)
    for i in range(-24, 24, 2):                      # 깎은 자국 같은 넓은 줄무늬
        g.box((i * 2 + 1, (row(430) + row(1200)) / 2, 0), (2, row(430) - row(1200), .012), "A2EA62", r=0, rough=1, smooth=False)
    for k in (-1, 0, 1):
        rng.seed(11)
        t = Group((k * PERIOD, 0, 0), 0, 1, g)
        for x, px, z, c, f in ((-11, 500, 2.0, "4CC04A", "F04A3C"), (-8.4, 470, 1.6, "6FD250", None), (-1.0, 462, 1.75, "6FD250", "FF8FC0"), (1.1, 500, 1.5, "4CC04A", None), (5.7, 470, 2.0, "4CC04A", "FFB52E"), (10.2, 488, 1.75, "6FD250", None)):
            part(puff_tree, t, (x, row(px), 0), z, c, f)
        for x, px, c in ((-9.7, 556, "FFD93D"), (-6.7, 550, "FF8FC0"), (2.0, 556, "FFFFFF"), (7.6, 552, "FFD93D"), (11.4, 560, "FF8FC0")):
            part(puff_bush, t, (x, row(px), 0), 1.5, "4FBF48", c)
        st = Group((-4.1, row(520), 0), 0, 1, t)     # 관중석: 꼬마 자동차들이 응원한다
        for i in range(3):
            part(st.box, (0, i * .9, .3 + i * .45), (4.5, .95, .6 + i * .9), ("FF7A6A", "FFC2B8", "FF7A6A")[i], r=.1)
            for j in range(4):
                part(mini_car, st, (-1.6 + j * 1.05 + (i % 2) * .2, i * .9 - .05, .6 + i * .9), rng.choice(("4AA3F0", "FFC93D", "7CC94A", "A974F5", "FF8FC0")), 0, .32)
        for x in (-2.15, 2.15):
            part(st.cyl, (x, 2.0, 2.0), .09, 4.0, "FFFFFF")
        part(awning, st, (0, 1.6, 4.0), 4.9, "FFFFFF", "F04A3C", n=8)
        for x in (3.3, 8.9):
            part(lambda: (t.cyl((x, row(556), 1.1), .08, 2.2, "FFFFFF"), t.blob((x, row(556), 2.25), (.14,) * 3, "FFD93D", bump=0)))
            part(flag, t, (x + .05, row(556), 1.3), 1.25, .85, 4, 3)
        for x, n, c in ((4.4, 2, "FFD93D"), (-12.0 + .4, 2, "4AA3F0")):
            for i in range(n):
                part(t.ring, (x, row(560), .16 + i * .3), .26, .16, "FFFFFF" if i % 2 else c)
    f = finish(part, True)
    save(f, "track", 88)
    save(streak(f), "track_blur", 88)

    g, part = scene()                                # 길 띠: 1px = 게임의 1px. 위아래로 두꺼운 연석이 있다
    far, near = ROAD_ROWS
    g.box((0, (row(far) + row(near)) / 2, .02), (PERIOD * 4, row(far) - row(near), .06), "8D8AAE", r=0, rough=1, smooth=False)
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            part[o.name] = 1
    for px in (far, near):
        for i in range(-24, 24):
            part(g.box, (i * 1.5 + .75, row(px), .13), (1.44, .56, .3), "FFFFFF" if i % 2 else "FF5548", r=.14, bump=0)
    for px in (far + 127, near - 127):
        for i in range(-12, 12):
            o = g.box((i * 3 + 1.5, row(px), .06), (1.5, .34, .03), "FFF3C4", r=0, bump=0)
    f = finish(part, True).crop((0, far - 42, 2400, near + 42))
    save(f, "track_road", 90)
    save(streak(f), "track_road_blur", 88)

    def hills():
        reset()
        ortho(PERIOD, 14, (0, 0, 0))
        g, part = Group(), Parts()
        for k in (-1, 0, 1):
            for x, w, h, c in ((-9, 5.5, 2.6, "B5EA6E"), (-2.5, 6, 3.3, "A2E060"), (4, 5, 2.4, "B5EA6E"), (10, 5.5, 3.0, "A2E060")):
                part(g.blob, (x + k * PERIOD, 4, -3.2), (w, 2, h + .6), c, bump=0)
            for x, z, c in ((-7, 1.7, .9), (1, 2.0, 1.1), (8, 1.5, .8)):
                part(cloud, g, (x + k * PERIOD, 0, z), c)
        return part
    ids = hills()
    im = level(render((2400, 600), True))
    save(toon(im, marks((4800, 1200), ids), 4), "track_hills", 88)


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


RAINBOW = ("F0524F", "FF9A3D", "FFD93D", "62CB4E", "4AA3F0", "A06BEE")


def rock(g, at, half, color="C99A68"):
    """각진 바위: 울퉁불퉁한 점들을 감싼 볼록한 덩어리"""
    import bmesh
    bm = bmesh.new()
    for _ in range(26):
        v = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        bm.verts.new((v.x * half[0], v.y * half[1], v.z * half[2]))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    me = bpy.data.meshes.new("rock"); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("rock", me); bpy.context.collection.objects.link(o)
    g.add(o, at, color, smooth=False, bump=0, rough=.9)
    return g._bevel(o, min(half) * .12)


def lolly_tree(g, at, s, a, b):
    """막대사탕 나무: 층층이 쌓인 둥근 잎"""
    t = Group(at, 0, s, g)
    t.cyl((0, 0, .35), .12, .8, "A9683A", top=.09, r=.05)
    for k, (z, r) in enumerate(((.8, .5), (1.14, .42), (1.45, .33), (1.72, .22))):
        t.blob((0, 0, z), (r, r, .2), b if k % 2 else a, bump=0)


def spring(g, at, z, color):
    """큼직한 꽃 한 송이"""
    t = Group(at, 0, 1, g)
    t.cyl((0, 0, z / 2), .035, z, "3FA845", r=0, bump=0)
    t.blob((.13, -.02, z * .4), (.14, .03, .06), "4FBF48", rot=(0, -28, 0), bump=0)
    for i in range(6):
        a = i * math.tau / 6
        t.blob((.17 * math.cos(a), -.05, z + .17 * math.sin(a)), (.125, .05, .125), color, bump=0)
    t.blob((0, -.11, z), (.11, .06, .11), "FFC421", bump=0)


RUSH_CELL, RUSH_ZOOM, RUSH_LIFT = 384, 100, 340      # 칸의 크기, 한 단위의 px, 칸에서 땅이 놓이는 높이. 게임의 scripts/road_ahead.gd와 같다


def rush_things():
    """무지개 레이싱의 길가와 길 위의 것들(그림판의 칸 순서)"""
    def tree(g, part):
        part(puff_tree, g, (0, 0, 0), 1.72, "3DB54A", "FF6FA8")

    def tree2(g, part):
        part(puff_tree, g, (0, 0, 0), 1.72, "8AD648", "FFB52E")

    def lolly(g, part):
        part(lolly_tree, g, (0, 0, 0), 1.65, "3DB54A", "A6E35C")

    def bush(g, part):
        part(puff_bush, g, (-.55, .2, 0), 1.5, "46B84A", "FFFFFF"); part(puff_bush, g, (.6, 0, 0), 1.25, "6CCB48", "FF8FC0")

    def flowers(g, part):
        for x, y, z, c in ((-.95, .1, .75, "FF7FB2"), (-.35, .2, 1.1, "FFFFFF"), (.3, 0, .8, "FF9A3D"), (.9, .2, 1.05, "A974F5")):
            part(spring, g, (x, y, 0), z, c)

    def rocks(g, part):
        for x, y, r in ((-.85, .1, .5), (.05, .25, .72), (.95, .1, .52), (-.4, -.35, .28), (.55, -.4, .3)):
            part(rock, g, (x, y, r * .75), (r, r * .8, r), ("CFA06C", "BF8C5A")[int(r * 100) % 2])
        for x in (-1.15, 1.2):
            part(cone, g, (x, -.7, 0), 1.35)

    def tire_wall(g, part):
        for x, n, y in ((-.85, 2, 0), (0, 3, .15), (.85, 2, 0)):
            t = Group((x, y, 0), 0, 1.55, g)
            for i in range(n):
                part(t.ring, (0, 0, .14 + i * .24), .22, .13, ("4A4658", "F0524F", "4A4658")[(i + (n == 3)) % 3])
        for x in (-.42, .42):
            part(cone, g, (x, -.62, 0), 1.35)

    def boulder(g, part):
        for x, y, z, c in ((-.5, .2, 1.15, "C99A68"), (.75, 0, .75, "D8AC78"), (-1.2, -.1, .45, "BF8C5A")):
            part(rock, g, (x, y, z * .7), (z * .85, z * .6, z), c)
        part(puff_bush, g, (.1, -.6, 0), .8, "46B84A", "FFD93D")

    def balloons(g, part):
        for i, (x, z) in enumerate(((-.62, 2.2), (0, 2.75), (.62, 2.25), (-.28, 1.75), (.34, 1.7))):
            part(lambda: (g.tube([(0, 0, .3), (x * .4, 0, 1.0), (x, 0, z - .4)], .018, "FFFFFF"), g.blob((x, -.05 * i, z), (.36, .34, .43), RAINBOW[i], rough=.2, bump=0)))
        part(g.box, (0, 0, .18), (.6, .5, .36), "FF7FB2", r=.1)

    def stand(g, part):
        for i in range(2):
            part(g.box, (0, i * .9, .3 + i * .45), (3.2, .95, .6 + i * .9), ("7CC4FF", "FFFFFF")[i], r=.1)
            for j in range(3):
                part(mini_car, g, (-1.05 + j * 1.0 + i * .1, i * .9 - .05, .6 + i * .9), ("F0524F", "FFC93D", "62CB4E", "A974F5", "FF8FC0", "FF9A3D")[i * 3 + j], 0, .31)
        for i in range(6):
            part(g.box, ((i - 2.5) * .56, .8, 2.55), (.55, .9, .1), RAINBOW[i], r=.04, rot=(24, 0, 0))

    def star(g, part):
        g.star((0, 0, 1.45), .98, "FFC928", .16, glow=.12, rough=.2, bump=0)
        for x in (-.24, .24):
            g.blob((x, -.33, 1.55), (.075, .04, .12), "5C3E54", bump=0)
            g.blob((x * 1.75, -.33, 1.33), (.1, .03, .06), "FF8F6B", bump=0)
        g.tube([(.17 * math.sin(a), -.34, 1.36 - .12 * math.cos(a)) for a in np.linspace(-1.1, 1.1, 9)], .028, "5C3E54")

    def tent(g, part):
        for i in range(12):
            a = i * 30
            part(g.box, (1.0 * math.sin(math.radians(a)), -1.0 * math.cos(math.radians(a)), .55), (.55, .1, 1.1), ("FF7FB2", "FFFFFF")[i % 2], r=.03, rot=(0, 0, a))
        for i in range(12):
            w = math.radians(15)
            p = [(1.25 * math.sin((i + q) * 2 * w), -1.25 * math.cos((i + q) * 2 * w), 1.1) for q in (-.5, .5)]
            part(lambda: g.add(mesh([*p, (0, 0, 2.2)], [(0, 1, 2)]), (0, 0, 0), ("F0524F", "FFF3D0")[i % 2], bump=0))
        part(lambda: (g.cyl((0, 0, 2.45), .035, .6, "FFFFFF"), g.box((.22, 0, 2.62), (.42, .04, .26), "FFD93D", r=.02)))

    def mill(g, part):
        part(g.cyl, (0, 0, .95), .55, 1.9, "FFF3D8", top=.36, r=.08)
        part(g.cyl, (0, 0, 2.12), .5, .5, "F0524F", top=.05, r=.04)
        for i in range(4):
            a = 45 + i * 90
            part(g.box, (.62 * math.sin(math.radians(a)), -.55, 1.9 + .62 * math.cos(math.radians(a))), (.3, .06, 1.0), RAINBOW[(i * 2 + i // 3) % 6], r=.05, rot=(0, a, 0))
        part(g.blob, (0, -.62, 1.9), (.13, .1, .13), "FFD93D", bump=0)

    def bolt(g, part):                                   # 스피드 아이템: 파란 동그라미 안의 노란 번개
        part(g.cyl, (0, .12, 1.4), 1.02, .2, "FFFFFF", rot=(90, 0, 0), r=.08)
        part(g.cyl, (0, .02, 1.4), .86, .2, "2F9BFF", rot=(90, 0, 0), r=.06, glow=.15, rough=.2, bump=0)
        pts = [(.22, .98), (-.52, -.08), (-.08, -.08), (-.3, -.98), (.52, .16), (.08, .16)]
        part(g.flat, pts, (0, -.22, 1.4), .16, "FFD42B", (90, 0, 0), curved=False, bevel=.05, glow=.2, rough=.2, bump=0)

    return (tree, tree2, lolly, bush, flowers, rocks, tire_wall, boulder, balloons, stand, star, tent, mill, bolt)


def do_rush(only=""):
    """무지개 레이싱(뒤에서 보는 화면): rush_props(길가와 길 위의 것들), rush_gate(출발과 결승 아치), rush_arch(무지개 길의 문), rush_sky(먼 언덕과 하늘). 길은 게임이 셰이더로 그린다"""
    def props():
        c, col = RUSH_CELL, 5
        things = rush_things()
        sheet = Image.new("RGBA", (c * col, c * math.ceil(len(things) / col)))
        for i, build in enumerate(things):
            reset()
            e = 16
            ortho(c / RUSH_ZOOM, e, (0, 0, (RUSH_LIFT - c / 2) / RUSH_ZOOM / math.cos(math.radians(e))))
            part = Parts()
            build(Group(), part)
            im = render((c, c), True)
            im = toon(im, marks((c * 2, c * 2), part), 5) if part else im
            im = toon(im, thick=4)
            im.paste((0, 0, 0, 0), (0, 0, c, 4))         # 윤곽선이 아래에서 위로 돌아 나온 자국을 지운다
            under = Image.new("RGBA", (c, c))
            box = im.getbbox()
            if build.__name__ not in ("star", "bolt"):                 # 땅에 옅은 그림자
                shade = Image.new("L", (c, c))
                ImageDraw.Draw(shade).ellipse((box[0] + 6, RUSH_LIFT - 22, box[2] - 6, RUSH_LIFT + 16), fill=80)
                under = Image.merge("RGBA", [Image.new("L", (c, c), v) for v in (30, 60, 40)] + [shade.filter(ImageFilter.GaussianBlur(4))])
            sheet.paste(Image.alpha_composite(under, im), (i % col * c, i // col * c))
        save(sheet, "rush_props", 88)

    def sky():
        reset()
        ortho(PERIOD, 10, (0, 0, 0))
        g, part = Group(), Parts()
        for k in (-1, 0, 1):
            for x, y, z, w, h, c in ((-8.5, 6, -2.95, 4.6, 1.9, "B4EC98"), (-1, 6, -2.95, 5.2, 2.1, "A2E588"), (6.5, 6, -2.95, 4.8, 1.8, "B4EC98"),
                                     (-11.5, 3, -2.5, 4.2, 1.2, "78D862"), (-4.6, 3, -2.5, 4.0, 1.0, "86DE6A"), (3.0, 3, -2.5, 4.4, 1.25, "78D862"), (10, 3, -2.5, 4.0, 1.05, "86DE6A")):
                part(g.blob, (x + k * PERIOD, y, z), (w, 1.5, h), c, bump=0, rough=1)
            part(lambda: [g.ring((-4.6 + k * PERIOD, 9, -3.1), 3.9 - n * .24, .25, c, rot=(90, 0, 0), bump=0, rough=.8) for n, c in enumerate(RAINBOW)])
            for x, z, c in ((-10.6, .75, 1.0), (.4, .85, .75), (3.6, .1, .6), (7.0, .95, 1.0), (10.4, .15, .65)):
                part(cloud, g, (x + k * PERIOD, 0, z), c)
        for o in bpy.data.objects:
            o.visible_shadow = False
        h = 372
        im = level(render((2400, h), True))
        im = toon(im, marks((4800, h * 2), part), 6).resize((2400, h))
        im.paste((0, 0, 0, 0), (0, 0, 2400, 4))
        t = np.linspace(0, 1, h)[:, None, None]
        stops = np.array([(47, 142, 246), (96, 184, 255), (176, 228, 255)], "float32")      # 진한 파랑에서 연한 하늘로
        back = np.where(t < .5, stops[0] + (stops[1] - stops[0]) * t * 2, stops[1] + (stops[2] - stops[1]) * (t * 2 - 1))
        back = Image.fromarray(np.broadcast_to(back + .5, (h, 2400, 3)).astype("uint8")).convert("RGBA")
        save(Image.alpha_composite(back, im).convert("RGB"), "rush_sky", 88)

    def gates():                                         # 1단위가 100px. 땅은 그림의 아래에서 40px 위
        for name in ("rush_gate", "rush_arch"):
            reset(); e = 8
            w, h = 1200, 820
            ortho(w / 100, e, (0, 0, (h / 2 - 40) / 100 / math.cos(math.radians(e))))
            g = Group()
            if name == "rush_gate":                      # 체커 무늬 판을 인 무지개 아치
                for x in (-4.9, 4.9):
                    for i in range(6):
                        g.cyl((x, 0, .45 + i * .9), .34, .9, RAINBOW[i] if x < 0 else RAINBOW[5 - i], r=.09)
                    g.star((x, -.4, 6.3), .72, "FFD93D", .16)
                g.box((0, 0, 5.4), (10.3, .6, 1.5), "FFFFFF", r=.22)
                for i in range(16):
                    for j in range(2):
                        g.box((-4.5 + i * .6, -.32, 5.1 + j * .6), (.6, .1, .6), "2E2C36" if (i + j) % 2 else "FFFFFF", r=0, bump=0)
                for k, x in enumerate((-3.0, -1.8, -.6, .6, 1.8, 3.0)):
                    g.blob((x, 0, 6.6 + .2 * (k % 2)), (.46, .46, .54), RAINBOW[k], rough=.25, bump=0)
            else:
                for k, c in enumerate(RAINBOW):          # 납작한 반달 모양 무지개
                    r = 5.3 - k * .27
                    a = [math.pi * i / 60 for i in range(61)]
                    g.tube([(r * math.cos(v), 0, 1.0 + (r - .15) * 1.12 * math.sin(v)) for v in a], .16, c, bump=0)
                for x in (-4.65, 4.65):
                    for dx, dz, r in ((0, .55, .8), (-.75, .35, .55), (.75, .35, .55)):
                        g.blob((x * .97 + dx * .9, -.5, dz), (r, r * .8, r * .8), "FFFFFF", glow=.1, bump=0)
            save(toon(render((w, h), True), thick=8), name)

    for name, build in (("props", props), ("sky", sky), ("gates", gates)):
        if only in ("", name):
            build()


def do_race_props():
    for name, build, size, width, elevation, z, turn in (("gate", p_gate, (960, 860), 4.8, ISO, 2.0, 0), ("signal", p_signal, (360, 720), 2.35, 6, 2.15, 0),
                                                         ("trophy_run", trophy("FFC421", "star"), (480, 520), 2.5, 12, 1.15, 0), ("trophy_signal", trophy("5BC8F0", "signal"), (480, 520), 2.5, 12, 1.15, 0)):
        reset(); ortho(width, elevation, (0, 0, z))
        bpy.context.scene.camera.data.sensor_fit = "HORIZONTAL"
        build(Group((0, 0, 0), turn))
        im = render(size, True)
        save(toon(im, thick=6 if name == "gate" else 8) if name in ("gate", "signal") else im, name)


def do_snackbar():
    """간식 가게 안: 남색 벽, 별 전구, 빨간 커튼"""
    def furnish(l, r):
        for w, k in ((l, -1), (r, 1)):
            for _ in range(26):
                w.star((k * rng.uniform(.6, 11), -.03, rng.uniform(1.5, 4.6)), rng.uniform(.05, .13), rng.choice(("FFE9A0", "FFFFFF", "8FB4FF")), .01, glow=.6, bump=0)
            for i in range(5):
                w.box((k * ((7.4 if k > 0 else 9.3) + i * .5), -.3, 2.6), (.5, .4, 5.2), "D8453C" if i % 2 else "EE5A4E", r=.1)
            w.box((k * (7.2 if k > 0 else 9.1), -.35, 1.6), (.2, .6, .2), "FFC93D", r=.05)
            for a, b in ((.3, 3.6), (3.6, 7.0)):
                for i in range(11):
                    t = i / 10
                    w.box((k * (a + (b - a) * t), -.2, 3.7 - 1.9 * t * (1 - t)), (.15, .15, .15), ("FFE9A0", "FF9EC4", "8FD6FF")[i % 3], r=.05, glow=1.3, bump=0)
        booth = Group(ground(470, 625), 45)                                  # 매표소
        booth.box((0, 0, .7), (2.2, 1.4, 1.4), "D8453C", r=.08); booth.box((0, -.72, .7), (1.9, .06, 1.0), "EE5A4E", r=.05); booth.star((0, -.78, .72), .3, "FFD93D", .02)
        booth.box((0, .1, 2.1), (1.9, 1.1, 1.4), "8FD6FF", r=.05, glow=.25, bump=0); booth.box((0, -.72, 1.44), (2.3, .5, .1), "FFC93D", r=.04)
        for x in (-1.0, 1.0):
            booth.box((x, 0, 2.1), (.16, 1.3, 1.5), "FFFFFF", r=.05)
        booth.box((0, -.05, 3.05), (2.5, 1.7, .5), "FFC93D", r=.12); booth.box((0, -.92, 3.05), (1.7, .06, .3), "FFFFFF", r=.03, glow=.4)
        for i in range(3):
            booth.box((-.5 + i * .5, -.96, 3.05), (.34, .04, .18), ("F04A3C", "4AA3F0", "7CC94A")[i], r=.03, bump=0)
        pop = Group(ground(690, 480), 45)                                     # 팝콘 기계
        pop.box((0, 0, .5), (1.3, 1.0, 1.0), "D8453C", r=.07); pop.box((0, 0, 1.75), (1.2, .9, 1.4), "CFEFFF", r=.05, glow=.3, bump=0)
        for _ in range(46):
            pop.blob((rng.uniform(-.52, .52), rng.uniform(-.5, -.38), rng.uniform(1.12, 1.75)), (.1, .08, .09), rng.choice(("FFF6DC", "FFE9A8", "FFFFFF")))
        for x in (-.62, .62):
            pop.box((x, -.44, 1.75), (.1, .1, 1.5), "FFC93D", r=.03)
        pop.box((0, 0, 2.6), (1.5, 1.2, .35), "FFC93D", r=.1); pop.blob((0, 0, 2.78), (.5, .4, .24), "FF7A6A", bump=0)
        for k in (-1, 1):
            pop.cyl((k * .5, .5, .1), .2, .1, "35333F", rot=(0, 90, 0), r=.03)
    iso_room("snackbar", ("3A48A6", "313E96"), "26317F", ("A797E4", "8C7BD0"), furnish)


def do_audience():
    """영상을 보는 자동차들의 뒷모습"""
    reset(); ortho(12, ISO, (0, 0, .85)); night(bpy.context.scene, .4, .7)
    g = Group()
    for x, c in ((-4.5, "FF8FC0"), (-1.5, "FFC93D"), (1.5, "7CC94A"), (4.5, "4AA3F0")):
        car(Group((x, 0, 0), 180, 1, g), mat(c, .3, 0, .05))
    save(render((1920, 480), True), "audience")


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


def big_frames(name):
    """마을 화면용(오른쪽 앞 3/4): 달리는 바퀴 네 장과 앞바퀴를 꺾은 두 장"""
    global STEER
    v, b = SHAPES["basic" if name == "car" else name], SHOP.get(name)
    f = [car_frame(640, ISO, FRONT, v["view"], v["lift"], b, spin=math.radians(15 * i)) for i in range(4)]
    for a in STEERS:
        STEER = a
        f.append(car_frame(640, ISO, FRONT, v["view"], v["lift"], b, spin=0))
    STEER = 0.0
    atlas(f, 3, f"{name}_big")


def do_bare():
    """바퀴 미션의 손님 자동차: 왼쪽 앞바퀴를 뺀 모습"""
    global BARE
    BARE = True
    atlas([car_frame(640, ISO, FRONT, 3.7, .85, spin=0)], 1, "car_bare")
    BARE = False


DIRS = (0, 90, 135, 180)       # 앞, 오른쪽, 오른쪽 뒤, 뒤. 왼쪽은 게임이 뒤집어 쓰고, 오른쪽 앞(45)은 _big에 있다


def do_car_dir(name):
    """달리는 방향마다 두 장씩(바퀴가 구른다). 얼굴이 가장 잘 보이는 오른쪽 앞 그림(_big)과 합쳐 여덟 방향이 된다"""
    v, b = SHAPES["basic" if name == "car" else name], SHOP.get(name)
    atlas([car_frame(480, ISO, t, v["view"], v["lift"], b, spin=math.radians(30 * k)) for k in (0, 1) for t in DIRS], 4, f"{name}_dir")


def do_cast_dir(name):
    """등장인물의 방향 그림. 보통 그림이 왼쪽 앞이라 왼쪽으로 돈 모습을 만든다"""
    atlas([cast_frame(name, 480, -t, 30 * k) for k in (0, 1) for t in DIRS], 4, f"{name}_dir")


def do_shop_car(name):
    """상점 자동차의 월드맵용 16방향"""
    b, v = SHOP[name], SHAPES[name]
    atlas([car_frame(256, LAYOUT["elevation"], i * 22.5, v["map_view"], v["map_lift"], b, spin=i) for i in range(16)], 4, f"{name}_map")


if __name__ == "__main__":
    for target in [a for a in sys.argv[1:] if a in ("map", "villages", "car_map", "car_bare", "cast", "props", "room", "showroom", "gas", "carwash", "classroom", "track", "rush", "race_props", "snackbar", "audience", "snacks", "sky", "street_props", "bits", "all") or a.startswith(("rush:", "street:", "lane:", "houses:", "car_dir:", "cast_dir:", "prop:", "props:", "cast:", "shop_car:", "car_big:", "villages:"))]:
        if target == "all":
            do_map(); do_villages(); do_car_map(); do_bare(); do_cast(); do_props(); do_room(); do_showroom(); do_gas(); do_carwash(); do_classroom(); do_track(); do_rush(); do_race_props(); do_snackbar(); do_audience(); do_snacks(); do_sky(); do_street_props(); do_bits()
            for name in CAST:
                do_cast_dir(name)
            for v in (*IDS, "plain", "night"):
                do_street(v)
            for v in IDS:
                do_street(v, True)
                do_houses(v)
            for name in SHOP:
                do_shop_car(name)
            for name in ("car", *SHOP):
                big_frames(name); do_car_dir(name)
        elif target.startswith("street:"):
            do_street(target[7:])
        elif target.startswith("rush:"):
            do_rush(target[5:])
        elif target.startswith("lane:"):
            do_street(target[5:], True)
        elif target.startswith("houses:"):
            do_houses(target[7:])
        elif target.startswith("car_dir:"):
            do_car_dir(target[8:])
        elif target.startswith("cast_dir:"):
            do_cast_dir(target[9:])
        elif target.startswith("props:"):
            do_props(target[6:])
        elif target.startswith("prop:"):
            do_street_props(target[5:])
        elif target.startswith("cast:"):
            do_cast(target[5:])
        elif target.startswith("car_big:"):
            big_frames(target[8:])
        elif target.startswith("villages:"):
            do_villages(target[9:])
        elif target.startswith("shop_car:"):
            do_shop_car(target[9:])
        else:
            {"map": do_map, "villages": do_villages, "car_map": do_car_map, "car_bare": do_bare, "cast": do_cast, "props": do_props, "room": do_room, "showroom": do_showroom, "gas": do_gas, "carwash": do_carwash, "classroom": do_classroom, "track": do_track, "rush": do_rush, "race_props": do_race_props, "snackbar": do_snackbar, "audience": do_audience, "snacks": do_snacks, "sky": do_sky, "street_props": do_street_props, "bits": do_bits}[target]()
