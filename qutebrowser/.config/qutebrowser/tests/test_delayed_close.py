"""Real QtWebEngine integration test, run with system python3 (no pytest).

Creates a temporary browser profile and local page; never uses the live profile.
"""

from pathlib import Path
import os
import subprocess
import sys
import tempfile
import time
import traceback


def run_in_browser(page_path, result_path):
    from qutebrowser.qt.core import QTimer, QUrl
    from qutebrowser.qt import sip
    from qutebrowser.qt.widgets import QApplication
    from qutebrowser.config import config
    from qutebrowser.mainwindow import mainwindow, tabbedbrowser
    from qutebrowser.utils import objreg
    from qutebrowser.keyinput import keyutils

    browser = objreg.get("tabbed-browser", scope="window", window=0)
    manager = tabbedbrowser.TabbedBrowser._delayed_close_manager
    dispatcher = objreg.get("command-dispatcher", scope="window", window=0, from_command=True)
    page_url = QUrl.fromLocalFile(page_path)
    passed = []

    def check(label):
        passed.append(label)
        print("PASS:", label, flush=True)

    def loaded_tab(target=browser):
        tab = target.tabopen(page_url, background=False)
        done = []
        tab.load_finished.connect(done.append)
        yield lambda: bool(done)
        assert done[-1], "Local test page failed to load"
        return tab

    def js(tab, code):
        results = []
        tab.run_js_async(code, results.append, world=0)
        yield lambda: bool(results)
        return results[0]

    def tests():
        config.instance.set_obj("tabs.last_close", "ignore")
        config.instance.set_obj("url.start_pages", ["about:blank"])
        manager.configure(60, 3)
        assert config.key_instance.get_bindings_for("normal")[keyutils.KeySequence.parse("d")] == "tab-close"
        assert config.key_instance.get_bindings_for("normal")[keyutils.KeySequence.parse("u")] == "undo"
        tab = yield from loaded_tab()
        token = yield from js(tab, "window.marker = Math.random(); document.querySelector('input').value = 'unsaved'; window.marker")
        idx = browser.widget.indexOf(tab)
        original_count = browser.widget.count()
        dispatcher.tab_close()
        assert browser.widget.indexOf(tab) == -1
        assert browser.widget.count() == original_count - 1
        assert tab.pending_removal and tab.audio.is_muted()
        assert not sip.isdeleted(tab)
        dispatcher.undo()
        assert browser.widget.currentWidget() is tab
        assert browser.widget.indexOf(tab) == idx
        assert not tab.pending_removal and not tab.audio.is_muted()
        assert (yield from js(tab, "[window.marker, document.querySelector('input').value]")) == [token, "unsaved"]
        check("d/u retain the actual page, JavaScript state, form value and position")

        tab.audio.set_muted(True, override=True)
        dispatcher.tab_close()
        dispatcher.undo()
        assert tab.audio.is_muted() and tab.audio._overridden
        check("previously muted tabs remain muted on undo")

        # A background navigation must not let content.mute unmute a held tab.
        tab.audio.set_muted(False, override=False)
        dispatcher.tab_close()
        tab.audio._on_url_changed(page_url)
        assert tab.audio.is_muted()
        # Config reload must reuse the existing manager and live tab.
        configfiles = __import__("qutebrowser.config.configfiles", fromlist=["read_config_py"])
        configfiles.read_config_py(str(Path(__file__).resolve().parents[1] / "config.py"))
        yield lambda: True
        assert tabbedbrowser.TabbedBrowser._delayed_close_manager is manager
        dispatcher.undo()
        assert browser.widget.currentWidget() is tab
        assert not tab.audio.is_muted() and not tab.audio._overridden
        check("config reload is idempotent; hidden navigation stays muted")

        manager.configure(0.15, 3)
        dispatcher.tab_close()
        yield lambda: sip.isdeleted(tab)
        assert not manager.held
        dispatcher.undo()
        replacement = browser.widget.currentWidget()
        assert replacement is not tab
        yield lambda: replacement.title() == "Delayed close test"
        assert (yield from js(replacement, "typeof window.marker")) == "undefined"
        check("expiry destroys the page and falls back to ordinary undo")

        manager.configure(60, 3)
        tabs = []
        for _ in range(4):
            item = yield from loaded_tab()
            tabs.append(item)
            browser.close_tab(item)
        yield lambda: sip.isdeleted(tabs[0])
        assert len(manager.held) == 3
        assert all(not sip.isdeleted(item) for item in tabs[1:])
        dispatcher.undo(depth=2)
        assert browser.widget.currentWidget() is tabs[2]
        dispatcher.undo()
        assert browser.widget.currentWidget() is tabs[3]
        dispatcher.undo()
        assert browser.widget.currentWidget() is tabs[1]
        dispatcher.undo()
        assert browser.widget.currentWidget() not in tabs
        check("global limit evicts oldest; depth and ordinary undo retain ordering")

        # One grouped entry with both live and expired members (:tab-only).
        manager.configure(60, 1)
        group = []
        for _ in range(2):
            group.append((yield from loaded_tab()))
        for i, item in enumerate(group):
            browser.close_tab(item, new_undo=i == 0)
        yield lambda: sip.isdeleted(group[0])
        before = browser.widget.count()
        dispatcher.undo()
        assert browser.widget.count() == before + 2
        assert browser.widget.indexOf(group[1]) >= 0
        assert not manager.held
        check("grouped undo restores a mixture of live and expired tabs")

        manager.configure(60, 3)
        pinned = yield from loaded_tab()
        pinned.set_pinned(True)
        dispatcher.tab_close(force=True)
        dispatcher.undo()
        assert browser.widget.currentWidget() is pinned and pinned.data.pinned
        pinned.set_pinned(False)
        check("pinned tabs retain their pinned state")

        manager.configure(0, 3)
        for item in list(browser.widgets()):
            if item is not pinned:
                browser.close_tab(item)
        manager.configure(60, 3)
        config.instance.set_obj("tabs.last_close", "blank")
        browser.close_tab(pinned)
        placeholder = browser.widget.currentWidget()
        yield lambda: placeholder.url() == QUrl("about:blank") and len(placeholder.history) == 1
        dispatcher.undo()
        assert browser.widget.count() == 1
        assert browser.widget.currentWidget() is pinned
        yield lambda: sip.isdeleted(placeholder)
        config.instance.set_obj("tabs.last_close", "ignore")
        dispatcher.tab_close()
        assert browser.widget.currentWidget() is pinned and not manager.held
        config.instance.set_obj("tabs.last_close", "blank")
        check("last-tab blank placeholder and ignore behavior are preserved")

        # Undo history resizing must also release tabs which become unreachable.
        browser.close_tab(pinned)
        config.instance.set_obj("tabs.undo_stack_size", 0)
        yield lambda: sip.isdeleted(pinned)
        assert not manager.held and not browser.undo_stack
        config.instance.set_obj("tabs.undo_stack_size", 100)
        check("clearing the undo stack releases retained pages")

        first = yield from loaded_tab()
        browser.close_tab(first)
        second_window = mainwindow.MainWindow(private=True)
        other = second_window.tabbed_browser
        second = yield from loaded_tab(other)
        other.close_tab(second)
        manager.configure(60, 1)
        yield lambda: sip.isdeleted(first)
        assert len(manager.held) == 1
        other.undo()
        assert other.widget.currentWidget() is second
        assert other.is_private
        other.close_tab(second)
        other.shutdown()
        yield lambda: sip.isdeleted(second)
        assert not manager.held
        second_window.close()
        check("limit spans windows; private undo and window cleanup work")

        final = yield from loaded_tab()
        browser.close_tab(final)
        manager.configure(60, 0)
        yield lambda: sip.isdeleted(final)
        assert not manager.held
        check("setting max_tabs=0 disables retention and frees held tabs")

    steps = tests()
    pending = None
    deadline = 0
    timer = QTimer()

    def tick():
        nonlocal pending, deadline
        try:
            if pending is not None and not pending():
                if time.monotonic() > deadline:
                    raise TimeoutError("Waiting after: " + str(passed[-1:]))
                return
            pending = next(steps)
            deadline = time.monotonic() + 15
        except StopIteration:
            timer.stop()
            Path(result_path).write_text("PASS\n" + "\n".join(passed))
            QApplication.instance().quit()
        except Exception:
            timer.stop()
            error = traceback.format_exc()
            print(error, flush=True)
            Path(result_path).write_text("FAIL\n" + error)
            QApplication.instance().quit()

    timer.timeout.connect(tick)
    timer.start(20)
    # Keep the Qt timer and generator alive for the duration of the run.
    browser._delayed_close_test_timer = timer


