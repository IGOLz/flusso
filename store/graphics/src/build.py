#!/usr/bin/env python3
"""Builds the HTML pages for the store graphics (rendered to PNG by a browser).

Usage: python3 store/graphics/src/build.py
Output: build/store-html/<platform>/<lang>/NN-name.html and build/store-html/feature-graphic.html

Each page is sized by its viewport: render Google Play phone screenshots at
1080x1920, App Store 6.9" at 1320x2868 and 6.5" at 1284x2778, the feature
graphic at 1024x500 (see store/README.md).
"""
import html
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build" / "store-html"
ICON = ROOT / "store" / "graphics" / "icon-1024.png"

# (file, screenshot or None for the drawn hero scene, status-bar height as a
#  fraction of the screenshot, status-bar background)
ANDROID = [
    ("01-bubble", None),
    ("02-dictate", "build/android-shots/home.png"),
    ("03-private", "build/android-shots/welcome.png"),
    ("04-history", "build/android-shots/history.png"),
    ("05-dictionary", "build/android-shots/dictionary.png"),
    ("06-snippets", "build/android-shots/snippets.png"),
]
IOS = [
    ("01-keyboard", "ios-hero"),
    ("02-dictate", "build/ios-shots/home.png"),
    ("03-private", "build/ios-shots/welcome.png"),
    ("04-history", "build/ios-shots/history.png"),
    ("05-dictionary", "build/ios-shots/dictionary.png"),
    ("06-snippets", "build/ios-shots/snippets.png"),
]

CAPTIONS = {
    "en": {
        "01-bubble": ("Speak in any app", "Tap the bubble above your keyboard and talk. Flusso types it."),
        "01-keyboard": ("Speak in any app", "Tap the mic on the Flusso Keyboard and talk. Flusso types it."),
        "02-dictate": ("Dictate, copy, share", "Right in the app, too: for notes, messages and more."),
        "03-private": ("Private by design", "Transcribed on your phone. Nothing is uploaded."),
        "04-history": ("Every dictation, on your phone", "Search, copy and share your history."),
        "05-dictionary": ("Spelled your way", "Teach Flusso names, brands and jargon."),
        "06-snippets": ("Say less, insert more", "A short phrase becomes your address, a link or a sign-off."),
    },
    "it": {
        "01-bubble": ("Parla in qualsiasi app", "Tocca la bolla sopra la tastiera e parla. Flusso scrive per te."),
        "01-keyboard": ("Parla in qualsiasi app", "Tocca il microfono della tastiera Flusso e parla. Flusso scrive per te."),
        "02-dictate": ("Detta, copia, condividi", "Anche dentro l'app: per note, messaggi e altro."),
        "03-private": ("Privacy per costruzione", "Trascritto sul telefono. Niente va online."),
        "04-history": ("Le tue dettature, sul telefono", "Cerca, copia e condividi la cronologia."),
        "05-dictionary": ("Scritto come vuoi tu", "Insegna a Flusso nomi, marchi e termini tecnici."),
        "06-snippets": ("Di' poco, inserisci tanto", "Una frase breve diventa indirizzo, link o firma."),
    },
}

STYLE = """
:root { --w: 100vw; --h: 100vh; }
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body { width: 100vw; height: 100vh; overflow: hidden; }
body {
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, sans-serif;
  background:
    radial-gradient(120vw 70vh at 0% 0%, #c98cf2 0%, transparent 60%),
    radial-gradient(120vw 80vh at 100% 100%, #2aa8ea 0%, transparent 60%),
    linear-gradient(160deg, #8a63f3 0%, #5b4cf0 45%, #3e6ce9 100%);
  color: white;
  -webkit-font-smoothing: antialiased;
}
.caption { position: absolute; left: 7vw; right: 7vw; top: calc(var(--h) * 0.055); text-align: center; }
.caption h1 { font-size: calc(var(--w) * 0.088); font-weight: 800; letter-spacing: -0.035em; line-height: 1.04; text-shadow: 0 0.4vw 2vw rgba(30, 10, 90, .25); }
.caption p { margin-top: calc(var(--w) * 0.03); font-size: calc(var(--w) * 0.043); font-weight: 500; line-height: 1.3; opacity: .92; }
.phone {
  position: absolute; left: calc((100vw - var(--phone)) / 2);
  top: calc(var(--h) * 0.25); width: var(--phone);
  aspect-ratio: var(--ratio);
  border-radius: calc(var(--phone) * 0.14); padding: calc(var(--phone) * 0.028);
  background: #121118;
  box-shadow: inset 0 0 0 0.35vw #2b2936;
}
/* The phone's shadow as its own blurred layer (a large box-shadow leaves tile seams in WebKit). */
.phone::before {
  content: ""; position: absolute; inset: 4% 3% -2%; z-index: -1; border-radius: inherit;
  background: rgba(20, 8, 80, .55); filter: blur(calc(var(--phone) * 0.06));
}
.screen { position: relative; width: 100%; height: 100%; border-radius: calc(var(--phone) * 0.115); overflow: hidden; background: #f6f5fb; }
.screen img { width: 100%; display: block; }
.status { position: absolute; left: 0; right: 0; top: 0; display: flex; align-items: center; justify-content: space-between;
  padding: 0 7%; font-weight: 600; color: #16151f; }
.status .icons { display: flex; gap: 0.6em; align-items: center; }
.status svg { height: 1em; width: auto; fill: #16151f; }
"""

