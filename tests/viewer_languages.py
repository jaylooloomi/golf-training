"""Check the viewer and standalone bundle using Playwright and Chromium.

    python3 -m pip install playwright
    python3 -m playwright install chromium
    python3 tests/viewer_languages.py
"""
import functools
import http.server
import shutil
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

from playwright.sync_api import sync_playwright


VIEWER = Path(__file__).resolve().parents[1] / "viewer"
LANGS = ("zh-Hant", "en", "ja", "ko")
SIZES = [(320, 640), (390, 844), (768, 1024), (1024, 768), (1280, 720), (1440, 900)]
MEASURE = """() => {
  const visible = el => el.getClientRects().length && el.clientWidth;
  const all = sel => Array.from(document.querySelectorAll(sel)).filter(visible);
  const controls = all('button, input, select, video, .stage, .controls, .stamp, .layers, table, .report, dialog, .scene .state');
  const rects = controls.map(el => {
    const {x,y,width,height} = el.getBoundingClientRect();
    return [el.id || el.className.baseVal || el.className, x+scrollX, y+scrollY, width, height];
  });
  const issues = [];
  if (document.documentElement.scrollWidth > innerWidth) issues.push('page overflow');
  for (const el of all('header h1, .brand, button, .scene, .layers label, [data-text], #sceneName, .stamp, #value, #metric, #threshold, #soundInfo, #modelNote, dd, dt, td, .channel label, #observation, #result')) {
    if (el.scrollWidth > el.clientWidth+1 || el.scrollHeight > el.clientHeight+1)
      issues.push([el.id || el.innerText, el.clientWidth, el.scrollWidth, el.clientHeight, el.scrollHeight]);
    if (el.innerText.match(/undefined|\\{\\d+\\}/)) issues.push('missing translation ' + el.innerText);
  }
  for (const el of all('button, .layers label, .channel label, #sceneName')) {
    const box=el.getBoundingClientRect(), range=document.createRange();
    for (const child of el.childNodes) {
      if (child.nodeType!==3 && child.tagName!=='SPAN') continue;
      range.selectNodeContents(child);
      for (const part of range.getClientRects()) {
        if (part.left < box.left-1 || part.right > box.right+1)
          issues.push('text overflow ' + el.innerText);
      }
    }
  }
  const select=document.getElementById('track');
  if(visible(select)) {
    const ctx=document.createElement('canvas').getContext('2d'), css=getComputedStyle(select);
    ctx.font=css.fontSize+' '+css.fontFamily;
    for (const opt of select.options)
      if (ctx.measureText(opt.textContent).width + parseFloat(css.paddingLeft) + parseFloat(css.paddingRight) + 18 > select.clientWidth)
        issues.push('option overflow ' + opt.textContent);
  }
  return {rects,issues};
}"""


class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def translate_path(self, path):
        if path == "/single.html":
            return str(self.server.bundle)
        return super().translate_path(path)


def switch(page, language):
    page.locator("#language").click()
    page.locator(f'#languages button[lang="{language}"]').click()
    assert page.locator("html").get_attribute("lang") == language
    assert page.evaluate("""() => Object.values(strings).every(values =>
      values.length===4 && values.every(value=>value.trim())) &&
      [...document.querySelectorAll('[data-text]')].every(el => el.textContent === t(el.dataset.text)) &&
      [...document.querySelectorAll('[data-label]')].every(el => el.getAttribute('aria-label'))""")


def check_layout(page, sizes):
    problems = []
    for width, height in sizes:
        page.set_viewport_size(dict(width=width, height=height))
        baseline = {}
        for language in LANGS:
            switch(page, language)
            for selector in [None, "#language", "#soundSettings", "#help"]:
                if selector:
                    page.locator(selector).click()
                result = page.evaluate(MEASURE)
                key = width, language, selector or "main"
                if result['issues']:
                    problems.append((key, result['issues']))
                rows = result['rects']
                expected = baseline.setdefault(selector, rows)
                shifts = [(a, b) for a, b in zip(expected, rows) if a != b]
                if len(expected) != len(rows) or shifts:
                    problems.append((key, "shift", shifts[:3]))
                if selector:
                    page.keyboard.press("Escape")
        print(f"{width} × {height} checked in four languages", flush=True)
    assert not problems, "\n" + "\n".join(map(str, problems))


