"""음성 안내를 만든다. 문장은 data/voice_lines.json, 결과는 assets/voice/<id>.ogg.

Supertonic 3(한국어 합성음, 모델은 OpenRAIL-M)를 sherpa-onnx로 돌린다. 모델은 저장소에 넣지 않는다.
  pip install sherpa-onnx numpy soundfile pyworld "setuptools<81"
  https://github.com/k2-fsa/sherpa-onnx/releases 의 tts-models에서 sherpa-onnx-supertonic-3-tts-int8-2026-05-11 을 받아 푼다.
  python tools/audio/build_voice.py <모델 폴더> [--check <한국어 받아쓰기 모델 폴더>] [id ...]

목소리는 말하는 이(who)마다 다르고, 감정(mood)에 따라 높낮이·억양·빠르기를 다르게 연기한다(MOODS).
who: guide 안내자 아저씨, me 내 자동차, bus·fire·police 친구들, baby 아기 자동차.
WORLD 보코더(pyworld, MIT)로 말의 가락을 넓히거나 올리고, 목의 울림을 굵거나 작게 바꾼다. 글에 <laugh>를 넣으면 웃는다.
어린 목소리는 천천히 말하게 한 뒤 그만큼 빨리 감아, 말하는 빠르기는 그대로 두고 목소리만 높고 작게 만든다.
한 문장을 여러 번 만들어 가장 자연스러운 빠르기의 것을 고른다.
--check를 주면 받아써서 문장과 같은 것 가운데서 고르고, 끝까지 다른 것은 알려 준다.
가족 목소리로 바꾸려면 같은 이름의 .ogg를 녹음해 덮어쓰면 된다."""
import json
import pathlib
import re
import sys

import numpy as np
import pyworld
import sherpa_onnx as so
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = pathlib.Path(__import__("os").environ.get("VOICE_OUT", ROOT / "assets/voice"))
VOICES = {                     # (목소리 번호, 어려지는 정도, 말하는 빠르기, 높낮이, 목의 울림: 1보다 작으면 굵다)
    "guide": (8, 1.0, .95, .97, .97),    # 따뜻한 어른
    "me": (3, 1.2, 1.0, 1.1, 1.0),       # 밝은 아이
    "bus": (4, 1.0, .86, .84, .92),      # 느긋하고 낮은 친구
    "fire": (0, 1.12, 1.1, 1.0, .98),    # 씩씩한 친구
    "police": (1, 1.24, .98, 1.12, 1.03),    # 또렷하고 높은 친구
    "baby": (3, 1.42, .96, 1.18, 1.04),  # 아기 자동차
}
MOODS = {                      # 감정: (빠르기, 높낮이, 억양의 폭, 끝을 올리는 정도)
    "joy": (1.05, 1.07, 1.45, .05),      # 기쁨: 높고 통통 튄다
    "wow": (1.08, 1.13, 1.6, .12),       # 놀람: 가장 높고 끝이 올라간다
    "praise": (.94, 1.04, 1.4, 0),       # 칭찬: 천천히, 노래하듯
    "guide": (.96, 1.0, 1.15, 0),        # 안내: 차분하게
    "clear": (.9, 1.02, 1.1, 0),         # 또박또박
    "calm": (.92, .97, 1.2, 0),          # 느긋하게
    "sad": (.88, .95, .85, -.08),        # 속상함: 낮고 작은 가락, 끝이 내려간다
}
LAUGH = .55                    # 웃음소리가 더하는 시간(초)


plain = lambda t: re.sub(r"[^가-힣0-9]", "", t)


def pace(text):
    """1초에 말하는 글자 수의 목표: 짧은 말은 또박또박, 긴 안내는 천천히"""
    n = len(plain(text))
    return 4.2 if n <= 4 else 5.6 if n <= 8 else 5.3


RATE = 22050
args = sys.argv[1:]
check = None
if "--check" in args:
    i = args.index("--check")
    check = pathlib.Path(args[i + 1])
    del args[i:i + 2]
model, only = pathlib.Path(args[0]), args[1:]

tts = so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(num_threads=1, supertonic=so.OfflineTtsSupertonicModelConfig(
    **{k: str(model / f"{k}.int8.onnx") for k in ("duration_predictor", "text_encoder", "vector_estimator", "vocoder")},
    tts_json=str(model / "tts.json"), unicode_indexer=str(model / "unicode_indexer.bin"), voice_style=str(model / "voice.bin")))))
ears = so.OfflineRecognizer.from_transducer(encoder=str(check / "encoder-epoch-99-avg-1.int8.onnx"), decoder=str(check / "decoder-epoch-99-avg-1.onnx"),
    joiner=str(check / "joiner-epoch-99-avg-1.int8.onnx"), tokens=str(check / "tokens.txt"), num_threads=1) if check else None