STATUS_ICONS = """<span class="icons">
<svg viewBox="0 0 20 14"><path d="M10 13.5 0.6 4.2a13.3 13.3 0 0 1 18.8 0z"/></svg>
<svg viewBox="0 0 18 14"><path d="M0 13.5h3v-4H0zm5 0h3V7H5zm5 0h3V3.5h-3zm5 0h3V0h-3z"/></svg>
<svg viewBox="0 0 26 13"><rect x="0.5" y="0.5" width="22" height="12" rx="3" fill="none" stroke="#16151f"/><rect x="2.5" y="2.5" width="18" height="8" rx="1.5"/><rect x="23.5" y="4" width="2" height="5" rx="1"/></svg>
</span>"""


def hero_scene() -> str:
    """The Flusso bubble above a keyboard in a chat app (Android)."""
    keys = "".join(
        "<div class='krow'>" + "".join("<i></i>" for _ in range(n)) + "</div>" for n in (10, 9, 7)
    )
    return f"""
<div class="scene">
  <div class="appbar"><b>Laura</b><span>online</span></div>
  <div class="msgs">
    <div class="msg them">Dinner tonight? I booked for 8.</div>
    <div class="msg me">Yes! I'm on my way.</div>
    <div class="msg them">Great, I'll grab a table.</div>
  </div>
  <div class="bubble"><div class="halo"></div><div class="core"><s></s><s></s><s></s><s></s><s></s></div></div>
  <div class="field"><span>Running about 10 minutes late, grab a table and I'll be there by 8.</span><em>➤</em></div>
  <div class="kbd">{keys}<div class="krow"><i class="w"></i><i class="space"></i><i class="w"></i></div></div>
</div>"""


HERO_STYLE = """
.scene { position: absolute; inset: 0; display: flex; flex-direction: column; background: #f3f2f8; font-size: calc(var(--phone) * 0.05); color: #16151f; }
.appbar { padding: 14% 7% 4%; background: white; display: flex; flex-direction: column; border-bottom: 1px solid #e6e4ee; }
.appbar b { font-size: 1.25em; } .appbar span { color: #1f9d6b; font-size: .8em; }
.msgs { flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: .7em; padding: 5% 6% 30%; }
.msg { max-width: 75%; padding: .7em 1em; border-radius: 1.2em; line-height: 1.3; }
.them { background: white; align-self: flex-start; border-bottom-left-radius: .3em; }
.me { background: #5b4cf0; color: white; align-self: flex-end; border-bottom-right-radius: .3em; }
.field { margin: 0 4% 3%; background: white; border-radius: 1.4em; padding: .8em 1em; display: flex; gap: .8em; align-items: flex-end;
  border: 2px solid #5b4cf0; line-height: 1.35; }
.field span { flex: 1; } .field em { font-style: normal; color: #5b4cf0; font-size: 1.2em; }
.kbd { background: #e3e1ec; padding: 3% 2% 9%; display: flex; flex-direction: column; gap: calc(var(--phone) * 0.017); }
.krow { display: flex; gap: calc(var(--phone) * 0.015); justify-content: center; }
.krow i { width: calc(var(--phone) * 0.083); height: calc(var(--phone) * 0.12); background: white; border-radius: calc(var(--phone) * 0.016); box-shadow: 0 calc(var(--phone) * 0.004) 0 #c9c6d6; }
.krow i.w { width: calc(var(--phone) * 0.15); background: #cfccdb; } .krow i.space { width: calc(var(--phone) * 0.45); }
.bubble { position: absolute; right: 5%; bottom: 43.5%; width: calc(var(--phone) * 0.19); height: calc(var(--phone) * 0.19); }
.bubble .halo { position: absolute; inset: -18%; border-radius: 50%; background: rgba(91, 76, 240, .25); }
.bubble .core { position: absolute; inset: 0; border-radius: 50%; display: flex; gap: 6%; align-items: center; justify-content: center;
  background: linear-gradient(140deg, #b57bee, #6a55f2 45%, #3f6fea 75%, #27a3e6); box-shadow: 0 calc(var(--phone) * 0.015) calc(var(--phone) * 0.04) rgba(40, 20, 120, .35); }
.bubble s { display: block; width: 8%; border-radius: 99px; background: white; }
.bubble s:nth-child(1) { height: 22%; } .bubble s:nth-child(2) { height: 42%; } .bubble s:nth-child(3) { height: 56%; }
.bubble s:nth-child(4) { height: 36%; } .bubble s:nth-child(5) { height: 24%; }
"""


