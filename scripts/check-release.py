#!/usr/bin/env python3
"""Checks the store listing and website for mistakes that would hold up a release."""
import json, plistlib, re, sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
problems = []

def check(ok, message):
    if not ok:
        problems.append(message)

meta = (root / "MacAppStore/APP_STORE_METADATA.md").read_text()

def block(heading):
    return re.search(rf"## {re.escape(heading)}.*?```\n(.*?)\n```", meta, re.S).group(1)

def field(name):
    return re.search(rf"\*\*{name}\*\*[^`]*`([^`]+)`", meta).group(1)

promo = re.search(r"## Promotional Text.*?\n> (.*?)\n", meta, re.S).group(1)
for name, text, limit in [
    ("App name", field("App Name"), 30),
    ("Subtitle", field("Subtitle"), 30),
    ("Purchase description", field("Description"), 45),
    ("Promotional text", promo, 170),
    ("Keywords", block("Keywords"), 100),
    ("Description", block("Description"), 4000),
    ("Review notes", block("App Review Information"), 4000),
]:
    check(len(text) <= limit, f"{name} is {len(text)} characters, the limit is {limit}")

version = (root / "VERSION").read_text().strip()
project = (root / "SpiderMac.xcodeproj/project.pbxproj").read_text()
check(set(re.findall(r"MARKETING_VERSION = ([\d.]+);", project)) == {version}, f"VERSION is {version} but the Xcode project disagrees")
check(f"Version {version}" in meta, f"The listing has no notes for version {version}")

privacy = plistlib.loads((root / "MacAppStore/PrivacyInfo.xcprivacy").read_bytes())
check(privacy["NSPrivacyTracking"] is False, "The privacy manifest says the app tracks people")

docs = root / "docs"
for page in sorted(docs.glob("*.html")):
    html = page.read_text()
    for needed in ["<title>", 'name="description"', 'name="viewport"', 'rel="icon"', 'lang="en"', "<h1"]:
        check(needed in html, f"{page.name} has no {needed}")
    ids = set(re.findall(r'id="([^"]+)"', html))
    for link in re.findall(r'(?:href|src)="([^"]+)"', html):
        if re.match(r"https?:|mailto:|data:", link):
            continue
        target, _, anchor = link.partition("#")
        check(not target or (docs / target).exists(), f"{page.name} links to missing {target}")
        check(target or anchor in ids, f"{page.name} links to missing #{anchor}")
    for data in re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S):
        json.loads(data)

for problem in problems:
    print("error:", problem)
sys.exit(1 if problems else 0)