def main():
    module_dir = Path(__file__).resolve().parents[1]
    late_install = "--late" in sys.argv[1:]
    with tempfile.TemporaryDirectory(prefix="qute-delayed-close-test-") as tmp:
        root = Path(tmp)
        page = root / "page.html"
        page.write_text("<title>Delayed close test</title><input><p>Local test page</p>")
        result = root / "result.txt"
        test_config = root / "config.py"
        load_config = ("config.load_autoconfig()\n" if late_install else
                       f"config.source({str(module_dir / 'config.py')!r})\n")
        late_config = (
            "    from qutebrowser.config import configfiles\n"
            f"    configfiles.read_config_py({str(module_dir / 'config.py')!r})\n"
            if late_install else ""
        )
        test_config.write_text(
            "import sys\n"
            f"sys.path.insert(0, {str(module_dir)!r})\n"
            + load_config +
            "c.url.start_pages = ['about:blank']\n"
            "c.url.default_page = 'about:blank'\n"
            "c.auto_save.session = False\n"
            "c.content.blocking.enabled = False\n"
            "c.qt.args = ['disable-gpu', 'no-sandbox']\n"
            f"sys.path.insert(0, {str(Path(__file__).resolve().parent)!r})\n"
            "from test_delayed_close import run_in_browser\n"
            "from qutebrowser.qt.core import QTimer\n"
            "from qutebrowser import app\n"
            "original_init = app.init\n"
            "def test_init(*, args):\n"
            "    original_init(args=args)\n"
            + late_config +
            f"    QTimer.singleShot(500, lambda: run_in_browser({str(page)!r}, {str(result)!r}))\n"
            "app.init = test_init\n"
        )
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen",
                   PYTHONDONTWRITEBYTECODE="1")
        print("Test profile:", root, flush=True)
        process = subprocess.run(
            ["qutebrowser", "--basedir", str(root / "profile"),
             "--config-py", str(test_config), "--no-err-windows", "about:blank"],
            env=env, timeout=60,
        )
        if process.returncode or not result.exists() or not result.read_text().startswith("PASS\n"):
            if result.exists():
                print(result.read_text())
            return 1
        print("All integration checks passed.")
        return 0


if __name__ == "__main__":
    sys.exit(main())
