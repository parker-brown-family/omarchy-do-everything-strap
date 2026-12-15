"""skill/SKILL.md and bin/strap change together: what the skill shows must run."""
import importlib.machinery, importlib.util, json, re, shlex, subprocess, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SKILL = (REPO / "skill/SKILL.md").read_text()
SETUP = (REPO / "skill/setup.md").read_text()
loader = importlib.machinery.SourceFileLoader("strap_cli", str(REPO / "bin/strap"))
strap = importlib.util.module_from_spec(importlib.util.spec_from_loader("strap_cli", loader))
loader.exec_module(strap)


def shown():
    """Every strap command in the skill: whole lines in its code blocks, and the
    ones named in a sentence that carry an argument."""
    blocks = "\n".join(re.findall(r"```bash\n(.*?)```", SKILL + SETUP, re.S)).replace("\\\n", " ")
    return [l for l in blocks.splitlines() if l.startswith("strap ")], re.findall(r"`(strap [^`]+)`", SKILL)


class SkillTest(unittest.TestCase):
    def test_every_command_it_shows_is_one_the_strap_takes(self):
        lines, named = shown()
        self.assertGreater(len(lines), 6)
        for line in lines + named:
            with self.subTest(line):
                strap.parser().parse_args(shlex.split(line)[1:])

    def test_every_card_it_shows_gives_its_reason(self):
        for line in shown()[0]:
            a = strap.parser().parse_args(shlex.split(line)[1:])
            if a.cmd == "add" and not a.parent:
                self.assertTrue(a.asked or a.needs_them, line)
                self.assertTrue(a.handoff, line)

    def test_every_option_of_add_is_taught(self):
        add = next(x for x in strap.parser()._actions if x.dest == "cmd").choices["add"]
        untaught = {o for x in add._actions for o in x.option_strings if o.startswith("--") and o not in SKILL}
        # Help is everywhere, --pane is for tools, and a refusal teaches --separate.
        self.assertEqual(untaught, {"--help", "--pane", "--separate"})

    def test_the_hook_it_hands_out_is_json_and_runs_the_news(self):
        hook = json.loads(re.search(r"```json\n(.*?)```", SETUP, re.S).group(1))
        self.assertIn("strap news", hook["hooks"]["SessionStart"][0]["hooks"][0]["command"])

    def test_omarchy_will_install_it(self):
        """It refuses a plugin holding a link, and says so only to the person installing."""
        files = subprocess.run(["git", "-C", REPO, "ls-files", "-s"], capture_output=True, text=True).stdout
        self.assertEqual([l for l in files.splitlines() if l.startswith("120000")], [])

    def test_its_opening_is_short_enough_to_be_listed_whole(self):
        self.assertLess(len(re.search(r"^description: (.*)$", SKILL, re.M).group(1)), 1024)


if __name__ == "__main__":
    unittest.main()
