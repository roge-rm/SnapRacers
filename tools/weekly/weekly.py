#!/usr/bin/env python3
"""SnapRacers weekly challenges. Run on loopback behind the HTTPS proxy."""

import argparse
from collections import Counter
from contextlib import closing
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import math
from pathlib import Path
import random
import re
import secrets
import sqlite3
import time


WEEK = 7 * 86400
RULES = 1
PAGE = 25


def catalogue(data):
    def design(path, field):
        raw = path.read_bytes()
        doc = json.loads(raw)
        if not doc.get("name") or not doc.get(field) or not re.fullmatch("[a-zA-Z0-9_-]+", path.stem):
            raise ValueError(path)
        return dict(id=path.stem, sha256=sha256(raw).hexdigest()), doc

    def stock(folder, field):
        return [design(f, field)[0] for f in sorted((data / folder).glob("*.json"))]

    cups = {"classic": [], "world": []}
    seen = set()
    for cup in json.loads((data / "grand_prix.json").read_bytes())["cups"]:
        tracks = []
        for key in cup["tracks"]:
            track, doc = design(data / "tracks" / (key + ".json"), "pieces")
            if key in seen or type(doc["laps"]) is not int or not 1 <= doc["laps"] <= 20:
                raise ValueError(key)
            seen.add(key)
            tracks.append(dict(track, laps=doc["laps"]))
        if len(tracks) != 4:
            raise ValueError(cup["id"])
        cups[cup["page"]].append(tracks)
    karts = stock("karts/stock", "parts")
    drivers = stock("characters/roster", "torso")
    if not all((karts, drivers, cups["classic"], cups["world"])):
        raise ValueError("Incomplete stock catalogue")
    return dict(rules=RULES, cups=cups, karts=karts, drivers=drivers)


def cycle(cat, recent):
    # One course per cup per round. Deal Classic and World alternately.
    pools = [[random.sample(cup, len(cup)) for cup in cups] for cups in cat["cups"].values()]
    for pool in pools:
        for cup in pool:
            if cup[0]["id"] in recent:
                for i, track in enumerate(cup):
                    if track["id"] not in recent:
                        cup[0], cup[i] = track, cup[0]
                        break
    result = []
    for i in range(4):
        for pool in pools:
            random.shuffle(pool)
        for n in range(max(map(len, pools))):
            for pool in pools:
                if n < len(pool):
                    result.append(pool[n][i])
    return result


def monday(now):
    today = datetime.fromtimestamp(now, timezone.utc).date()
    return today - timedelta(days=today.weekday())


def advance(db, cat, today):
    record = db.execute("SELECT state FROM rotation").fetchone()
    if record:
        state = json.loads(record[0])
        day = datetime.fromisoformat(state["week"]).date() + timedelta(days=7)
    else:
        state = dict(recent=[], courses=[], karts=[], drivers=[])
        day = today
    if day > today:
        return
    while day <= today:
        if not state["courses"] or state["rules"] != cat["rules"]:
            state.update(courses=cycle(cat, state["recent"]), rules=cat["rules"],
                         stock={k: cat[k] for k in ("karts", "drivers")}, karts=[], drivers=[])
        track = state["courses"].pop(0)
        state["recent"] = state["recent"][-3:] + [track["id"]]
        state["week"] = day.isoformat()
        ends = int(datetime.combine(day, datetime.min.time(), timezone.utc).timestamp()) + WEEK
        event = dict(week=state["week"], course=track["id"], course_sha256=track["sha256"],
                     laps=track["laps"], rules=state["rules"], ends=ends, cancelled=False,
                     layout="normal", weather="clear", daytime=True, slot=0)
        for kind in ("driver", "kart"):
            key = kind + "s"
            if not state[key]:
                state[key] = state["stock"][key].copy()
                random.shuffle(state[key])
            choice = state[key].pop()
            event[kind] = choice["id"]
            event[kind + "_sha256"] = choice["sha256"]
        db.execute("INSERT INTO events VALUES (?,?)", (event["week"], json.dumps(event)))
        day += timedelta(days=7)
    db.execute("REPLACE INTO rotation VALUES (1,?)", (json.dumps(state),))
    cutoff = (today - timedelta(days=7)).isoformat()
    db.execute("DELETE FROM scores WHERE week < ?", (cutoff,))
    db.execute("DELETE FROM held WHERE week < ?", (cutoff,))
    db.execute("DELETE FROM players WHERE touched < ? AND id NOT IN (SELECT player FROM scores)", (cutoff,))


