"""자동차 소리를 만든다: 출발(drive), 시동(start), 브레이크(brake), 경적(horn), 사이렌, 문(door), 이어지는 엔진음(loop).
결과는 assets/cars/. 게임에서는 scripts/sound.gd의 Sound.car()와 Sound.engine()이 쓴다.

엔진과 브레이크는 실제 녹음에서 만든다: Kenney의 Starter Kit Racing(소리는 CC0)
  git clone https://github.com/KenneyNL/Starter-Kit-Racing     # audio/engine.ogg, engine-motorcycle.ogg, skid.ogg
녹음을 회전수(rpm) 곡선에 따라 빠르고 느리게 돌려 부릉 하고 올라갔다 내려오게 하고, 자동차마다 높이와 음색을 바꾼다.
경적·사이렌·문은 실제 소리의 배음과 울림을 본떠 합성한다.
  pip install numpy scipy soundfile
  python tools/audio/build_cars.py <Starter-Kit-Racing 폴더>"""
import pathlib
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, sosfiltfilt

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/cars"
RATE = 32000
rng = np.random.default_rng(3)
SRC = pathlib.Path(sys.argv[1]) / "audio"

# 이름: 엔진 높이, 녹음, 밝기(Hz 위를 깎는다), 경적 음(Hz), 경적 박자[(시작, 길이)], 큰 차인지(브레이크의 공기 소리)
CARS = {
    "basic": (1.25, "engine", 3200, (415, 523), ((0, .11), (.17, .24)), False),
    "truck": (.68, "engine", 1500, (175, 220, 262), ((0, .5),), True),
    "bus": (.78, "engine", 1800, (294, 370), ((0, .16), (.24, .34)), True),
    "police": (1.5, "engine", 3600, (440, 554), ((0, .1),), False),
    "fire": (.72, "engine", 1700, (185, 233), ((0, .22),), True),
    "sports": (2.2, "engine-motorcycle", 6000, (523, 659), ((0, .08), (.13, .08), (.26, .2)), False),
    "camper": (1.0, "engine", 2400, (349, 440, 523), ((0, .13), (.2, .13), (.4, .3)), False),
    "guide": (1.08, "engine", 2600, (330, 415), ((0, .14), (.22, .3)), False),
}


def filt(x, kind, hz, order=2):
    return sosfilt(butter(order, hz, kind, fs=RATE, output="sos"), x)


def load(name):
    x, r = sf.read(SRC / f"{name}.ogg")
    x = x.mean(1) if x.ndim > 1 else x
    return np.interp(np.arange(0, len(x) - 1, r / RATE), np.arange(len(x)), x)


def curve(points, seconds):
    t = np.arange(int(seconds * RATE)) / RATE
    x, y = zip(*points)
    return np.interp(t, x, y)


def engine(source, rpm, bright):
    """녹음을 회전수에 맞춰 읽는다. 폰 스피커에서도 들리게 낮은 소리는 줄이고 가운데 소리를 세운다"""
    at = (np.cumsum(rpm) + rng.uniform(0, len(source))) % (len(source) - 1)
    x = np.interp(at, np.arange(len(source)), source)
    x = filt(x, "low", bright)
    return filt(x, "high", 70) * .5 + filt(x, "band", (180, bright)) * 1.3


def room(x, seconds=.22, wet=.16):
    """바깥에서 나는 것처럼 짧게 울린다"""
    n = int(seconds * RATE)
    tail = rng.normal(0, 1, n) * np.exp(-np.arange(n) / RATE * 22)
    tail = filt(tail, "low", 2600)
    y = np.convolve(x, tail / np.sqrt((tail ** 2).sum()))
    y[:len(x)] = y[:len(x)] * wet + x
    y[len(x):] *= wet
    return y


