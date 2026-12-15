"""bin/strap-ask: opens an agent without touching files that are not the strap's."""
import json, os, subprocess, tempfile, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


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

    def run_(self, prog, *args):
        r = subprocess.run([REPO / "bin" / prog, *args], env=self.env, cwd=self.home, capture_output=True, text=True)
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
        item = self.run_("strap", "add", "T", "--by", "t", "--why", "w", "--done-when", "d", "--asked", "a")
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


if __name__ == "__main__":
    unittest.main()
