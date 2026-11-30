#!/usr/bin/env python3
"""Builds the HTML pages for the store graphics (rendered to PNG by a browser).

Usage: python3 store/graphics/src/build.py
Output: build/store-html/<platform>/<lang>/NN-name.html and build/store-html/feature-graphic-<lang>.html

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

# (file name, real screenshot). Screenshots must show the shipping app.
ANDROID = [
    ("01-bubble", "build/android-shots/how-2.png"),
    ("02-dictate", "build/android-shots/home.png"),
    ("03-private", "build/android-shots/welcome.png"),
    ("04-history", "build/android-shots/history.png"),
    ("05-dictionary", "build/android-shots/dictionary.png"),
    ("06-snippets", "build/android-shots/snippets.png"),
]
IOS = [
    ("01-keyboard", "build/ios-screens/light-keyboard-inserted.png"),
    ("02-dictate", "build/ios-shots/home.png"),
    ("03-private", "build/ios-shots/settings.png"),
    ("04-history", "build/ios-shots/history.png"),
    ("05-dictionary", "build/ios-shots/dictionary.png"),
    ("06-snippets", "build/ios-shots/snippets.png"),
]

CAPTIONS = {
    "en": {
        "01-bubble": ("Voice typing above your keyboard", "Tap the bubble and talk. Flusso types it."),
        "01-keyboard": ("Dictate with Flusso Keyboard", "Tap the mic and talk. Flusso types it."),
        "02-dictate": ("Dictate, copy, share", "Right in the app, too: for notes, messages and more."),
        "03-private": ("Private by design", "Transcribed on your phone. Nothing is uploaded."),
        "03-private@ios": ("Private by design", "History stays on your iPhone. Nothing is uploaded."),
        "04-history": ("Every dictation, on your phone", "Search, copy and share your history."),
        "05-dictionary": ("Spelled your way", "Teach Flusso names, brands and jargon."),
        "06-snippets": ("Say less, insert more", "A short phrase becomes your address, a link or a sign-off."),
    },
    "it": {
        "01-bubble": ("Detta sopra la tastiera", "Tocca la bolla e parla. Flusso scrive per te."),
        "01-keyboard": ("Detta con la tastiera Flusso", "Tocca il microfono e parla. Flusso scrive per te."),
        "02-dictate": ("Detta, copia, condividi", "Anche dentro l'app: per note, messaggi e altro."),
        "03-private": ("La voce resta sul telefono", "Trascritto sul telefono. Niente va online."),
        "03-private@ios": ("La voce resta sull'iPhone", "La cronologia resta sull'iPhone. Niente va online."),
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


FEATURE_TEXT = {
    "en": ("Voice typing above your keyboard.<br>Private, on your phone.", "25 LANGUAGES · NO ACCOUNT · OPEN SOURCE"),
    "it": ("Dettatura sopra la tastiera.<br>Privata, sul telefono.", "25 LINGUE · SENZA ACCOUNT · OPEN SOURCE"),
}


def feature_graphic(lang: str) -> str:
    tagline, small = FEATURE_TEXT[lang]
    icon = ICON.as_uri()
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{STYLE}
.fg {{ position: absolute; inset: 0; display: flex; align-items: center; padding: 0 7vw; gap: 5vw; }}
.fg img {{ width: 25vw; border-radius: 5.6vw; box-shadow: 0 2vw 5vw rgba(20, 8, 80, .45); }}
.fg h1 {{ font-size: 10.5vw; font-weight: 800; letter-spacing: -0.04em; line-height: 1; }}
.fg p {{ font-size: 3.6vw; font-weight: 600; margin-top: 2vw; line-height: 1.3; opacity: .95; }}
.fg small {{ display: block; margin-top: 2.2vw; font-size: 2.4vw; font-weight: 500; opacity: .85; letter-spacing: .02em; }}
</style></head><body><div class="fg"><img src="{icon}"><div>
<h1>Flusso</h1><p>{tagline}</p>
<small>{small}</small></div></div></body></html>"""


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
                body, extra = screenshot_body(shot, status_fraction, "#f6f5fb"), ""
                caption = captions.get(f"{name}@{platform}", captions[name])
                (folder / f"{name}.html").write_text(page(caption, body, ratio, phone, extra))
                manifest.append(str((folder / f"{name}.html").relative_to(ROOT)))
    for lang in FEATURE_TEXT:
        path = OUT / f"feature-graphic-{lang}.html"
        path.write_text(feature_graphic(lang))
        manifest.append(str(path.relative_to(ROOT)))
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1))
    print("\n".join(manifest))


if __name__ == "__main__":
    main()