SCHEMA = """
CREATE TABLE IF NOT EXISTS rotation (id INTEGER PRIMARY KEY, state TEXT);
CREATE TABLE IF NOT EXISTS events (week TEXT PRIMARY KEY, event TEXT);
CREATE TABLE IF NOT EXISTS players (id TEXT PRIMARY KEY, name TEXT UNIQUE, touched TEXT, locked INTEGER);
CREATE TABLE IF NOT EXISTS attempts (id TEXT PRIMARY KEY, player TEXT, week TEXT, started REAL,
                                     expires INTEGER, body TEXT, reply TEXT);
CREATE TABLE IF NOT EXISTS scores (week TEXT, player TEXT, time INTEGER, PRIMARY KEY (week, player));
CREATE TABLE IF NOT EXISTS held (week TEXT, player TEXT, time INTEGER, splits TEXT,
                                 PRIMARY KEY (week, player));
CREATE INDEX IF NOT EXISTS standings ON scores(week,time);
"""


class Refused(Exception):
    pass


def integer(v):
    if type(v) not in (int, float) or not 0 <= v <= 2**31 or v != int(v):
        raise Refused("invalid")
    return int(v)


def name_for(db):
    for _ in range(50):
        colour = secrets.choice("Blue Red Green Gold Silver Violet Amber White Black Coral Aqua Lime".split())
        noun = secrets.choice("Fox Jet Falcon Comet Star Hare Bear Wolf Moose Lynx Owl Rocket".split())
        name = f"{colour} {noun} {secrets.randbelow(9000)+1000}"
        if not db.execute("SELECT 1 FROM players WHERE name=?", (name,)).fetchone():
            return name
    raise Refused("limited")


def standings(db, week, player, offset=0):
    args = (week,)
    total = db.execute("SELECT COUNT(*) FROM scores WHERE week=?", args).fetchone()[0]
    rows = db.execute("""SELECT name, time, rank() OVER (ORDER BY time) AS rank
                         FROM scores JOIN players ON player=id WHERE week=?
                         ORDER BY time,name LIMIT ? OFFSET ?""", (week, PAGE, offset))
    mine = {}
    personal = db.execute("""SELECT name,time FROM scores JOIN players ON player=id
                             WHERE week=? AND player=?""", (week, player)).fetchone()
    if personal:
        name, best = personal
        n, faster = db.execute("SELECT COUNT(*),MAX(time) FROM scores WHERE week=? AND time<?",
                               (week, best)).fetchone()
        mine = dict(name=name, time=best, rank=n+1, gap=best-faster if faster else 0)
    return dict(total=total, mine=mine, rows=[dict(r) for r in rows])


