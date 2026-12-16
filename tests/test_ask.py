"""bin/strap-ask: opens an agent without touching files that are not the strap's."""
import json, os, shlex, subprocess, tempfile, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HANDOFF = "# Where it stands\n" + "The beds are dug and the seed is bought. " * 8


class AskTest(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory(); self.addCleanup(d.cleanup)
        self.home = Path(d.name)
        (self.home / "bin").mkdir(); (self.home / "rt").mkdir()
        self.log, self.desktop = self.home / "opened", self.home / "desktop"
        self.program("terminal-delight", "exit 1")
        self.program("omarchy-agent", f'printf "%s\\n" "--dir=$PWD" "$@" >>"{self.log}"')
        self.program("omarchy-default-agent", "echo codex")
        # The real ones would move the windows of whoever runs the tests.
        self.program("hyprctl", f'echo "hyprctl $*" >>"{self.desktop}"; [ "$1" = clients ] && cat "{self.home}/clients"; exit 0')
        self.program("omarchy-shell", f'echo "omarchy-shell $*" >>"{self.desktop}"')
        (self.home / "clients").write_text("[]")
        self.desk = self.home / "desk"
        self.env = dict(os.environ, HOME=str(self.home), XDG_RUNTIME_DIR=str(self.home / "rt"), STRAP_DESK=str(self.desk),
                        STRAP_FILE=str(self.home / "strap.json"), PATH=f"{self.home}/bin:{os.environ['PATH']}")
        for name in ("STRAP_AGENT", "STRAP_WORKSPACE", "XDG_CONFIG_HOME", "HYPRLAND_INSTANCE_SIGNATURE"):
            self.env.pop(name, None)

    def program(self, name, body):
        p = self.home / "bin" / name; p.write_text(f"#!/bin/bash\n{body}\n"); p.chmod(0o755)

    def terminal_delight(self, answer="echo '4242\topening'"):
        """One that is running, keeps what it was sent, one argument a line, and answers."""
        self.sent = self.home / "sent"
        self.program("terminal-delight", f'[ "$2" = ping ] && exit 0\nprintf "%s\\n" "$@" >"{self.sent}"\n{answer}')

    def asked(self, flag):
        lines = self.sent.read_text().split("\n")
        return lines[lines.index(flag) + 1]

    def run_(self, prog, *args, stdin="", ok=True):
        r = subprocess.run([REPO / "bin" / prog, *args], env=self.env, cwd=self.home, capture_output=True, text=True, input=stdin)
        if not ok:
            return r
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout.strip()

    def notes(self):
        return sorted((self.home / "rt/strap").glob("ask-*"))

    def test_a_new_desk_is_told_what_it_is_for(self):
        self.run_("strap-ask")
        for name in ("AGENTS.md", "CLAUDE.md"):
            self.assertEqual((self.desk / name).read_text(), (REPO / "skill/desk.md").read_text())
        self.assertIn(f"--dir={self.desk}", self.log.read_text())

    def test_a_persons_own_instructions_in_the_desk_are_left_alone(self):
        self.desk.mkdir()
        for name in ("AGENTS.md", "CLAUDE.md"):
            (self.desk / name).write_text("mine")
        self.run_("strap-ask")
        for name in ("AGENTS.md", "CLAUDE.md"):
            self.assertFalse((self.desk / name).is_symlink())
            self.assertEqual((self.desk / name).read_text(), "mine")

    def test_asking_about_a_card_with_no_folder_opens_in_a_desk_that_exists(self):
        item = self.run_("strap", "add", "T", "--by", "t", "--why", "w", "--done-when", "d", "--asked", "a", "--handoff", "-", stdin=HANDOFF)
        self.run_("strap-ask", "--item", item)
        self.assertTrue(self.desk.is_dir())
        self.assertIn(f"--dir={self.desk}", self.log.read_text())

    def test_a_card_as_full_as_it_may_be_still_opens_in_its_folder_under_its_name(self):
        item = self.run_("strap", "add", "Big card", "--by", "t", "--why", "w", "--done-when", "d", "--asked", "a", "--project", str(self.home), "--handoff", "-", stdin=HANDOFF)
        store = self.home / "strap.json"; d = json.loads(store.read_text()); card = d["items"][0]
        # 60 steps of 4,000 characters: more than one argument of a program may hold.
        card["steps"] = [dict(card, id=f"{item}.{n}", title=f"Step {n}", why="w" * 4000, steps=[]) for n in range(1, 61)]; card["next"] = 61
        store.write_text(json.dumps(d))
        self.terminal_delight()
        self.run_("strap-ask", "--pickup", f"{item}.60")
        self.assertEqual((self.asked("--cwd"), self.asked("--tab"), self.asked("--pane")), (str(self.home), "Big card", "Step 60"))

    def test_each_agent_gets_its_own_note_and_day_old_ones_go(self):
        self.run_("strap-ask", "--initiative", "Garden")
        old = self.notes()[0]; os.utime(old, (0, 0))
        self.run_("strap-ask", "--initiative", "The band")
        self.run_("strap-ask", "--initiative", "Garden")
        texts = [p.read_text() for p in self.notes()]
        self.assertNotIn(old, self.notes())
        self.assertEqual((len(texts), sum("The band" in t for t in texts)), (2, 1))
        self.assertTrue(all(p.stat().st_mode & 0o77 == 0 for p in self.notes()))

    def card(self, title, *more):
        return self.run_("strap", "add", title, "--by", "t", "--why", "w", "--done-when", "d", "--asked", "a", "--handoff", "-", *more, stdin=HANDOFF)

    def test_pickup_starts_in_the_cards_folder_with_its_handoff(self):
        folder = self.home / "my garden"; folder.mkdir()
        item = self.card("Plant Sam's beds; $(touch pwned)", "--project", str(folder))
        self.run_("strap-ask", "--pickup", item)
        opened, note = self.log.read_text(), self.notes()[0].read_text()
        self.assertIn(f"--dir={folder}\n", opened)
        self.assertIn(str(self.home / "handoffs/s1.md"), note)
        # The first message says which card, and where the rest of what it needs is.
        self.assertEqual(opened.split("\n")[1:5], ["--agent", "codex", "--prompt",
            f"Pick up s1 from my Do Everything Strap: Plant Sam's beds; $(touch pwned). First read {self.notes()[0]}: it says what this is and how to start."])
        self.assertFalse((self.home / "pwned").exists())

    def test_in_terminal_delight_the_tab_and_the_pane_arrive_named_and_nothing_is_asked_twice(self):
        self.terminal_delight()
        folder = self.home / "garden"; folder.mkdir()
        card = self.card("Plant Sam's beds; $(touch pwned)", "--project", str(folder))
        self.run_("strap", "add", "Water them", "--parent", card, "--by", "t", "--why", "w", "--done-when", "d")
        self.run_("strap-ask", "--press", "c0de", "--pickup", card + ".1")
        self.assertEqual(self.asked("--pressed"), "strap:c0de")
        self.assertEqual((self.asked("--tab"), self.asked("--pane"), self.asked("--cwd")), ("Plant Sam's beds; $(touch pwned)", "Water them", str(folder)))
        self.run_("strap-ask", "--pickup", card)
        self.assertNotIn("--pressed", self.sent.read_text(), "run by hand, it claims no press")
        self.assertEqual(self.asked("--pane"), "Plant Sam's beds; $(touch pwned)")
        # The line it types into the new shell is one command that says it all.
        words = shlex.split(self.asked("--run"))
        self.assertEqual(words[:5], ["omarchy-agent", "--inline", "--agent", "codex", "--prompt"])
        self.assertIn("Plant Sam's beds; $(touch pwned)", words[5])
        self.assertEqual(len(words), 6)
        self.assertFalse(self.log.exists(), "no second terminal opens")

    def test_a_long_title_still_fits_what_terminal_delight_takes(self):
        self.terminal_delight()
        self.env["XDG_RUNTIME_DIR"] = str(self.home / "Sam's"); (self.home / "Sam's").mkdir()
        self.run_("strap-ask", "--pickup", self.card("Ask the landlord's office about the boiler, " * 12))
        self.assertLessEqual(len(self.asked("--run")), 400)
        self.notes = lambda: sorted((self.home / "Sam's/strap").glob("ask-*"))
        self.assertEqual(shlex.split(self.asked("--run"))[-1], f"Read {self.notes()[0]}: it says what this is and how to start.")
        self.assertLessEqual(len(self.asked("--tab")), 80)

    def test_an_older_terminal_delight_is_asked_in_the_words_it_knows(self):
        self.terminal_delight('case "$*" in *--tab*) echo "terminal-delight ctl: unknown flag \\"--tab\\"" >&2; exit 2;; esac; echo "4242\tqueued"')
        self.run_("strap-ask", "--pickup", self.card("Plant the beds"))
        self.assertNotIn("--tab", self.sent.read_text())

    def test_a_refusal_from_terminal_delight_is_passed_on(self):
        self.terminal_delight('echo "err busy: one tab request a second"; exit 2')
        r = subprocess.run([REPO / "bin/strap-ask", "--pickup", self.card("Plant the beds")], env=self.env, capture_output=True, text=True)
        self.assertEqual((r.returncode, "busy" in r.stderr), (2, True))

    def test_the_agents_window_comes_forward_and_a_floating_strap_steps_aside(self):
        self.terminal_delight()
        card = self.card("Plant the beds")
        self.run_("strap-ask", "--pickup", card)
        self.assertIn("pid:4242", self.desktop.read_text())
        self.assertNotIn("strap hide", self.desktop.read_text(), "a strap in a tile covers nothing")
        (self.home / "clients").write_text(json.dumps([{"title": "Do Everything Strap", "floating": True}]))
        self.run_("strap-ask", "--pickup", card)
        self.assertIn("omarchy-shell -q strap hide", self.desktop.read_text())

    def test_it_passes_on_a_start_that_failed_and_not_how_the_agent_ended(self):
        card = self.card("Plant the beds")
        self.program("omarchy-agent", "echo no terminal here >&2; exit 4")
        r = self.run_("strap-ask", "--pickup", card, ok=False)
        self.assertEqual((r.returncode, "no terminal here" in r.stderr), (4, True))
        self.program("omarchy-agent", "sleep 2.6; echo it crashed >&2; exit 4")
        r = self.run_("strap-ask", "--pickup", card, ok=False)
        self.assertEqual((r.returncode, r.stderr), (0, ""))

    def test_an_agent_that_answers_once_and_leaves_is_not_handed_a_message_to_wait_on(self):
        for name in ("wl-copy", "notify-send"):
            self.program(name, f'cat >>"{self.home}/{name}" </dev/stdin')
        self.env["STRAP_AGENT"] = "kimi"; card = self.card("Plant the beds")
        self.run_("strap-ask", "--item", card)
        self.assertNotIn("--prompt", self.log.read_text())
        self.assertIn("Plant the beds", (self.home / "wl-copy").read_text())
        self.run_("strap-ask", "--pickup", card)
        self.assertIn("--prompt", self.log.read_text())

    def test_it_opens_the_agent_the_person_chose(self):
        def opened():
            self.log.unlink(missing_ok=True); self.run_("strap-ask"); return self.log.read_text().split("\n")[1:-1]
        self.assertEqual(opened(), ["--agent", "codex"])
        mine = self.home / ".config/strap/agent"; mine.parent.mkdir(parents=True); mine.write_text("claude\n")
        self.assertEqual(opened(), ["--agent", "claude"])
        self.env["STRAP_AGENT"] = "pi"
        self.assertEqual(opened(), ["--agent", "pi"])
        # None chosen: Omarchy's own panel asks, and a tab would have nothing to run.
        del self.env["STRAP_AGENT"]; mine.unlink(); self.program("omarchy-default-agent", "true"); self.terminal_delight()
        self.assertEqual(opened(), ["--pick"])
        self.env["STRAP_AGENT"] = "claude; rm"
        self.assertNotEqual(subprocess.run([REPO / "bin/strap-ask"], env=self.env, capture_output=True).returncode, 0)

    def test_picking_up_a_step_uses_its_cards_folder_and_handoff(self):
        folder = self.home / "garden"; folder.mkdir()
        item = self.card("Plant the beds", "--project", str(folder))
        self.run_("strap", "add", "Water them", "--parent", item, "--by", "t", "--why", "w", "--done-when", "d")
        self.run_("strap-ask", "--pickup", item + ".1")
        note = self.notes()[0].read_text()
        self.assertIn(f"--dir={folder}\n", self.log.read_text())
        for said in ("handoffs/s1.md", "Plant the beds", "Water them"):
            self.assertIn(said, note)

    def test_picking_up_an_initiative_tells_every_open_card_and_sits_where_most_of_them_are(self):
        beds, shed = self.home / "beds", self.home / "shed"; beds.mkdir(); shed.mkdir()
        self.run_("strap", "initiative", "Garden", "--about", "Beds, trees and the shed")
        for title, folder in (("Paint the shed", shed), ("Dig the beds", beds), ("Buy the seed", beds), ("Sharpen the spade", shed)):
            self.card(title, "--project", str(folder), "--initiative", "Garden")
        self.card("Order strings", "--project", str(shed))
        self.run_("strap", "done", "s4")
        self.run_("strap-ask", "--pickup", "i1")
        note = self.notes()[0].read_text()
        self.assertIn(f"--dir={beds}\n", self.log.read_text())
        self.assertIn("Pick up the initiative Garden", self.log.read_text())
        for said in ("Beds, trees and the shed", "Paint the shed", "Dig the beds", "Buy the seed", "handoffs/s3.md", f"folder:    {shed}"):
            self.assertIn(said, note)
        for other in ("Sharpen the spade", "Order strings"):
            self.assertNotIn(other, note)

    def test_pickup_says_so_when_the_folder_or_the_handoff_is_gone(self):
        folder = self.home / "garden"; folder.mkdir()
        item = self.card("Plant the beds", "--project", str(folder))
        folder.rmdir(); (self.home / "handoffs/s1.md").unlink()
        self.run_("strap-ask", "--pickup", item)
        note = self.notes()[0].read_text()
        self.assertIn(f"--dir={self.desk}\n", self.log.read_text())
        self.assertIn(f"The card's folder, {folder}, is gone", note)
        self.assertIn("No handoff is there to read", note)


if __name__ == "__main__":
    unittest.main()
