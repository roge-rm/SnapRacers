"""Run with heavy build python3 -B tests/weekly_service_test.py."""

from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from datetime import datetime, timezone
from pathlib import Path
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
        with sqlite3.connect(self.path) as db:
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
        with sqlite3.connect(self.path) as db:
            for table in ("players","attempts","held","scores"):
                self.assertEqual(db.execute("SELECT COUNT(*) FROM " + table).fetchone()[0],0)


if __name__ == "__main__":
    unittest.main()
