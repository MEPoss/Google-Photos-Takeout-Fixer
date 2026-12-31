"""
Build standalone .app bundle with py2app.

Uso: packaging/macos/build.sh, che dopo py2app aggiunge Sparkle e crea il DMG.
"""

import os

from setuptools import setup

APP = ["launcher.py"]
VERSION = "1.4.1"


def collect_tree(src_root):
    """Restituisce una lista di tuple (dest_dir, [file...]) per py2app data_files,
    preservando la struttura di cartelle relativa a src_root."""
    entries = []
    for dirpath, _dirnames, filenames in os.walk(src_root):
        if not filenames:
            continue
        rel_dir = os.path.relpath(dirpath, os.path.dirname(src_root))
        files = [os.path.join(dirpath, f) for f in filenames]
        entries.append((rel_dir, files))
    return entries


DATA_FILES = collect_tree("templates") + collect_tree("vendor")

OPTIONS = {
    "argv_emulation": False,
    "packages": [
        "flask", "jinja2", "werkzeug", "markupsafe", "click", "itsdangerous", "blinker",
        "timezonefinder", "timezonefinder_data", "tzdata", "numpy", "h3", "cffi",
    ],
    "includes": ["webview", "objc", "Foundation", "AppKit", "WebKit", "Quartz", "PyObjCTools", "core", "app", "updates", "mac_settings"],
    "iconfile": "AppIcon.icns",
    "plist": {
        "CFBundleName": "Google Photos Takeout Fixer",
        "CFBundleDisplayName": "Google Photos Takeout Fixer",
        "CFBundleIdentifier": "com.ugopossenti.googlephotostakeoutfixer",
        "CFBundleVersion": VERSION,
        "CFBundleShortVersionString": VERSION,
        "LSMinimumSystemVersion": "12.0",
        "NSHighResolutionCapable": True,
        # Le finestre di Sparkle seguono le lingue dichiarate qui.
        "CFBundleDevelopmentRegion": "en",
        "CFBundleLocalizations": ["en", "it"],
        "SUFeedURL": "https://github.com/MEPoss/Google-Photos-Takeout-Fixer/releases/latest/download/appcast.xml",
        "SUPublicEDKey": "9TmZix57c22sHMTlkU2xa4VOW+asxfFhnUs3SM4X2P4=",
        "SUEnableAutomaticChecks": True,
        "SUAllowsAutomaticUpdates": True,
        "SUVerifyUpdateBeforeExtraction": True,
    },
}

setup(
    app=APP,
    data_files=DATA_FILES,
    options={"py2app": OPTIONS},
    setup_requires=["py2app"],
)
