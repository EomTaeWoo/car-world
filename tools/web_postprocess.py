#!/usr/bin/env python3
"""Godot 4.3 웹 내보내기 결과를 폰에서 열기 좋게 다듬는다.

- index.wasm(약 35MB)을 gzip으로 압축해 index.wasm.gz(약 8MB)로 바꾼다.
  페이지에서 fetch를 감싸, 받는 대로 브라우저의 DecompressionStream으로 풀어 Godot에 넘긴다.
  (호스팅이 Content-Encoding으로 이미 풀어서 보내도 동작하도록 첫 바이트로 판별한다.)
- 로딩 화면에 제목과 받은 비율을 보여 준다.
- user:// 영구 저장(IndexedDB)을 끈다. 샌드박스 iframe 등 저장소가 막힌 곳에서도 시작되게.
- 글꼴 라이선스 파일을 함께 넣는다.
- 아이폰에서 소리가 나게 한다: 무음 스위치가 켜져 있어도 들리게 하고, 손을 뗄 때마다 멈춰 있는 소리를 다시 켠다.
- 폰이 세로일 때 "가로로 돌려 주세요" 화면을 띄운다. 돌리면 사라지고, 회전을 잠근 사람은 버튼으로 넘긴다.

사용법: godot --headless --path . --export-release "Web" build/web/index.html
        python3 tools/web_postprocess.py build/web
"""
import gzip
import pathlib
import shutil
import sys

SHIM = """<script>
(function () {
  // index.wasm 요청을 index.wasm.gz로 바꿔 받고, gzip이면 받는 대로 풀어서 흘려보낸다(진행 막대가 실제로 차오르게).
  const origFetch = window.fetch.bind(window);
  window.fetch = function (input, init) {
    const url = typeof input === 'string' ? input : (input && input.url) || '';
    if (!/\\.wasm$/.test(url.split('?')[0])) {
      return origFetch(input, init);
    }
    return origFetch(url + '.gz', init).then(async function (res) {
      if (!res.ok) { return res; }
      const reader = res.body.getReader();
      // 압축 표시(1f 8b)를 보려면 첫 두 바이트가 필요하다
      let head = new Uint8Array(0);
      let ended = false;
      while (head.length < 2 && !ended) {
        const part = await reader.read();
        ended = part.done;
        if (part.value) {
          const joined = new Uint8Array(head.length + part.value.length);
          joined.set(head);
          joined.set(part.value, head.length);
          head = joined;
        }
      }
      let body = new ReadableStream({
        start(c) { c.enqueue(head); },
        async pull(c) {
          const part = await reader.read();
          if (part.done) { c.close(); } else { c.enqueue(part.value); }
        },
        cancel(reason) { return reader.cancel(reason); },
      });
      if (head[0] === 0x1f && head[1] === 0x8b) {
        if (!('DecompressionStream' in window)) {
          throw new Error('이 브라우저는 압축 해제를 지원하지 않아요. iOS 16.4 이상이나 최신 브라우저에서 열어 주세요.');
        }
        body = body.pipeThrough(new DecompressionStream('gzip'));
      }
      return new Response(body, { status: 200, headers: { 'Content-Type': 'application/wasm' } });
    });
  };

  // 진행 막대 위에 "불러오는 중 42%"를 보여 준다. 다 받은 뒤 시작을 준비하는 동안에는 문구를 바꾼다.
  const bar = document.getElementById('status-progress');
  const text = document.getElementById('load-text');
  new MutationObserver(function () {
    const ratio = bar.max > 0 && bar.hasAttribute('value') ? bar.value / bar.max : 0;
    text.textContent = ratio >= 1 ? '마을을 여는 중…' : '불러오는 중 ' + Math.floor(ratio * 100) + '%';
  }).observe(bar, { attributes: true });
})();
</script>
"""

