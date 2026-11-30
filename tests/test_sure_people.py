import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


RESOLVER = Path(__file__).resolve().parents[1] / "flakes/hosts/suremac/sure-people.py"
FAKE_NOTION = """
import json
import os
import sys

def row(name, github, slack_id="", slack_handle=""):
    return {"properties": {
        "Name": {"title": [{"plain_text": name}]},
        "Github": {"rich_text": [{"plain_text": github}]},
        "Slack ID": {"rich_text": [{"plain_text": slack_id}]},
        "Slack Mention": {"rich_text": [{"plain_text": slack_handle}]},
    }}

cursor = json.loads(sys.argv[sys.argv.index("--data") + 1]).get("start_cursor")
mode = os.environ.get("SURE_PEOPLE_TEST_SCENARIO")
if cursor is None:
    page = {"results": [row("Kevin Alder", "kevin-alder", "U012ABC", "@kevin.alder")],
            "has_more": True, "next_cursor": "second-page"}
elif mode == "http":
    sys.exit("error: Public API request failed (403 Forbidden): private detail")
elif mode == "cursor":
    page = {"results": [], "has_more": True, "next_cursor": cursor}
else:
    page = {"results": [row("James (Kevin) Birch", "")], "has_more": False}
print(json.dumps(page))
"""


class SurePeopleTests(unittest.TestCase):
    def setUp(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.cwd = root
        self.cache = root / "sure-people/people.json"
        self.env = {"PATH": str(root), "XDG_CACHE_HOME": str(root)}
        self.ntn = root / "ntn"
        self.ntn.write_text(f"#!{sys.executable}\n{FAKE_NOTION}", encoding="utf-8")
        self.ntn.chmod(0o700)

    def lookup(self, *arguments, scenario="ok"):
        return subprocess.run(
            [sys.executable, str(RESOLVER), *arguments],
            cwd=self.cwd,
            env={**self.env, "SURE_PEOPLE_TEST_SCENARIO": scenario},
            capture_output=True,
            text=True,
            timeout=10,
        )

    def test_preferred_name_without_login_remains_ambiguous(self):
        result = self.lookup("Kevin")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertIn("Ambiguous name", result.stderr)
        self.assertIn("Kevin Alder", result.stderr)
        self.assertIn("James (Kevin) Birch", result.stderr)
        self.assertEqual(stat.S_IMODE(self.cache.stat().st_mode), 0o600)

        self.ntn.unlink()  # A full-name retry and other warm lookups are offline.
        for flags, expected in [
            ([], "kevin-alder"),
            (["--slack"], "<@U012ABC>"),
            (["--slack-handle"], "@kevin.alder"),
        ]:
            with self.subTest(flags=flags):
                result = self.lookup(*flags, "Kevin Alder")
                self.assertEqual((result.returncode, result.stdout, result.stderr), (0, expected + "\n", ""))

    def test_partial_refresh_preserves_existing_cache(self):
        self.cache.parent.mkdir()
        self.cache.write_text(json.dumps([["Existing Person", "existing-person", None, None]]), encoding="utf-8")
        original = self.cache.read_bytes()
        for scenario, diagnostic in [("http", "HTTP 403"), ("cursor", "Unexpected Company Phonebook response")]:
            with self.subTest(scenario=scenario):
                result = self.lookup("--refresh", scenario=scenario)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
                self.assertIn(diagnostic, result.stderr)
                self.assertNotIn("private detail", result.stderr)
                self.assertEqual(self.cache.read_bytes(), original)
                self.assertEqual(list(self.cache.parent.iterdir()), [self.cache])


if __name__ == "__main__":
    if len(sys.argv) > 1:
        RESOLVER = Path(sys.argv.pop(1)).resolve()
    unittest.main()
