#!/usr/bin/env python3
"""Checks that the built app carries the drawer icon chosen on 23.12.2026.

Usage after a build:  scripts/pruefe-app-icon.py <path to CarbStock.app>
Source: App/Resources/AppIcon.icon is flat (no glass, gloss, shadow), no old placeholder beside it. Result: Info.plist
names AppIcon and the compiled catalog holds every layer including its dark and tinted variant. Exit 0 = all good.
"""
import json
import plistlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "App/Resources/AppIcon.icon"
PLACEHOLDER = ROOT / "App/Resources/Assets.xcassets/AppIcon.appiconset"
LAYERS = ["gels", "drawer", "handle"]


def main(app):
    findings = []
    spec = json.loads((SOURCE / "icon.json").read_text()) if SOURCE.is_dir() else {"groups": []}
    if not spec["groups"] or any(g.get("specular") or g["shadow"]["kind"] != "none" or any(l["glass"] for l in g["layers"])
                                 for g in spec["groups"]):
        findings.append("App/Resources/AppIcon.icon is missing or not flat")
    if PLACEHOLDER.exists():
        findings.append("placeholder AppIcon.appiconset is still there")
    info = plistlib.loads((app / "Info.plist").read_bytes())
    name = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get("CFBundleIconName")
    if name != "AppIcon":
        findings.append(f"Info.plist: CFBundleIconName is {name!r}")
    catalog = json.loads(subprocess.run(["xcrun", "assetutil", "--info", str(app / "Assets.car")],
                                        check=True, capture_output=True, text=True).stdout)
    names = [str(e.get(key, "")) for e in catalog for key in ("Name", "RenditionName")]
    for layer in LAYERS:
        for variant in (layer, f"{layer}-dark", f"{layer}-tinted"):
            if not any(variant in n for n in names):
                findings.append(f"catalog lacks the layer {variant}")
    for finding in findings:
        print("MISSING:", finding)
    print(f"{len(findings)} finding(s).")
    return 1 if findings else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    sys.exit(main(Path(sys.argv[1])))
