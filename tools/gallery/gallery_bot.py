#!/usr/bin/env python3
"""Fills the SnapRacers gallery from a Discord forum channel.

Posts older than the wait are checked by the game (--check-gallery) and the good
ones go in the output folder with an index.json. A post that was deleted comes
off the list on the next run. Python 3 standard library only.

  gallery_bot.py [--config FILE] [--dry-run]     one run
  gallery_bot.py [--config FILE] --list          what is listed and rejected
  gallery_bot.py [--config FILE] --remove ID     take an item off for good
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://discord.com/api/v10"
USER_AGENT = "SnapRacersGalleryBot/1.0"
MAX_FILE = 1024 * 1024
DISCORD_EPOCH = 1420070400000
CODE_RE = re.compile(r"SNAPRACERS:[A-Za-z0-9+/=_-]+\.")

DEFAULTS = {
    "wait_days": 7,
    "token_file": "/etc/snapracers-gallery.token",
    "output_dir": "/srv/snapracers-gallery",
    "state_file": "",
    "checker": [
        "/opt/snapracers-gallery/server/godot", "--headless",
        "--main-pack", "/opt/snapracers-gallery/server/snapracers.pck", "--",
    ],
}


class DiscordError(Exception):
    pass


class NotFound(DiscordError):
    pass


class CheckerError(Exception):
    pass


def log(text):
    print(text, flush=True)


def iso(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def parse_iso(text):
    return datetime.datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()


def snowflake_time(sid):
    return ((int(sid) >> 22) + DISCORD_EPOCH) / 1000.0


def thread_created(thread):
    stamp = (thread.get("thread_metadata") or {}).get("create_timestamp")
    if stamp:
        try:
            return parse_iso(stamp)
        except ValueError:
            pass
    return snowflake_time(thread["id"])


def write_atomic(path, data):
    folder = os.path.dirname(path) or "."
    os.makedirs(folder, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=".tmp-")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def load_config(path):
    with open(path) as f:
        cfg = dict(DEFAULTS)
        cfg.update(json.load(f))
    for key in ("guild_id", "forum_id"):
        if not cfg.get(key):
            raise SystemExit("settings need " + key)
    if not cfg["state_file"]:
        cfg["state_file"] = cfg["output_dir"].rstrip("/") + ".state.json"
    return cfg


class Api:
    """Discord calls. Waits and tries again on 429."""

    def __init__(self, token, sleep=time.sleep):
        self.token = token
        self.sleep = sleep

    def _open(self, req, tries=5):
        for _ in range(tries):
            try:
                return urllib.request.urlopen(req, timeout=30)
            except urllib.error.HTTPError as e:
                if e.code == 404:
                    raise NotFound(req.full_url)
                if e.code == 429:
                    wait = 5.0
                    try:
                        wait = float(e.headers.get("Retry-After") or json.loads(e.read()).get("retry_after", 5))
                    except (ValueError, TypeError):
                        pass
                    self.sleep(min(max(wait, 0.5), 120))
                    continue
                raise DiscordError("HTTP %d for %s" % (e.code, req.full_url))
            except (urllib.error.URLError, OSError) as e:
                raise DiscordError("%s: %s" % (req.full_url, e))
        raise DiscordError("rate limited: " + req.full_url)

    def get(self, path, params=None):
        url = API + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        req = urllib.request.Request(url, headers={
            "Authorization": "Bot " + self.token, "User-Agent": USER_AGENT})
        with self._open(req) as r:
            return json.loads(r.read())

    def download(self, url, limit):
        """The body of url, or None if it is over limit bytes."""
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with self._open(req) as r:
            data = r.read(limit + 1)
        return None if len(data) > limit else data


class Checker:
    def __init__(self, cmd, timeout=120):
        self.cmd = list(cmd)
        self.timeout = timeout

    def run(self, text):
        """Returns (result dict, clean file bytes or None)."""
        with tempfile.TemporaryDirectory(prefix="gallery-") as d:
            src, out = os.path.join(d, "in.txt"), os.path.join(d, "out.json")
            with open(src, "wb") as f:
                f.write(text)
            try:
                p = subprocess.run(self.cmd + ["--check-gallery", src, out],
                                   capture_output=True, timeout=self.timeout)
            except (OSError, subprocess.TimeoutExpired) as e:
                raise CheckerError(str(e))
            lines = p.stdout.decode("utf-8", "replace").strip().splitlines()
            try:
                res = json.loads(lines[-1])
            except (IndexError, ValueError):
                raise CheckerError("no answer from the checker (exit %d)" % p.returncode)
            if not isinstance(res, dict) or "ok" not in res:
                raise CheckerError("odd answer from the checker")
            if res["ok"] and p.returncode == 0 and os.path.exists(out):
                with open(out, "rb") as f:
                    return res, f.read()
            if res["ok"]:
                raise CheckerError("the checker said ok but gave no file")
            return res, None


class State:
    def __init__(self, path):
        self.path = path
        self.data = {"items": {}, "rejected": {}, "removed": []}
        if os.path.exists(path):
            with open(path) as f:
                self.data.update(json.load(f))

    items = property(lambda s: s.data["items"])
    rejected = property(lambda s: s.data["rejected"])
    removed = property(lambda s: s.data["removed"])

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode())


def index_bytes(state):
    items = sorted(state.items.values(), key=lambda i: i["posted"], reverse=True)
    return json.dumps({"version": 1, "items": items}, indent=1).encode()


def item_path(out_dir, entry):
    return os.path.join(out_dir, entry["file"])


def write_all(cfg, state, new_files, gone):
    """Item files first, then the state, then the index."""
    out = cfg["output_dir"]
    for rel, data in new_files.items():
        write_atomic(os.path.join(out, rel), data)
    state.save()
    write_atomic(os.path.join(out, "index.json"), index_bytes(state))
    for rel in gone:
        try:
            os.unlink(os.path.join(out, rel))
        except FileNotFoundError:
            pass


def forum_threads(api, cfg):
    """Every thread of the forum, active and archived."""
    forum = str(cfg["forum_id"])
    found = {}
    active = api.get("/guilds/%s/threads/active" % cfg["guild_id"])
    for t in active.get("threads", []):
        if str(t.get("parent_id")) == forum:
            found[t["id"]] = t
    before = None
    while True:
        params = {"limit": 100}
        if before:
            params["before"] = before
        page = api.get("/channels/%s/threads/archived/public" % forum, params)
        threads = page.get("threads", [])
        for t in threads:
            if str(t.get("parent_id", forum)) == forum:
                found[t["id"]] = t
        if not page.get("has_more") or not threads:
            break
        stamps = [(t.get("thread_metadata") or {}).get("archive_timestamp") for t in threads]
        stamps = [s for s in stamps if s]
        if not stamps:
            break
        before = min(stamps, key=parse_iso)
    return found


def post_source(api, message):
    """The text to give the checker, or None when the post has neither a file nor a code."""
    for a in message.get("attachments", []):
        if str(a.get("filename", "")).lower().endswith(".json"):
            if int(a.get("size", 0)) > MAX_FILE:
                return None
            data = api.download(a["url"], MAX_FILE)
            return data
    m = CODE_RE.search(message.get("content") or "")
    return message["content"].encode() if m else None


def run(cfg, api, checker, state, now=None, dry=False):
    """One pass. Returns a list of lines saying what changed; nothing is written if Discord fails."""
    now = time.time() if now is None else now
    wait = float(cfg["wait_days"]) * 86400
    threads = forum_threads(api, cfg)
    changes = []
    new_files, gone = {}, []

    # Items whose thread is no longer listed come off on a 404.
    drop = []
    for tid, entry in state.items.items():
        if tid in threads:
            continue
        try:
            api.get("/channels/%s" % tid)
        except NotFound:
            drop.append(tid)
    # Candidates are collected before anything changes.
    game = None
    todo = []
    for tid, t in threads.items():
        if tid in state.items or tid in state.removed:
            continue
        if now - thread_created(t) < wait:
            continue
        if tid in state.rejected:
            if game is None:
                game = probe_game(checker)
            if state.rejected[tid].get("game") == game:
                continue
        todo.append(t)

    added, rejected = {}, {}
    for t in todo:
        tid = t["id"]
        try:
            message = api.get("/channels/%s/messages/%s" % (tid, tid))
        except NotFound:
            continue
        source = post_source(api, message)
        if source is None:
            changes.append("skip %s: no file or code" % tid)
            continue
        try:
            res, clean = checker.run(source)
        except CheckerError as e:
            changes.append("skip %s: %s" % (tid, e))
            continue
        if clean is None:
            rejected[tid] = {"why": res.get("why", ""), "game": res.get("game", "")}
            changes.append("reject %s: %s" % (tid, res.get("why", "")))
            continue
        author = message.get("author") or {}
        rel = "items/%s.json" % tid
        added[tid] = {
            "id": tid, "kind": res["kind"], "name": res["name"], "about": res.get("about", ""),
            "by": author.get("global_name") or author.get("username") or "",
            "posted": iso(thread_created(t)), "added": iso(now),
            "game": res["game"], "file": rel, "size": len(clean),
        }
        new_files[rel] = clean
        changes.append("add %s: %s %s" % (tid, res["kind"], res["name"]))

    for tid in drop:
        gone.append(state.items[tid]["file"])
        changes.append("remove %s: %s" % (tid, state.items[tid]["name"]))
        del state.items[tid]
    for tid in added:
        state.rejected.pop(tid, None)
    state.items.update(added)
    state.rejected.update(rejected)
    if not dry:
        write_all(cfg, state, new_files, gone)
    return changes


def probe_game(checker):
    """The game version the checker runs, found by giving it nothing."""
    try:
        res, _ = checker.run(b"")
    except CheckerError:
        return None
    return res.get("game")


def remove(cfg, state, tid):
    entry = state.items.pop(tid, None)
    if tid not in state.removed:
        state.removed.append(tid)
    state.rejected.pop(tid, None)
    write_all(cfg, state, {}, [entry["file"]] if entry else [])
    return entry


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--config", default="/etc/snapracers-gallery.json")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--remove", metavar="ID")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(argv)
    cfg = load_config(args.config)
    state = State(cfg["state_file"])

    if args.list:
        for i in sorted(state.items.values(), key=lambda i: i["posted"], reverse=True):
            print("%s  %-7s %s  by %s  %s" % (i["id"], i["kind"], i["name"], i["by"], i["posted"][:10]))
        for tid, r in state.rejected.items():
            print("%s  rejected (%s): %s" % (tid, r.get("game", ""), r.get("why", "")))
        for tid in state.removed:
            print("%s  removed" % tid)
        return 0
    if args.remove:
        entry = remove(cfg, state, args.remove)
        log("removed %s" % (entry["name"] if entry else args.remove + " (blocked)"))
        return 0

    with open(cfg["token_file"]) as f:
        token = f.read().strip()
    try:
        changes = run(cfg, Api(token), Checker(cfg["checker"]), state, dry=args.dry_run)
    except DiscordError as e:
        log("Discord problem, nothing changed: %s" % e)
        return 1
    for c in changes:
        log(("would " if args.dry_run else "") + c)
    log("%d items listed" % len(state.items))
    return 0


if __name__ == "__main__":
    sys.exit(main())
