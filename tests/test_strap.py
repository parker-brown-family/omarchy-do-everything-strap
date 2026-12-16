"""bin/strap: the rules the store must always keep, tested through the command."""
import datetime, fcntl, json, os, subprocess, sys, tempfile, time, unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

STRAP = os.environ.get("STRAP_BIN") or str(Path(__file__).resolve().parent.parent / "bin" / "strap")

HANDOFF = "# Where it stands\n" + "The beds are dug and the seed is bought. " * 8


class StrapTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.env = dict(os.environ, STRAP_FILE=f"{self.dir.name}/strap.json", STRAP_BY="test")

    def tearDown(self):
        self.dir.cleanup()

    def run_strap(self, *args, ok=True, handoff=HANDOFF):
        # A card needs a handoff; a test that isn't about that gets one without saying so.
        if args[0] == "add" and handoff and not {"--parent", "--handoff"} & set(args):
            args += ("--handoff", "-")
        r = subprocess.run([STRAP, *args], env=self.env, capture_output=True, text=True, input=handoff or "")
        if ok:
            self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def add(self, title="Task", *extra):
        return self.run_strap("add", title, "--why", "because", "--done-when", "it is done", "--asked", "their words", *extra).stdout.strip()

    def store(self):
        return json.loads(Path(self.env["STRAP_FILE"]).read_text())

    def test_an_item_without_why_or_done_when_is_refused_and_nothing_is_written(self):
        r = self.run_strap("add", "Vague", "--why", "x", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertIn("--done-when", r.stderr)
        self.assertFalse(Path(self.env["STRAP_FILE"]).exists())

    def test_an_item_needs_an_author(self):
        env = dict(self.env); env.pop("STRAP_BY")
        r = subprocess.run([STRAP, "add", "T", "--why", "w", "--done-when", "d"], env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertIn("--by", r.stderr)

    def test_ids_are_never_reused_after_a_remove(self):
        a, b = self.add("A"), self.add("B")
        self.run_strap("rm", b)
        self.assertEqual(self.add("C"), "s3")
        self.assertEqual(a, "s1")

    def test_steps_get_dotted_ids_under_their_item(self):
        parent = self.add("Apply to 10 jobs")
        self.assertEqual(self.add("one", "--parent", parent), "s1.1")
        self.assertEqual(self.add("two", "--parent", parent), "s1.2")
        self.run_strap("rm", "s1.2")
        self.assertEqual(self.add("three", "--parent", parent), "s1.3")

    def test_an_artifact_that_does_not_exist_is_refused(self):
        item = self.add()
        r = self.run_strap("artifact", item, "Ghost", "/no/such/file.pdf", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.store()["items"][0]["artifacts"], [])

    def test_artifact_kinds_and_absolute_paths(self):
        f = Path(self.dir.name) / "letter.pdf"; f.write_text("%PDF")
        item = self.add("With file", "--artifact", f"Letter={f}", "--artifact", "Site=https://example.com")
        arts = self.store()["items"][0]["artifacts"]
        self.assertEqual([a["kind"] for a in arts], ["pdf", "url"])
        self.assertTrue(arts[0]["primary"])
        self.assertTrue(Path(arts[0]["path"]).is_absolute())

    def test_lint_finds_a_file_deleted_after_it_was_attached(self):
        f = Path(self.dir.name) / "gone.html"; f.write_text("x")
        self.add("T", "--artifact", f"Page={f}")
        f.unlink()
        r = self.run_strap("lint", ok=False)
        self.assertEqual(r.returncode, 1)
        self.assertIn("is gone", r.stdout)

    def test_twenty_agents_adding_at_once_get_twenty_ids_and_a_valid_store(self):
        with ThreadPoolExecutor(20) as pool:
            ids = list(pool.map(lambda n: self.add(f"T{n}"), range(20)))
        self.assertEqual(len(set(ids)), 20)
        self.assertEqual(len(self.store()["items"]), 20)

    def test_a_corrupt_store_is_reported_not_overwritten(self):
        p = Path(self.env["STRAP_FILE"]); p.write_text("{not json")
        r = self.run_strap("add", "T", "--why", "w", "--done-when", "d", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(p.read_text(), "{not json")

    def test_a_local_file_url_gets_the_same_checks_as_a_path(self):
        item = self.add()
        r = self.run_strap("artifact", item, "Ghost", "file:///no/such/application.pdf", ok=False)
        self.assertEqual(r.returncode, 2)
        f = Path(self.dir.name) / "my letter#final.pdf"; f.write_text("%PDF")
        self.run_strap("artifact", item, "Letter", "file://" + __import__("urllib.parse").parse.quote(str(f)))
        art = self.store()["items"][0]["artifacts"][0]
        self.assertEqual(art["path"], str(f))
        self.assertEqual(art["kind"], "pdf")

    def test_an_item_with_open_steps_cannot_be_closed_by_accident(self):
        parent = self.add("Apply to 10 jobs")
        self.add("one", "--parent", parent)
        r = self.run_strap("done", parent, ok=False)
        self.assertIn("open steps", r.stderr)
        self.assertEqual(self.store()["items"][0]["status"], "open")
        self.run_strap("done", parent, "--with-steps")
        self.assertEqual(self.store()["items"][0]["steps"][0]["status"], "done")

    def test_steps_are_one_level_deep(self):
        parent = self.add("P")
        step = self.add("S", "--parent", parent)
        r = self.run_strap("add", "G", "--why", "w", "--done-when", "d", "--parent", step, ok=False)
        self.assertIn("one level", r.stderr)

    def test_a_folder_it_cannot_write_gives_one_plain_line(self):
        self.add("A")
        os.chmod(self.dir.name, 0o500)
        try:
            r = self.run_strap("done", "s1", ok=False)
        finally:
            os.chmod(self.dir.name, 0o700)
        self.assertEqual(r.returncode, 2)
        self.assertNotIn("Traceback", r.stderr)
        self.assertIn("nothing was written", r.stderr)
        self.assertEqual(self.store()["items"][0]["status"], "open")

    def test_edit_changes_wording_but_never_blanks_it(self):
        item = self.add("AI Engineer")
        self.run_strap("edit", item, "--title", "Riverside · Planning grant")
        self.assertEqual(self.store()["items"][0]["title"], "Riverside · Planning grant")
        r = self.run_strap("edit", item, "--why", "  ", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.store()["items"][0]["why"], "because")

    def test_ratings_are_set_by_word_or_number_cleared_by_none_and_absent_when_unrated(self):
        item = self.add("Strut pickup")
        self.assertNotIn("priority", self.store()["items"][0])
        self.assertIn("priority not rated", self.run_strap("show", item).stdout)
        self.run_strap("edit", item, "--priority", "P1", "--difficulty", "hard")
        it = self.store()["items"][0]
        self.assertEqual((it["priority"], it["difficulty"]), (1, 3))
        r = self.run_strap("edit", item, "--difficulty", "warp", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.store()["items"][0]["difficulty"], 3)
        self.run_strap("edit", item, "--priority", "none")
        self.assertNotIn("priority", self.store()["items"][0])

    def order(self):
        return [i["id"] for i in self.store()["items"]]

    def person(self, *args):
        return self.run_strap("status", *args, "--by", "person")

    def day(self, n):
        return (datetime.date.today() + datetime.timedelta(days=n)).isoformat()

    def test_a_due_date_is_real_and_read_back_with_its_weekday(self):
        self.add("Key")
        self.assertIn("Sunday, December 20, 2026", self.run_strap("edit", "s1", "--due", "2026-12-20").stderr)
        for bad in ("Saturday Dec 20", "2026-02-30", "20261220"):
            self.assertIn("--due", self.run_strap("edit", "s1", "--due", bad, ok=False).stderr)
        self.run_strap("edit", "s1", "--expects", "Sam", "--due", "none")
        it = self.store()["items"][0]
        self.assertEqual((it.get("due"), it["expects"]), (None, "Sam"))

    def test_lint_names_a_date_that_is_only_in_the_words(self):
        self.add("Strut pickup, Tuesday 9 to 3")
        self.assertIn("'Tuesday' but has no --due", self.run_strap("lint", ok=False).stdout)
        self.run_strap("edit", "s1", "--due", self.day(1))
        self.run_strap("lint")

    def test_cards_due_by_tomorrow_come_first_then_priority(self):
        self.add("a"); self.add("b", "--priority", "1"); self.add("c", "--due", self.day(1)); self.add("d", "--due", self.day(9))
        self.assertEqual(self.order(), ["s3", "s2", "s4", "s1"])

    def test_a_moved_card_stays_put_whatever_is_rated_or_added(self):
        for n in "abcd":
            self.add(n)
        self.run_strap("move", "s4", "1")
        self.add("e", "--priority", "1")
        self.assertEqual(self.order(), ["s4", "s5", "s1", "s2", "s3"])
        # Moving another past it shifts it one place, and both then hold.
        self.run_strap("move", "s3", "1")
        self.run_strap("edit", "s2", "--priority", "1")
        self.assertEqual(self.order(), ["s3", "s4", "s2", "s5", "s1"])
        self.run_strap("unpin", "s3")
        self.assertEqual(self.order(), ["s2", "s4", "s5", "s1", "s3"])
        self.assertIn("5 places", self.run_strap("move", "s1", "6", ok=False).stderr)

    def test_a_step_moves_within_its_card(self):
        self.add("a")
        for n in "xyz":
            self.add(n, "--parent", "s1")
        self.run_strap("move", "s1.3", "1")
        self.assertEqual([s["id"] for s in self.store()["items"][0]["steps"]], ["s1.3", "s1.1", "s1.2"])

    def test_a_tick_is_news_in_that_project_until_one_agent_takes_it(self):
        self.add("a", "--project", "/srv/app"); self.add("b", "--project", "/srv/other")
        self.assertEqual(self.run_strap("news", "--all").stdout, "")
        self.person("s1", "done")
        for folder, hears in (("/srv/app", True), ("/srv/app/sub", True), ("/srv/other", False), ("/srv/application", False)):
            self.assertEqual("s1 a: ticked done" in self.run_strap("news", "--project", folder).stdout, hears, folder)
        self.run_strap("take", "s1", "--by", "claude")
        self.assertIn("claude already took it", self.run_strap("take", "s1", "--by", "codex", ok=False).stderr)
        self.assertEqual(self.run_strap("news", "--all").stdout, "")
        # An agent acted on it and they reopen it: that is news again.
        self.person("s1", "open")
        self.assertIn("s1 a: reopened", self.run_strap("news", "--all").stdout)

    def test_a_tick_undone_before_any_agent_took_it_is_no_news(self):
        self.add("a")
        self.person("s1", "done"); self.person("s1", "open")
        self.assertEqual(self.run_strap("news", "--all").stdout, "")

    def test_an_agent_closing_its_own_item_is_no_news(self):
        self.add("a")
        self.run_strap("done", "s1", "--by", "claude")
        self.assertEqual(self.run_strap("news", "--all").stdout, "")

    def refused(self, *args):
        was = self.store()
        r = self.run_strap(*args, ok=False)
        self.assertEqual((r.returncode, self.store()), (2, was))
        return r.stderr

    def test_a_card_says_they_asked_or_why_no_agent_can_do_it_and_a_step_need_not(self):
        self.add("Apply to 10 jobs")
        self.assertIn("--needs-them", self.refused("add", "Review my work", "--why", "w", "--done-when", "d"))
        self.run_strap("add", "Riverside", "--parent", "s1", "--why", "w", "--done-when", "d")
        self.run_strap("add", "Sign in to the bank", "--why", "w", "--done-when", "d", "--needs-them", "it wants their phone")
        self.assertIn("only them: it wants their phone", self.run_strap("show", "s2").stdout)
        self.assertIn("they said: their words", self.run_strap("show", "s1").stdout)

    def test_nearly_the_same_card_twice_is_refused_until_called_separate(self):
        self.add("Reply to Sam about the estimate")
        again = ("add", "Reply to Sam about the estimates", "--why", "w", "--done-when", "d", "--asked", "x")
        self.assertIn("s1 'Reply to Sam about the estimate' is already there", self.refused(*again))
        self.run_strap(*again, "--separate")
        self.person("s1", "done"); self.person("s2", "done")
        self.run_strap(*again)

    def test_three_unasked_cards_from_one_folder_is_all_they_get(self):
        card = lambda title, folder, *why: ("add", title, "--why", "w", "--done-when", "d", "--project", folder, *why)
        for t in ("Sign in", "Pick a price", "Call the bank"):
            self.run_strap(*card(t, "/srv/a", "--needs-them", "theirs"))
        self.assertIn("s1, s2, s3 from this folder", self.refused(*card("Approve the form", "/srv/a", "--needs-them", "theirs")))
        self.run_strap(*card("Approve the form", "/srv/b", "--needs-them", "theirs"))
        self.run_strap(*card("Book the hall", "/srv/a", "--asked", "book the hall"))

    def test_a_card_with_a_start_day_waits_at_the_end_and_comes_forward_on_it(self):
        self.add("one", "--from", self.day(7)); self.add("two"); self.add("three", "--priority", "1")
        self.assertEqual(self.order(), ["s3", "s2", "s1"])
        self.run_strap("edit", "s1", "--from", self.day(0))
        self.assertEqual(self.order(), ["s1", "s3", "s2"])
        self.run_strap("edit", "s2", "--due", self.day(1))
        self.assertEqual(self.order(), ["s2", "s1", "s3"])
        self.assertIn("after it is due", self.refused("edit", "s2", "--from", self.day(5)))
        self.assertIn("--from", self.refused("edit", "s2", "--from", "next week"))

    def test_lint_names_a_later_that_is_only_in_the_words(self):
        self.add("Climbing trip", "--asked", "a climbing trip after Easter")
        self.assertIn("'after Easter' but has no --from", self.run_strap("lint", ok=False).stdout)
        self.run_strap("edit", "s1", "--from", self.day(30))
        self.run_strap("lint")

    def test_only_they_say_no_and_the_agent_hears_it(self):
        self.add("a"); self.add("x", "--parent", "s1"); self.add("y", "--parent", "s1")
        self.assertIn("only the person", self.run_strap("status", "s1", "dropped", "--by", "claude", ok=False).stderr)
        self.person("s1.1", "dropped")
        self.assertIn("s1.1 x: turned down, not doing this", self.run_strap("news", "--all").stdout)
        # A step they said no to no longer holds the card open, or counts in it.
        self.assertIn("[0/1]", self.run_strap("ls").stdout)
        self.run_strap("done", "s1.2", "--by", "claude"); self.person("s1", "done")

    def test_cards_belong_to_initiatives_they_named(self):
        self.run_strap("initiative", "Garden", "--about", "Beds, trees and the shed")
        self.assertIn("there is Garden", self.run_strap("add", "x", "--why", "w", "--done-when", "d", "--initiative", "Gardn", ok=False).stderr)
        self.add("a", "--initiative", "garden"); self.add("b")
        self.add("step", "--parent", "s1")
        self.assertIn("on the card", self.run_strap("edit", "s1.1", "--initiative", "garden", ok=False).stderr)
        self.assertEqual(self.run_strap("lint", ok=False).stdout.count("belongs to no initiative"), 1)
        # Renaming keeps its cards; removing one that has cards is refused.
        self.run_strap("initiative", "Garden", "--rename", "Back yard")
        self.assertIn("for:       Back yard", self.run_strap("show", "s1").stdout)
        self.assertIn("still has cards (s1)", self.run_strap("initiative", "back yard", "--rm", ok=False).stderr)
        self.run_strap("edit", "s1", "--initiative", "none")
        self.run_strap("initiative", "i1", "--rm")
        self.assertEqual(self.store()["initiatives"], [])


    def test_the_list_stops_at_what_the_window_will_draw(self):
        self.add("First")
        d = self.store(); one = d["items"][0]
        d["items"] = [dict(one, id=f"s{n}", title=f"Job {n}") for n in range(1, 501)]; d["next"] = 501
        Path(self.env["STRAP_FILE"]).write_text(json.dumps(d))
        r = self.run_strap("add", "One more", "--why", "w", "--done-when", "d", "--asked", "x", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertIn("500 cards", r.stderr)
        self.assertEqual(len(self.store()["items"]), 500)
        for n in range(60):
            self.run_strap("initiative", f"Thing {n}")
        self.assertIn("60 initiatives", self.run_strap("initiative", "Another", ok=False).stderr)
        self.assertIn("4000 characters", self.run_strap("artifact", "s1", "Page", "https://x.test/" + "a" * 4000, ok=False).stderr)

    def test_a_full_list_takes_a_tick_and_a_move_but_nothing_new(self):
        self.add("First")
        d = self.store(); one = d["items"][0]
        # 490 cards that come to just under the megabyte, past where adding stops.
        pad = 2080 - len(json.dumps(one, indent=1))
        d["items"] = [dict(one, id=f"s{n}", title=f"Job {n}", why="w" * pad) for n in range(1, 491)]; d["next"] = 491
        f = Path(self.env["STRAP_FILE"]); f.write_text(json.dumps(d, indent=1))
        self.run_strap("arrange")
        self.assertTrue(1048576 - 65536 < f.stat().st_size < 1048576, f.stat().st_size)
        r = self.run_strap("add", "One more", "--why", "w", "--done-when", "d", "--asked", "x", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertIn("the list is full", r.stderr)
        self.run_strap("status", "s3", "done", "--by", "person")
        self.run_strap("move", "s4", "1")
        self.assertEqual(self.store()["items"][0]["id"], "s4")
        self.run_strap("rm", "s3")

    def test_a_list_too_big_or_not_a_plain_file_is_refused_before_it_is_parsed(self):
        self.add("First")
        f = Path(self.env["STRAP_FILE"]); good = f.read_text()
        with f.open("a") as big:
            big.truncate(3 << 30)   # three gigabytes that take no room on disk
        # With half a gigabyte to live in, reading it whole would end in a MemoryError.
        def refused(*args, says):
            r = subprocess.run(["bash", "-c", 'ulimit -v 524288; exec "$@"', "_", STRAP, *args], env=self.env, capture_output=True, text=True, timeout=10)
            self.assertEqual(r.returncode, 2, r.stderr)
            self.assertIn(says, r.stderr)
        for args in (("status", "s1", "done", "--by", "person"), ("ls",), ("news",), ("rm", "s1")):
            refused(*args, says="over 1 MB")
        self.assertEqual(f.stat().st_size, 3 << 30)
        f.write_text(good + " " * (1048577 - len(good)))
        refused("ls", says="over 1 MB")
        f.write_text(good + " " * (1048576 - len(good)))
        self.run_strap("ls")
        f.unlink(); os.mkfifo(f)
        refused("ls", says="not an ordinary file")
        f.unlink(); f.symlink_to("/dev/zero")
        refused("status", "s1", "done", says="not an ordinary file")
        f.unlink(); f.write_text(good)
        lock = f.with_suffix(".lock"); lock.unlink(); os.mkfifo(lock)
        refused("ls", says="not an ordinary file")

    def test_a_handoff_too_big_to_read_is_refused(self):
        big = Path(self.dir.name) / "big.md"; big.write_text("word " * 220000)
        self.assertIn("over 1 MB", self.run_strap("add", "T", "--why", "w", "--done-when", "d", "--asked", "x", handoff=big.read_text(), ok=False).stderr)
        self.add("First")
        # The tests live in a temporary folder, which a handoff may not be in.
        env = dict(self.env, TMPDIR=f"{self.dir.name}/elsewhere"); (Path(self.dir.name) / "elsewhere").mkdir()
        r = subprocess.run([STRAP, "edit", "s1", "--handoff", str(big)], env=env, capture_output=True, text=True)
        self.assertIn("over 1 MB", r.stderr)

    def test_a_list_somebody_else_holds_is_given_up_on_and_said(self):
        self.add("First")
        held = open(Path(self.env["STRAP_FILE"]).with_suffix(".lock")); fcntl.flock(held, fcntl.LOCK_EX)
        start = time.time()
        r = self.run_strap("status", "s1", "done", ok=False)
        self.assertEqual(r.returncode, 2)
        self.assertIn("held the list for 5 seconds", r.stderr)
        self.assertTrue(4.5 < time.time() - start < 9)
        held.close()
        self.run_strap("status", "s1", "done")

    def test_a_list_damaged_in_its_structure_is_never_written_over(self):
        self.add("A"); self.add("B"); self.add("step", "--parent", "s1")
        good = self.store()
        def low(d): d["next"] = 1
        def twins(d): d["items"][1]["id"] = "s1"
        def null(d): d["items"][0] = None
        def step_counter(d): d["items"][0]["next"] = 1
        def no_files(d): del d["items"][0]["artifacts"]
        def no_steps(d): del d["items"][1]["steps"]
        def newer(d): d["version"] = 2
        def bare(d): del d["next"]
        for harm in (low, twins, null, step_counter, no_files, no_steps, newer, bare):
            d = json.loads(json.dumps(good)); harm(d)
            text = json.dumps(d); Path(self.env["STRAP_FILE"]).write_text(text)
            for args in (("add", "C", "--why", "w", "--done-when", "d", "--asked", "a"), ("initiative", "Garden"), ("arrange",)):
                r = self.run_strap(*args, ok=False)
                self.assertEqual(r.returncode, 2, (harm.__name__, args))
                self.assertIn("nothing was written", r.stderr)
            self.assertEqual(Path(self.env["STRAP_FILE"]).read_text(), text)

    def test_a_card_too_big_to_read_is_refused(self):
        item = self.add()
        for args in (("edit", item, "--why", "x" * 4001), ("add", "Many", "--why", "w", "--done-when", "d", "--asked", "a", *["--artifact", "f=/tmp"] * 41)):
            self.assertEqual(self.run_strap(*args, ok=False).returncode, 2)
        for i in range(40):
            self.run_strap("artifact", item, f"f{i}", "/tmp")
        self.assertIn("40 files", self.run_strap("artifact", item, "one more", "/tmp", ok=False).stderr)
        self.assertEqual(len(self.store()["items"][0]["artifacts"]), 40)

    def test_a_card_needs_a_handoff_worth_reading_and_a_step_uses_its_cards(self):
        card = ("add", "Plant the beds", "--why", "w", "--done-when", "d", "--asked", "a")
        self.assertIn("missing --handoff", self.run_strap(*card, ok=False, handoff=None).stderr)
        self.assertIn("too short", self.run_strap(*card, "--handoff", "-", ok=False, handoff="do it").stderr)
        self.assertEqual(self.store()["items"] if Path(self.env["STRAP_FILE"]).exists() else [], [])
        self.run_strap(*card)
        kept = Path(self.store()["items"][0]["handoff"])
        self.assertEqual((kept, kept.read_text()), (Path(self.dir.name) / "handoffs/s1.md", HANDOFF.strip() + "\n"))
        self.assertEqual(kept.stat().st_mode & 0o77, 0)
        self.run_strap("add", "Water them", "--parent", "s1", "--why", "w", "--done-when", "d")
        self.assertNotIn("handoff", self.store()["items"][0]["steps"][0])
        self.assertIn(f"handoff:   {kept}", self.run_strap("show", "s1").stdout)
        self.run_strap("rm", "s1")
        self.assertFalse(kept.exists())

    def test_a_handoff_the_project_keeps_is_named_and_never_deleted(self):
        f = Path(self.dir.name) / "where-it-stands.md"; f.write_text(HANDOFF)
        card = ("add", "Plant the beds", "--why", "w", "--done-when", "d", "--asked", "a", "--handoff", str(f))
        self.assertIn("temporary folder", self.run_strap(*card, ok=False).stderr)
        self.env["TMPDIR"] = "/var/tmp"
        self.assertIn("no such Markdown file", self.run_strap(*card[:-1], self.dir.name, ok=False).stderr)
        self.run_strap(*card)
        self.assertEqual(self.store()["items"][0]["handoff"], str(f.resolve()))
        self.run_strap("edit", "s1", "--handoff", "-")
        self.run_strap("edit", "s1", "--handoff", str(f))
        self.run_strap("rm", "s1")
        self.assertTrue(f.exists())

    def test_a_list_from_before_handoffs_still_works_and_lint_names_the_gap(self):
        self.add("Old card")
        p = Path(self.env["STRAP_FILE"]); d = self.store(); kept = Path(d["items"][0].pop("handoff")); p.write_text(json.dumps(d))
        self.assertIn("none written yet", self.run_strap("show", "s1").stdout)
        self.assertIn("s1: has no handoff", self.run_strap("lint", ok=False).stdout)
        self.run_strap("edit", "s1", "--handoff", "-"); kept.unlink()
        self.assertIn("is gone", self.run_strap("lint", ok=False).stdout)


if __name__ == "__main__":
    unittest.main()