class Service:
    def __init__(self, path, cat, clock=time.time):
        self.path, self.cat, self.clock = path, cat, clock
        with closing(sqlite3.connect(path)) as db:
            db.executescript(SCHEMA)
        self.rates = Counter()
        self.minute = None

    def request(self, action, body, token="", address="local"):
        if not isinstance(body, dict):
            raise Refused("invalid")
        # Consume attempts and replace bests in the same transaction.
        with closing(sqlite3.connect(self.path)) as db, db:
            db.row_factory = sqlite3.Row
            db.execute("BEGIN IMMEDIATE")
            now = self.clock()
            today = monday(now)
            if self.minute != now // 60:
                self.rates.clear()
                self.minute = now // 60
            self.rates[address, action] += 1
            if self.rates[address, action] > (120 if action == "board" else 30):
                raise Refused("limited")
            advance(db, self.cat, today)
            db.execute("DELETE FROM attempts WHERE expires<=?", (now,))
            # Rejecting a late result must not roll back the new week.
            db.commit()
            db.execute("BEGIN IMMEDIATE")
            player = sha256(token.encode()).hexdigest()
            who = db.execute("SELECT * FROM players WHERE id=?", (player,)).fetchone()
            if action == "remove":
                db.execute("DELETE FROM scores WHERE player=?", (player,))
                db.execute("DELETE FROM held WHERE player=?", (player,))
                db.execute("DELETE FROM attempts WHERE player=?", (player,))
                db.execute("DELETE FROM players WHERE id=?", (player,))
                return dict(removed=True)
            if action == "shuffle":
                if not who or who["locked"]:
                    raise Refused("unauthorized")
                name = name_for(db)
                db.execute("UPDATE players SET name=? WHERE id=?", (name, player))
                return dict(name=name)
            if action == "board" and body.get("previous"):
                today -= timedelta(days=7)
            week = today.isoformat()
            row = db.execute("SELECT event FROM events WHERE week=?", (week,)).fetchone()
            if not row:
                raise Refused("empty")
            event = json.loads(row[0])
            if event["cancelled"]:
                raise Refused("cancelled")
            if action == "board":
                board = standings(db, week, player, integer(body.get("offset", 0)))
                return dict(event=event, now=int(now), **board)
            if body.get("week") != week:
                raise Refused("ended")
            if integer(body.get("rules")) != event["rules"]:
                raise Refused("rules")
            if action == "start":
                if not who:
                    token = secrets.token_urlsafe(32)
                    player = sha256(token.encode()).hexdigest()
                    name = name_for(db)
                    db.execute("INSERT INTO players VALUES (?,?,?,0)", (player, name, week))
                else:
                    name = who["name"]
                    db.execute("UPDATE players SET touched=? WHERE id=?", (week, player))
                attempt = secrets.token_urlsafe(24)
                expires = min(event["ends"], int(now)+3600)
                db.execute("INSERT INTO attempts VALUES (?,?,?,?,?,NULL,NULL)",
                           (attempt, player, week, now, expires))
                return dict(now=int(now), attempt=attempt, expires=expires, token=token, name=name,
                            name_locked=bool(who and who["locked"]))
            if action != "post" or not who:
                raise Refused("unauthorized")
            return self.post(db, body, player, event, now, who["name"])

    def post(self, db, body, player, event, now, name):
        week = event["week"]
        if not isinstance(body.get("attempt"), str) or body.get("course") != event["course"]:
            raise Refused("invalid")
        attempt = db.execute("SELECT * FROM attempts WHERE id=? AND player=? AND week=?",
                             (body["attempt"], player, week)).fetchone()
        if not attempt:
            raise Refused("expired")
        laps = body.get("laps_ms")
        if not isinstance(laps, list) or len(laps) != event["laps"]:
            raise Refused("invalid")
        laps = [integer(ms) for ms in laps]
        first = integer(body.get("first_ms"))
        score = integer(body.get("time"))
        if body.get("name") != name:
            return dict(status="name_changed", name=name, now=int(now))
        data = json.dumps([score, first, laps])
        if attempt["reply"]:
            if data != attempt["body"]:
                raise Refused("invalid")
            return dict(json.loads(attempt["reply"]), now=int(now))
        elapsed = first + sum(laps)
        # The clock and each split are rounded separately.
        if not score or not first or not min(laps) or abs(elapsed-10*score) > 5 + math.ceil((len(laps)+1)/2):
            raise Refused("invalid")
        if elapsed > (now-attempt["started"]+1)*1000:
            raise Refused("invalid")
        # Hold very short laps for review. This is a sanity check on reported times.
        if min(laps) < 10000 or first < 100:
            db.execute("""INSERT INTO held VALUES (?,?,?,?)
                ON CONFLICT(week,player) DO UPDATE SET time=excluded.time,splits=excluded.splits
                WHERE excluded.time<held.time""", (week, player, score, data))
            status = "held"
        else:
            result = db.execute("""INSERT INTO scores VALUES (?,?,?)
                ON CONFLICT(week,player) DO UPDATE SET time=excluded.time WHERE excluded.time<scores.time""",
                                (week, player, score))
            status = "posted" if result.rowcount else "slower"
        db.execute("UPDATE players SET locked=1 WHERE id=?", (player,))
        board = standings(db, week, player)
        reply = dict(now=int(now), status=status, mine=board["mine"], total=board["total"])
        db.execute("UPDATE attempts SET body=?,reply=? WHERE id=?", (data,json.dumps(reply),body["attempt"]))
        return reply


