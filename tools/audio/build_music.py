"""배경음악을 처음부터 만든다(모두 오리지널 가락). 마을마다 빠르기, 조, 악기, 북을 달리한다.
   쓰기: pip install numpy soundfile && python tools/audio/build_music.py  → assets/music/*.ogg

가락은 한 마디를 여덟 칸으로 나눠 적는다. 숫자는 으뜸음부터의 음계(8은 한 옥타브 위의 으뜸음), '-'는 이어 가기, '.'는 쉬기."""
import pathlib
import sys

import numpy as np
import soundfile as sf

RATE = 32000
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/music"
MAJOR = (0, 2, 4, 5, 7, 9, 11)
rng = np.random.default_rng(7)


def tone(kind, freq, sec):
    """악기 소리 하나(끝까지 저절로 잦아든다)"""
    ring = {"marimba": .5, "bell": 1.5, "pluck": .8, "flute": .1, "lead": .1, "bass": .2, "tuba": .1, "pad": .5}[kind]
    n = int((sec + ring) * RATE)
    t = np.arange(n) / RATE
    s = lambda k, a=1.0: a * np.sin(2 * np.pi * freq * k * t)
    hold = np.clip((sec + ring - t) / ring, 0, 1) ** 1.5 * np.minimum(1, t / .02)
    if kind == "marimba":
        return s(1) * np.exp(-t * 6) + s(3.93, .35) * np.exp(-t * 18) + s(9.2, .1) * np.exp(-t * 40)
    if kind == "bell":
        return s(1) * np.exp(-t * 2.6) + s(2.76, .3) * np.exp(-t * 6) + s(5.4, .12) * np.exp(-t * 12)
    if kind == "pluck":
        return sum(s(k, 1 / k ** 1.3) * np.exp(-t * (3 + 2.2 * k)) for k in range(1, 9)) * .8
    if kind == "flute":
        shake = 1 + .004 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t / .3)
        p = 2 * np.pi * freq * np.cumsum(shake) / RATE
        return (np.sin(p) + .22 * np.sin(2 * p) + .07 * np.sin(3 * p)) * hold * .8
    if kind == "lead":
        return sum(s(k, 1 / k) for k in (1, 3, 5, 7)) * hold * .5 * (.6 + .4 * np.exp(-t * 6))
    if kind == "bass":
        return (s(1) + s(2, .4) + s(3, .15)) * np.exp(-t * 3) * np.clip((sec + ring - t) / ring, 0, 1)
    if kind == "tuba":
        return (s(1) + s(2, .55) + s(3, .3) + s(4, .12)) * hold * np.exp(-t * 2.5) * .8
    return (s(1) + s(1.004, .7) + s(2, .2)) * hold * np.minimum(1, t / .25) * .4


def drum(kind):
    t = np.arange(int(.3 * RATE)) / RATE
    noise = rng.uniform(-1, 1, len(t))
    if kind == "kick":
        return np.sin(2 * np.pi * (48 * t + 5 * (1 - np.exp(-t * 28)))) * np.exp(-t * 13)
    if kind == "hat":
        return np.diff(noise, prepend=0) * np.exp(-t * 70) * .4
    if kind == "shaker":
        return np.diff(noise, prepend=0) * np.exp(-((t - .03) / .02) ** 2) * .35
    if kind == "clap":
        return (noise - np.convolve(noise, np.ones(9) / 9, "same")) * (np.exp(-t * 32) + .6 * np.exp(-np.abs(t - .012) * 300)) * .5
    return (np.sin(2 * np.pi * 820 * t) + .5 * np.sin(2 * np.pi * 1240 * t)) * np.exp(-t * 55) * .6      # wood


def pitch(root, degree):
    octave, step = divmod(degree - 1, 7)
    return 440 * 2 ** ((root + MAJOR[step] + 12 * octave - 69) / 12)