def ios_hero_scene() -> str:
    """A chat on iPhone with the real Flusso Keyboard (bottom of a simulator screenshot) listening."""
    keyboard = (ROOT / "build/ios-screens/light-keyboard-listening.png").as_uri()
    return f"""
<div class="iscene">
  <div class="ibar"><b>Laura</b></div>
  <div class="imsgs">
    <div class="msg them">Dinner tonight? I booked for 8.</div>
    <div class="msg me">Yes! I'm on my way.</div>
    <div class="msg them">Great, I'll grab a table.</div>
  </div>
  <div class="ifield"><span>Running about 10 minutes late, grab a table and I'll be there by 8.</span></div>
  <div class="ikbd" style="background-image:url('{keyboard}')"></div>
</div>"""


IOS_HERO_STYLE = """
.iscene { position: absolute; inset: 0; display: flex; flex-direction: column; background: #ffffff; font-size: calc(var(--phone) * 0.045); color: #111; }
.ibar { padding: 17% 6% 3%; text-align: center; border-bottom: 1px solid #ececf0; background: #f7f7f9; }
.ibar b { font-size: 1.05em; }
.imsgs { flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: .6em; padding: 4% 5% 5%; }
.msg { max-width: 75%; padding: .6em .95em; border-radius: 1.2em; line-height: 1.3; }
.them { background: #e9e9eb; align-self: flex-start; }
.me { background: #5b4cf0; color: white; align-self: flex-end; }
.ifield { margin: 0 4% 3%; border: 1.5px solid #d6d6dc; border-radius: 1.3em; padding: .6em .9em; line-height: 1.35; }
/* The bottom 39% of a 1206x2622 simulator screenshot: the Flusso Keyboard. */
.ikbd { width: 100%; aspect-ratio: 1206 / 1023; background-size: 100% auto; background-position: bottom; background-repeat: no-repeat; }
"""


def page(caption, body_html, ratio, phone, extra_style="") -> str:
    title, sub = caption
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{STYLE}{extra_style}
:root {{ --phone: {phone}; }}
.phone {{ --ratio: {ratio}; }}</style></head><body>
<div class="caption"><h1>{html.escape(title)}</h1><p>{html.escape(sub)}</p></div>
<div class="phone"><div class="screen">{body_html}</div></div>
</body></html>"""


def screenshot_body(path: str, status_fraction: float, status_bg: str) -> str:
    src = (ROOT / path).as_uri()
    return f"""<img src="{src}">
<div class="status" style="height:{status_fraction * 100:.2f}%; background:{status_bg}; font-size: calc(var(--phone) * 0.045)">
<span>9:41</span>{STATUS_ICONS}</div>"""


def feature_graphic() -> str:
    icon = ICON.as_uri()
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{STYLE}
.fg {{ position: absolute; inset: 0; display: flex; align-items: center; padding: 0 7vw; gap: 5vw; }}
.fg img {{ width: 25vw; border-radius: 5.6vw; box-shadow: 0 2vw 5vw rgba(20, 8, 80, .45); }}
.fg h1 {{ font-size: 10.5vw; font-weight: 800; letter-spacing: -0.04em; line-height: 1; }}
.fg p {{ font-size: 3.6vw; font-weight: 600; margin-top: 2vw; line-height: 1.3; opacity: .95; }}
.fg small {{ display: block; margin-top: 2.2vw; font-size: 2.4vw; font-weight: 500; opacity: .85; letter-spacing: .02em; }}
</style></head><body><div class="fg"><img src="{icon}"><div>
<h1>Flusso</h1><p>Voice typing for every app.<br>Private, on your phone.</p>
<small>25 LANGUAGES · NO ACCOUNT · OPEN SOURCE</small></div></div></body></html>"""


def main() -> None:
    manifest = []
    # Phone width: the whole screen fits under the caption (Play 1080x1920, App Store ~1320x2868).
    for platform, shots, ratio, status_fraction, phone in (
        ("android", ANDROID, "1080 / 2400", 0.054, "59vw"),
        ("ios", IOS, "1206 / 2622", 0.062, "72vw"),
    ):
        for lang, captions in CAPTIONS.items():
            folder = OUT / platform / lang
            folder.mkdir(parents=True, exist_ok=True)
            for name, shot in shots:
                if shot is None:
                    body, extra = hero_scene(), HERO_STYLE
                elif shot == "ios-hero":
                    body, extra = ios_hero_scene(), IOS_HERO_STYLE
                else:
                    body, extra = screenshot_body(shot, status_fraction, "#f6f5fb"), ""
                (folder / f"{name}.html").write_text(page(captions[name], body, ratio, phone, extra))
                manifest.append(str((folder / f"{name}.html").relative_to(ROOT)))
    (OUT / "feature-graphic.html").write_text(feature_graphic())
    manifest.append(str((OUT / "feature-graphic.html").relative_to(ROOT)))
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1))
    print("\n".join(manifest))


if __name__ == "__main__":
    main()
