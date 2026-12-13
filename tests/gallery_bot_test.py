import json
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools", "gallery"))
import gallery_bot as gb  # noqa: E402

STUB = r'''
import json, sys
a = sys.argv
game = open(a[1]).read().strip()
i = a.index("--check-gallery")
text = open(a[i + 1]).read()
if "needs2" in text and game < "2":
    print(json.dumps({"ok": False, "why": "newer game", "game": game})); sys.exit(1)
if not text.strip() or "bad" in text:
    print(json.dumps({"ok": False, "why": "bad", "game": game})); sys.exit(1)
name = "file" if text.lstrip().startswith("{") else "code"
open(a[i + 2], "w").write('{"clean": "%s"}' % name)
print(json.dumps({"ok": True, "kind": "course", "name": name, "about": "", "game": game}))
'''

DAY = 86400
NOW = 1_800_000_000.0
FORUM, GUILD = "500", "400"


def sf(ts):
    return str(((int(ts * 1000) - gb.DISCORD_EPOCH) << 22))


def thread(tid, age_days, parent=FORUM, archived=False):
    created = NOW - age_days * DAY
    meta = {"create_timestamp": gb.iso(created), "archive_timestamp": gb.iso(created + 10)}
    return {"id": str(tid), "parent_id": parent, "thread_metadata": meta}


class FakeApi:
    def __init__(self):
        self.active = []
        self.archived = []      # pages: list of lists
        self.messages = {}      # thread id -> message dict
        self.files = {}         # url -> bytes
        self.fail = False
        self.calls = []

    def get(self, path, params=None):
        self.calls.append((path, dict(params or {})))
        if self.fail:
            raise gb.DiscordError("down")
        if path.endswith("/threads/active"):
            return {"threads": self.active}
        if path.endswith("/threads/archived/public"):
            n = sum(1 for c in self.calls if c[0] == path) - 1
            page = self.archived[n] if n < len(self.archived) else []
            return {"threads": page, "has_more": n + 1 < len(self.archived)}
        parts = path.strip("/").split("/")
        if parts[0] == "channels" and len(parts) == 4:
            if parts[3] in self.messages:
                return self.messages[parts[3]]
            raise gb.NotFound(path)
        if parts[0] == "channels" and len(parts) == 2:
            if parts[1] in self.messages:
                return {"id": parts[1]}
            raise gb.NotFound(path)
        raise AssertionError(path)

    def download(self, url, limit):
        data = self.files[url]
        return None if len(data) > limit else data


def msg(content="", attachments=(), name="Sam", user="sam"):
    return {"content": content, "attachments": list(attachments),
            "author": {"username": user, "global_name": name}}


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.stub = os.path.join(d, "stub.py")
        self.ver = os.path.join(d, "game.txt")
        with open(self.stub, "w") as f:
            f.write(STUB)
        self.set_game("1")
        self.cfg = {"guild_id": GUILD, "forum_id": FORUM, "wait_days": 7,
                    "output_dir": os.path.join(d, "out"),
                    "state_file": os.path.join(d, "state.json"),
                    "checker": [sys.executable, self.stub, self.ver]}
        self.api = FakeApi()

    def tearDown(self):
        self.tmp.cleanup()

    def set_game(self, v):
        with open(self.ver, "w") as f:
            f.write(v)

    def run_bot(self, dry=False):
        state = gb.State(self.cfg["state_file"])
        return gb.run(self.cfg, self.api, gb.Checker(self.cfg["checker"]), state, now=NOW, dry=dry)

    def index(self):
        with open(os.path.join(self.cfg["output_dir"], "index.json")) as f:
            return json.load(f)

    def ids(self):
        return [i["id"] for i in self.index()["items"]]