def check_state(page):
    page.locator("#soundSettings").click()
    page.locator("#track").select_option("C")
    page.locator("#music").fill("25")
    page.locator("#ambient").fill("15")
    page.locator("#soundToggle").click()
    page.keyboard.press("Escape")
    page.wait_for_function("audios.length === 2 && audios.every(a=>!a.paused && a.currentTime>0)")
    page.locator("#showTruth").check()
    page.locator("#speed").select_option("0.125")
    page.locator("#back").click()
    page.wait_for_function("!video.seeking")
    before = page.evaluate("[video.src, video.currentTime, current, data.scene, $('path').getAttribute('d')]")
    switch(page, "en")
    assert page.evaluate("[video.src, video.currentTime, current, data.scene, $('path').getAttribute('d')]") == before
    assert page.evaluate("$('showTruth').checked && video.playbackRate === .125")
    page.locator("#play").click()
    start = page.evaluate("[video.currentTime, ...audios.map(a=>a.currentTime)]")
    switch(page, "ja")
    page.wait_for_timeout(120)
    assert page.evaluate("""start=>[video,...audios].every((media,i)=>
        !media.paused && media.currentTime>start[i]) &&
        $('track').value==='C' && audios[0].volume===.25 && audios[1].volume===.15""", start)
    page.locator("#play").click()
    page.reload()
    assert page.locator("html").get_attribute("lang") == "ja"
    assert page.locator("#track").input_value() == "C"


def check_page(browser, url, sizes):
    page = browser.new_page()
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.set_default_timeout(8000)
    page.add_init_script("""window.audios=[];
        window.Audio=class extends Audio {constructor(){super();audios.push(this);}};""")
    page.goto(url)
    page.locator(".scene").nth(4).click()
    page.wait_for_function("video.readyState>=2 && !video.seeking")
    check_layout(page, sizes)
    check_state(page)
    page.locator(".scene").last.click()
    for language in LANGS:
        switch(page, language)
        assert page.evaluate("$('value').textContent===t('noFalse')")
        assert not page.evaluate(MEASURE)["issues"]
    assert not errors, errors
    page.close()


def check_recovery(browser, origin):
    for width, height in [(320, 640), (390, 844), (768, 1024), (1280, 830)]:
        page = browser.new_page(viewport=dict(width=width, height=height))
        page.set_default_timeout(8000)
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.goto(origin)
        page.route("**/left.mp4", lambda route: route.abort(), times=1)
        page.locator(".scene").nth(1).click()
        page.wait_for_selector("#retry")
        assert not page.locator("#overlay").is_visible()
        baseline = None
        for lang in LANGS:
            switch(page, lang)
            bounds = page.locator("#retry").bounding_box()
            baseline = baseline or bounds
            assert baseline == bounds, (width, lang, baseline, bounds)
        page.locator("#retry").click()
        page.wait_for_function("video.readyState >= 2 && !video.seeking")
        assert page.locator("#overlay").is_visible()
        assert page.evaluate("data.scene === 'left' && video.paused")
        for index in (1, 0, 2, 3, 4, 5):
            if index != 1:
                page.locator(".scene").nth(index).click()
                page.wait_for_function("video.readyState >= 2 && !video.seeking")
            if index == 5:
                assert not page.locator("#peak").is_visible()
                continue
            page.locator("#peak").click()
            page.wait_for_function("!video.seeking")
            assert page.evaluate("""() => {
              const distances = frames.map(f => f.distance ?? -1);
              return current === distances.indexOf(Math.max(...distances))
                && Math.abs(video.currentTime - frames[current].t) < 1/data.fps
                && video.paused && $('showTruth').checked && $('showPath').checked;
            }""")
        # Hold the response until after the user presses play.
        held = []
        page.route("**/right.mp4", lambda route: held.append(route))
        with page.expect_request("**/right.mp4"):
            page.locator(".scene").nth(2).click()
        page.locator("#play").click()
        held.pop().continue_()
        page.wait_for_function("!video.paused && video.currentTime > .02")
        assert not errors, errors
        page.close()
        print(f"PASS · {width} recovery, six scenes and delayed play")


def main():
    with tempfile.TemporaryDirectory() as directory, sync_playwright() as playwright:
        bundle = Path(directory) / "single.html"
        subprocess.run([sys.executable, str(VIEWER / "standalone.py"), str(bundle)], check=True)
        handler = functools.partial(Handler, directory=str(VIEWER))
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            server.bundle = bundle
            threading.Thread(target=server.serve_forever, daemon=True).start()
            origin = f"http://127.0.0.1:{server.server_port}"
            browser = playwright.chromium.launch(executable_path=shutil.which("chromium"))
            try:
                check_recovery(browser, origin)
                check_page(browser, origin + "/", SIZES)
                check_page(browser, origin + "/single.html", SIZES[:2] + [(1280, 720)])
            finally:
                browser.close()
                server.shutdown()
    print("PASS · No layout shifts, clipped labels or playback resets.")


if __name__ == "__main__":
    main()
