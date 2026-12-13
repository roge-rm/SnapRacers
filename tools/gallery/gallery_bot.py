#!/usr/bin/env python3
"""Fills the SnapRacers gallery from a Discord forum channel, in two parts.

fetch reads the forum with the bot's token. A week after a post (or after its
last edit) it puts the post in the queue folder, and it writes the ids of posts
that were deleted or edited to the queue's takedown.json.

publish runs the game's checker (--check-gallery) over the queue with no network
and no token, and keeps the output folder: index.json and items/.

  gallery_bot.py fetch [--config FILE] [--dry-run | --list | --remove ID]
  gallery_bot.py publish [--config FILE] [--dry-run | --list]

Python 3 standard library only.
"""
import argparse
import base64
import datetime
import http.client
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
MAX_TRIES = 3
ARCHIVE_PAGE = 100
DISCORD_EPOCH = 1420070400000
CODE_RE = re.compile(r"SNAPRACERS:[A-Za-z0-9+/=_-]+\.")
PUBLIC_KEYS = ("id", "kind", "name", "about", "by", "posted", "added", "game", "file", "size")

DEFAULTS = {
    "wait_days": 7,
    "token_file": "/etc/snapracers-gallery/token",
    "queue_dir": "/var/lib/snapracers-gallery-queue",
    "fetch_state": "/var/lib/snapracers-gallery/state.json",
    "check_state": "/var/lib/snapracers-gallery-check/state.json",
    "output_dir": "/srv/snapracers-gallery",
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


def stamp_iso(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).isoformat(timespec="milliseconds")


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


def write_atomic(path, data, mode=0o644):
    """Writes path through a temp file and a rename, synced to disk."""
    folder = os.path.dirname(path) or "."
    os.makedirs(folder, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=".tmp-")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    dfd = os.open(folder, os.O_RDONLY)
    try:
        os.fsync(dfd)
    finally:
        os.close(dfd)


def unlink(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass


def load_json(path, default):
    if not os.path.exists(path):
        return default
    with open(path) as f:
        return json.load(f)


def load_config(path, need_forum=False):
    with open(path) as f:
        cfg = dict(DEFAULTS)
        cfg.update(json.load(f))
    if need_forum:
        for key in ("guild_id", "forum_id"):
            if not cfg.get(key):
                raise SystemExit("settings need " + key)
    return cfg


def read_token(cfg):
    """The token from systemd's credentials folder, or else token_file."""
    creds = os.environ.get("CREDENTIALS_DIRECTORY")
    path = os.path.join(creds, "token") if creds else cfg["token_file"]
    with open(path) as f:
        return f.read().strip()


class Api:
    """Discord calls. Waits and tries again on 429."""

    def __init__(self, token, sleep=time.sleep):
        self.token = token
        self.sleep = sleep

    def _read(self, req, limit=None, tries=5):
        for _ in range(tries):
            try:
                with urllib.request.urlopen(req, timeout=30) as r:
                    # read(-1) returns a chunked reply raw, chunk sizes and all.
                    return r.read() if limit is None else r.read(limit)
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
            except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
                raise DiscordError("%s: %s" % (req.full_url, e))
        raise DiscordError("rate limited: " + req.full_url)

    def get(self, path, params=None):
        url = API + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        req = urllib.request.Request(url, headers={
            "Authorization": "Bot " + self.token, "User-Agent": USER_AGENT})
        try:
            return json.loads(self._read(req))
        except ValueError as e:
            raise DiscordError("bad JSON from %s: %s" % (url, e))

    def download(self, url, limit):
        """The body of url, or None if it is over limit bytes."""
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        data = self._read(req, limit + 1)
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


def probe_game(checker):
    """The game version the checker runs, found by giving it nothing."""
    try:
        res, _ = checker.run(b"")
    except CheckerError:
        return None
    return res.get("game")


# Fetch: the Discord side.

class FetchState:
    """queued: id -> edited stamp of the post in the queue. skipped: id -> {edited, why}.
    down: ids for publish to take off. removed: ids Dan took off for good."""

    def __init__(self, path):
        self.path = path
        self.data = {"queued": {}, "skipped": {}, "down": [], "removed": []}
        self.data.update(load_json(path, {}))

    queued = property(lambda s: s.data["queued"])
    skipped = property(lambda s: s.data["skipped"])
    down = property(lambda s: s.data["down"])
    removed = property(lambda s: s.data["removed"])

    def take_down(self, tid):
        if tid not in self.down:
            self.down.append(tid)

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


def queue_path(cfg, tid):
    return os.path.join(cfg["queue_dir"], "items", "%s.json" % tid)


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
        params = {"limit": ARCHIVE_PAGE}
        if before:
            params["before"] = before
        page = api.get("/channels/%s/threads/archived/public" % forum, params)
        threads = page.get("threads", [])
        fresh = 0
        for t in threads:
            if t["id"] not in found:
                fresh += 1
            if str(t.get("parent_id", forum)) == forum:
                found[t["id"]] = t
        if not page.get("has_more") or not threads:
            break
        stamps = [(t.get("thread_metadata") or {}).get("archive_timestamp") for t in threads]
        stamps = [parse_iso(s) for s in stamps if s]
        if not stamps:
            break
        # Pages overlap by a millisecond so threads archived at the same moment
        # as the last one on a page come again on the next; ids drop the repeats.
        # When that brings nothing new it steps just past the oldest instead.
        low = min(stamps)
        overlap, past = stamp_iso(low + 0.001), stamp_iso(low)
        if fresh and overlap != before:
            before = overlap
        elif past != before:
            before = past
        else:
            break
    return found


def post_source(api, message):
    """(text for the checker, None) or (None, why it was skipped)."""
    for a in message.get("attachments", []):
        if str(a.get("filename", "")).lower().endswith(".json"):
            if int(a.get("size", 0)) > MAX_FILE:
                return None, "file over 1 MB"
            try:
                data = api.download(a["url"], MAX_FILE)
            except DiscordError as e:
                return None, "download failed: %s" % e
            if data is None:
                return None, "file over 1 MB"
            return data, None
    m = CODE_RE.search(message.get("content") or "")
    if m:
        return message["content"].encode(), None
    return None, "no file or code"


def fetch(cfg, api, state, now=None, dry=False):
    """One pass over the forum. Returns lines saying what changed.
    Nothing is written if a Discord call fails."""
    now = time.time() if now is None else now
    wait = float(cfg["wait_days"]) * 86400
    threads = forum_threads(api, cfg)
    changes = []
    new_files, gone = {}, []

    ids = (set(threads) | set(state.queued)) - set(state.removed)
    for tid in sorted(ids, key=int):
        created = thread_created(threads[tid]) if tid in threads else snowflake_time(tid)
        if now - created < wait:
            continue
        try:
            message = api.get("/channels/%s/messages/%s" % (tid, tid))
        except NotFound:
            state.skipped.pop(tid, None)
            if tid in state.queued:
                del state.queued[tid]
                state.take_down(tid)
                gone.append(queue_path(cfg, tid))
                changes.append("down %s: deleted" % tid)
            continue
        edited = message.get("edited_timestamp") or ""
        if tid in state.queued:
            if state.queued[tid] == edited:
                continue
            del state.queued[tid]
            state.take_down(tid)
            gone.append(queue_path(cfg, tid))
            changes.append("down %s: edited, waits again" % tid)
        start = max(created, parse_iso(edited)) if edited else created
        if now - start < wait:
            continue
        if state.skipped.get(tid, {}).get("edited", None) == edited:
            continue
        source, why = post_source(api, message)
        if source is None:
            state.skipped[tid] = {"edited": edited, "why": why}
            changes.append("skip %s: %s" % (tid, why))
            continue
        author = message.get("author") or {}
        entry = {
            "id": tid, "edited": edited, "posted": iso(created),
            "by": author.get("global_name") or author.get("username") or "",
            "source": base64.b64encode(source).decode(),
        }
        new_files[queue_path(cfg, tid)] = json.dumps(entry).encode()
        state.queued[tid] = edited
        state.skipped.pop(tid, None)
        if tid in state.down:
            state.down.remove(tid)
        changes.append("queue %s" % tid)

    if not dry:
        write_fetch(cfg, state, new_files, gone)
    return changes


def write_fetch(cfg, state, new_files, gone):
    """Queue files, then the takedown list, then the state, then old queue files go."""
    for path, data in new_files.items():
        write_atomic(path, data, 0o640)
    write_atomic(os.path.join(cfg["queue_dir"], "takedown.json"),
                 json.dumps(sorted(state.down)).encode(), 0o640)
    state.save()
    for path in gone:
        if path not in new_files:
            unlink(path)


def remove(cfg, state, tid):
    """Takes an item off for good."""
    state.queued.pop(tid, None)
    state.skipped.pop(tid, None)
    if tid not in state.removed:
        state.removed.append(tid)
    state.take_down(tid)
    write_fetch(cfg, state, {}, [queue_path(cfg, tid)])


# Publish: the checking side. No network and no token.

class CheckState:
    """items: id -> listed entry plus its edited stamp.
    checked: id -> {edited, game, why, tries} for posts that failed."""

    def __init__(self, path):
        self.path = path
        self.data = {"items": {}, "checked": {}}
        self.data.update(load_json(path, {}))

    items = property(lambda s: s.data["items"])
    checked = property(lambda s: s.data["checked"])

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


def index_bytes(state):
    items = sorted(state.items.values(), key=lambda i: i["posted"], reverse=True)
    items = [{k: i[k] for k in PUBLIC_KEYS} for i in items]
    return json.dumps({"version": 1, "items": items}, indent=1).encode()


def read_queue(cfg):
    """(takedown ids, {id: queued post})."""
    qdir = cfg["queue_dir"]
    down = set(str(i) for i in load_json(os.path.join(qdir, "takedown.json"), []))
    queue = {}
    idir = os.path.join(qdir, "items")
    names = sorted(os.listdir(idir)) if os.path.isdir(idir) else []
    for name in names:
        if not name.endswith(".json") or name.startswith("."):
            continue
        try:
            with open(os.path.join(idir, name)) as f:
                entry = json.load(f)
            entry["source"] = base64.b64decode(entry["source"])
            queue[str(entry["id"])] = entry
        except (OSError, ValueError, KeyError, TypeError) as e:
            log("bad queue file %s: %s" % (name, e))
    return down, queue


def publish(cfg, checker, state, now=None, dry=False):
    """Applies takedowns and checks what's new in the queue. Returns lines saying what changed."""
    now = time.time() if now is None else now
    down, queue = read_queue(cfg)
    changes = []
    new_files, gone = {}, []
    game = []  # probed once, when first needed

    def current_game():
        if not game:
            game.append(probe_game(checker))
        return game[0]

    def take_off(tid, why):
        entry = state.items.pop(tid)
        gone.append(entry["file"])
        changes.append("remove %s: %s (%s)" % (tid, entry["name"], why))

    for tid in sorted(down & set(state.items), key=int):
        take_off(tid, "taken down")
    for tid in list(state.checked):
        if tid not in queue:
            del state.checked[tid]

    for tid in sorted(queue, key=int):
        q = queue[tid]
        if tid in down:
            continue
        edited = q.get("edited", "")
        if tid in state.items and state.items[tid].get("edited") == edited:
            continue
        old = state.checked.get(tid)
        if old and old.get("edited") == edited:
            if not old.get("crash") or old.get("tries", 0) >= MAX_TRIES:
                if old.get("game") == current_game():
                    continue
        try:
            res, clean = checker.run(q["source"])
        except CheckerError as e:
            same = old and old.get("crash") and old.get("edited") == edited \
                and old.get("game") == current_game()
            tries = old["tries"] + 1 if same else 1
            state.checked[tid] = {"edited": edited, "game": current_game(), "why": str(e),
                                  "crash": True, "tries": tries}
            changes.append("checker failed on %s (try %d): %s" % (tid, tries, e))
            if tid in state.items:
                take_off(tid, "edited")
            continue
        if clean is None:
            state.checked[tid] = {"edited": edited, "game": res.get("game", ""),
                                  "why": res.get("why", "")}
            changes.append("reject %s: %s" % (tid, res.get("why", "")))
            if tid in state.items:
                take_off(tid, "edited")
            continue
        rel = "items/%s.json" % tid
        state.items[tid] = {
            "id": tid, "kind": res["kind"], "name": res["name"], "about": res.get("about", ""),
            "by": q.get("by", ""), "posted": q.get("posted", iso(now)), "added": iso(now),
            "game": res["game"], "file": rel, "size": len(clean), "edited": edited,
        }
        state.checked.pop(tid, None)
        new_files[rel] = clean
        changes.append("add %s: %s %s" % (tid, res["kind"], res["name"]))

    if not dry:
        write_publish(cfg, state, new_files, gone)
    return changes


def write_publish(cfg, state, new_files, gone):
    """Item files first, then the state, then the index, then old files go."""
    out = cfg["output_dir"]
    for rel, data in new_files.items():
        write_atomic(os.path.join(out, rel), data)
    state.save()
    write_atomic(os.path.join(out, "index.json"), index_bytes(state))
    for rel in gone:
        if rel not in new_files:
            unlink(os.path.join(out, rel))


def main(argv=None):
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--config", default="/etc/snapracers-gallery.json")
    common.add_argument("--dry-run", action="store_true")
    common.add_argument("--list", action="store_true")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="part", required=True)
    f = sub.add_parser("fetch", parents=[common], help="read the forum into the queue")
    f.add_argument("--remove", metavar="ID", help="take an item off for good")
    sub.add_parser("publish", parents=[common], help="check the queue and write the gallery")
    args = ap.parse_args(argv)
    cfg = load_config(args.config, need_forum=args.part == "fetch" and not args.list and not args.remove)
    say = "would " if args.dry_run else ""

    if args.part == "fetch":
        state = FetchState(cfg["fetch_state"])
        if args.list:
            for tid, edited in sorted(state.queued.items()):
                print("%s  queued  %s" % (tid, edited or "not edited"))
            for tid, s in sorted(state.skipped.items()):
                print("%s  skipped: %s" % (tid, s.get("why", "")))
            for tid in state.down:
                print("%s  taken down" % tid)
            for tid in state.removed:
                print("%s  removed" % tid)
            return 0
        if args.remove:
            if not args.dry_run:
                remove(cfg, state, args.remove)
            log("%sremove %s; publish takes it off on its next run" % (say, args.remove))
            return 0
        try:
            changes = fetch(cfg, Api(read_token(cfg)), state, dry=args.dry_run)
        except DiscordError as e:
            log("Discord problem, nothing changed: %s" % e)
            return 1
        for c in changes:
            log(say + c)
        log("%d posts queued" % len(state.queued))
        return 0

    state = CheckState(cfg["check_state"])
    if args.list:
        for i in sorted(state.items.values(), key=lambda i: i["posted"], reverse=True):
            print("%s  %-7s %s  by %s  %s" % (i["id"], i["kind"], i["name"], i["by"], i["posted"][:10]))
        for tid, r in sorted(state.checked.items()):
            what = "checker failed %d times" % r.get("tries", 0) if r.get("crash") else "rejected"
            print("%s  %s (%s): %s" % (tid, what, r.get("game", ""), r.get("why", "")))
        return 0
    changes = publish(cfg, Checker(cfg["checker"]), state, dry=args.dry_run)
    for c in changes:
        log(say + c)
    log("%d items listed" % len(state.items))
    return 0


if __name__ == "__main__":
    sys.exit(main())