class BotTest(Base):
    def test_week_rule(self):
        self.api.active = [thread(1, 6.9), thread(2, 7.1)]
        self.api.messages = {"1": msg("SNAPRACERS:abc."), "2": msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])

    def test_snowflake_fallback(self):
        t = {"id": sf(NOW - 8 * DAY), "parent_id": FORUM}
        self.api.active = [t]
        self.api.messages = {t["id"]: msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), [t["id"]])

    def test_other_channels_ignored(self):
        self.api.active = [thread(1, 9, parent="999")]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_entry_fields_and_order(self):
        self.api.active = [thread(1, 9), thread(2, 8)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.", name=None, user="uu"),
                             "2": msg("SNAPRACERS:abc.")}
        self.run_bot()
        items = self.index()["items"]
        self.assertEqual([i["id"] for i in items], ["2", "1"])
        self.assertEqual(items[1]["by"], "uu")
        self.assertEqual(items[0]["by"], "Sam")
        self.assertEqual(items[0]["file"], "items/2.json")
        self.assertEqual(set(items[0]), {"id", "kind", "name", "about", "by", "posted",
                                         "added", "game", "file", "size"})
        with open(os.path.join(self.cfg["output_dir"], "items/2.json")) as f:
            self.assertEqual(json.load(f), {"clean": "code"})

    def test_deleted_post_removed(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.api.active = []
        self.api.messages = {}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "items/1.json")))

    def test_attachment_beats_code(self):
        url = "http://cdn/x.json"
        self.api.files[url] = b'{"a": 1}'
        att = {"filename": "Cup.JSON", "size": 8, "url": url}
        self.api.active = [thread(1, 9), thread(2, 9), thread(3, 9)]
        self.api.messages = {
            "1": msg("SNAPRACERS:abc.", [att]),
            "2": msg("look SNAPRACERS:abc. here"),
            "3": msg("nothing here", [{"filename": "a.png", "size": 3, "url": url}]),
        }
        self.run_bot()
        items = {i["id"]: i for i in self.index()["items"]}
        self.assertEqual(items["1"]["name"], "file")
        self.assertEqual(items["2"]["name"], "code")
        self.assertNotIn("3", items)

    def test_big_attachment_skipped(self):
        att = {"filename": "a.json", "size": gb.MAX_FILE + 1, "url": "http://cdn/big"}
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.", [att])}
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_rejection_retried_after_version_change(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:needs2.")}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        state = gb.State(self.cfg["state_file"])
        self.assertEqual(state.rejected["1"]["game"], "1")
        before = len(self.api.calls)
        self.run_bot()  # same version: not fetched again
        self.assertFalse(any("/messages/" in c[0] for c in self.api.calls[before:]))
        self.set_game("2")
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.assertNotIn("1", gb.State(self.cfg["state_file"]).rejected)

    def test_archived_paging(self):
        self.api.archived = [[thread(1, 9)], [thread(2, 10)], [thread(3, 11)]]
        self.api.messages = {k: msg("SNAPRACERS:abc.") for k in "123"}
        self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3"])
        pages = [c for c in self.api.calls if c[0].endswith("archived/public")]
        self.assertEqual(len(pages), 3)
        self.assertIn("before", pages[1][1])

    def test_remove_blocks(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        state = gb.State(self.cfg["state_file"])
        gb.remove(self.cfg, state, "1")
        self.assertEqual(self.ids(), [])
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "items/1.json")))

    def test_discord_failure_leaves_index(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        path = os.path.join(self.cfg["output_dir"], "index.json")
        with open(path, "rb") as f:
            before = f.read()
        self.api.fail = True
        with self.assertRaises(gb.DiscordError):
            self.run_bot()
        with open(path, "rb") as f:
            self.assertEqual(f.read(), before)

    def test_failure_midway_writes_nothing(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {}
        orig = self.api.get

        def flaky(path, params=None):
            if "/messages/" in path:
                raise gb.DiscordError("boom")
            return orig(path, params)
        self.api.get = flaky
        with self.assertRaises(gb.DiscordError):
            self.run_bot()
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "index.json")))

    def test_dry_run_writes_nothing(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        changes = self.run_bot(dry=True)
        self.assertEqual(len(changes), 1)
        self.assertFalse(os.path.exists(self.cfg["output_dir"]))

    def test_429_waits(self):
        import urllib.error
        waits = []
        api = gb.Api("t", sleep=waits.append)
        err = urllib.error.HTTPError("u", 429, "x", {"Retry-After": "2"}, None)

        class Resp:
            def __enter__(s): return s
            def __exit__(s, *a): pass
            def read(s, n=-1): return b'{"ok": 1}'
        with mock.patch("urllib.request.urlopen", side_effect=[err, Resp()]):
            self.assertEqual(api.get("/x"), {"ok": 1})
        self.assertEqual(waits, [2.0])


if __name__ == "__main__":
    unittest.main()