class Handler(BaseHTTPRequestHandler):
    timeout = 8

    def log_message(self, *args):
        pass

    def do_POST(self):
        try:
            if self.path not in {"/weekly/" + a for a in ("board","start","shuffle","post","remove")}:
                raise Refused("invalid")
            size = int(self.headers.get("Content-Length", 0))
            if not 0 < size <= 4096:
                raise Refused("invalid")
            body = json.loads(self.rfile.read(size))
            auth = self.headers.get("Authorization", "")
            token = auth[7:] if auth.startswith("Bearer ") else ""
            peer = self.headers.get("X-Real-IP", self.client_address[0])
            result = self.server.service.request(self.path.split("/")[-1], body, token, peer)
            code = 200
        except Refused as exc:
            result = dict(error=str(exc))
            code = 429 if str(exc) == "limited" else 400
        except (ValueError, RecursionError):
            code, result = 400, dict(error="invalid")
        except (OSError, sqlite3.Error):
            code, result = 503, dict(error="unavailable")
        data = json.dumps(result).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def moderate(path, action, week, name):
    with closing(sqlite3.connect(path)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        if action == "list":
            for row in db.execute("""SELECT name,time,splits FROM held JOIN players ON player=id
                                     WHERE week=? ORDER BY time""", (week,)):
                print(*row)
        elif action == "cancel":
            row = db.execute("SELECT event FROM events WHERE week=?", (week,)).fetchone()
            if not row:
                raise SystemExit("Unknown week")
            event = json.loads(row[0])
            event["cancelled"] = True
            db.execute("UPDATE events SET event=? WHERE week=?", (json.dumps(event),week))
        else:
            who = db.execute("SELECT id FROM players WHERE name=?", (name,)).fetchone()
            if not who:
                raise SystemExit("Unknown player")
            params = (week, who[0])
            if action == "hide":
                db.execute("DELETE FROM scores WHERE week=? AND player=?", params)
            elif action == "approve":
                db.execute("""INSERT INTO scores SELECT week,player,time FROM held
                              WHERE week=? AND player=? ON CONFLICT(week,player)
                              DO UPDATE SET time=excluded.time WHERE excluded.time<scores.time""", params)
            db.execute("DELETE FROM held WHERE week=? AND player=?", params)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default="weekly.sqlite")
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument("--clock-file", type=Path)
    parser.add_argument("--catalogue", type=Path)
    parser.add_argument("--generate", type=Path)
    parser.add_argument("--moderate", choices=("list", "hide", "approve", "dismiss", "cancel"))
    parser.add_argument("--week")
    parser.add_argument("--name")
    args = parser.parse_args()
    if args.moderate:
        if not args.week:
            parser.error("Give the Monday date with --week")
        moderate(args.db, args.moderate, args.week, args.name)
        return
    if args.catalogue:
        cat = json.loads(args.catalogue.read_bytes())
    else:
        cat = catalogue(Path(__file__).resolve().parents[2] / "data")
    if args.generate:
        tmp = args.generate.with_suffix(".tmp")
        tmp.write_text(json.dumps(cat, indent=2))
        tmp.replace(args.generate)
        return
    clock = (lambda: float(args.clock_file.read_text())) if args.clock_file else time.time
    with HTTPServer(("127.0.0.1", args.port), Handler) as server:
        server.service = Service(args.db, cat, clock)
        print(f"Listening on 127.0.0.1:{server.server_port}", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
