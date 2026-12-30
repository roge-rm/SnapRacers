import io
import json
import os
import sys
import tempfile
import unittest
import zipfile
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools", "gallery"))
import gallery_bot as gb  # noqa: E402

STUB = r'''
import hashlib, json, sys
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
open(a[i + 2], "w").write(json.dumps({"clean": name, "src": text}))
print(json.dumps({"ok": True, "kind": "course", "name": name, "about": "", "game": game, "signature": hashlib.md5(text.encode()).hexdigest()}))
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
    return {"id": str(tid), "parent_id": parent, "thread_metadata": meta,
            "owner_id": "u1", "name": "Post %s" % tid}


class FakeApi:
    def __init__(self):
        self.active = []
        self.archived = []      # threads, paged newest archived first by `before`
        self.messages = {}      # thread id -> list of message dicts
        self.files = {}         # url -> bytes, or an exception to raise
        self.fail = False
        self.send_error = None
        self.calls = []
        self.sent = []
        self.downloads = []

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
        if parts[0] == "channels" and parts[2] == "messages":
            if parts[1] not in self.messages:
                raise gb.NotFound(path)
            msgs = sorted(self.messages[parts[1]], key=lambda m: int(m["id"]), reverse=True)
            if len(parts) == 4:
                for m in msgs:
                    if m["id"] == parts[3]:
                        return m
                raise gb.NotFound(path)
            if "before" in params:
                msgs = [m for m in msgs if int(m["id"]) < int(params["before"])]
            return msgs[:params["limit"]]
        raise AssertionError(path)

    def send(self, method, path):
        self.sent.append((method, path))
        if self.send_error:
            raise self.send_error

    def download(self, url, limit):
        self.downloads.append(url)
        data = self.files[url]
        if isinstance(data, Exception):
            raise data
        return None if len(data) > limit else data


def msg(mid, content="", attachments=(), name="Sam", user="sam", uid="u1", edited=None, age=9):
    """A message with id mid, posted age days before NOW."""
    return {"id": str(mid), "content": content, "attachments": list(attachments),
            "edited_timestamp": edited, "timestamp": gb.iso(NOW - age * DAY),
            "author": {"id": uid, "username": user, "global_name": name}}


def att(name, url, size=10):
    return {"filename": name, "size": size, "url": url}


def make_zip(files):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files:
            z.writestr(name, data)
    return buf.getvalue()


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
                    "done_dir": os.path.join(d, "done"),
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
        return [p["id"] for p in self.index()["posts"]]

    def names(self, tid):
        for p in self.index()["posts"]:
            if p["id"] == tid:
                return [i["name"] for i in p["items"]]
        return []

    def files(self):
        d = os.path.join(self.cfg["output_dir"], "items")
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    def check_files(self):
        expected = [os.path.basename(i["file"]) for post in self.index()["posts"] for i in post["items"]]
        self.assertEqual(self.files(), sorted(expected))

    def flags(self, dry=False):
        state = gb.FetchState(self.cfg["fetch_state"])
        return gb.update_flags(self.cfg, self.api, state, now=self.now, dry=dry)

    def post(self, tid, age, *msgs):
        """A thread created age days ago holding msgs."""
        self.api.active.append(thread(tid, age))
        self.api.messages[str(tid)] = list(msgs)


class FetchTest(Base):
    def test_week_rule(self):
        self.post(1, 6.9, msg(1, "SNAPRACERS:abc.", age=6.9))
        self.post(2, 7.1, msg(2, "SNAPRACERS:abc.", age=7.1))
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])

    def test_snowflake_and_starter_author_fallback(self):
        tid = sf(NOW - 8 * DAY)
        self.api.active = [{"id": tid, "parent_id": FORUM}]
        m = msg(tid, "SNAPRACERS:abc.", age=8)
        self.api.messages = {tid: [m]}
        self.run_bot()
        self.assertEqual(self.ids(), [tid])

    def test_other_channels_ignored(self):
        self.api.active = [thread(1, 9, parent="999")]
        self.api.messages = {"1": [msg(1, "SNAPRACERS:abc.")]}
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_picture_first_then_code_in_a_reply(self):
        self.post(1, 9, msg(1, "", [att("pic.png", "u")]), msg(10, "SNAPRACERS:abc.", age=8))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.assertEqual(self.index()["posts"][0]["posted"], gb.iso(NOW - 8 * DAY))

    def test_newest_owner_message_wins_and_others_are_ignored(self):
        self.post(1, 10, msg(1, "SNAPRACERS:abc.", age=10), msg(10, "SNAPRACERS:v2.", age=8),
                  msg(11, "SNAPRACERS:other.", age=8, uid="u2", name="Pat"),
                  msg(12, "no code here", age=8))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])
        self.assertEqual(self.index()["posts"][0]["by"], "Sam")

    def test_five_codes_in_one_message(self):
        text = "a SNAPRACERS:a1. b SNAPRACERS:a2. SNAPRACERS:a3.\nSNAPRACERS:a4. SNAPRACERS:a5. SNAPRACERS:a1."
        self.post(1, 9, msg(1, text))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"] * 5)
        self.check_files()

    def test_json_attachments_and_a_code_together(self):
        self.api.files["u1"] = b'{"a": 1}'
        self.api.files["u2"] = b'{"a": 2}'
        self.post(1, 9, msg(1, "SNAPRACERS:abc.", [att("a.JSON", "u1"), att("b.json", "u2"),
                                                   att("c.png", "u2"), att("again.json", "u1")]))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code", "file", "file"])

    def test_zip_members(self):
        big = b'{"a": "' + b"x" * (gb.MAX_FILE + 10) + b'"}'
        data = make_zip([("good.json", b'{"a": 1}'), ("bad.json", b"bad"), ("big.json", big),
                         ("../x/evil.json", b'{"v2": 1}'), ("notes.txt", b'{"a": 3}'),
                         ("folder/", b""), ("inner.zip", make_zip([("n.json", b'{"a": 4}')]))])
        self.api.files["z"] = data
        self.post(1, 9, msg(1, "", [att("many.zip", "z", len(data))]))
        self.run_bot()
        self.assertEqual(self.names("1"), ["file", "file2"])
        self.check_files()
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "x")))
        self.assertFalse(os.path.exists(os.path.join(self.cfg["output_dir"], "..", "x")))

    def test_zip_over_8_mb_skipped(self):
        self.post(1, 9, msg(1, "", [att("big.zip", "z", gb.MAX_ZIP + 1)]))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).skipped["1"]["why"], "file too big")

    def test_zip_with_too_many_members(self):
        data = make_zip([("m%d.json" % n, b'{"n": %d}' % n) for n in range(60)])
        self.api.files["z"] = data
        self.post(1, 9, msg(1, "", [att("a.zip", "z", len(data))]))
        self.run_bot()
        self.assertEqual(len(self.names("1")), gb.MAX_ZIP_MEMBERS)

    def test_zip_bomb_total_size(self):
        pad = b"0" * 900000
        data = make_zip([("m%d.json" % n, b'{"n": %d, "p": "%s"}' % (n, pad)) for n in range(30)])
        self.assertLess(len(data), gb.MAX_ZIP)
        self.api.files["z"] = data
        self.post(1, 9, msg(1, "", [att("a.zip", "z", len(data))]))
        self.run_bot()
        self.assertEqual(len(self.names("1")), gb.MAX_ZIP_TOTAL // 900030)

    def test_zip_bomb_with_small_declared_size(self):
        data = bytearray(make_zip([("a.json", b'{"p": "' + b"0" * 3_000_000 + b'"}')]))
        for sig, off in ((b"PK\x03\x04", 22), (b"PK\x01\x02", 24)):
            at = data.index(sig) + off
            data[at:at + 4] = (100).to_bytes(4, "little")
        self.api.files["z"] = bytes(data)
        self.post(1, 9, msg(1, "", [att("a.zip", "z", len(data))]))
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_not_a_zip(self):
        self.api.files["z"] = b"not a zip at all"
        self.post(1, 9, msg(1, "", [att("a.zip", "z", 16)]))
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_duplicate_files_listed_once(self):
        data = make_zip([("a.json", b'{"a": 1}'), ("copy.json", b'{"a": 1}')])
        self.api.files["z"] = data
        self.api.files["u"] = b'{"a": 1}'
        self.post(1, 9, msg(1, "", [att("a.zip", "z", len(data)), att("b.json", "u")]))
        self.run_bot()
        self.assertEqual(self.names("1"), ["file"])

    def test_item_cap(self):
        data = make_zip([("m%d.json" % n, b'{"n": %d}' % n) for n in range(50)])
        self.api.files["z"] = data
        with mock.patch.object(gb, "MAX_ITEMS", 20):
            self.post(1, 9, msg(1, "", [att("a.zip", "z", len(data))]))
            self.run_bot()
        self.assertEqual(len(self.names("1")), 20)

    def test_week_counts_from_the_newest_message(self):
        self.post(1, 20, msg(1, "SNAPRACERS:abc.", age=20), msg(10, "SNAPRACERS:v2.", age=3))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.now = NOW + 4.1 * DAY
        self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])

    def test_edit_restarts_the_week(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc.", edited=gb.iso(NOW - 2 * DAY)))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.now = NOW + 5.1 * DAY
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_old_version_stays_listed_until_the_new_one_has_waited(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc.", age=9))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])
        self.api.messages["1"].append(msg(10, "SNAPRACERS:v2.", age=2))
        self.now = NOW
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).items["1"]["posted"], gb.iso(NOW - 9 * DAY))
        self.now = NOW + 4.9 * DAY
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])
        self.now = NOW + 5.1 * DAY
        self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])
        self.assertEqual(self.index()["posts"][0]["posted"], gb.iso(NOW - 2 * DAY))

    def test_same_size_update_and_caption_edit(self):
        self.post(1, 20, msg(1, "SNAPRACERS:aa.", age=20))
        self.run_bot()
        first = self.index()["posts"][0]
        self.api.messages["1"].append(msg(2, "SNAPRACERS:bb.", age=10))
        self.run_bot()
        second = self.index()["posts"][0]
        self.assertEqual(second["uploaded"], first["uploaded"])
        self.assertEqual(second["updated"], gb.iso(NOW - 10 * DAY))
        self.assertEqual(second["items"][0]["previous"], [first["items"][0]["signature"]])
        self.assertNotEqual(second["items"][0]["file"], first["items"][0]["file"])
        self.assertEqual(second["items"][0]["size"], first["items"][0]["size"])
        self.check_files()
        self.api.messages["1"][-1] = msg(2, "caption SNAPRACERS:bb.", age=10, edited=gb.iso(NOW - 8 * DAY))
        self.run_bot()
        third = self.index()["posts"][0]
        self.assertEqual(third["items"], second["items"])
        self.assertEqual(third["updated"], second["updated"])

    def test_older_downloads(self):
        self.post(1, 20, msg(1, "SNAPRACERS:aa.", age=20))
        self.run_bot()
        state = gb.CheckState(self.cfg["check_state"])
        del state.items["1"]["items"][0]["signature"]
        state.save()
        self.publish()
        self.assertTrue(self.index()["posts"][0]["items"][0]["signature"])
        old = [{"name": "A", "kind": "kart", "signature": "1"},
               {"name": "B", "kind": "kart", "signature": "2", "previous": ["0"]}]
        new = [dict(old[1], signature="3", previous=[]), old[0].copy()]
        gb.keep_versions(old, new)
        self.assertEqual(new[0]["previous"], ["2", "0"])
        self.assertNotIn("previous", new[1])

    def test_legacy_post(self):
        self.post(1, 20, msg(1, "SNAPRACERS:aa.", age=20))
        self.run_bot()
        state = gb.CheckState(self.cfg["check_state"])
        old = state.items["1"]
        del old["uploaded"]
        item = old["items"][0]
        out = self.cfg["output_dir"]
        os.rename(os.path.join(out, item["file"]), os.path.join(out, "items/1-1.json"))
        item["file"] = "items/1-1.json"
        state.save()
        self.api.messages["1"].append(msg(2, "SNAPRACERS:aa.", age=10))
        self.run_bot()
        post = self.index()["posts"][0]
        self.assertNotIn("uploaded", post)
        self.assertNotIn("updated", post)
        self.assertEqual(post["first_posted"], old["posted"])
        self.check_files()
        self.api.messages["1"].append(msg(3, "SNAPRACERS:bb.", age=8))
        self.run_bot()
        post = self.index()["posts"][0]
        self.assertEqual(post["updated"], gb.iso(NOW - 8 * DAY))
        self.assertEqual(post["first_posted"], old["posted"])

    def test_edit_of_the_listed_message_waits_its_own_week(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.run_bot()
        self.api.messages["1"] = [msg(1, "SNAPRACERS:v2.", edited=gb.iso(NOW))]
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])
        self.now = NOW + 7.1 * DAY
        self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])
        self.assertEqual(self.index()["posts"][0]["updated"], gb.iso(NOW))

    def test_fewer_items_in_the_new_version_deletes_files(self):
        self.post(1, 20, msg(1, "SNAPRACERS:a1. SNAPRACERS:a2. SNAPRACERS:a3."))
        self.run_bot()
        self.assertEqual(len(self.files()), 3)
        self.api.messages["1"].append(msg(10, "SNAPRACERS:v2.", age=8))
        self.run_bot()
        self.check_files()

    def test_deleting_the_listed_message_takes_it_down(self):
        self.post(1, 9, msg(1, "", [att("p.png", "u")]), msg(10, "SNAPRACERS:abc.", age=9))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.api.messages["1"] = [msg(1, "", [att("p.png", "u")])]
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(self.files(), [])
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))

    def test_deleting_the_listed_message_with_a_ready_newer_one_replaces_it(self):
        self.post(1, 20, msg(1, "", [att("p.png", "u")]), msg(10, "SNAPRACERS:abc.", age=9))
        self.run_bot()
        self.api.messages["1"] = [msg(1), msg(20, "SNAPRACERS:v2.", age=8)]
        self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])

    def test_deleted_message_beyond_the_page_cap_is_checked_alone(self):
        self.post(1, 20, msg(1, "SNAPRACERS:abc.", age=9))
        self.run_bot()
        self.api.messages["1"] = [msg(100 + n, "chat", uid="u2") for n in range(5)]
        with mock.patch.object(gb, "MAX_MESSAGES", 3), mock.patch.object(gb, "MESSAGE_PAGE", 3):
            self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_thread_deleted(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.api.active = []
        del self.api.messages["1"]
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(self.files(), [])
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))

    def test_message_paging(self):
        self.post(1, 20, msg(1, "SNAPRACERS:abc.", age=10), *[msg(100 + n, "chat", uid="u2") for n in range(7)])
        with mock.patch.object(gb, "MESSAGE_PAGE", 3):
            self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_skipped_waits_for_an_edit(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc.", [att("a.json", "http://cdn/big", gb.MAX_FILE + 1)]))
        self.api.messages["1"][0]["content"] = ""
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).skipped["1"]["why"], "file too big")
        self.api.messages["1"] = [msg(1, "SNAPRACERS:abc.", edited=gb.iso(NOW - 8 * DAY))]
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_failed_download_skipped_and_run_goes_on(self):
        url = "http://cdn/x.json"
        self.api.files[url] = gb.DiscordError("HTTP 500")
        self.post(1, 9, msg(1, "", [att("a.json", url)]))
        self.post(2, 9, msg(2, "SNAPRACERS:abc."))
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])
        self.assertIn("download failed", gb.FetchState(self.cfg["fetch_state"]).skipped["1"]["why"])
        self.api.files[url] = b'{"a": 1}'
        self.run_bot()
        self.assertEqual(self.ids(), ["2"])

    def test_archived_paging(self):
        self.api.archived = [thread(1, 9), thread(2, 10), thread(3, 11)]
        self.api.messages = {k: [msg(int(k), "SNAPRACERS:abc.")] for k in "123"}
        with mock.patch.object(gb, "ARCHIVE_PAGE", 1):
            self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3"])
        pages = [c for c in self.api.calls if c[0].endswith("archived/public")]
        self.assertIn("before", pages[1][1])

    def test_archived_paging_same_timestamp(self):
        at = NOW - DAY
        self.api.archived = [thread(1, 9, archived_at=at + 5), thread(2, 10, archived_at=at),
                             thread(3, 11, archived_at=at), thread(4, 20)]
        self.api.messages = {k: [msg(int(k), "SNAPRACERS:abc.")] for k in "1234"}
        with mock.patch.object(gb, "ARCHIVE_PAGE", 2):
            self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3", "4"])

    def test_remove_blocks(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.run_bot()
        gb.remove(self.cfg, gb.FetchState(self.cfg["fetch_state"]), "1")
        self.publish()
        self.assertEqual(self.ids(), [])
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(self.files(), [])

    def test_discord_failure_leaves_queue(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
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
            if "/messages" in path:
                raise gb.DiscordError("boom")
            return orig(path, params)
        self.api.get = flaky
        with self.assertRaises(gb.DiscordError):
            self.fetch()
        self.assertFalse(os.path.exists(self.cfg["queue_dir"]))

    def test_dry_run_writes_nothing(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.assertEqual(len(self.fetch(dry=True)), 1)
        self.assertFalse(os.path.exists(self.cfg["queue_dir"]))
        self.fetch()
        self.assertEqual(len(self.publish(dry=True)), 1)
        self.assertFalse(os.path.exists(self.cfg["output_dir"]))


class FlagTest(Base):
    URL = "/channels/1/messages/1/reactions/%F0%9F%8F%81/@me"

    def listed(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.run_bot()

    def test_flag_added_once_and_removed_on_takedown(self):
        self.listed()
        self.flags()
        self.flags()
        self.assertEqual(self.api.sent, [("PUT", self.URL)])
        del self.api.messages["1"]
        self.run_bot()
        self.flags()
        self.flags()
        self.assertEqual(self.api.sent, [("PUT", self.URL), ("DELETE", self.URL)])
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).flagged, [])

    def test_nothing_before_the_index_exists(self):
        self.fetch()
        self.flags()
        self.assertEqual(self.api.sent, [])

    def test_dry_run_sends_nothing(self):
        self.listed()
        self.assertEqual(self.flags(dry=True), ["flag 1"])
        self.assertEqual(self.api.sent, [])

    def test_archived_thread_is_not_fatal_and_is_retried(self):
        self.listed()
        self.api.send_error = gb.DiscordError("HTTP 400", 400, 50083)
        self.flags()
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).flagged, [])
        self.now += 1.01 * DAY
        self.api.send_error = gb.DiscordError("HTTP 403", 403, 50013)
        self.flags()
        self.now += 1.01 * DAY
        self.api.send_error = None
        self.flags()
        self.assertEqual(len(self.api.sent), 3)
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).flagged, ["1"])

    def test_other_reaction_errors_are_not_fatal(self):
        self.listed()
        self.api.send_error = gb.DiscordError("HTTP 500", 500)
        self.flags()
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).flagged, [])

    def test_api_error_code_is_read(self):
        import urllib.error
        err = urllib.error.HTTPError("u", 400, "x", {}, io.BytesIO(b'{"code": 50083}'))
        with mock.patch("urllib.request.urlopen", side_effect=err):
            with self.assertRaises(gb.DiscordError) as cm:
                gb.Api("t").send("PUT", "/x")
        self.assertEqual((cm.exception.status, cm.exception.code), (400, 50083))


class ApiTest(unittest.TestCase):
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
    def test_index_v2_shape_and_order(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc.", name=None, user="uu"))
        self.api.active[0]["name"] = "x" * 200
        self.post(2, 8, msg(2, "SNAPRACERS:a1. SNAPRACERS:a2.", age=8))
        self.run_bot()
        idx = self.index()
        self.assertEqual(list(idx), ["version", "posts"])
        self.assertEqual(idx["version"], 2)
        posts = idx["posts"]
        self.assertEqual([p["id"] for p in posts], ["2", "1"])
        self.assertEqual(set(posts[0]), {"id", "title", "by", "posted", "added", "uploaded", "items"})
        self.assertEqual(posts[0]["title"], "Post 2")
        self.assertEqual(len(posts[1]["title"]), 120)
        self.assertEqual(posts[1]["by"], "uu")
        self.assertEqual(posts[0]["by"], "Sam")
        self.assertEqual(posts[0]["posted"], gb.iso(NOW - 8 * DAY))
        self.assertEqual(posts[0]["uploaded"], gb.iso(NOW - 8 * DAY))
        self.assertEqual(posts[0]["added"], gb.iso(NOW))
        self.assertEqual(len(posts[0]["items"]), 2)
        item = posts[0]["items"][0]
        self.assertEqual(set(item), {"kind", "name", "about", "game", "file", "size", "signature"})
        self.assertRegex(item["file"], r"^items/2-1-[0-9a-f]{16}\.json$")
        with open(os.path.join(self.cfg["output_dir"], item["file"])) as f:
            self.assertEqual(json.load(f)["clean"], "code")
        self.assertEqual(item["size"], os.path.getsize(os.path.join(self.cfg["output_dir"], item["file"])))

    def test_post_with_no_good_items_is_rejected_not_listed(self):
        self.post(1, 9, msg(1, "SNAPRACERS:bad. SNAPRACERS:bad2."))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).decided["1"]["outcome"], "rejected")

    def test_bad_items_left_out_of_a_good_post(self):
        self.post(1, 9, msg(1, "SNAPRACERS:bad. SNAPRACERS:abc."))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])

    def test_rejection_retried_after_version_change(self):
        self.post(1, 9, msg(1, "SNAPRACERS:needs2."))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).decided["1"]["game"], "1")
        with mock.patch.object(gb.Checker, "run", wraps=gb.Checker(self.cfg["checker"]).run) as run:
            self.publish()  # same version: only the probe runs
            self.assertEqual(run.call_count, 1)
        self.run_bot()
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))
        self.set_game("2")
        self.run_bot()  # publish finds the new version
        self.run_bot()  # fetch queues the post again
        self.assertEqual(self.ids(), ["1"])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).decided["1"]["outcome"], "listed")

    def test_rejection_retried_after_a_newer_message(self):
        self.post(1, 9, msg(1, "SNAPRACERS:bad."))
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.api.messages["1"].append(msg(10, "SNAPRACERS:abc.", age=8))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])

    def test_rejected_new_version_keeps_the_old_one(self):
        self.post(1, 20, msg(1, "SNAPRACERS:abc."))
        self.run_bot()
        self.api.messages["1"].append(msg(10, "SNAPRACERS:bad.", age=8))
        self.run_bot()
        self.assertEqual(self.names("1"), ["code"])
        self.check_files()
        self.assertNotIn("updated", self.index()["posts"][0])
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).decided["1"]["outcome"], "rejected")

    def test_checker_crash_gives_up_after_three(self):
        self.post(1, 9, msg(1, "SNAPRACERS:crash."))
        for _ in range(5):
            self.run_bot()
        st = gb.CheckState(self.cfg["check_state"])
        self.assertIn("checker failed 3 times", st.decided["1"]["why"])
        self.assertNotIn("1", st.checked)
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))
        self.set_game("2")
        self.run_bot()
        self.run_bot()
        self.assertEqual(gb.CheckState(self.cfg["check_state"]).checked["1"]["tries"], 1)

    def test_publish_has_no_token_or_network(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.fetch()
        with mock.patch("urllib.request.urlopen", side_effect=AssertionError("network")):
            self.publish()
        self.assertEqual(self.ids(), ["1"])

    def test_write_atomic_mode(self):
        path = os.path.join(self.tmp.name, "w", "a.json")
        gb.write_atomic(path, b"x", 0o640)
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o640)
        self.assertEqual(os.listdir(os.path.dirname(path)), ["a.json"])


class Clock:
    def __init__(self):
        self.t = 0.0

    def __call__(self):
        return self.t


class SlowChecker(gb.Checker):
    """The stub checker, with each run taking step seconds on clock."""

    def __init__(self, cmd, clock, step):
        super().__init__(cmd)
        self.clock, self.step, self.runs = clock, step, 0

    def run(self, text):
        self.clock.t += self.step
        self.runs += 1
        return super().run(text)


class RunLimitTest(Base):
    def queue_files(self):
        d = os.path.join(self.cfg["queue_dir"], "items")
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    def test_fetch_spreads_posts_over_runs_oldest_first(self):
        for n in range(1, 13):
            self.post(n, 30, msg(n, "SNAPRACERS:abc.", age=30 - n))
        self.fetch()
        st = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual(sorted(st.queued, key=int), [str(n) for n in range(1, 11)])
        self.fetch()
        self.assertEqual(len(gb.FetchState(self.cfg["fetch_state"]).queued), 12)

    def test_fetch_download_budget(self):
        for n in range(1, 5):
            self.api.files["u%d" % n] = b'{"n": %d}' % n + b" " * 990
            self.post(n, 30, msg(n, "", [att("a.json", "u%d" % n, 1000)], age=30 - n))
        with mock.patch.object(gb, "MAX_RUN_BYTES", 2500):
            self.fetch()
            self.assertEqual(self.api.downloads, ["u1", "u2"])
            self.fetch()
            self.assertEqual(self.api.downloads, ["u1", "u2", "u3", "u4"])

    def test_state_saved_after_each_post(self):
        for n in range(1, 5):
            self.api.files["u%d" % n] = b'{"n": %d}' % n
            self.post(n, 30, msg(n, "", [att("a.json", "u%d" % n)], age=30 - n))
        self.api.files["u3"] = RuntimeError("killed")
        with self.assertRaises(RuntimeError):
            self.fetch()
        self.assertEqual(sorted(gb.FetchState(self.cfg["fetch_state"]).queued), ["1", "2"])
        self.assertEqual(self.queue_files(), ["1.json", "2.json"])
        self.api.files["u3"] = b'{"n": 3}'
        self.api.downloads = []
        self.run_bot()
        self.assertEqual(self.api.downloads, ["u3", "u4"])
        self.assertEqual(sorted(self.ids()), ["1", "2", "3", "4"])

    def test_queue_sources_go_after_a_decision(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.post(2, 9, msg(2, "SNAPRACERS:bad."))
        self.run_bot()
        self.assertEqual(self.queue_files(), ["1.json", "2.json"])
        self.fetch()
        self.assertEqual(self.queue_files(), [])
        st = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual(st.queued, {})
        self.assertEqual(st.listed, {"1": {"msg": "1", "edited": ""}})
        self.run_bot()
        self.assertEqual(self.queue_files(), [])
        self.assertEqual(self.ids(), ["1"])

    def test_publish_reads_only_the_entry_it_checks(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.post(2, 9, msg(2, "SNAPRACERS:abc."))
        self.run_bot()
        with mock.patch.object(gb, "read_entry", wraps=gb.read_entry) as read:
            self.publish()
            self.assertEqual(read.call_count, 2)
        self.fetch()
        with mock.patch.object(gb, "read_entry", wraps=gb.read_entry) as read:
            self.publish()
            self.assertEqual(read.call_count, 0)

    def test_publish_time_budget_stops_and_resumes(self):
        for n in range(1, 5):
            self.post(n, 30, msg(n, "SNAPRACERS:abc.", age=30 - n))
        self.fetch()
        clock = Clock()
        checker = SlowChecker(self.cfg["checker"], clock, 100)
        with mock.patch.object(gb, "RUN_BUDGET", 250):
            st = gb.CheckState(self.cfg["check_state"])
            changes = gb.publish(self.cfg, checker, st, now=self.now, clock=clock)
            self.assertIn("out of time", changes[-1])
            self.assertEqual(sorted(self.ids()), ["1", "2"])
            self.assertEqual(sorted(gb.CheckState(self.cfg["check_state"]).items), ["1", "2"])
            st = gb.CheckState(self.cfg["check_state"])
            gb.publish(self.cfg, checker, st, now=self.now, clock=clock)
        self.assertEqual(sorted(self.ids()), ["1", "2", "3", "4"])

    def test_publish_saves_after_each_post(self):
        for n in range(1, 4):
            self.post(n, 30, msg(n, "SNAPRACERS:abc.", age=30 - n))
        self.fetch()
        orig = gb.Checker.run
        calls = []

        def run(checker, text):
            calls.append(text)
            if len(calls) == 4:
                raise KeyboardInterrupt()
            return orig(checker, text)
        with mock.patch.object(gb.Checker, "run", run), self.assertRaises(KeyboardInterrupt):
            self.publish()
        self.assertEqual(sorted(self.ids()), ["1", "2"])
        self.assertEqual(sorted(gb.CheckState(self.cfg["check_state"]).decided), ["1", "2"])
        self.publish()
        self.assertEqual(sorted(self.ids()), ["1", "2", "3"])

    def test_slow_post_rejected_and_not_retried(self):
        codes = " ".join("SNAPRACERS:c%d." % n for n in range(10))
        self.post(1, 9, msg(1, codes))
        self.post(2, 9, msg(2, "SNAPRACERS:abc."))
        self.fetch()
        clock = Clock()
        checker = SlowChecker(self.cfg["checker"], clock, 100)
        gb.publish(self.cfg, checker, gb.CheckState(self.cfg["check_state"]), now=self.now, clock=clock)
        st = gb.CheckState(self.cfg["check_state"])
        self.assertEqual(st.decided["1"]["why"], "too slow to check")
        self.assertEqual(self.ids(), ["2"])
        self.fetch()
        checker.runs = 0
        gb.publish(self.cfg, checker, gb.CheckState(self.cfg["check_state"]), now=self.now, clock=clock)
        self.assertEqual(checker.runs, 1)  # the probe
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))
        self.api.messages["1"] = [msg(1, "SNAPRACERS:abc.", edited=gb.iso(NOW - 8 * DAY))]
        self.run_bot()
        self.assertEqual(sorted(self.ids()), ["1", "2"])


class TakedownTest(Base):
    def test_deleting_listed_message_after_a_rejected_newer_one(self):
        self.post(1, 30, msg(1, "", [att("p.png", "u")]), msg(10, "SNAPRACERS:abc.", age=20))
        self.run_bot()
        self.api.messages["1"].append(msg(20, "SNAPRACERS:bad.", age=8))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.run_bot()
        self.api.messages["1"] = [m for m in self.api.messages["1"] if m["id"] != "10"]
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_deleting_listed_message_with_a_skipped_newer_one(self):
        self.post(1, 30, msg(1, "SNAPRACERS:abc.", age=20))
        self.run_bot()
        self.api.messages["1"].append(msg(20, "", [att("a.json", "big", gb.MAX_FILE + 1)], age=8))
        self.run_bot()
        self.assertEqual(self.ids(), ["1"])
        self.assertEqual(gb.FetchState(self.cfg["fetch_state"]).skipped["1"]["why"], "file too big")
        self.api.messages["1"] = [m for m in self.api.messages["1"] if m["id"] != "1"]
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_deleting_listed_message_when_the_newer_one_fails_to_download(self):
        self.post(1, 30, msg(1, "SNAPRACERS:abc.", age=20))
        self.run_bot()
        self.api.files["x"] = gb.DiscordError("HTTP 500")
        self.api.messages["1"] = [msg(20, "", [att("a.json", "x")], age=8)]
        self.run_bot()
        self.assertEqual(self.ids(), [])

    def test_deleting_listed_message_while_the_newer_one_waits_for_the_budget(self):
        self.post(1, 30, msg(1, "SNAPRACERS:abc.", age=20))
        self.run_bot()
        self.post(2, 30, msg(2, "SNAPRACERS:abc.", age=20))
        self.api.messages["1"] = [msg(20, "SNAPRACERS:v2.", age=8)]
        with mock.patch.object(gb, "MAX_RUN_VERSIONS", 1):
            self.run_bot()
            self.assertEqual(self.ids(), ["2"])
            self.run_bot()
        self.assertEqual(self.names("1"), ["code2"])

    def test_queued_newer_version_rejected_after_listed_message_deleted(self):
        self.post(1, 30, msg(1, "SNAPRACERS:abc.", age=20))
        self.run_bot()
        self.api.messages["1"] = [msg(20, "SNAPRACERS:bad.", age=8)]
        self.fetch()
        st = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual(st.gone, ["1"])
        self.assertEqual(self.ids(), ["1"])
        self.publish()
        self.assertEqual(self.ids(), [])
        self.run_bot()
        st = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual((st.gone, st.listed, st.queued), ([], {}, {}))
        self.assertEqual(self.ids(), [])

    def test_queued_message_deleted_before_it_is_checked(self):
        self.post(1, 30, msg(1, "", [att("p.png", "u")]), msg(10, "SNAPRACERS:abc.", age=20))
        self.fetch()
        self.assertTrue(os.path.exists(gb.queue_path(self.cfg, "1")))
        self.api.messages["1"] = [msg(1, "", [att("p.png", "u")])]
        self.run_bot()
        self.assertEqual(self.ids(), [])
        self.assertFalse(os.path.exists(gb.queue_path(self.cfg, "1")))


class FlagRetryTest(Base):
    def test_archived_thread_retried_once_a_day(self):
        self.post(1, 9, msg(1, "SNAPRACERS:abc."))
        self.run_bot()
        self.api.send_error = gb.DiscordError("HTTP 400", 400, 50083)
        for _ in range(5):
            self.flags()
            self.now += 3600
        self.assertEqual(len(self.api.sent), 1)
        self.now += DAY
        self.api.send_error = None
        self.flags()
        self.assertEqual(len(self.api.sent), 2)
        st = gb.FetchState(self.cfg["fetch_state"])
        self.assertEqual((st.flagged, st.flag_failed), (["1"], {}))


if __name__ == "__main__":
    unittest.main()