def save(name, x, loud, soft_in=.012, soft_out=.08, middle=0):
    """귀에 들리는 크기(200Hz 위)를 맞추고 꼭대기를 눌러, 갑자기 큰 소리가 나지 않게 한다"""
    x = filt(x, "high", 45)
    a, b = int(soft_in * RATE), int(soft_out * RATE)
    if a:
        x[:a] *= np.linspace(0, 1, a)
        x[-b:] *= np.linspace(1, 0, b)
    h = filt(x, "high", 200)
    size = RATE // 20
    strong = max(np.sqrt(np.mean(c ** 2)) for c in np.array_split(h, max(1, len(h) // size)))
    x = x * loud / strong
    x = np.tanh(x / .6) * .6
    if middle:                           # 이어지는 소리: 거르개가 처음과 끝에 남긴 흔적을 빼고 가운데 한 바퀴만
        x = x[middle:middle * 2]
    OUT.mkdir(parents=True, exist_ok=True)
    sf.write(OUT / f"{name}.ogg", x.astype("float32"), RATE, format="OGG", subtype="VORBIS", compression_level=.6)
    print(f"{name:14s} {len(x) / RATE:.2f}초 꼭대기 {abs(x).max():.2f}")


def beep(notes, seconds):
    """전자 경적: 배음이 많은 두세 음, 나팔의 울림통(1.2k, 2.4kHz), 살짝 처지며 자리 잡는 음높이"""
    t = np.arange(int(seconds * RATE)) / RATE
    x = np.zeros(len(t))
    for note in notes:
        settle = note * (1 - .02 * np.exp(-t * 60))
        phase = 2 * np.pi * np.cumsum(settle) / RATE
        for k in range(1, int(5200 / note) + 1):
            f = note * k
            body = .35 + np.exp(-((f - 1200) / 500) ** 2) + .7 * np.exp(-((f - 2400) / 600) ** 2)
            x += np.sin(phase * k + rng.uniform(0, 6)) * body / k ** .55
    x += filt(rng.normal(0, .5, len(t)), "band", (900, 3000)) * .3
    x = np.tanh(x / np.abs(x).max() * 1.8)
    n = int(.008 * RATE)
    x[:n] *= np.linspace(0, 1, n)
    n = min(len(x), int(.03 * RATE))
    x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


def siren(kind):
    """경찰차는 오르내리는 소리, 소방차는 두 음을 오가는 삐뽀. 귀가 아프지 않게 높은 소리를 깎는다"""
    if kind == "police":
        t = np.arange(int(1.15 * RATE)) / RATE
        hz = 640 + 620 * (.5 - .5 * np.cos(2 * np.pi * t / .575)) ** .8
    else:
        t = np.arange(int(1.4 * RATE)) / RATE
        hz = np.where((t / .35).astype(int) % 2 == 0, 880.0, 660.0)
        hz = sosfiltfilt(butter(1, 40, "low", fs=RATE, output="sos"), hz)
    phase = 2 * np.pi * np.cumsum(hz) / RATE
    x = sum(np.sin(phase * k) / k ** 1.3 for k in range(1, 7))
    return filt(np.tanh(x), "low", 2600)


def place(parts, seconds):
    x = np.zeros(int(seconds * RATE))
    for at, p in parts:
        i = int(at * RATE)
        n = min(len(p), len(x) - i)
        x[i:i + n] += p[:n]
    return x


skid = load("skid")
for name, (tune, source, bright, notes, beats, heavy) in CARS.items():
    src = load(source)
    slow = 1.12 if heavy else 1.0        # 큰 차는 천천히 올라간다
    rpm = curve([(0, .8), (.1 * slow, 1.0), (.42 * slow, 2.1), (.5 * slow, 1.45), (.85 * slow, 1.95), (1.35 * slow, .85), (1.6, .75)], 1.6)
    gain = curve([(0, .35), (.12, .9), (.42 * slow, 1), (.52 * slow, .7), (.85 * slow, .85), (1.35 * slow, .35), (1.6, 0)], 1.6)
    save(f"{name}_drive", engine(src, rpm * tune, bright) * gain, .15)
    crank = engine(src, curve([(0, .5), (.5, .62)], .5) * tune, bright) * (.45 + .55 * np.abs(np.sin(np.pi * 8.5 * np.arange(int(.5 * RATE)) / RATE)))
    whine = beep((310 * tune ** .4,), .5) * .05
    catch = engine(src, curve([(0, .9), (.16, 2.3), (.5, 1.0), (1.2, .85)], 1.2) * tune, bright) * curve([(0, .5), (.12, 1.2), (.5, .8), (.8, .6), (1.2, 0)], 1.2)
    save(f"{name}_start", place([(0, crank * .7 + whine), (.46, catch)], 1.66), .14)
    n = int(.42 * RATE)
    grab = filt(np.interp(np.arange(n) * (.62 if heavy else .8) + RATE, np.arange(len(skid)), skid), "low", 2200) * np.exp(-np.arange(n) / RATE * 9)
    if heavy:                            # 치익
        n = int(.4 * RATE)
        hiss = filt(rng.normal(0, 1, n), "band", (1800, 6000)) * np.exp(-np.arange(n) / RATE * 8) * .05
        grab = place([(0, grab * .6), (.12, hiss)], .55)
    save(f"{name}_brake", grab, .05)
    parts = [(at, beep(notes, seconds)) for at, seconds in beats]
    length = max(at + seconds for at, seconds in beats)
    if name in ("police", "fire"):
        parts = [(at, p * .6) for at, p in parts] + [(length + .06, siren(name) * .8)]
        length += .06 + len(parts[-1][1]) / RATE
    save(f"{name}_horn", room(place(parts, length + .02)), .11 if name not in ("police", "fire") else .085)

# 이어지는 엔진음 하나. 게임이 자동차마다 다른 높이로 튼다. 끝과 처음을 겹쳐 이음매를 없앤다
src, lap = load("engine"), int(.4 * RATE)
x = engine(src, np.full(int(8.6 * RATE), 1.3), 2800)[RATE // 10:]
loop = x[:int(8 * RATE)].copy()
over = np.linspace(0, 1, lap)
end = x[len(loop):len(loop) + lap]
loop[:lap] = loop[:lap] * over ** .5 + end * (1 - over) ** .5
save("loop", np.tile(loop, 3), .13, soft_in=0, middle=len(loop))
t = np.arange(int(.4 * RATE)) / RATE     # 문 닫는 소리: 철컥 하는 걸쇠와 묵직한 쿵
thump = np.sin(2 * np.pi * (95 * t + 2.2 * (1 - np.exp(-t * 40)))) * np.exp(-t * 20) + filt(rng.normal(0, 1, len(t)), "low", 700) * np.exp(-t * 34) * 1.5
click = filt(rng.normal(0, 1, len(t)), "band", (1500, 5000)) * np.exp(-t * 240)
save("door", room(place([(0, click * .5), (.035, thump), (.05, click * .7), (.11, click * .25)], .4)), .12, soft_in=.002)
