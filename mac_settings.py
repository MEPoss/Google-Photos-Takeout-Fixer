"""
La finestra Impostazioni su macOS, scritta in Swift (packaging/macos/settings).

Su Linux, o avviando da sorgente, non fa niente.
"""

import sys

_native = None
_observer = None


def available():
    return sys.platform == "darwin" and bool(getattr(sys, "frozen", False)) and _load() is not None


def _load():
    global _native
    if _native is None:
        import ctypes

        import objc
        from Foundation import NSBundle

        path = NSBundle.mainBundle().privateFrameworksPath() + "/libTakeoutSettings.dylib"
        try:
            ctypes.CDLL(path)
            _native = objc.lookUpClass("TakeoutSettings")
        except (OSError, objc.error):
            return None
    return _native


def start(menu_title):
    """Rimette l'icona scelta e dà alla voce di menu la scorciatoia ⌘ virgola.
    Da chiamare sul main thread."""
    global _observer
    import AppKit
    from PyObjCTools import AppHelper

    app = AppKit.NSApplication.sharedApplication()

    def add_shortcut():
        item = app.mainMenu().itemAtIndex_(0).submenu().itemWithTitle_(menu_title)
        if item is not None:
            item.setKeyEquivalent_(",")

    _load().applyIcon()
    add_shortcut()
    # pywebview ricrea il menu ogni volta che la finestra torna davanti: la scorciatoia va rimessa dopo.
    _observer = AppKit.NSNotificationCenter.defaultCenter().addObserverForName_object_queue_usingBlock_(
        AppKit.NSWindowDidBecomeKeyNotification, None, None, lambda _: AppHelper.callAfter(add_shortcut)
    )


def show():
    """Voce di menu: pywebview la chiama su un thread secondario."""
    from PyObjCTools import AppHelper

    AppHelper.callAfter(_load().show)


def connect(controller):
    """Collega gli interruttori degli aggiornamenti a Sparkle."""
    if available():
        _load().connect_(controller)


def set_update(version):
    """La versione da mostrare nella riga in cima, o None."""
    if available():
        _load().setAvailable_(version)