SOUND = """<script>
(function () {
  // 아이폰의 웹 소리는 벨소리로 다뤄져 무음 스위치에 함께 꺼진다. 동영상 같은 "재생"이라고 알려 준다(iOS 16.4 이상).
  function playback() {
    try { if (navigator.audioSession) { navigator.audioSession.type = 'playback'; } } catch (e) {}
  }
  playback();
  // 엔진이 만드는 AudioContext를 붙잡아 둔다
  const made = [];
  ['AudioContext', 'webkitAudioContext'].forEach(function (name) {
    const Real = window[name];
    if (!Real) { return; }
    window[name] = class extends Real {
      constructor(...args) { super(...args); made.push(this); }
    };
  });
  // 아이폰은 손가락을 뗀 순간(touchend)에만 소리를 켤 수 있고, 전화가 오거나 화면을 껐다 켜면 다시 멈춘다(interrupted).
  // 그래서 누를 때마다 멈춰 있으면 다시 켠다. 게임 화면이 이벤트를 막아도 먼저 받도록 capture로 듣는다.
  function wake() {
    made.forEach(function (ctx) {
      if (ctx.state === 'running' || ctx.state === 'closed') { return; }
      playback();
      const quiet = ctx.createBufferSource();
      quiet.buffer = ctx.createBuffer(1, 1, 22050);
      quiet.connect(ctx.destination);
      quiet.start(0);
      ctx.resume().catch(function () {});
    });
  }
  ['touchend', 'pointerup', 'click', 'keydown'].forEach(function (type) {
    window.addEventListener(type, wake, { capture: true, passive: true });
  });
})();
</script>
"""

LOADING = """<style>
#status{background:#47C8F2}
#status-splash{display:none}
#load-title{font:700 min(11vw,72px)/1.2 system-ui,sans-serif;color:#FFFFFF}
#load-text{font:500 18px/1.6 system-ui,sans-serif;color:#FFFFFF;margin-top:12px}
#status-progress{bottom:22%;height:12px;accent-color:#FFD93D}
</style>
"""

ROTATE = """<style>
#rotate-hint{display:none;position:fixed;inset:0;z-index:5;flex-direction:column;align-items:center;justify-content:center;
font:700 26px/1.4 system-ui,sans-serif;color:#FFFFFF;background:#47C8F2;text-align:center}
#rotate-hint i{width:84px;height:148px;margin-bottom:56px;border:8px solid #FFFFFF;border-radius:18px;background:#FFD93D;
animation:turn 2.4s ease-in-out infinite}
#rotate-hint button{margin-top:44px;padding:12px 24px;border:0;border-radius:24px;font:600 16px system-ui,sans-serif;color:#1E6F95;background:#FFFFFFcc}
@keyframes turn{0%,25%{transform:rotate(0)}60%,100%{transform:rotate(-90deg)}}
@media (orientation:portrait) and (pointer:coarse){#rotate-hint{display:flex}}
</style>
"""


def main(out_dir: str) -> None:
    out = pathlib.Path(out_dir)
    wasm = out / "index.wasm"
    html = out / "index.html"
    if wasm.exists():
        (out / "index.wasm.gz").write_bytes(gzip.compress(wasm.read_bytes(), compresslevel=9, mtime=0))
        wasm.unlink()
    text = html.read_text(encoding="utf-8")
    if "window.fetch = function" not in text:
        text = text.replace("</head>", LOADING + "</head>", 1)
        text = text.replace('<progress id="status-progress">',
                            '<div id="load-title">자동차 월드</div>\n\t\t\t<div id="load-text" role="status">불러오는 중</div>\n\t\t\t<progress id="status-progress">', 1)
        text = text.replace('<script src="index.js"></script>', SOUND + SHIM + '<script src="index.js"></script>', 1)
    if "rotate-hint" not in text:
        text = text.replace("</head>", ROTATE + "</head>", 1)
        text = text.replace("<body>", '<body>\n\t\t<div id="rotate-hint"><i></i>폰을 가로로 돌려 주세요<button type="button" onclick="this.parentNode.remove()">세로로 그냥 할게요</button></div>', 1)
    text = text.replace('"gdextensionLibs":[]}', '"gdextensionLibs":[],"persistentPaths":[]}', 1)
    text = text.replace('<html lang="en">', '<html lang="ko">', 1)
    text = text.replace(
        "<title>car-world</title>",
        "<title>자동차 월드</title>\n\t\t<meta name=\"description\" content=\"3세 이상 아이를 위한 자동차 마을 놀이 게임. 폰과 PC 브라우저에서 바로 할 수 있어요.\">",
        1,
    )
    html.write_text(text, encoding="utf-8")
    # 글꼴 라이선스(OFL)는 글꼴이 들어간 배포본에 함께 넣어야 한다
    for lic in (pathlib.Path(__file__).resolve().parents[1] / "assets" / "fonts").glob("*-LICENSE.txt"):
        shutil.copy(lic, out / lic.name)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "build/web")
