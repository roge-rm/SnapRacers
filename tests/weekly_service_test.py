"""Run with heavy build python3 -B tests/weekly_service_test.py."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from copy import deepcopy
from datetime import datetime, timezone
from pathlib import Path
from hashlib import sha256
import sqlite3
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/weekly"))
from weekly import Service, WEEK, Refused, catalogue, moderate


class Weekly(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cat = catalogue(ROOT / "data")

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "test.sqlite"
        self.now = datetime(2026, 12, 28, tzinfo=timezone.utc).timestamp()
        self.api = Service(self.path, deepcopy(self.cat), lambda: self.now)
        self.event = self.api.request("board", {})["event"]
        self.week = self.event["week"]

    def start(self, token=""):
        return self.api.request("start", dict(week=self.week, rules=1.0), token)

    def run_body(self, start, lap=30000):
        return dict(week=self.week, rules=1, name=start["name"], attempt=start["attempt"], time=(lap*3+1000)//10,
                    first_ms=1000, laps_ms=[lap]*3, course=self.event["course"])

    def post(self, start, lap=30000):
        self.now += 120
        return self.api.request("post", self.run_body(start, lap), start["token"])

    def test_cycles(self):
        last = []
        for _ in range(3):
            seen = set()
            for i in range(96):
                event = self.api.request("board", {})["event"]
                self.assertEqual(event["ends"], self.now + WEEK)
                course = event["course"]
                self.assertNotIn(course, last)
                self.assertNotIn(course, seen)
                self.assertEqual(len(event["course_sha256"]), 64)
                seen.add(course)
                last = last[-3:] + [course]
                self.now += WEEK

    def test_restart_and_rollover(self):
        start = self.start()
        self.assertEqual(self.week, "2026-12-28")
        self.api = Service(self.path, self.cat, lambda: self.now)
        self.assertEqual(self.event, self.api.request("board", {})["event"])
        self.now += WEEK
        with ThreadPoolExecutor(2) as pool:
            a,b = pool.map(lambda _: self.api.request("board", {})["event"], range(2))
        self.assertEqual(a,b)
        self.assertEqual(a["week"], "2027-01-04")
        self.assertEqual(self.event, self.api.request("board", dict(previous=True))["event"])
        with self.assertRaisesRegex(Refused,"ended"):
            self.post(start)
        self.now += 10*WEEK
        self.api.request("board", {})
        with closing(sqlite3.connect(self.path)) as db, db:
            self.assertEqual(db.execute("SELECT COUNT(*) FROM events").fetchone()[0], 12)

    def test_new_stock_at_next_cycle(self):
        for kart in self.api.cat["karts"]:
            kart["id"] = "new"
        self.now += WEEK
        self.assertNotEqual(self.api.request("board", {})["event"]["kart"], "new")
        self.now += WEEK*95
        self.assertEqual(self.api.request("board", {})["event"]["kart"], "new")

    def test_ranking_and_privacy(self):
        first, second, third, fourth = [self.start() for _ in range(4)]
        token = fourth["token"]
        name = self.api.request("shuffle", {}, token)["name"]
        self.assertEqual(self.post(fourth)["status"], "name_changed")
        self.assertEqual(self.api.request("board", {})["total"], 0)
        fourth["name"] = name
        for player, lap in zip((first, second, third, fourth), (22000, 23000, 23000, 24000)):
            self.post(player, lap)
        board = self.api.request("board", {}, token)
        self.assertEqual([r["rank"] for r in board["rows"]], [1,2,2,4])
        self.assertEqual(board["mine"], dict(name=name,time=7300,rank=4,gap=300))
        self.assertNotIn(token, str(board))
        self.assertEqual(self.api.request("board",dict(offset=3))["rows"][0]["name"], name)
        self.assertEqual(self.post(self.start(token))["status"], "slower")
        self.assertEqual(self.post(self.start(token), 20000)["mine"]["rank"], 1)
        with self.assertRaisesRegex(Refused,"unauthorized"):
            self.api.request("shuffle",{},token)
        self.api.request("remove",{},token)
        self.assertEqual(self.api.request("board",{},token)["total"], 3)
        self.assertNotEqual(self.start(token)["token"],token)

    def test_invalid_and_concurrent(self):
        start = self.start()
        token = start["token"]
        body = self.run_body(start)
        with self.assertRaisesRegex(Refused,"invalid"):
            self.api.request("post",body,token)
        self.now += 150
        for patch in (dict(time=1),dict(first_ms=-1),dict(laps_ms=[]),
                      dict(rules=2),dict(course="other"),dict(attempt="bad")):
            with self.assertRaises(Refused):
                self.api.request("post",dict(body,**patch),token)
        with ThreadPoolExecutor(2) as pool:
            a,b = pool.map(lambda _: self.api.request("post",body,token), range(2))
        self.assertEqual(a,b)
        self.assertEqual(a["status"],"posted")
        self.now += 20
        self.assertEqual(self.api.request("post",body,token)["now"], self.now)
        with self.assertRaisesRegex(Refused,"invalid"):
            self.post(start,22000)
        start = self.start(token)
        self.now += 3600
        with self.assertRaisesRegex(Refused,"expired"):
            self.post(start)

    def test_hold_and_remove(self):
        start = self.start()
        self.assertEqual(self.post(start,5000)["status"], "held")
        self.assertEqual(self.api.request("board",{})["total"],0)
        moderate(self.path,"approve",self.week,start["name"])
        self.assertEqual(self.api.request("board",{})["total"],1)
        moderate(self.path,"hide",self.week,start["name"])
        self.assertEqual(self.api.request("board",{})["total"],0)
        moderate(self.path,"cancel",self.week,None)
        with self.assertRaisesRegex(Refused,"cancelled"):
            self.start()

    def test_limits_and_retention(self):
        start = self.start()
        self.post(start)
        for _ in range(30):
            self.start()
        with self.assertRaisesRegex(Refused,"limited"):
            self.start()
        self.now += WEEK
        self.assertEqual(self.api.request("board",dict(previous=True))["total"],1)
        self.now += WEEK
        self.assertEqual(self.api.request("board",dict(previous=True))["total"],0)
        with closing(sqlite3.connect(self.path)) as db, db:
            self.assertEqual(db.execute("SELECT COUNT(*) FROM players").fetchone()[0], 31)
            for table in ("attempts","held","scores"):
                self.assertEqual(db.execute("SELECT COUNT(*) FROM " + table).fetchone()[0],0)

    def test_name_rules_and_concurrent_claims(self):
        short = self.api.request("name", dict(name="rm"))
        self.assertEqual(short["name"], "rm")
        self.assertTrue(self.api.request("name", dict(name="RM"))["taken"])
        for name in [None, "a", " a ", "--", "a+b", "a" * 17, "___", "red\nfox", "Zoë"]:
            with self.assertRaisesRegex(Refused, "bad_name"):
                self.api.request("name", dict(name=name))
        for name in ["Admin", "S_t_a_f_f", "F-u-c-K", "Sh1t", "Official"]:
            with self.assertRaisesRegex(Refused, "reserved"):
                self.api.request("name", dict(name=name))
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(lambda n: self.api.request("name", dict(name=n)),
                                    ["  Blue  Sky  ", "blue sky"]))
        winner, loser = sorted(results, key=lambda r: r.get("taken", False))
        self.assertTrue(loser["taken"])
        self.assertEqual(winner["name"].lower(), "blue sky")
        self.assertNotIn("token", loser)
        self.assertEqual(len(loser["suggestions"]), 3)
        for name in loser["suggestions"]:
            self.assertEqual(self.api.request("name", dict(name=name))["name"], name)
        self.assertFalse(self.api.request("board", {})["rows"])

    def test_rename_and_previous_results(self):
        start = self.start()
        token = start["token"]
        self.assertFalse(start["chosen"])
        self.post(start)
        chosen = self.api.request("name", dict(name="Pine"), token)
        self.assertEqual(chosen["rename_at"], self.now + WEEK)
        self.assertTrue(self.start(token)["chosen"])
        for action in [dict(name="Juniper"), dict(random=True)]:
            blocked = self.api.request("name", action, token)
            self.assertNotIn("name", blocked)
            self.assertEqual(blocked["rename_at"], chosen["rename_at"])
        with self.assertRaisesRegex(Refused, "unauthorized"):
            self.api.request("shuffle", {}, token)
        self.assertEqual(self.post(start)["status"], "name_changed")
        self.assertEqual(self.api.request("board", {}, token)["mine"]["name"], "Pine")
        self.now = chosen["rename_at"]
        board = self.api.request("board", {}, token)
        self.assertTrue(board["chosen"])
        self.assertEqual(board["rename_at"], 0)
        self.assertEqual(board["racing_name"], "Pine")
        suggested = self.api.request("name", dict(suggest=True), token)["name"]
        self.assertLessEqual(len(suggested), 16)
        self.assertEqual(self.api.request("board", {}, token)["racing_name"], "Pine")
        new = self.api.request("name", dict(random=True), token)["name"]
        self.assertEqual(self.api.request("board", dict(previous=True))["rows"][0]["name"], new)
        self.assertIn("token", self.api.request("name", dict(name="Pine")))

    def test_recovery(self):
        token = self.api.request("name", dict(name="Paddy"))["token"]
        race = self.start(token)
        self.post(race)
        self.post(self.start(token), 5000)
        old = self.api.request("code", {}, token)["code"]
        code = self.api.request("code", {}, token)["code"]
        self.assertEqual(len(code), 39)
        with closing(sqlite3.connect(self.path)) as db, db:
            self.assertEqual(db.execute("SELECT recovery FROM players").fetchone()[0],
                             sha256(code.replace("-", "").encode()).hexdigest())
        for bad in [None, old, "0" * 32]:
            with self.assertRaisesRegex(Refused, "bad_code"):
                self.api.request("recover", dict(code=bad))
        self.api = Service(self.path, self.cat, lambda: self.now)
        restored = self.api.request("recover", dict(code=code.upper().replace("-", " ")))
        new = restored["token"]
        self.assertNotEqual(token, new)
        self.assertTrue(restored["chosen"])
        self.assertEqual(restored["rename_at"], race["rename_at"])
        with self.assertRaisesRegex(Refused, "bad_code"):
            self.api.request("recover", dict(code=code))
        with self.assertRaisesRegex(Refused, "unauthorized"):
            self.api.request("code", {}, token)
        with self.assertRaisesRegex(Refused, "expired"):
            self.api.request("post", self.run_body(race), new)
        with self.assertRaisesRegex(Refused, "unauthorized"):
            self.api.request("remove", {}, token)
        self.assertEqual(self.api.request("board", {}, new)["mine"]["name"], "Paddy")
        moderate(self.path, "approve", self.week, "Paddy")
        self.assertEqual(self.api.request("board", {}, new)["mine"]["time"], 1600)
        code = self.api.request("code", {}, new)["code"]
        self.api.request("remove", {}, new)
        with self.assertRaisesRegex(Refused, "bad_code"):
            self.api.request("recover", dict(code=code))

    def test_lost_reply(self):
        first = self.api.request("prepare", {})["token"]
        self.api.request("name", dict(name="Willow", destination=first))
        self.assertEqual(self.api.request("resolve", {}, first)["name"], "Willow")
        code = self.api.request("code", {}, first)["code"]
        aborted = self.api.request("prepare", {})["token"]
        self.assertFalse(self.api.request("resolve", {}, aborted)["active"])
        with self.assertRaisesRegex(Refused, "unauthorized"):
            self.api.request("recover", dict(code=code, destination=aborted))
        second = self.api.request("prepare", {})["token"]
        self.api.request("recover", dict(code=code, destination=second))
        self.assertEqual(self.api.request("resolve", {}, second)["name"], "Willow")
        self.assertFalse(self.api.request("resolve", {}, first)["active"])

    def test_expiry(self):
        claim = dict(name="Zebra")
        token = self.api.request("name", claim)["token"]
        self.now += WEEK
        self.api.request("board", {}, token)
        self.now += 90 * 86400 - 1
        self.assertTrue(self.api.request("name", claim)["taken"])
        self.now += 1
        self.assertNotEqual(self.api.request("name", claim)["token"], token)

    def test_upgrade(self):
        token = "legacy"
        name = "Silver Falcon 1000"
        with closing(sqlite3.connect(self.path)) as db, db:
            db.execute("DROP TABLE players")
            db.execute("CREATE TABLE players (id TEXT PRIMARY KEY, name TEXT UNIQUE, touched TEXT, locked INTEGER)")
            db.execute("INSERT INTO players VALUES (?,?,?,1)", (sha256(token.encode()).hexdigest(), name, self.week))
        self.api = Service(self.path, self.cat, lambda: self.now)
        self.assertEqual(self.start(token)["name"], name)
        self.assertFalse(self.api.request("name", dict(name=name), token)["chosen"])
        self.assertEqual(self.api.request("name", dict(name="Falcon"), token)["name"], "Falcon")


if __name__ == "__main__":
    unittest.main()
