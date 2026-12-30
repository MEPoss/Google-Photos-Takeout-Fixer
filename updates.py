"""
Aggiornamenti su macOS, con Sparkle: legge l'annuncio allegato all'ultima
release su GitHub e accetta solo versioni firmate con la nostra chiave.

Su Linux, o avviando da sorgente, non fa niente.
"""

import sys

import mac_settings

_busy = lambda: False
_controller = None
_delegate = None

TEXTS = {
    "it": {
        "settings": "Impostazioni…",
        "menu": "Cerca aggiornamenti…",
        "wait_title": "L'aggiornamento parte a fine elaborazione",
        "wait_body": "Puoi lasciare lavorare l'app: ti chiede lei quando riavviare.",
        "title": "Elaborazione finita. Riavviare per aggiornare?",
        "body": "Il riepilogo a schermo si chiude con il riavvio. I file già elaborati restano dove sono.",
        "now": "Riavvia ora",
        "later": "Alla chiusura",
    },
    "en": {
        "settings": "Settings…",
        "menu": "Check for Updates…",
        "wait_title": "The update will start when processing finishes",
        "wait_body": "You can leave the app working: it will ask you when to relaunch.",
        "title": "Processing finished. Relaunch to update?",
        "body": "The on-screen summary closes when the app relaunches. Processed files stay where they are.",
        "now": "Relaunch Now",
        "later": "When I Quit",
    },
}


def available():
    """Vero solo nell'app costruita con packaging/macos/build.sh."""
    if sys.platform != "darwin" or not getattr(sys, "frozen", False):
        return False
    from Foundation import NSBundle

    return NSBundle.mainBundle().objectForInfoDictionaryKey_("SUFeedURL") is not None


def text(key):
    from Foundation import NSLocale

    languages = NSLocale.preferredLanguages()
    italian = bool(languages) and languages[0].lower().startswith("it")
    return TEXTS["it" if italian else "en"][key]


def start(busy):
    """Avvia Sparkle. `busy` dice se c'è un'elaborazione in corso.
    Da chiamare sul main thread."""
    global _busy, _controller, _delegate
    if _controller is not None:
        return
    _busy = busy

    import objc
    from Foundation import NSBundle

    path = NSBundle.mainBundle().privateFrameworksPath() + "/Sparkle.framework"
    objc.loadBundle("Sparkle", {}, bundle_path=path)
    _delegate = _make_delegate(objc)
    _controller = objc.lookUpClass(
        "SPUStandardUpdaterController"
    ).alloc().initWithStartingUpdater_updaterDelegate_userDriverDelegate_(True, _delegate, None)
    mac_settings.connect(_controller)


def check():
    """Voce di menu: pywebview la chiama su un thread secondario."""
    from PyObjCTools import AppHelper

    AppHelper.callAfter(lambda: _controller and _controller.checkForUpdates_(None))


def _make_delegate(objc):
    import AppKit
    from PyObjCTools import AppHelper

    # Senza questa descrizione Python non saprebbe chiamare il blocco di Sparkle.
    objc.registerMetaDataForSelector(
        b"NSObject",
        b"updater:shouldPostponeRelaunchForUpdate:untilInvokingBlock:",
        {
            "retval": {"type": objc._C_NSBOOL},
            "arguments": {
                4: {"callable": {"retval": {"type": b"v"}, "arguments": {0: {"type": b"^v"}}}},
            },
        },
    )

    class TakeoutFixerUpdaterDelegate(
        AppKit.NSObject, protocols=[objc.protocolNamed("SPUUpdaterDelegate")]
    ):
        def updater_didFindValidUpdate_(self, updater, item):
            mac_settings.set_update(item.displayVersionString())

        def updaterDidNotFindUpdate_(self, updater):
            mac_settings.set_update(None)

        def updater_shouldPostponeRelaunchForUpdate_untilInvokingBlock_(self, updater, item, relaunch):
            """Mai chiudere l'app a metà di un'elaborazione."""
            if not _busy():
                return False

            def explain():
                # La finestra di Sparkle resterebbe aperta con un pulsante che non reagisce.
                for window in AppKit.NSApplication.sharedApplication().windows():
                    controller = window.windowController()
                    if controller is not None and controller.className() == "SUStatusController":
                        window.orderOut_(None)
                alert = AppKit.NSAlert.alloc().init()
                alert.setMessageText_(text("wait_title"))
                alert.setInformativeText_(text("wait_body"))
                alert.runModal()
                wait()

            def wait():
                if _busy():
                    AppHelper.callLater(1, wait)
                    return
                alert = AppKit.NSAlert.alloc().init()
                alert.setMessageText_(text("title"))
                alert.setInformativeText_(text("body"))
                alert.addButtonWithTitle_(text("now"))
                alert.addButtonWithTitle_(text("later"))
                # "Alla chiusura": Sparkle installa da solo quando si esce dall'app.
                if alert.runModal() == AppKit.NSAlertFirstButtonReturn:
                    relaunch()

            AppHelper.callLater(0, explain)
            return True

    return TakeoutFixerUpdaterDelegate.alloc().init()
