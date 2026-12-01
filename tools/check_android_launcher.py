#!/usr/bin/env python3
"""Verify the installed game's launcher orientation from apkanalyzer manifest print."""
import sys
from xml.etree import ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"

def verify(root):
    app = root.find("application")
    if app is None:
        raise ValueError("missing application")
    activities = {a.get(ANDROID + "name"): a for a in app.findall("activity")}
    found = 0
    for node in list(app.findall("activity")) + list(app.findall("activity-alias")):
        for intent in node.findall("intent-filter"):
            actions = {a.get(ANDROID + "name") for a in intent.findall("action")}
            cats = {c.get(ANDROID + "name") for c in intent.findall("category")}
            if "android.intent.action.MAIN" not in actions or "android.intent.category.LAUNCHER" not in cats:
                continue
            found += 1
            target = activities.get(node.get(ANDROID + "targetActivity")) if node.tag == "activity-alias" else node
            orientation = target.get(ANDROID + "screenOrientation") if target is not None else None
            try:
                numeric = int(orientation or "", 0)
            except ValueError:
                numeric = None
            if orientation != "landscape" and numeric != 0:
                raise ValueError(f"launcher {node.get(ANDROID + 'name')}: expected landscape, got {orientation!r}")
    if not found:
        raise ValueError("no MAIN/LAUNCHER activity")

if __name__ == "__main__":
    verify(ET.parse(sys.argv[1]).getroot())
    print("ANDROID_LANDSCAPE_LAUNCHER_OK")