SONGS = {
    # 월드맵: 산책하듯 밝게
    "map": dict(bpm=116, root=60, lead="marimba", second="pluck", bass="bass", chords="1 5 6 4 1 5 4 1 4 5 3 6 4 5 1 1",
        tune="5-3-5-8- 7-5-2--- 6-8-6-5- 4-6-4--- 5-3-5-8- 9-7-5-7- 8-6-4-6- 8---.... "
             "6-6-8-6- 5-7-9-7- 5-7-5-3- 6-8-10--- 9-8-6-4- 5-7-9-7- 8-5-3-5- 8---....",
        drums=dict(kick="x...x...", shaker="x.xxx.xx", wood="..x...x.")),
    # 정비소: 뚝딱뚝딱 쿵작쿵작
    "garage": dict(bpm=108, root=55, lead="pluck", second="marimba", bass="tuba", chords="1 1 4 1 5 5 1 5 1 1 4 1 4 5 1 1",
        tune="8.8.10-8- 5.5.8--- 6.6.8-6- 5-3-1--- 2.2.4-2- 5.5.7-5- 8-7-6-7- 5---.... "
             "8.8.10-8- 5.5.8--- 6-8-11-10- 8-5-3--- 4-6-8-6- 7-9-7-5- 8.8.10.10. 8---....",
        drums=dict(kick="x...x...", wood="..x...xx", hat="..x...x.")),
    # 레이싱: 빠르게 달리기
    "racing": dict(bpm=144, root=57, lead="lead", second="pluck", bass="bass", chords="1 1 6 6 4 4 5 5 1 1 3 3 4 5 1 1",
        tune="1-3-5-5- 8---5--- 6-6-8-6- 5---3--- 4-6-8-8- 10---8--- 9-9-8-7- 5---.... "
             "1-3-5-5- 8-10-8-5- 7-7-9-7- 5---3--- 4-6-8-6- 7-9-11-9- 8-8-8.8. 8---....",
        drums=dict(kick="x.x.x.x.", clap="..x...x.", hat="xxxxxxxx")),
    # 튜닝: 반짝반짝 멋 부리기
    "tuning": dict(bpm=120, root=53, lead="bell", second="pluck", bass="bass", chords="1 6 4 5 1 6 4 5 4 3 2 5 4 5 1 1",
        tune="5.8.-.9.8 .5.6-.5. 4.6.-.8.9 .8.7-.5. 5.8.-.9.10 .8.6-.8. 6.8.-.9.8 .7.5-.... "
             "8-6.8-6. 7-5.7-5. 6-4.6-4. 5-7.9-7. 8.8.10.8. 9.9.11.9. 8.5.3.5. 8---....",
        drums=dict(kick="x..x..x.", clap="..x...x.", shaker="xxxxxxxx")),
    # 자동차극장: 별밤의 오르골
    "cinema": dict(bpm=84, root=63, lead="bell", second="pad", bass="bass", chords="1 6 4 5 1 6 4 1 4 5 3 6 2 5 1 1",
        tune="3---5-8- 6-----5- 4---6-8- 7------- 10---8-5- 6-----8- 6---5-4- 5------- "
             "6---8-10- 9---7-5- 7---5-3- 6------- 4---6-8- 7---9-7- 8------- 8---....",
        drums=dict(shaker="..x...x.")),
    # 공부마을: 피리와 실로폰
    "study": dict(bpm=104, root=62, lead="flute", second="marimba", bass="bass", chords="1 4 1 5 1 4 5 1 6 4 1 5 6 4 5 1",
        tune="5-6-5-3- 4-6-4--- 3-5-3-1- 2------- 5-6-5-3- 4-8-6--- 7-9-7-5- 8---.... "
             "8-8-7-6- 6-5-4--- 5-5-3-1- 2---5--- 8-8-7-6- 6-8-4--- 5-4-3-2- 1---....",
        drums=dict(kick="x...x...", wood="x.x.x.x.", shaker="..x...x.")),
}


def bars(tune):
    """마디마다 여덟 칸. 두 자리 숫자도 한 칸이다"""
    for bar in tune.split():
        cells, i = [], 0
        while i < len(bar):
            two = bar[i:i + 2] in ("10", "11", "12")
            cells.append(bar[i:i + 2] if two else bar[i])
            i += 2 if two else 1
        assert len(cells) in (8, 9), (bar, len(cells))
        yield cells[:8]


def build(name, song):
    step = 60 / song["bpm"] / 2
    chords = [int(c) for c in song["chords"].split()]
    tune = list(bars(song["tune"]))
    assert len(tune) == len(chords) == 16, (name, len(tune), len(chords))
    total = round(16 * 8 * step * RATE)
    mix = np.zeros(total)

    def put(sound, at, loud):           # 끝을 넘는 울림은 앞에 이어 붙여 이음매를 없앤다
        first = round(at * step * RATE)
        np.add.at(mix, (first + np.arange(len(sound))) % total, sound * loud)

    cells = [c for bar in tune for c in bar]
    for i, c in enumerate(cells):
        if c in "-.":
            continue
        long = 1
        while i + long < len(cells) and cells[i + long] == "-":
            long += 1
        put(tone(song["lead"], pitch(song["root"] + 12, int(c)), long * step * .95), i, .5)
    for b, root in enumerate(chords):
        low = pitch(song["root"] - 24, root if root < 6 else root - 7)
        fifth = pitch(song["root"] - 24, (root if root < 6 else root - 7) + 4)
        for at, f in ((0, low), (4, fifth)):
            put(tone(song["bass"], f, step * 2.4), b * 8 + at, .5)
        voices = [root, root + 2, root + 4] if root < 5 else [root - 7, root - 5, root - 3]
        if song["second"] == "pad":
            for d in voices:
                put(tone("pad", pitch(song["root"], d), step * 7), b * 8, .22)
        else:
            for at in (2, 6) if name != "study" else (1, 3, 5, 7):
                for d in voices if name != "study" else [voices[(at // 2) % 3]]:
                    put(tone(song["second"], pitch(song["root"], d), step * .7), b * 8 + at, .16 if name != "study" else .24)
        for kind, beat in song["drums"].items():
            for at, x in enumerate(beat):
                if x == "x":
                    put(drum(kind), b * 8 + at, {"kick": .5, "clap": .28, "hat": .16, "shaker": .22, "wood": .16}[kind])
    mix *= .1 / np.sqrt(np.mean(mix ** 2))          # 모든 곡을 같은 크기로
    mix = np.tanh(mix * 1.1) / 1.1
    OUT.mkdir(parents=True, exist_ok=True)
    sf.write(OUT / f"{name}.ogg", mix.astype("float32"), RATE, format="OGG", subtype="VORBIS", compression_level=.62)
    print(name, f"{total / RATE:.1f}초", f"peak {np.abs(mix).max():.2f}", (OUT / f"{name}.ogg").stat().st_size)


for song_name in sys.argv[1:] or SONGS:
    build(song_name, SONGS[song_name])