def act(x, shift, wide, end, body, seconds):
    """말의 가락(F0)과 울림(포먼트)을 바꿔 연기하고, 길이를 seconds에 맞춘다"""
    x = x.astype("float64")
    f, t = pyworld.harvest(x, RATE, f0_floor=70, f0_ceil=750)
    voiced = f > 0
    if voiced.sum() < 5:
        return x
    tone, breath = pyworld.cheaptrick(x, f, t, RATE), pyworld.d4c(x, f, t, RATE)
    middle, g = np.log(f[voiced]).mean(), f.copy()
    g[voiced] = np.exp(middle + np.log(shift) + np.clip((np.log(f[voiced]) - middle) * wide, -.55, .55))
    g *= 1 + end * np.clip((np.linspace(0, 1, len(f)) - .65) / .35, 0, 1)
    if body != 1:
        k = np.arange(tone.shape[1])
        tone = np.exp(np.stack([np.interp(k / body, k, np.log(r)) for r in tone])).copy(order="C")
        breath = np.stack([np.interp(k / body, k, r) for r in breath]).copy(order="C")
    slow = float(np.clip(seconds / (len(x) / RATE), .95, 1.4))      # 너무 늘리면 소리가 뭉개진다
    return pyworld.synthesize(g, tone, breath, RATE, frame_period=5.0 * slow)


def speak(text, who, speed, mood="guide"):
    voice, up, own, shift, body = VOICES[who]
    fast, high, wide, end = MOODS[mood]
    speed *= fast
    g = so.GenerationConfig()
    g.sid, g.num_steps, g.speed, g.extra = voice, 16, speed * own / up, {"lang": "ko"}
    made = tts.generate(text, g)
    x = np.array(made.samples)
    if up != 1:                                        # 빨리 감아 목소리를 높인다(원래 소리의 결이 상하지 않게 44.1kHz에서)
        x = np.interp(np.arange(0, len(x) - 1, up), np.arange(len(x)), x)
    n = int(len(x) * RATE / made.sample_rate)          # 22050Hz로 낮춘다(정확히 반이라 이웃끼리 평균)
    x = x[:len(x) // 2 * 2].reshape(-1, 2).mean(1) if made.sample_rate == RATE * 2 else np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)
    size = RATE // 100                                 # 앞뒤의 조용한 곳을 잘라 낸다
    loud = np.sqrt(np.mean(x[:len(x) // size * size].reshape(-1, size) ** 2, 1)) > .006
    first, last = np.argmax(loud), len(loud) - np.argmax(loud[::-1])
    x = x[max(0, first - 2) * size:(last + 6) * size].copy()
    fade = min(len(x), size * 5)
    x[-fade:] *= np.linspace(1, 0, fade)
    want = len(plain(text)) / (pace(text) * own * fast) + LAUGH * text.count("<laugh>") + .1
    x = act(x, shift * high, wide, end, body, want)
    x *= .13 / np.sqrt(np.mean(x ** 2))
    return np.clip(np.tanh(x), -.97, .97).astype("float32")


def hear(x):
    s = ears.create_stream()
    s.accept_waveform(RATE, np.concatenate([np.zeros(RATE // 3), x, np.zeros(RATE // 2)]).astype("float32"))
    ears.decode_stream(s)
    return s.result.text


OUT.mkdir(parents=True, exist_ok=True)
for line in json.loads((ROOT / "data/voice_lines.json").read_text()):
    if only and line["id"] not in only:
        continue
    say, heard, takes = line.get("say", line["text"]), [], []
    for speed in (1.0, .92, 1.08, .85, 1.0, .96):      # 같은 빠르기라도 만들 때마다 조금씩 다르다
        x = speak(say, line["who"], speed, line["mood"])
        if ears:
            heard.append(hear(x))
        right = not ears or plain(heard[-1]) == plain(say)
        takes.append((not right, abs(np.log(len(plain(say)) / max(.1, len(x) / RATE - .1 - LAUGH * say.count("<laugh>")) / (pace(say) * VOICES[line["who"]][2] * MOODS[line["mood"]][0]))), len(takes), x))
        if sum(not t[0] for t in takes) == (2 if ears else 1):
            break
    best = min(takes, key=lambda t: t[:3])
    if best[0]:
        print("다르게 들림:", line["id"], line["who"], say, sorted(set(heard)), flush=True)
    sf.write(OUT / f"{line['id']}.ogg", best[3], RATE, format="OGG", subtype="VORBIS", compression_level=.6)
