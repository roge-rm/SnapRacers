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
if "crash" in text:
    sys.exit(3)
if "needs2" in text and game < "2":
    print(json.dumps({"ok": False, "why": "newer game", "game": game})); sys.exit(1)
if not text.strip() or "bad" in text:
    print(json.dumps({"ok": False, "why": "bad", "game": game})); sys.exit(1)
name = "file" if text.lstrip().startswith("{") else "code"
if "v2" in text:
    name += "2"
open(a[i + 2], "w").write('{"clean": "%s"}' % name)
print(json.dumps({"ok": True, "kind": "course", "name": name, "about": "", "game": game}))
'''

DAY = 86400
NOW = 1_800_000_000.0
FORUM, GUILD = "500", "400"


def sf(ts):
    return str(((int(ts * 1000) - gb.DISCORD_EPOCH) << 22))


def thread(tid, age_days, parent=FORUM, archived_at=None):
    created = NOW - age_days * DAY
    archived_at = created + 10 if archived_at is None else archived_at
    meta = {"create_timestamp": gb.iso(created), "archive_timestamp": gb.iso(archived_at)}
    return {"id": str(tid), "parent_id": parent, "thread_metadata": meta}


class FakeApi:
    def __init__(self):
        self.active = []
        self.archived = []      # threads, paged newest archived first by `before`
        self.messages = {}      # thread id -> message dict
        self.files = {}         # url -> bytes, or an exception to raise
        self.fail = False
        self.calls = []

    def get(self, path, params=None):
        params = dict(params or {})
        self.calls.append((path, params))
        if self.fail:
            raise gb.DiscordError("down")
        if path.endswith("/threads/active"):
            return {"threads": self.active}
        if path.endswith("/threads/archived/public"):
            stamp = lambda t: gb.parse_iso(t["thread_metadata"]["archive_timestamp"])
            rest = sorted(self.archived, key=stamp, reverse=True)
            if "before" in params:
                rest = [t for t in rest if stamp(t) < gb.parse_iso(params["before"])]
            n = params["limit"]
            return {"threads": rest[:n], "has_more": len(rest) > n}
        parts = path.strip("/").split("/")
        if parts[0] == "channels" and len(parts) == 4:
            if parts[3] in self.messages:
                return self.messages[parts[3]]
            raise gb.NotFound(path)
        raise AssertionError(path)

    def download(self, url, limit):
        data = self.files[url]
        if isinstance(data, Exception):
            raise data
        return None if len(data) > limit else data


def msg(content="", attachments=(), name="Sam", user="sam", edited=None):
    return {"content": content, "attachments": list(attachments), "edited_timestamp": edited,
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
                    "queue_dir": os.path.join(d, "queue"),
                    "fetch_state": os.path.join(d, "fetch", "state.json"),
                    "check_state": os.path.join(d, "check", "state.json"),
                    "output_dir": os.path.join(d, "out"),
                    "checker": [sys.executable, self.stub, self.ver]}
        self.api = FakeApi()
        self.now = NOW

    def tearDown(self):
        self.tmp.cleanup()

    def set_game(self, v):
        with open(self.ver, "w") as f:
            f.write(v)

    def fetch(self, dry=False):
        state = gb.FetchState(self.cfg["fetch_state"])
        return gb.fetch(self.cfg, self.api, state, now=self.now, dry=dry)

    def publish(self, dry=False):
        state = gb.CheckState(self.cfg["check_state"])
        return gb.publish(self.cfg, gb.Checker(self.cfg["checker"]), state, now=self.now, dry=dry)

    def run_bot(self):
        return self.fetch() + self.publish()

    def index(self):
        with open(os.path.join(self.cfg["output_dir"], "index.json")) as f:
            return json.load(f)

    def ids(self):
        return [i["id"] for i in self.index()["items"]]

    def message_calls(self, since=0):
        return [c for c in self.api.calls[since:] if "/messages/" in c[0]]


class FetchTest(Base):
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

    def test_edit_restarts_the_week(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.", edited=gb.iso(NOW - 2 * DAY))}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.now = NOW + 5.1 * DAY
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_edit_after_publish_takes_it_off_and_waits(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.api.messages["1"] = msg("SNAPRACERS:v2.", edited=gb.iso(NOW))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "items/1.json")))
        self.now = NOW + 7.1 * DAY
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.assertEqual(self.index()["items"][0]["name"], "code2")
        self.assertNotIn("edited", self.index()["items"][0])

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
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))

    def test_deleted_starter_message_in_live_thread(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        del self.api.messages["1"]
        self.run_bot()
        self.assertEqual(self.ids(), [])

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

    def test_skipped_waits_for_an_edit(self):
        att = {"filename": "a.json", "size": gb.MAX_FILE + 1, "url": "http://cdn/big"}
        self.api.active = [thread(1, 9), thread(2, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.", [att]), "2": msg("hello")}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        state = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual(state.skipped["1"]["why"], "file over 1 MB")
        self.assertEqual(state.skipped["2"]["why"], "no file or code")
        self.api.files["http://cdn/big"] = b"x"
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.api.messages["2"] = msg("SNAPRACERS:abc.", edited=gb.iso(NOW - 8 * DAY))
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])

    def test_failed_download_skipped_and_run_goes_on(self):
        url = "http://cdn/x.json"
        self.api.files[url] = gb.DiscordError("HTTP 500")
        att = {"filename": "a.json", "size": 8, "url": url}
        self.api.active = [thread(1, 9), thread(2, 9)]
        self.api.messages = {"1": msg("", [att]), "2": msg("SNAPRACERS:abc.")}
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])
        state = gb.FetchState(self.cfg["fetch_state"])
        self.assertIn("download failed", state.skipped["1"]["why"])
        self.api.files[url] = b'{"a": 1}'
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])

    def test_archived_paging(self):
        self.api.archived = [thread(1, 9), thread(2, 10), thread(3, 11)]
        self.api.messages = {k: msg("SNAPRACERS:abc.") for k in "123"}
        with mock.patch.object(gb, "ARCHIVE_PAGE", 1):
            self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3"])
        pages = [c for c in self.api.calls if c[0].endswith("archived/public")]
        self.assertIn("before", pages[1][1])

    def test_archived_paging_same_timestamp(self):
        at = NOW - DAY
        self.api.archived = [thread(1, 9, archived_at=at + 5), thread(2, 10, archived_at=at),
                             thread(3, 11, archived_at=at), thread(4, 20)]
        self.api.messages = {k: msg("SNAPRACERS:abc.") for k in "1234"}
        with mock.patch.object(gb, "ARCHIVE_PAGE", 2):
            self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3", "4"])

    def test_remove_blocks(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.run_bot()
        gb.remove(self.cfg, gb.FetchState(self.cfg["fetch_state"]), "1")
        self.publish()
        self.assertEqual(self.ids(), [])
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "items/1.json")))

    def test_discord_failure_leaves_queue(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.fetch()
        path = os.path.join(self.cfg["queue_dir"], "takedown.json")
        with open(path, "rb") as f:
            before = f.read()
        self.api.fail = True
        with self.assertRaises(gb.DiscordError):
            self.fetch()
        with open(path, "rb") as f:
            self.assertEqual(f.read(), before)

    def test_failure_midway_writes_nothing(self):
        self.api.active = [thread(1, 9)]
        orig = self.api.get

        def flaky(path, params=None):
            if "/messages/" in path:
                raise gb.DiscordError("boom")
            return orig(path, params)
        self.api.get = flaky
        with self.assertRaises(gb.DiscordError):
            self.fetch()
        self.assertFalse(os.path.exists(self.cfg["queue_dir"]))

    def test_dry_run_writes_nothing(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.assertEqual(len(self.fetch(dry=True)), 1)
        self.assertFalse(os.path.exists(self.cfg["queue_dir"]))
        self.fetch()
        self.assertEqual(len(self.publish(dry=True)), 1)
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

    def test_chunked_reply(self):
        # Discord sends chunked replies; a real server checks they're read whole.
        import http.server
        import threading

        class Chunked(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def do_GET(s):
                s.send_response(200)
                s.send_header("Content-Type", "application/json")
                s.send_header("Transfer-Encoding", "chunked")
                s.end_headers()
                for part in (b'{"threads": [', b'], "has_more": false}'):
                    s.wfile.write(b"%x\r\n%s\r\n" % (len(part), part))
                s.wfile.write(b"0\r\n\r\n")

            def log_message(s, *a):
                pass

        server = http.server.HTTPServer(("127.0.0.1", 0), Chunked)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            with mock.patch.object(gb, "API", "http://127.0.0.1:%d" % server.server_port):
                self.assertEqual(gb.Api("t").get("/x"), {"threads": [], "has_more": False})
        finally:
            server.shutdown()
            server.server_close()

    def test_download_timeout_is_discord_error(self):
        api = gb.Api("t", sleep=lambda s: None)
        with mock.patch("urllib.request.urlopen", side_effect=TimeoutError("slow")):
            with self.assertRaises(gb.DiscordError):
                api.download("http://cdn/x", 10)


class PublishTest(Base):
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
        self.assertEqual(set(items[0]), set(gb.PUBLIC_KEYS))
        with open(os.path.join(self.cfg["output_dir"], "items/2.json")) as f:
            self.assertEqual(json.load(f), {"clean": "code"})

    def test_rejection_retried_after_version_change(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:needs2.")}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).checked["1"]["game"], "1")
        with mock.patch.object(gb.Checker, "run", wraps=gb.Checker(self.cfg["checker"]).run) as run:
            self.publish()  # same version: only the probe runs
            self.assertEqual(run.call_count, 1)
        self.set_game("2")
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.assertNotIn("1", gb.CheckState(self.cfg["check_state"]).checked)

    def test_rejection_retried_after_edit(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:bad.")}
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.api.messages["1"] = msg("SNAPRACERS:abc.", edited=gb.iso(NOW - 8 * DAY))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_checker_crash_gives_up_after_three(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:crash.")}
        for _ in range(5):
            self.run_bot()
        r = gb.CheckState(self.cfg["check_state"]).checked["1"]
        self.assertEqual(r["tries"], gb.MAX_TRIES)
        self.set_game("2")
        self.publish()
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).checked["1"]["tries"], 1)

    def test_publish_has_no_token_or_network(self):
        self.api.active = [thread(1, 9)]
        self.api.messages = {"1": msg("SNAPRACERS:abc.")}
        self.fetch()
        with mock.patch("urllib.request.urlopen", side_effect=AssertionError("network")):
            self.publish()
        self.assertEqual(self.ids(), ["1"])

    def test_write_atomic_mode(self):
        path = os.path.join(self.tmp.name, "w", "a.json")
        gb.write_atomic(path, b"x", 0o640)
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o640)
        self.assertEqual(os.listdir(os.path.dirname(path)), ["a.json"])


if __name__ == "__main__":
    unittest.main()
