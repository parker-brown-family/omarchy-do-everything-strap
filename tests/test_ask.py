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
        self.log = self.home / "opened"
        for name, body in (("terminal-delight", "exit 1"), ("uwsm-app", f'printf "%s\\n" "$@" >>"{self.log}"')):
            p = self.home / "bin" / name; p.write_text(f"#!/bin/sh\n{body}\n"); p.chmod(0o755)
        self.desk = self.home / "desk"
        self.env = dict(os.environ, HOME=str(self.home), XDG_RUNTIME_DIR=str(self.home / "rt"), STRAP_DESK=str(self.desk),
                        STRAP_FILE=str(self.home / "strap.json"), PATH=f"{self.home}/bin:{os.environ['PATH']}")
        self.env.pop("STRAP_AGENT", None)

    def run_(self, prog, *args, stdin=""):
        r = subprocess.run([REPO / "bin" / prog, *args], env=self.env, cwd=self.home, capture_output=True, text=True, input=stdin)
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
        # What the terminal runs is one command whose last word is the whole first turn.
        words = shlex.split(subprocess.run(["bash", "-c", 'printf "%q " ' + opened.rstrip("\n").split("\n")[-1]], capture_output=True, text=True, cwd=self.home).stdout)
        self.assertEqual(words[-1], "Pick up s1 from my Do Everything Strap: Plant Sam's beds; $(touch pwned)")
        self.assertFalse((self.home / "pwned").exists())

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
        self.assertIn("Pick\\ up\\ the\\ initiative\\ Garden", self.log.read_text())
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
