"""건물과 소품 그림에서 비어 있는 둘레를 재어 data/trims.json에 적는다. 게임은 그 안쪽만 그린다(scripts/scenery.gd의 _stand).
그림을 새로 만들었으면 다시 실행한다: python3 tools/art/trims.py"""
import json, pathlib
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
out = {}
for f in sorted((ROOT / "assets/sprites").glob("*.webp")):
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
(ROOT / "data/trims.json").write_text("{\n" + ",\n".join(f'\t"{k}": {json.dumps(v)}' for k, v in out.items()) + "\n}\n")
