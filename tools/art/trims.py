"""건물과 소품 그림에서 비어 있는 둘레를 재어 data/trims.json에 적는다. 게임은 그 안쪽만 그린다(scripts/scenery.gd의 _stand).
자동차는 data/car_trims.json에, 모든 칸을 합친 둘레를 칸 안 비율(왼쪽, 위, 오른쪽, 아래)로 적는다. 안테나가 휘고 거울이 들릴 만큼 넉넉히 둔다(car_face.gd의 dress).
무지개 레이싱의 그림판과 문은 data/rush_trims.json에 적는다(road_ahead.gd).
그림을 새로 만들었으면 다시 실행한다: python3 tools/art/trims.py"""
import json, pathlib
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
out, cars, rush = {}, {}, {}
for f in sorted((ROOT / "assets/sprites").glob("*.webp")):
    cells = {"big": (3, 2), "dir": (4, 2), "map": (4, 4), "bare": (1, 1)}.get(f.stem.rsplit("_", 1)[-1])
    if cells and (ROOT / f"assets/sprites/{f.stem}_mask.webp").exists():
        im = Image.open(f).convert("RGBA").getchannel("A").point(lambda v: 255 if v > 2 else 0)
        w, h = im.width // cells[0], im.height // cells[1]
        seen = [im.crop((x * w, y * h, x * w + w, y * h + h)).getbbox() for x in range(cells[0]) for y in range(cells[1])]
        seen = [b for b in seen if b]
        cars[f.stem] = [round(max(0, min(b[0] for b in seen) / w - .03), 3), round(max(0, min(b[1] for b in seen) / h - .03), 3),
                       round(min(1, max(b[2] for b in seen) / w + .03), 3), round(min(1, max(b[3] for b in seen) / h + .03), 3)]
        continue
    if f.stem == "rush_props":           # 무지개 레이싱의 그림판 5x3칸. 그림이 있는 칸만, 칸 안 비율로
        im = Image.open(f).convert("RGBA").getchannel("A").point(lambda v: 255 if v > 2 else 0)
        c = im.width // 5
        seen = [im.crop((i % 5 * c, i // 5 * c, i % 5 * c + c, i // 5 * c + c)).getbbox() for i in range(15)]
        rush[f.stem] = [[round(max(0, b[0] - 2) / c, 3), round(max(0, b[1] - 2) / c, 3), round(min(c, b[2] + 2) / c, 3), round(min(c, b[3] + 2) / c, 3)] for b in seen if b]
        continue
    if f.stem in ("rush_gate", "rush_arch"):      # 가운데가 빈 커다란 문은 12x8로 나누어 그림이 있는 줄 토막만: [왼쪽, 위, 폭, 높이]
        im = Image.open(f).convert("RGBA").getchannel("A").point(lambda v: 255 if v > 2 else 0)
        w, h = im.width // 12, im.height / 8
        rush[f.stem] = []
        for y in range(8):
            a, b = round(y * h), round((y + 1) * h)
            full = [im.crop((x * w, a, x * w + w, b)).getbbox() is not None for x in range(12)] + [False]
            for x in range(12):
                if full[x] and (x == 0 or not full[x - 1]):
                    rush[f.stem].append([x * w, a, (full.index(False, x) - x) * w, b - a])
        continue
    many = 3 if f.stem.startswith("houses_") else 1
    if many == 1 and not f.stem.startswith(("village_", "prop_")):
        continue
    im = Image.open(f).convert("RGBA").getchannel("A").point(lambda v: 255 if v > 2 else 0)
    w = im.width // many
    boxes = []
    for i in range(many):
        a, b, c, d = im.crop((i * w, 0, (i + 1) * w, im.height)).getbbox()
        a, b, c, d = max(0, a - 2), max(0, b - 2), min(w, c + 2), min(im.height, d + 2)
        boxes.append([i * w + a, b, c - a, d - b])
    out[f.stem] = boxes
for name, table in (("trims", out), ("car_trims", cars), ("rush_trims", rush)):
    (ROOT / f"data/{name}.json").write_text("{\n" + ",\n".join(f'\t"{k}": {json.dumps(v)}' for k, v in table.items()) + "\n}\n")
