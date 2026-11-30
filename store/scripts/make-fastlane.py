#!/usr/bin/env python3
"""Builds the fastlane metadata folders from the store kit, so the texts live
in one place (store/*/listing.md) and the graphics in store/graphics.

Usage: python3 store/scripts/make-fastlane.py
Output:
  Android/fastlane/metadata/android/{en-US,it-IT}/...   (fastlane supply)
  iOS/fastlane/metadata/{en-US,it}/... + screenshots/   (fastlane deliver)
"""
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STORE = ROOT / "store"
GRAPHICS = STORE / "graphics"

SITE = "https://igolz.github.io/flusso/"
SUPPORT = "https://igolz.github.io/flusso/#support"
PRIVACY = "https://igolz.github.io/flusso/privacy.html"
SUPPORT_EMAIL = "goshinyapp@gmail.com"


def blocks(path: Path) -> dict:
    """{'## Section': {'### Heading (max N)': text}} from a listing file."""
    text = path.read_text()
    out, section = {}, None
    for part in re.split(r"(?m)^(## .*|### .*)$", text):
        if part.startswith("## "):
            section = part.strip()
            out[section] = {}
        elif part.startswith("### "):
            heading = part.strip()
        elif section and "```" in part:
            body = re.search(r"```\n(.*?)\n```", part, re.S)
            if body:
                out[section][heading] = body.group(1)
    return out


def pick(section: dict, prefix: str) -> str:
    for heading, body in section.items():
        if heading.startswith("### " + prefix):
            return body
    raise KeyError(prefix)


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text.strip() + "\n")


def version_code() -> int:
    gradle = (ROOT / "Android" / "app" / "build.gradle.kts").read_text()
    return int(re.search(r"versionCode\s*=\s*(\d+)", gradle).group(1))


def android() -> None:
    listing = blocks(STORE / "google-play" / "listing.md")
    code = version_code()
    base = ROOT / "Android" / "fastlane" / "metadata" / "android"
    shutil.rmtree(base, ignore_errors=True)
    for locale, section, names, graphics_lang in (
        ("en-US", "## en-US", ("App name", "Short description", "Full description", "Release notes"), "en"),
        ("it-IT", "## it-IT", ("Nome app", "Descrizione breve", "Descrizione completa", "Note di rilascio"), "it"),
    ):
        s = listing[section]
        d = base / locale
        write(d / "title.txt", pick(s, names[0]))
        write(d / "short_description.txt", pick(s, names[1]))
        write(d / "full_description.txt", pick(s, names[2]))
        write(d / "changelogs" / f"{code}.txt", pick(s, names[3]))
        images = d / "images"
        images.mkdir(parents=True, exist_ok=True)
        shutil.copy(GRAPHICS / "play-icon-512.png", images / "icon.png")
        shutil.copy(GRAPHICS / "google-play" / f"feature-graphic-{graphics_lang}.png", images / "featureGraphic.png")
        shots = images / "phoneScreenshots"
        shots.mkdir(exist_ok=True)
        for i, png in enumerate(sorted((GRAPHICS / "google-play" / f"phone-{graphics_lang}").glob("*.png")), 1):
            shutil.copy(png, shots / f"{i}_{png.name}")


def ios() -> None:
    listing = blocks(STORE / "app-store" / "listing.md")
    base = ROOT / "iOS" / "fastlane"
    meta = base / "metadata"
    phone_file = meta / "review_information" / "phone_number.txt"
    phone = phone_file.read_text() if phone_file.exists() else None
    shutil.rmtree(meta, ignore_errors=True)
    shutil.rmtree(base / "screenshots", ignore_errors=True)
    for locale, section, names, graphics_lang in (
        ("en-US", "## English (U.S.)", ("Name", "Subtitle", "Promotional text", "Description", "Keywords"), "en"),
        ("it", "## Italian", ("Nome", "Sottotitolo", "Testo promozionale", "Descrizione", "Parole chiave"), "it"),
    ):
        s = listing[section]
        d = meta / locale
        write(d / "name.txt", pick(s, names[0]))
        write(d / "subtitle.txt", pick(s, names[1]))
        write(d / "promotional_text.txt", pick(s, names[2]))
        write(d / "description.txt", pick(s, names[3]))
        write(d / "keywords.txt", pick(s, names[4]))
        write(d / "marketing_url.txt", SITE)
        write(d / "support_url.txt", SUPPORT)
        write(d / "privacy_url.txt", PRIVACY)
        shots = base / "screenshots" / locale
        shots.mkdir(parents=True, exist_ok=True)
        for size in ("6.9", "6.5"):
            for png in sorted((GRAPHICS / "app-store" / f"{size}-{graphics_lang}").glob("*.png")):
                shutil.copy(png, shots / f"{size}_{png.name}")
    write(meta / "copyright.txt", "2026 Alessandro Craciun")
    write(meta / "primary_category.txt", "PRODUCTIVITY")
    write(meta / "secondary_category.txt", "UTILITIES")
    notes = (STORE / "app-store" / "ReviewNotes.md").read_text()
    write(meta / "review_information" / "notes.txt", re.search(r"```\n(.*?)\n```", notes, re.S).group(1))
    write(meta / "review_information" / "email_address.txt", SUPPORT_EMAIL)
    write(meta / "review_information" / "first_name.txt", "Alessandro")
    write(meta / "review_information" / "last_name.txt", "Craciun")
    write(meta / "review_information" / "demo_user.txt", "")
    write(meta / "review_information" / "demo_password.txt", "")
    # The phone number is required by App Review: review_information/phone_number.txt
    # is written by hand (the folder is not committed) and kept across runs.
    if phone is not None:
        write(meta / "review_information" / "phone_number.txt", phone)


if __name__ == "__main__":
    android()
    ios()
    print("fastlane metadata written")
