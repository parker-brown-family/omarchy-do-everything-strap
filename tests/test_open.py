"""strap-open: which pages open through the save service, so notes on them reach the file."""
import importlib.machinery, importlib.util, sys, tempfile, unittest
from pathlib import Path

sys.dont_write_bytecode = True
_load = importlib.machinery.SourceFileLoader("strap_open", str(Path(__file__).resolve().parent.parent / "bin/strap-open"))
strap_open = importlib.util.module_from_spec(importlib.util.spec_from_loader("strap_open", _load))
_load.exec_module(strap_open)

BRIEF = '<!-- briefing: {"id": "x"} --><script id="report-notes"></script>'
SERVES = 'print("Browser review")\nprint("http://127.0.0.1:4000/review/abc/")\n'


class SavingUrl(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.addCleanup(self.d.cleanup)
        self.page = Path(self.d.name) / "page.html"
        strap_open.BRIEF = Path(self.d.name) / "brief.py"

    def url(self, html, service):
        self.page.write_text(html)
        if service is not None:
            strap_open.BRIEF.write_text(service)
        return strap_open.saving_url(self.page)

    def test_a_brief_opens_where_its_notes_are_saved(self):
        self.assertEqual(self.url(BRIEF, SERVES), "http://127.0.0.1:4000/review/abc/")

    def test_any_other_page_opens_from_disk(self):
        self.assertIsNone(self.url("<title>a page</title>", SERVES))

    def test_a_page_built_of_file_links_keeps_them_and_a_few_do_not_count(self):
        link = '<a href="file:///tmp/a.pdf">a</a>'
        self.assertIsNone(self.url(BRIEF + link * 200, SERVES))
        self.assertIsNotNone(self.url(BRIEF + link * 6, SERVES))

    def test_a_page_too_big_to_look_through_opens_from_disk(self):
        self.assertIsNone(self.url(BRIEF + " " * strap_open.PAGE_BYTES, SERVES))
        self.assertIsNotNone(self.url(BRIEF + " " * (strap_open.PAGE_BYTES - len(BRIEF)), SERVES))

    def test_a_save_service_that_fails_or_is_missing_never_stops_the_page_opening(self):
        self.assertIsNone(self.url(BRIEF, None))
        self.assertIsNone(self.url(BRIEF, "raise SystemExit('no')"))

    def test_an_address_that_is_not_this_machine_is_never_opened(self):
        self.assertIsNone(self.url(BRIEF, 'print("http://example.com/review/")'))


if __name__ == "__main__":
    unittest.main()
