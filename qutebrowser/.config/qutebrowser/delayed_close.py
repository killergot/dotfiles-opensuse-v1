# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep recently closed qutebrowser tabs alive for a short undo grace period.

Uses private qutebrowser APIs, tested with 3.7.0 / QtWebEngine. Portions of the
close/undo flow follow qutebrowser's GPL-3.0-or-later tabbedbrowser.py.
"""

import math
import time

from qutebrowser.qt.core import QTimer, QUrl


def install(*, seconds=60, max_tabs=3):
    """Install once Qt exists; safe to call again on :config-source.

    max_tabs is shared by all windows. Zero for either option disables keeping
    tabs alive. New settings also apply to tabs already being retained.
    """
    if (isinstance(seconds, bool) or not isinstance(seconds, (int, float))
            or not math.isfinite(seconds) or not 0 <= seconds <= 2147483):
        raise ValueError("delayed_close.seconds must be between 0 and 2147483")
    if isinstance(max_tabs, bool) or not isinstance(max_tabs, int) or max_tabs < 0:
        raise ValueError("delayed_close.max_tabs must be a nonnegative integer")
    from qutebrowser import app
    from qutebrowser.misc import objects

    # At initial config load even QApplication does not exist yet, so a timer
    # cannot be used. app is already imported and survives config's sys.modules
    # cleanup. Restore the one-shot startup wrapper as soon as it is called.
    if objects.qapp is None:
        original_init = app.init

        def initialize(*, args):
            app.init = original_init
            _install(seconds, max_tabs)
            original_init(args=args)

        app.init = initialize
    else:
        _install(seconds, max_tabs)


def _install(seconds, max_tabs):
    from qutebrowser.mainwindow import tabbedbrowser

    cls = tabbedbrowser.TabbedBrowser
    manager = getattr(cls, "_delayed_close_manager", None)
    if manager is None:
        manager = _Manager(tabbedbrowser)
        cls._delayed_close_manager = manager

        def remove(browser, tab, **kwargs):
            return manager.remove(browser, tab, **kwargs)

        def undo(browser, depth=1):
            return manager.undo(browser, depth)

        def update_stack_size(browser):
            manager.original_update_stack_size(browser)
            manager.prune(browser)

        cls._remove_tab = remove
        cls.undo = undo
        cls._update_stack_size = update_stack_size
    manager.configure(seconds, max_tabs)


class _HeldTab:
    def __init__(self, browser, tab, entry):
        self.browser = browser
        self.tab = tab
        self.entry = entry
        self.closed_at = time.monotonic()
        self.muted = tab.audio.is_muted()
        self.mute_override = tab.audio._overridden
        self.timer = QTimer(browser)
        self.timer.setSingleShot(True)


class _Manager:
    def __init__(self, module):
        self.module = module
        cls = module.TabbedBrowser
        self.original_remove = cls._remove_tab
        self.original_undo = cls.undo
        self.original_update_stack_size = cls._update_stack_size
        self.held = {}  # insertion-ordered, keyed by undo entry identity
        self.seconds = 60
        self.max_tabs = 3

    def configure(self, seconds, max_tabs):
        self.seconds = seconds
        self.max_tabs = max_tabs
        for key, held in list(self.held.items()):
            remaining = seconds - (time.monotonic() - held.closed_at)
            if remaining <= 0 or max_tabs == 0:
                self.dispose(key)
            else:
                held.timer.start(max(1, math.ceil(remaining * 1000)))
        self.trim()

    def take(self, key):
        held = self.held.pop(key)
        held.timer.stop()
        held.timer.deleteLater()
        return held

    def dispose(self, key):
        held = self.take(key)
        held.tab.private_api.shutdown()
        held.tab.deleteLater()

    def trim(self):
        while len(self.held) > self.max_tabs:
            self.dispose(next(iter(self.held)))

    def prune(self, browser):
        entries = {id(entry) for group in browser.undo_stack for entry in group}
        for key, held in list(self.held.items()):
            if held.browser is browser and key not in entries:
                self.dispose(key)

    def flush(self, browser):
        for key, held in list(self.held.items()):
            if held.browser is browser:
                self.dispose(key)

    def remove(self, browser, tab, *, add_undo=True, new_undo=True, crashed=False):
        from qutebrowser.browser import browsertab
        from qutebrowser.config import config
        from qutebrowser.misc import objects
        from qutebrowser.utils import usertypes

        if (not self.seconds or not self.max_tabs or not add_undo or crashed
                or browser.is_shutting_down
                or config.val.tabs.undo_stack_size == 0
                or objects.backend != usertypes.Backend.QtWebEngine
                or not tab.url().isValid() or tab.url().isEmpty()):
            result = self.original_remove(
                browser, tab, add_undo=add_undo, new_undo=new_undo, crashed=crashed)
            self.prune(browser)
            return result

        idx = browser.widget.indexOf(tab)
        if idx == -1:
            raise self.module.TabDeletedError("Tab is not in the tab bar")
        try:
            history = tab.history.private_api.serialize()
        except browsertab.WebTabError:
            return self.original_remove(
                browser, tab, add_undo=add_undo, new_undo=new_undo, crashed=crashed)

        entry = self.module._UndoEntry(
            url=tab.url(), history=history, index=idx, pinned=tab.data.pinned)
        held = _HeldTab(browser, tab, entry)
        key = id(entry)
        held.timer.timeout.connect(lambda: self.dispose(key))
        if not getattr(browser, "_delayed_close_cleanup", False):
            # Also covers shutdown callbacks connected before module installation.
            browser.shutting_down.connect(lambda: self.flush(browser))
            browser._delayed_close_cleanup = True
        if new_undo or not browser.undo_stack:
            browser.undo_stack.append([entry])
        else:
            browser.undo_stack[-1].append(entry)
        self.held[key] = held

        tab.action.exit_fullscreen()
        tab.audio.set_muted(True, override=True)
        if tab is browser._now_focused:
            browser._now_focused = None
        # Exclude the hidden tab from qutebrowser's tab focus history too.
        tab.pending_removal = True
        browser.widget.removeTab(idx)
        tab.hide()
        held.timer.start(max(1, math.ceil(self.seconds * 1000)))
        self.prune(browser)
        self.trim()

    def undo(self, browser, depth):
        from qutebrowser.config import config

        entries = browser.undo_stack[-depth]
        if not any(id(entry) in self.held for entry in entries):
            return self.original_undo(browser, depth)

        # Match upstream's replacement of an unused last-close placeholder.
        placeholder = None
        last_close = config.val.tabs.last_close
        if (browser.widget.count() == 1
                and last_close in {"blank", "startpage", "default-page"}):
            tab = browser.widget.widget(0)
            urls = {
                "blank": QUrl("about:blank"),
                "startpage": config.val.url.start_pages[0],
                "default-page": config.val.url.default_page,
            }
            if (len(tab.history) == 1 and tab.url().toString().rstrip("/")
                    == urls[last_close].toString().rstrip("/")):
                placeholder = tab

        del browser.undo_stack[-depth]
        for entry in reversed(entries):
            if id(entry) in self.held:
                held = self.take(id(entry))
                tab = held.tab
                tab.pending_removal = False
                browser.widget.insertTab(entry.index, tab, tab.title())
                browser.widget.update_tab_favicon(tab)
                tab.audio.set_muted(held.muted, override=held.mute_override)
                browser.widget.setCurrentWidget(tab)
                tab.setFocus()
                # Insert first so removing the placeholder cannot close the window.
                if placeholder is not None:
                    self.original_remove(browser, placeholder, add_undo=False)
                    placeholder = None
            else:
                if placeholder is not None:
                    tab = placeholder
                    placeholder = None
                else:
                    tab = browser.tabopen(background=False, idx=entry.index)
                tab.history.private_api.deserialize(entry.history)
                tab.set_pinned(entry.pinned)
                tab.setFocus()
        self.prune(browser)
