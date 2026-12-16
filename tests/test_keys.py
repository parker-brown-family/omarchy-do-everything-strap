"""The strap window driven by real key presses, on a private X display.

Nothing reaches the desktop this runs from: Xvfb holds the window, and every
program the window can start is a stand-in that writes to a log.
"""
import json, os, random, shutil, subprocess, sys, tempfile, time, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OMARCHY = os.environ.get("OMARCHY_PATH") or "/usr/share/omarchy"
SHELL = """
import Quickshell
import Quickshell.Io
import QtQuick
import "plugin" as Plugin
ShellRoot {
  Plugin.Service { id: svc; Component.onCompleted: shown = true }
  IpcHandler {
    target: "probe"
    function state(): string {
      var w = svc.window
      return JSON.stringify({ shown: svc.shown, focused: w.focused, at: w.at, item: w.item ? w.item.id : "", step: w.step ? w.step.id : "",
        file: w.files.length ? w.files[w.fileAt].art.label : "", help: w.helpOpen, query: w.helpQuery, top: w.helpFound.length ? w.helpFound[w.helpPick].says : "", hits: w.helpFound.length, said: w.said, ini: w.ini.name, shows: w.items.map(function(i) { return i.id }).join(" "), find: w.findOpen, typed: w.finder.query, hit: w.finder.hit ? w.finder.hit.id : "", found: w.finder.found.map(function(h) { return h.id }).join(" "), counts: svc.openCount + " open, " + svc.waitingCount + " yours, " + svc.laterCount + " later", zoom: svc.zoom, cards: svc.items.length, load: svc.loadError, stamp: svc.lastStamp, text: svc.lastText.length, hand: w.dragging, tag: w.dragging ? [w.tag.head, w.tag.title].concat(w.tag.lines.map(function(l) { return l[1] })).join(" | ") : "", trouble: svc.actionError })
    }
  }
}
"""


def art(label, **kw):
    return {"label": label, "kind": "file", "path": f"/tmp/{label}", **kw}


def card(id, status="open", steps=(), artifacts=()):
    return {"id": id, "title": f"Card {id}", "why": "w", "done_when": "d", "status": status, "by": "test",
            "project": "", "created": "x", "updated": "x", "artifacts": list(artifacts), "steps": list(steps), "next": len(steps) + 1}


def step(id, status="open", artifacts=()):
    return {"id": id, "title": f"Step {id}", "why": "w", "done_when": "d", "status": status, "by": "test",
            "created": "x", "updated": "x", "artifacts": list(artifacts)}


STORE = [
    card("s1", steps=[step("s1.1", "done"), step("s1.2", artifacts=[art("two")]), step("s1.3")], artifacts=[art("one")]),
    card("s2", "waiting", artifacts=[art("plain"), art("main", primary=True)]),
    card("s3"),
    card("s4", "waiting"),
]


@unittest.skipUnless(all(map(shutil.which, ("Xvfb", "quickshell", "xdotool"))) and Path(OMARCHY, "shell/Commons").exists(),
                     "needs Xvfb, quickshell, xdotool and the Omarchy shell")
