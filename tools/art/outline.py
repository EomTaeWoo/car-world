"""레이싱마을에서 자동차에 두르는 만화풍 윤곽선을 얼굴 자리 마스크(<자동차>_big_mask, <자동차>_dir_mask)의 알파 채널에 구워 둔다.
셰이더(scripts/car_paint.gdshader의 ink)는 어차피 읽는 마스크만 보면 되므로 더 느려지지 않는다.
자동차 그림을 새로 만들었으면 다시 실행한다: python3 tools/art/outline.py"""
import pathlib
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2] / "assets/sprites"
CELLS = {"big": (3, 2), "dir": (4, 2)}
THICK = 0.013                             # 칸 폭에 견준 굵기

for mask in sorted(ROOT.glob("*_mask.webp")):
    name, kind = mask.stem[:-5], mask.stem[:-5].rsplit("_", 1)[-1]
    if kind not in CELLS:
        continue
    car, face = Image.open(ROOT / f"{name}.webp").convert("RGBA").getchannel("A"), Image.open(mask).convert("RGB")
    w, h = car.width // CELLS[kind][0], car.height // CELLS[kind][1]
    line = Image.new("L", car.size)
    thick = max(2, round(w * THICK))
    for x in range(CELLS[kind][0]):       # 칸마다 따로 해서 옆 칸으로 번지지 않는다
        for y in range(CELLS[kind][1]):
            box = (x * w, y * h, x * w + w, y * h + h)
            cell = car.crop(box).filter(ImageFilter.GaussianBlur(thick * 0.75))
            line.paste(cell.point(lambda v: max(0, min(255, round((v - 14) / 40 * 255)))), box)
    line = Image.composite(Image.new("L", car.size, 255), line, car.point(lambda v: 255 if v > 0 else 0)).point(lambda v: v // 17 * 17)
    if line.size != face.size:
        line = line.resize(face.size, Image.LANCZOS)
    face.putalpha(line)
    face.save(mask, lossless=True, exact=True, method=6)
    print(mask.name, mask.stat().st_size)
