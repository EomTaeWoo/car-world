"""음성 안내를 만든다. 문장은 data/voice_lines.json, 결과는 assets/voice/<id>.ogg.

Supertonic 3(한국어 합성음, 모델은 OpenRAIL-M)를 sherpa-onnx로 돌린다. 모델은 저장소에 넣지 않는다.
  pip install sherpa-onnx numpy soundfile
  https://github.com/k2-fsa/sherpa-onnx/releases 의 tts-models에서 sherpa-onnx-supertonic-3-tts-int8-2026-05-11 을 받아 푼다.
  python tools/audio/build_voice.py <모델 폴더> [--check <한국어 받아쓰기 모델 폴더>] [id ...]

목소리는 말하는 이(who)마다 다르다: guide 안내자 아저씨, me 내 자동차, bus·fire·police 친구들.
어린 목소리는 천천히 말하게 한 뒤 그만큼 빨리 감아, 말하는 빠르기는 그대로 두고 목소리만 높고 작게 만든다.
한 문장을 여러 번 만들어 가장 자연스러운 빠르기의 것을 고른다.
--check를 주면 받아써서 문장과 같은 것 가운데서 고르고, 끝까지 다른 것은 알려 준다.
가족 목소리로 바꾸려면 같은 이름의 .ogg를 녹음해 덮어쓰면 된다."""
import json
import pathlib
import re
import sys

import numpy as np
import sherpa_onnx as so
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/voice"
VOICES = {                     # (목소리 번호, 높이는 정도, 말하는 빠르기)
    "guide": (8, 1.0, .96),    # 따뜻한 어른
    "me": (3, 1.2, 1.0),       # 밝은 아이
    "bus": (4, 1.02, .92),     # 느긋하고 낮은 친구
    "fire": (0, 1.2, 1.04),    # 씩씩한 친구
    "police": (1, 1.28, 1.0),  # 또랑또랑하고 높은 친구
}
PACE = 5.2                     # 1초에 말하는 글자 수의 목표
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


def speak(text, who, speed):
    voice, up, own = VOICES[who]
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
    x *= .13 / np.sqrt(np.mean(x ** 2))
    return np.clip(np.tanh(x), -.97, .97).astype("float32")


def hear(x):
    s = ears.create_stream()
    s.accept_waveform(RATE, np.concatenate([np.zeros(RATE // 3), x, np.zeros(RATE // 2)]).astype("float32"))
    ears.decode_stream(s)
    return s.result.text


plain = lambda t: re.sub(r"[^가-힣0-9]", "", t)
OUT.mkdir(parents=True, exist_ok=True)
for line in json.loads((ROOT / "data/voice_lines.json").read_text()):
    if only and line["id"] not in only:
        continue
    say, heard, takes = line.get("say", line["text"]), [], []
    for speed in (1.0, .92, 1.08, .85, 1.0, .96):      # 같은 빠르기라도 만들 때마다 조금씩 다르다
        x = speak(say, line["who"], speed)
        if ears:
            heard.append(hear(x))
        right = not ears or plain(heard[-1]) == plain(say)
        takes.append((not right, abs(np.log(len(plain(say)) / max(.1, len(x) / RATE - .1) / PACE)), len(takes), x))
        if sum(not t[0] for t in takes) == (2 if ears else 1):
            break
    best = min(takes, key=lambda t: t[:3])
    if best[0]:
        print("다르게 들림:", line["id"], line["who"], say, sorted(set(heard)), flush=True)
    sf.write(OUT / f"{line['id']}.ogg", best[3], RATE, format="OGG", subtype="VORBIS", compression_level=.6)