class KeysTest(unittest.TestCase):
    ui = '{"zoom": 1}'

    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)
        sh, fake = self.dir / "shell", self.dir / "bin"
        (sh / "plugin").mkdir(parents=True); fake.mkdir(); (self.dir / "rt").mkdir(mode=0o700)
        for d in ("Commons", "Ui"):
            (sh / d).symlink_to(f"{OMARCHY}/shell/{d}")
        for f in ("Service.qml", "StrapWindow.qml", "StrapKeys.qml", "KeyHelp.qml", "StrapFind.qml", "strap.desktop"):
            shutil.copy(REPO / f, sh / "plugin")
        shutil.copytree(REPO / "bin", sh / "plugin/bin")
        # The agent opener is a stand-in too: a real one would start a real agent.
        (sh / "plugin/bin/strap-ask").unlink()
        self.log = self.dir / "actions.log"; self.log.touch()
        for b, at in [(n, fake) for n in ("xdg-open", "wl-copy", "notify-send", "gio", "uwsm-app", "ripdrag", "terminal-delight")] + [
                ("strap-ask", sh / "plugin/bin"), ("strap-open", sh / "plugin/bin"), ("strap-drag", sh / "plugin/bin")]:
            (at / b).unlink(missing_ok=True)
            (at / b).write_text(f'#!/bin/sh\necho "{b} $*" >>"{self.log}"\n'); (at / b).chmod(0o755)
        # It keeps the code each press came with to one side, so the log says what was asked for.
        self.codes = self.dir / "codes"
        (sh / "plugin/bin/strap-ask").write_text(f'#!/bin/sh\n[ "$1" = --press ] && echo "$2" >>"{self.codes}" && shift 2\necho "strap-ask $*" >>"{self.log}"\n')
        (sh / "shell.qml").write_text(SHELL)
        self.store = self.dir / "strap.json"
        self.store.write_text(json.dumps({"version": 1, "next": 9, "items": STORE}))
        (self.dir / "strap-ui.json").write_text(self.ui)
        env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
        # A high number of our own: never the desktop's display, and tests run
        # side by side do not race for the same low one.
        for _ in range(5):
            display = random.randint(2000, 30000)
            x = subprocess.Popen(["Xvfb", f":{display}", "-screen", "0", "1040x660x24"], stderr=subprocess.DEVNULL)
            self.addCleanup(x.wait); self.addCleanup(x.terminate)
            end = time.time() + 20
            while x.poll() is None and time.time() < end and not Path(f"/tmp/.X11-unix/X{display}").exists():
                time.sleep(0.05)
            if x.poll() is None:
                break
        else:
            self.fail("no private X display would start")
        self.env = dict(env, DISPLAY=f":{display}", HOME=str(self.dir), XDG_CACHE_HOME=str(self.dir / "cache"), XDG_RUNTIME_DIR=str(self.dir / "rt"),
                        STRAP_FILE=str(self.store), QT_QPA_PLATFORM="xcb", __GLX_VENDOR_LIBRARY_NAME="mesa", PATH=f"{fake}:{env['PATH']}")
        self.qslog = open(self.dir / "qs.log", "w+"); self.addCleanup(self.qslog.close)
        q = subprocess.Popen(["quickshell", "-p", str(sh)], env=self.env, stdout=self.qslog, stderr=self.qslog)
        self.addCleanup(q.wait); self.addCleanup(q.terminate)
        self.until(lambda: self.state() and self.state()["item"] == "s1", 20)
        def focused():
            self.x("search", "--name", "Do Everything Strap", "windowfocus")
            time.sleep(0.2)
            return self.state()["focused"]
        self.until(focused, 20)

    def x(self, *a):
        return subprocess.run(["xdotool", *a], env=self.env, capture_output=True, text=True)

    def state(self):
        r = subprocess.run(["quickshell", "ipc", "-p", str(self.dir / "shell"), "call", "probe", "state"],
                           env=self.env, capture_output=True, text=True)
        return json.loads(r.stdout) if r.stdout.startswith("{") else None

    def until(self, ok, limit=6):
        end = time.time() + limit
        while time.time() < end:
            if ok():
                return
            time.sleep(0.1)
        self.fail(f"still not so after {limit} s; state {self.state()}\n" + (self.dir / "qs.log").read_text()[-2000:])

    def press(self, *keys):
        for k in keys:
            self.x("key", k); time.sleep(0.08)
        time.sleep(0.15)
        return self.state()

    def status(self, id):
        for it in json.loads(self.store.read_text())["items"]:
            for t in [it, *it["steps"]]:
                if t["id"] == id:
                    return t["status"]

    def lit(self, s):
        return {"inis": s["ini"], "belt": s["item"], "steps": s["step"], "files": s["file"]}[s["at"]]

    def test_left_and_right_move_the_belt_and_stop_at_the_ends(self):
        self.assertEqual(self.lit(self.press("Right")), "s2")
        self.assertEqual(self.lit(self.press("Left", "Left")), "s1")
        self.assertEqual(self.lit(self.press("End", "Right")), "s4")
        self.assertEqual(self.lit(self.press("3")), "s3")

    def test_left_and_right_in_the_steps_move_the_step_and_shift_moves_the_card(self):
        # Down lands on the first step still open, not on the ticked one.
        self.assertEqual(self.lit(self.press("Down")), "s1.2")
        self.assertEqual([self.lit(self.press("Right")) for _ in range(2)], ["s1.3", "s1.3"])
        self.assertEqual([self.lit(self.press("Left")) for _ in range(3)], ["s1.2", "s1.1", "s1.1"])
        self.assertEqual(self.lit(self.press("shift+Right")), "s2")

    def test_down_goes_section_by_section_then_file_by_file_and_up_comes_back(self):
        self.assertEqual([self.lit(self.press("Down")) for _ in range(4)], ["s1.2", "one", "two", "two"])
        self.assertEqual([self.lit(self.press("Up")) for _ in range(3)], ["one", "s1.2", "s1"])

    def test_left_and_right_in_the_files_change_the_step_and_stay_in_the_files(self):
        self.press("Down", "Down", "Down")
        s = self.press("Right")
        self.assertEqual((s["at"], s["step"], s["file"]), ("files", "s1.3", "one"))
        s = self.press("Left")
        self.assertEqual((s["at"], s["step"]), ("files", "s1.2"))
        # A card without steps: its files have no row to move along but the belt.
        self.assertEqual(self.lit(self.press("2", "Down", "Right")), "s3")

    def test_tab_jumps_between_the_sections(self):
        self.assertEqual([self.lit(self.press("Tab")) for _ in range(3)], ["s1.2", "one", "s1"])
        self.assertEqual(self.lit(self.press("shift+Tab", "Down")), "two")

    def test_space_works_through_the_steps_then_closes_the_card_and_moves_on(self):
        s = self.press("space")
        self.assertEqual((self.lit(s), self.status("s1.2")), ("s1.2", "open"), "the first Space only goes to the open step")
        self.assertEqual(self.lit(self.press("space")), "s1.3")
        self.until(lambda: self.status("s1.2") == "done")
        self.assertEqual(self.lit(self.press("space")), "s1")
        self.until(lambda: self.status("s1.3") == "done")
        time.sleep(0.5)
        self.assertEqual(self.lit(self.press("space")), "s2")
        self.until(lambda: self.status("s1") == "done")

    def test_undo_gives_your_move_back_and_returns_the_light(self):
        self.press("2", "space")
        self.until(lambda: self.status("s2") == "done")
        s = self.press("u")
        self.until(lambda: self.status("s2") == "waiting")
        self.assertEqual(self.lit(s), "s2")
        self.assertIn("Nothing to undo", self.press("u")["said"])

    def test_an_undo_never_overtakes_the_tick_it_undoes(self):
        real = self.dir / "shell/plugin/bin/strap"; kept = real.with_name("strap-real"); real.rename(kept)
        # A tick that takes its time: the undo is asked for while it is still running.
        real.write_text(f'#!/bin/sh\n[ "$1 $3" = "status done" ] && sleep 1.5\n"{kept}" "$@"; r=$?\necho "wrote $*" >>"{self.log}"; exit $r\n'); real.chmod(0o755)
        self.press("3", "Return", "space", "u")
        self.until(lambda: self.log.read_text().count("wrote status s3") == 2)
        self.assertEqual(self.status("s3"), "open")
        # And a key pressed before the file has caught up acts on what the screen shows.
        self.press("3", "Return", "space", "3", "Return", "space")
        self.until(lambda: self.log.read_text().count("wrote status s3") == 4)
        self.assertEqual(self.status("s3"), "open")

    def test_a_tick_the_command_refuses_goes_back_to_open(self):
        real = self.dir / "shell/plugin/bin/strap"; kept = real.with_name("strap-real"); real.rename(kept)
        real.write_text(f'#!/bin/sh\n[ "$1" = status ] && {{ echo "strap: no" >&2; exit 2; }}\nexec "{kept}" "$@"\n'); real.chmod(0o755)
        self.press("3", "Return", "space")
        self.until(lambda: "Couldn't mark s3 done" in self.state()["trouble"])
        self.until(lambda: self.state()["counts"].startswith("4 open"))

    def test_a_list_with_a_broken_card_keeps_the_last_good_one_on_screen(self):
        for bad in ("{}", '{"version": 1, "next": 2, "items": [null]}',
                    json.dumps({"version": 1, "next": 9, "items": [card("s7", artifacts=[{"label": "No target"}])]})):
            self.store.write_text(bad)
            time.sleep(5)
            self.assertEqual(self.state()["item"], "s1")

    def test_n_goes_round_the_cards_that_are_your_move(self):
        self.assertEqual([self.lit(self.press("n")) for _ in range(3)], ["s2", "s4", "s2"])

    def test_file_keys_act_on_the_lit_file_or_the_main_one(self):
        self.press("2", "Return", "Down", "c", "3", "Return")
        self.until(lambda: "wl-copy" in self.log.read_text())
        self.assertIn("No file", self.state()["said"])
        log = self.log.read_text()
        self.assertIn("strap-open /tmp/main", log)
        self.assertIn("wl-copy /tmp/plain", log)
        self.assertEqual(log.count("strap-open"), 1)

    def test_shift_c_copies_the_file_and_d_a_plus_start_their_programs(self):
        self.press("2", "shift+c", "d", "a", "q", "plus", "shift+a")
        self.until(lambda: self.log.read_text().count("strap-ask") == 4)
        log = self.log.read_text()
        for line in ("wl-copy --type text/uri-list file:///tmp/main", "strap-drag /tmp/main", "strap-ask --item s2", "strap-ask --pickup s2"):
            self.assertIn(line, log)
        self.assertEqual(log.count("strap-ask \n"), 2)

    def test_a_picks_up_the_lit_step_and_never_a_closed_one(self):
        s = self.press("Down", "a")
        self.assertEqual((s["at"], s["step"], s["said"]), ("steps", "s1.2", "Opening an agent to pick up: Step s1.2"))
        self.until(lambda: "strap-ask --pickup s1.2\n" in self.log.read_text())
        self.assertIn("Already closed", self.press("Left", "a")["said"])
        self.assertEqual(self.log.read_text().count("--pickup"), 1)

    def test_the_handoff_is_a_file_like_any_other_and_shown_once(self):
        cards = [dict(card("s1"), handoff="/srv/garden/HANDOFF.md"),
                 dict(card("s2", artifacts=[art("Where it stands", path="/srv/garden/HANDOFF.md")]), handoff="/srv/garden/HANDOFF.md")]
        self.store.write_text(json.dumps({"version": 1, "next": 9, "items": cards}))
        self.until(lambda: self.state()["file"] == "Handoff")
        self.press("Return")
        self.until(lambda: "strap-open /srv/garden/HANDOFF.md" in self.log.read_text())
        self.assertEqual(self.press("2")["file"], "Where it stands")
        self.assertEqual(self.press("Down", "Down")["file"], "Where it stands")

    def test_f1_opens_the_keys_page_which_holds_every_other_key(self):
        for opener in ("F1", "question"):
            self.assertTrue(self.press(opener)["help"])
            s = self.press("space", "Right", "a")
            self.assertEqual((s["help"], self.lit(s), s["query"]), (True, "s1", " a"))
            s = self.press("Escape")
            self.assertEqual((s["help"], s["query"]), (True, ""))
            s = self.press("Escape")
            self.assertEqual((s["help"], s["shown"]), (False, True))
        self.assertFalse(self.press("F1", "F1")["help"])
        self.assertEqual(self.log.read_text(), "")

    def test_f1_then_typing_filters_the_keys_and_enter_does_the_lit_one(self):
        s = self.press("F1", "c", "p", "y", "space", "p", "t", "h")
        self.assertEqual((s["query"], s["top"]), ("cpy pth", "Copy the file's path"))
        self.assertEqual(self.press("BackSpace", "BackSpace", "BackSpace", "BackSpace")["query"], "cpy")
        s = self.press("ctrl+BackSpace", "s", "m", "a", "l", "l")
        self.assertEqual(s["top"], "Smaller")
        s = self.press("Return")
        self.assertEqual((s["help"], s["zoom"]), (False, 0.9))
        s = self.press("F1", "z", "q", "x", "j")
        self.assertEqual((s["hits"], s["help"]), (0, True))
        self.assertEqual(self.press("Return")["help"], True)
        self.assertEqual(self.log.read_text(), "")

    def test_a_held_space_ticks_once(self):
        self.press("Down")
        self.x("keydown", "space"); time.sleep(1.5); self.x("keyup", "space"); time.sleep(0.4)
        self.assertEqual((self.status("s1.2"), self.status("s1.3")), ("done", "open"))

    def order(self):
        return [it["id"] for it in json.loads(self.store.read_text())["items"]]

    def test_ctrl_arrows_move_the_card_and_u_puts_it_back(self):
        self.x("key", "--delay", "10", "ctrl+Right", "ctrl+Right")
        self.until(lambda: self.order() == ["s2", "s3", "s1", "s4"])
        self.assertEqual(self.lit(self.state()), "s1", "the light goes with the card")
        self.press("ctrl+Right", "ctrl+Right")
        self.until(lambda: self.order() == ["s2", "s3", "s4", "s1"])
        self.press("u", "u", "u")
        self.until(lambda: self.order() == ["s1", "s2", "s3", "s4"])
        self.assertEqual(self.state()["trouble"], "")

    def test_ctrl_arrows_in_the_steps_move_the_step(self):
        self.press("Down", "ctrl+Right")
        self.until(lambda: [s["id"] for s in json.loads(self.store.read_text())["items"][0]["steps"]] == ["s1.1", "s1.3", "s1.2"])
        self.assertEqual(self.order(), ["s1", "s2", "s3", "s4"])

    def test_pulling_a_card_with_the_mouse_moves_it_and_a_click_only_opens_it(self):
        self.x("mousemove", "110", "110", "mousedown", "1")
        for px in range(130, 600, 30):
            self.x("mousemove", str(px), "110")
        self.x("mouseup", "1")
        self.until(lambda: self.order() == ["s2", "s3", "s1", "s4"])
        self.x("mousemove", "110", "110", "click", "1"); time.sleep(0.4)
        self.assertEqual((self.lit(self.state()), self.order()), ("s2", ["s2", "s3", "s1", "s4"]))

    def drag(self, *points, drop=True):
        """The agent button, pulled from its place through these points. A third number waits there that long."""
        at = (990, 28)
        self.x("mousemove", "990", "28", "mousedown", "1")
        for x, y, *wait in points:
            for i in range(1, 9):
                self.x("mousemove", str(at[0] + (x - at[0]) * i // 8), str(at[1] + (y - at[1]) * i // 8))
            time.sleep(wait[0] if wait else 0.2)
            at = (x, y)
        s = self.state()
        if drop:
            self.x("mouseup", "1"); time.sleep(0.2)
        return s

    def picked(self):
        return [l.split()[-1] for l in self.log.read_text().splitlines() if l.startswith("strap-ask --pickup")]

    def test_the_agent_button_dropped_on_a_card_or_its_pane_picks_that_card_up(self):
        s = self.drag((330, 110))
        self.assertIn("PICK UP THIS CARD | Card s2 | the strap's own folder | no handoff yet", s["tag"])
        self.until(lambda: self.picked() == ["s2"])
        self.assertEqual((self.state()["hand"], self.state()["said"]), (False, "Opening an agent to pick up: Card s2"))
        self.drag((500, 230))
        self.until(lambda: self.picked() == ["s2", "s1"])

    def test_the_row_holds_still_under_a_drag_when_an_agent_changes_the_list(self):
        def turn(change):
            d = json.loads(self.store.read_text()); change(d["items"]); new = self.store.with_suffix(".new"); new.write_text(json.dumps(d)); new.replace(self.store); time.sleep(5)
        self.assertIn("Card s2", self.drag((330, 110), drop=False)["tag"])
        turn(lambda items: items.reverse())
        self.x("mousemove", "332", "112"); time.sleep(0.2)
        self.assertIn("Card s2", self.state()["tag"])
        self.x("mouseup", "1")
        self.until(lambda: self.picked() == ["s2"])
        self.until(lambda: self.state()["shows"].split()[-1] == "s1")
        # Closed on the way there: nothing opens, and the strap says why.
        lit = self.drag((330, 110), drop=False)["tag"].split(" | ")[1]
        turn(lambda items: next(i for i in items if i["title"] == lit).update(status="done"))
        self.x("mouseup", "1"); time.sleep(0.4)
        self.assertEqual((self.state()["said"], self.picked()), (f"Closed while you carried it there: {lit}", ["s2"]))

    def test_waiting_over_a_card_opens_it_so_one_drag_reaches_its_step(self):
        self.press("3")
        self.assertEqual(self.drag((110, 110, 1.2), drop=False)["item"], "s1")
        # The steps, under the card's four lines: the second is open, the first is done.
        hits = {}
        for x in (80, 190, 300, 400):
            for y in range(300, 500, 20):
                self.x("mousemove", str(x), str(y)); time.sleep(0.03)
                hits.setdefault(self.state()["tag"].split(" | ")[1], (x, y))
        self.assertIn("Already closed: Step s1.1", hits)
        self.x("mousemove", *map(str, hits["Step s1.3"])); time.sleep(0.1)
        self.x("mouseup", "1")
        self.until(lambda: self.picked() == ["s1.3"])

    def cursor(self):
        """How many pixels of the pointer show, and which pointer it is."""
        code = """
import ctypes as C
x, f = C.CDLL("libX11.so.6"), C.CDLL("libXfixes.so.3")
class I(C.Structure): _fields_ = [(n, C.c_short) for n in "xy"] + [(n, C.c_ushort) for n in "whab"] + [("s", C.c_ulong), ("p", C.POINTER(C.c_ulong))]
x.XOpenDisplay.restype = C.c_void_p
f.XFixesGetCursorImage.argtypes, f.XFixesGetCursorImage.restype = [C.c_void_p], C.POINTER(I)
i = f.XFixesGetCursorImage(x.XOpenDisplay(None)).contents
v = [i.p[k] & 0xffffffff for k in range(i.w * i.h)]
print(sum(1 for q in v if q >> 24), hash(tuple(v)))"""
        shown, which = subprocess.run([sys.executable, "-c", code], env=self.env, capture_output=True, text=True, check=True).stdout.split()
        return int(shown), which

    def test_the_strap_says_yes_once_to_the_code_of_a_press_and_to_no_other(self):
        def asked(code):
            return subprocess.run(["quickshell", "ipc", "-p", str(self.dir / "shell"), "call", "strap", "pressed", code], env=self.env, capture_output=True, text=True).stdout.strip()
        self.x("key", "a")
        self.until(lambda: self.codes.exists() and self.codes.read_text())
        code = self.codes.read_text().strip()
        self.assertRegex(code, "^[0-9a-f]{32}$")
        self.assertEqual([asked("0" * 32), asked(code), asked(code)], ["no", "yes", "no"])

    def test_the_letters_are_the_pointer_while_they_are_dragged(self):
        self.x("mousemove", "500", "400"); time.sleep(0.4)
        arrow = self.cursor()
        self.x("mousemove", "990", "28"); time.sleep(0.4)
        hand = self.cursor()
        self.assertGreater(arrow[0], 0)
        self.assertGreater(hand[0], 0)
        # A wheel area over the whole window once kept the arrow on every button.
        self.assertNotEqual(arrow[1], hand[1])
        self.drag((330, 110), drop=False)
        self.assertEqual(self.cursor()[0], 0)
        self.press("Escape")
        self.x("mouseup", "1", "mousemove", "500", "400"); time.sleep(0.4)
        self.assertEqual(self.cursor(), arrow)

    def test_a_drag_held_at_the_end_of_the_belt_runs_it_on_to_the_last_card(self):
        self.store.write_text(json.dumps({"version": 1, "next": 99, "items": [card(f"s{n}") for n in range(1, 13)]}))
        self.until(lambda: "s12" in self.state()["shows"])
        self.drag((1020, 110, 4))
        self.until(lambda: self.picked() == ["s12"])

    def test_the_agent_button_let_go_elsewhere_or_put_back_with_escape_opens_nothing(self):
        self.drag((400, 28))
        self.assertIn("Nothing picked up", self.state()["said"])
        self.drag((330, 110), drop=False)
        # Keys act on nothing while it is in the hand.
        self.assertTrue(self.press("space", "a")["hand"])
        self.assertFalse(self.press("Escape")["hand"])
        self.x("mousemove", "340", "112"); self.x("mouseup", "1"); time.sleep(0.4)
        s = self.state()
        self.assertEqual((s["shown"], s["hand"], self.picked(), self.status("s2")), (True, False, [], "waiting"))
        # A click is still "new", and a hand that shakes a little is a click.
        self.x("mousemove", "990", "28", "mousedown", "1"); self.x("mousemove", "993", "30"); self.x("mouseup", "1")
        self.until(lambda: self.log.read_text().count("strap-ask \n") == 1)

    def test_an_initiative_is_picked_up_by_a_drop_or_by_its_key(self):
        self.initiatives()
        d = json.loads(self.store.read_text())
        for it, folder in zip(d["items"], ("/srv/seeds", "", "", "/srv/garden")):
            it["project"] = folder
        d["items"][3]["handoff"] = "/srv/garden/HANDOFF.md"
        was = self.state()["stamp"]
        self.store.write_text(json.dumps(d))
        self.until(lambda: self.state()["stamp"] not in ("", was))
        # All, then Garden with s1 and s4, then Hiking, then Running, which has none.
        tags = {}
        self.x("mousemove", "990", "28", "mousedown", "1")
        for x in range(960, 20, -12):
            self.x("mousemove", str(x), "66"); time.sleep(0.02)
            t = self.state()["tag"].split(" | ")
            tags.setdefault(t[1], (x, t))
        self.assertIn("All is every initiative. Drop it on one", tags)
        self.assertIn("Nothing open in Running", tags)
        # One card in each folder: the front one's wins, as `strap show i1` has it.
        self.assertEqual(tags["Garden"][1], ["PICK UP THIS INITIATIVE", "Garden", "/srv/seeds", "2 cards, 1 handoff"])
        told = subprocess.run([str(REPO / "bin/strap"), "show", "i1", "--json"], env=self.env, capture_output=True, text=True).stdout
        self.assertEqual(json.loads(told)["project"], "/srv/seeds")
        self.x("mousemove", str(tags["Garden"][0]), "66"); time.sleep(0.1); self.x("mouseup", "1")
        self.until(lambda: self.picked() == ["i1"])
        self.press("0", "Up", "a")
        self.assertIn("A picks up one", self.state()["said"])
        self.press("Right", "Right", "a")
        self.until(lambda: self.picked() == ["i1", "i2"])
        self.assertIn("Nothing open in Running", self.press("Right", "a")["said"])

    def test_delete_turns_a_card_down_tells_the_agent_and_u_takes_it_back(self):
        s = self.press("3", "Delete")
        self.assertEqual(self.lit(s), "s4")
        self.until(lambda: self.status("s3") == "dropped")
        heard = lambda: subprocess.run([str(REPO / "bin/strap"), "news", "--all"], env=self.env, capture_output=True, text=True).stdout
        self.assertIn("s3 Card s3: turned down, not doing this", heard())
        self.press("u")
        self.until(lambda: self.status("s3") == "open")
        self.assertEqual(heard(), "")

    def test_a_turned_down_step_no_longer_holds_the_card_open(self):
        self.press("Down", "Delete")
        self.until(lambda: self.status("s1.2") == "dropped")
        self.press("space")
        self.until(lambda: self.status("s1.3") == "done")
        time.sleep(0.5)
        self.press("space")
        self.until(lambda: self.status("s1") == "done")

    def initiatives(self):
        d = json.loads(self.store.read_text())
        d["initiatives"] = [{"id": f"i{n}", "name": name} for n, name in ((1, "Garden"), (2, "Hiking"), (3, "Running"))]
        d["next_initiative"] = 4
        for it, ini in zip(d["items"], ("i1", "i2", None, "i1")):
            if ini:
                it["initiative"] = ini
        self.store.write_text(json.dumps(d))
        self.until(lambda: self.state()["shows"] and self.press("Up")["at"] == "inis", 12)

    def test_up_from_the_cards_reaches_the_initiatives_and_picking_one_keeps_its_cards(self):
        self.initiatives()
        s = self.press("Right")
        self.assertEqual((self.lit(s), s["shows"]), ("Garden", "s1 s4"))
        s = self.press("Down", "Right")
        self.assertEqual((self.lit(s), s["at"]), ("s4", "belt"))
        # From anywhere, and the light stays in the cards.
        s = self.press("bracketright")
        self.assertEqual((s["ini"], self.lit(s)), ("Hiking", "s2"))
        s = self.press("bracketright", "a", "space", "Delete")
        self.assertEqual((s["ini"], s["shows"], s["item"]), ("Running", "", ""))
        self.press("plus")
        self.until(lambda: "strap-ask --initiative Running" in self.log.read_text())
        self.assertEqual(self.press("0")["shows"], "s1 s2 s3 s4")

    def test_moving_a_card_inside_an_initiative_passes_the_hidden_ones(self):
        self.initiatives()
        self.press("Right", "Down", "ctrl+Right")
        self.until(lambda: self.order() == ["s2", "s3", "s4", "s1"])
        self.assertEqual(self.state()["shows"], "s4 s1")
        self.press("u")
        self.until(lambda: self.order() == ["s1", "s2", "s3", "s4"])

    def test_ctrl_arrows_move_an_initiative_but_never_past_all(self):
        self.initiatives()
        names = lambda: [i["name"] for i in json.loads(self.store.read_text())["initiatives"]]
        self.press("Right", "ctrl+Right")
        self.until(lambda: names() == ["Hiking", "Garden", "Running"])
        s = self.press("ctrl+Left", "ctrl+Left")
        self.until(lambda: names() == ["Garden", "Hiking", "Running"])
        self.assertEqual(s["ini"], "Garden")

    def test_slash_finds_a_step_and_enter_goes_to_it_without_opening_anything(self):
        s = self.press("slash", "s", "t", "e", "p", "space", "s", "1", "period", "3")
        self.assertEqual((s["find"], s["typed"], s["hit"], self.lit(s)), (True, "step s1.3", "s1.3", "s1"))
        s = self.press("Return")
        self.assertEqual((s["find"], s["at"], self.lit(s)), (False, "steps", "s1.3"))
        self.assertEqual(self.log.read_text(), "")

    def test_enter_lights_the_file_and_ctrl_enter_opens_it_and_stays(self):
        s = self.press("slash", "t", "w", "o")
        self.assertEqual(s["hit"], "s1.2#0")
        s = self.press("ctrl+Return")
        self.until(lambda: "strap-open /tmp/two" in self.log.read_text())
        self.assertEqual((s["find"], s["hit"], self.lit(s)), (True, "s1.2#0", "s1"))
        s = self.press("Return")
        self.assertEqual((s["find"], s["at"], s["step"], self.lit(s)), (False, "files", "s1.2", "two"))
        self.assertEqual(self.log.read_text().count("strap-open"), 1)

    def test_ctrl_enter_on_a_card_opens_its_main_file_and_says_so_when_there_is_none(self):
        self.press("ctrl+f", "c", "a", "r", "d", "space", "s", "2", "ctrl+Return")
        self.until(lambda: "strap-open /tmp/main" in self.log.read_text())
        s = self.press("BackSpace", "3", "ctrl+Return")
        self.assertIn("No document", s["said"])
        self.assertEqual(self.log.read_text().count("strap-open"), 1)

    def test_the_search_holds_every_other_key_and_escape_closes_only_it(self):
        s = self.press("slash", "c", "a", "r", "d", "Down", "Down")
        self.assertEqual((s["found"], s["hit"], self.lit(s)), ("s1 s2 s3 s4", "s3", "s1"))
        s = self.press("space", "Delete", "Up")
        self.assertEqual((s["typed"], s["hit"]), ("card ", "s1"))
        s = self.press("Escape")
        self.assertEqual((s["find"], s["shown"], self.lit(s), s["said"]), (False, True, "s1", ""))
        self.assertEqual(self.press("slash", "z", "q", "Return")["found"], "")
        self.assertEqual([self.status(f"s{n}") for n in range(1, 5)], ["open", "waiting", "open", "waiting"])

    def test_the_search_reaches_past_the_picked_initiative_and_finds_initiatives(self):
        self.initiatives()
        self.press("Right")  # Garden: s1 and s4 only
        s = self.press("slash", "c", "a", "r", "d", "space", "s", "2", "Return")
        self.assertEqual((s["ini"], self.lit(s)), ("All", "s2"))
        s = self.press("slash", "h", "k", "n", "g", "Return")
        self.assertEqual((s["ini"], self.lit(s)), ("Hiking", "s2"))

    def test_a_click_on_a_result_goes_to_it_and_ctrl_click_opens_its_document(self):
        self.press("slash", "c", "a", "r", "d", "space", "s", "2")
        self.x("mousemove", "250", "160", "keydown", "ctrl", "click", "1", "keyup", "ctrl")
        self.until(lambda: "strap-open /tmp/main" in self.log.read_text())
        self.assertTrue(self.state()["find"])
        self.x("click", "1"); time.sleep(0.4)
        s = self.state()
        self.assertEqual((s["find"], self.lit(s)), (False, "s2"))

    def test_a_card_waiting_for_its_day_is_not_counted_and_n_passes_it(self):
        d = json.loads(self.store.read_text())
        d["items"][1]["from"] = "2999-01-01"
        self.store.write_text(json.dumps(d))
        self.until(lambda: self.state()["counts"] == "3 open, 1 yours, 1 later", 12)
        self.assertEqual(self.lit(self.press("1", "n")), "s4")

    def test_super_and_alt_chords_are_left_alone(self):
        self.assertEqual(self.lit(self.press("super+Right", "alt+Right", "alt+space")), "s1")

    def swap(self, text):
        """As bin/strap writes it: a new file, renamed over the old one."""
        new = self.store.with_suffix(".new"); new.write_text(text); new.replace(self.store)

    def test_a_list_too_big_to_draw_is_refused_and_the_last_good_one_stays(self):
        def made(**kw):
            return json.dumps({"version": 1, "next": 9999, "items": STORE, **kw})
        bad = [
            (made(pad="x" * 1048576), "over 1 MB"),
            (made(items=[card(f"s{n}") for n in range(1, 502)]), "501 cards"),
            (made(items=[card("s1", steps=[step(f"s1.{n}") for n in range(1, 62)])]), "61 steps"),
            (made(items=[card("s1", artifacts=[art("a")] * 41)]), "41 files"),
            (made(initiatives=[{"id": f"i{n}", "name": "x"} for n in range(1, 62)]), "61 initiatives"),
            (made(items=[dict(card("s1"), why="x" * 8001)]), "8001 characters"),
        ]
        for text, says in bad:
            with self.subTest(says):
                self.swap(text)
                self.until(lambda: says in self.state()["load"])
                self.assertEqual(self.state()["shows"], "s1 s2 s3 s4")
                # Too big is never read at all: what is held is still the good list.
                if says == "over 1 MB":
                    self.assertLess(self.state()["text"], 10000)
                self.swap(made())
                self.until(lambda: self.state()["load"] == "")

    def test_a_tick_that_could_not_be_written_is_said_and_does_not_stay_ticked(self):
        good = self.store.read_text()
        # s2 has no steps, so one Space ticks it.
        self.press("2")
        with self.store.open("a") as f:
            f.truncate(3 << 30)
        self.press("space")
        self.until(lambda: "over 1 MB" in self.state()["trouble"])
        self.until(lambda: self.state()["load"].startswith("The list file is over 1 MB") and self.state()["counts"] == "4 open, 2 yours, 0 later")
        self.swap(good)
        self.until(lambda: self.state()["load"] == "")

    def test_a_disk_that_does_not_answer_is_said_and_tried_again(self):
        slow = self.dir / "bin/stat"; slow.write_text("#!/bin/sh\nexec sleep 20\n"); slow.chmod(0o755)
        self.until(lambda: "did not answer" in self.state()["load"], 14)
        self.assertEqual(self.state()["cards"], 4)
        slow.unlink()
        self.until(lambda: self.state()["load"] == "", 14)

    def test_the_fullest_list_allowed_is_shown_whole(self):
        one = card("s1")
        pad = 1048576 // 500 - len(json.dumps(one)) - 12
        text = json.dumps({"version": 1, "next": 501, "items": [dict(one, id=f"s{n}", why="é" * (pad // 2)) for n in range(1, 501)]}, ensure_ascii=False)
        self.assertGreater(len(text.encode()), 1000000)
        self.assertLessEqual(len(text.encode()), 1048576)
        for n in range(4):
            self.swap(text + " " * n)
            self.until(lambda: (self.state()["cards"], self.state()["load"], self.state()["text"]) == (500, "", len(text) + n))

    def test_a_list_that_is_not_a_plain_file_is_never_opened_and_one_that_went_comes_back(self):
        good = self.store.read_text()
        self.store.unlink(); os.mkfifo(self.store)
        self.until(lambda: "Can't read" in self.state()["load"])
        self.store.unlink()
        self.until(lambda: (self.state()["load"], self.state()["cards"]) == ("", 0))
        self.store.symlink_to("/dev/zero")
        self.until(lambda: "Can't read" in self.state()["load"])
        self.store.unlink(); self.store.write_text(good)
        self.until(lambda: (self.state()["load"], self.state()["cards"]) == ("", 4))

    def test_the_same_file_is_read_once_and_a_storm_of_writes_is_not_followed_one_by_one(self):
        # Every read of the list runs head; the stand-in counts them.
        reads = self.dir / "reads"; head = self.dir / "bin/head"
        head.write_text(f'#!/bin/sh\necho x >>"{reads}"\nexec /usr/bin/head "$@"\n'); head.chmod(0o755)
        count = lambda: len(reads.read_text().split()) if reads.exists() else 0
        time.sleep(9)
        self.assertEqual(count(), 0)
        end, writes = time.time() + 2, 0
        while time.time() < end:
            self.swap(json.dumps({"version": 1, "next": 9, "items": STORE, "n": writes})); writes += 1; time.sleep(0.005)
        self.swap(json.dumps({"version": 1, "next": 9, "items": STORE[:2]}))
        self.until(lambda: self.state()["cards"] == 2)
        self.assertGreater(writes, 100)
        self.assertLessEqual(count(), 12)

    def test_size_keys_and_escape(self):
        self.assertAlmostEqual(self.press("ctrl+equal", "ctrl+equal")["zoom"], 1.2)
        self.assertAlmostEqual(self.press("ctrl+minus")["zoom"], 1.1)
        self.assertAlmostEqual(self.press("ctrl+0")["zoom"], 1.0)
        self.assertFalse(self.press("Escape")["shown"])

    def tearDown(self):
        self.qslog.flush()
        bad = [l for l in (self.dir / "qs.log").read_text().splitlines()
               if "HYPRLAND" not in l and any(w in l for w in ("TypeError", "ReferenceError", "Binding loop", "is not a", "Cannot"))]
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()
