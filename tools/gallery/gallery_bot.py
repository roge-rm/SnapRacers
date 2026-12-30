#!/usr/bin/env python3
"""Fills the SnapRacers gallery from a Discord forum channel, in two parts.

fetch reads the forum with the bot's token. In each post only the poster's
newest message with a .json, a .zip or a SNAPRACERS: code counts. A week after
that message (or its last edit) fetch puts it in the queue folder, at most
MAX_RUN_VERSIONS posts and MAX_RUN_BYTES of downloads a run. A version that's
listed stays until a newer one has waited its own week. Posts that were deleted,
or whose listed message was deleted, go in the queue's takedown.json. Fetch also
puts a flag reaction on the starter message of each listed post.

publish runs the game's checker (--check-gallery) over the queue with no network
and no token, opens the zips, and keeps the output folder: index.json and items/.
It writes what it listed and rejected to the done folder, and fetch then deletes
those queue files.

  gallery_bot.py fetch [--config FILE] [--dry-run | --list | --remove ID]
  gallery_bot.py publish [--config FILE] [--dry-run | --list]

Python 3 standard library only.
"""
import argparse
import base64
import datetime
import hashlib
import http.client
import io
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import time
import zipfile
import urllib.error
import urllib.parse
import urllib.request

API = "https://discord.com/api/v10"
USER_AGENT = "SnapRacersGalleryBot/1.0"
MAX_FILE = 3 * 1024 * 1024    # as Sharing.MOST_BYTES in the game
MAX_ZIP = 8 * 1024 * 1024
MAX_DOWNLOADS = 16 * 1024 * 1024
MAX_ZIP_MEMBERS = 50
MAX_ZIP_TOTAL = 16 * 1024 * 1024
MAX_ITEMS = 200
MAX_MESSAGES = 1000
MESSAGE_PAGE = 100
FLAG = "%F0%9F%8F%81"
MAX_TRIES = 3
ARCHIVE_PAGE = 100
MAX_RUN_VERSIONS = 10
MAX_RUN_BYTES = 64 * 1024 * 1024
CHECK_TIMEOUT = 30      # seconds for one checker run
POST_BUDGET = 10 * 60   # seconds of checking for one post, then it's rejected as too slow
RUN_BUDGET = 20 * 60    # seconds for a publish run; the unit's TimeoutStartSec is 30 min
FLAG_RETRY = 86400      # seconds before a failed reaction is tried again
DISCORD_EPOCH = 1420070400000
CODE_RE = re.compile(r"SNAPRACERS:[A-Za-z0-9+/=_-]+\.")
POST_KEYS = ("id", "title", "by", "posted", "added", "uploaded", "first_posted", "updated", "items")
ITEM_FILE_RE = re.compile(r"^\d+(-\d+(-[0-9a-f]{16})?)?\.json$")
DONE_FILE_RE = re.compile(r"^\d+\.json$")

DEFAULTS = {
    "wait_days": 7,
    "token_file": "/etc/snapracers-gallery/token",
    "queue_dir": "/var/lib/snapracers-gallery-queue",
    "done_dir": "/var/lib/snapracers-gallery-done",
    "fetch_state": "/var/lib/snapracers-gallery/state.json",
    "check_state": "/var/lib/snapracers-gallery-check/state.json",
    "output_dir": "/srv/snapracers-gallery",
    "checker": [
        "/opt/snapracers-gallery/server/godot", "--headless",
        "--main-pack", "/opt/snapracers-gallery/server/snapracers.pck", "--",
    ],
}


class DiscordError(Exception):
    def __init__(self, text, status=None, code=None):
        super().__init__(text)
        self.status = status
        self.code = code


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
                code = None
                try:
                    code = json.loads(e.read(4096)).get("code")
                except (ValueError, TypeError, AttributeError, OSError):
                    pass
                raise DiscordError("HTTP %d for %s" % (e.code, req.full_url), e.code, code)
            except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
                raise DiscordError("%s: %s" % (req.full_url, e))
        raise DiscordError("rate limited: " + req.full_url)

    def send(self, method, path):
        """PUT or DELETE with no body."""
        req = urllib.request.Request(API + path, data=b"" if method == "PUT" else None,
                                     method=method, headers={
            "Authorization": "Bot " + self.token, "User-Agent": USER_AGENT})
        self._read(req)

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
    def __init__(self, cmd, timeout=CHECK_TIMEOUT):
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
    """queued: thread id -> {qid, msg, edited} of a version in the queue that
    publish hasn't decided on yet. listed: thread id -> {msg, edited} of the
    version publish lists, copied from its done records. skipped: thread id ->
    {msg, edited, why}. owners: thread id -> the poster's user id.
    gone: ids whose listed message was deleted while a newer version waits in
    the queue. down: ids for publish to take off. removed: ids Dan took off for
    good. flagged: ids carrying our reaction. flag_failed: id -> when a
    reaction on it last failed."""

    def __init__(self, path):
        self.path = path
        self.data = {"queued": {}, "listed": {}, "skipped": {}, "owners": {}, "gone": [],
                     "down": [], "removed": [], "flagged": [], "flag_failed": {}}
        self.data.update(load_json(path, {}))
        for tid, q in self.queued.items():
            if q.get("owner"):
                self.owners.setdefault(tid, q.pop("owner"))

    queued = property(lambda s: s.data["queued"])
    listed = property(lambda s: s.data["listed"])
    skipped = property(lambda s: s.data["skipped"])
    owners = property(lambda s: s.data["owners"])
    gone = property(lambda s: s.data["gone"])
    down = property(lambda s: s.data["down"])
    removed = property(lambda s: s.data["removed"])
    flagged = property(lambda s: s.data["flagged"])
    flag_failed = property(lambda s: s.data["flag_failed"])

    def take_down(self, tid):
        if tid not in self.down:
            self.down.append(tid)

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


def queue_path(cfg, tid):
    return os.path.join(cfg["queue_dir"], "items", "%s.json" % tid)


def version_key(msg_id, edited):
    return "%s|%s" % (msg_id, edited or "")


def entry_key(e):
    return version_key(e.get("msg"), e.get("edited")) if e else None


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


def thread_messages(api, tid):
    """(messages newest first, True if there were more than MAX_MESSAGES).
    Raises NotFound if the thread is gone."""
    msgs, before = [], None
    while len(msgs) < MAX_MESSAGES:
        params = {"limit": MESSAGE_PAGE}
        if before:
            params["before"] = before
        page = api.get("/channels/%s/messages" % tid, params)
        msgs.extend(page)
        if len(page) < MESSAGE_PAGE:
            return msgs, False
        before = min(page, key=lambda m: int(m["id"]))["id"]
    return msgs, True


def message_time(m):
    try:
        return parse_iso(m["timestamp"])
    except (KeyError, ValueError, TypeError):
        return snowflake_time(m["id"])


def counted_time(m):
    """When the week starts: the message's time, or its edit if later."""
    start = message_time(m)
    if m.get("edited_timestamp"):
        try:
            start = max(start, parse_iso(m["edited_timestamp"]))
        except ValueError:
            pass
    return start


def attachment_kind(a):
    name = str(a.get("filename", "")).lower()
    if name.endswith(".json"):
        return "json"
    if name.endswith(".zip"):
        return "zip"
    return None


def has_content(m):
    if CODE_RE.search(m.get("content") or ""):
        return True
    return any(attachment_kind(a) for a in m.get("attachments", []))


def wanted_files(m):
    """(attachment, size limit) for each file build_sources would download."""
    out, total = [], 0
    for a in m.get("attachments", []):
        kind = attachment_kind(a)
        if not kind:
            continue
        limit = MAX_FILE if kind == "json" else MAX_ZIP
        size = int(a.get("size", 0))
        if size > limit or total + size > MAX_DOWNLOADS:
            out.append((a, None))
            continue
        total += size
        out.append((a, limit))
    return out


def build_sources(api, m):
    """(list of sources for the queue or None, why it was skipped, bytes downloaded)."""
    sources, got, big = [], 0, False
    content = m.get("content") or ""
    if CODE_RE.search(content):
        sources.append({"type": "text", "data": base64.b64encode(content.encode()).decode()})
    for a, limit in wanted_files(m):
        if limit is None:
            big = True
            continue
        try:
            data = api.download(a["url"], limit)
        except DiscordError as e:
            return None, "download failed: %s" % e, got
        if data is None:
            big = True
            continue
        got += len(data)
        sources.append({"type": attachment_kind(a), "name": str(a.get("filename", ""))[:100],
                        "data": base64.b64encode(data).decode()})
    if not sources:
        return None, "file too big" if big else "no file or code", got
    return sources, None, got


def read_listed(cfg):
    """Ids in the published index.json, or None if it can't be read."""
    path = os.path.join(cfg["output_dir"], "index.json")
    try:
        with open(path) as f:
            return set(str(p["id"]) for p in json.load(f)["posts"])
    except (OSError, ValueError, KeyError, TypeError):
        return None


def read_done(cfg):
    """(publish's record for each post or None if the folder can't be read,
    the checker's game version or None)."""
    d = cfg["done_dir"]
    try:
        names = os.listdir(d)
    except OSError:
        return None, None
    records = {}
    for name in names:
        if not DONE_FILE_RE.match(name):
            continue
        try:
            with open(os.path.join(d, name)) as f:
                rec = json.load(f)
            records[str(rec["id"])] = rec
        except (OSError, ValueError, KeyError, TypeError) as e:
            log("bad done record %s: %s" % (name, e))
    try:
        game = load_json(os.path.join(d, "game.json"), {}).get("game")
    except (OSError, ValueError, AttributeError):
        game = None
    return records, game


def apply_done(cfg, state, records):
    """Copies what publish lists into state and forgets queued versions it has
    decided on. Returns the queue files to delete."""
    for tid in list(state.listed):
        if tid not in records:
            del state.listed[tid]
    for tid, rec in records.items():
        listed = rec.get("listed")
        if listed:
            state.listed[tid] = {"msg": str(listed.get("msg")), "edited": listed.get("edited") or ""}
        else:
            state.listed.pop(tid, None)
    gone = []
    for tid, q in list(state.queued.items()):
        rec = records.get(tid)
        if rec and rec.get("outcome") and rec.get("qid") == q.get("qid") and entry_key(rec) == entry_key(q):
            del state.queued[tid]
            if tid in state.gone:
                state.gone.remove(tid)
            gone.append(queue_path(cfg, tid))
    return gone


def commit(cfg, state, path=None, data=None, gone=()):
    """A queue file, then the takedown list, then the state, then old queue files go."""
    if path:
        write_atomic(path, data, 0o640)
    write_atomic(os.path.join(cfg["queue_dir"], "takedown.json"),
                 json.dumps({"down": sorted(state.down), "gone": sorted(state.gone)}).encode(), 0o640)
    state.save()
    for p in gone:
        if p != path:
            unlink(p)


def fetch(cfg, api, state, now=None, dry=False):
    """One pass over the forum. Returns lines saying what changed.
    Nothing from the pass over the threads is written if a Discord call fails.
    Downloads come after, oldest ready first, each saved as soon as it's done."""
    now = time.time() if now is None else now
    wait = float(cfg["wait_days"]) * 86400
    changes = []
    records, game = read_done(cfg)
    gone_files = apply_done(cfg, state, records) if records is not None else []
    if gone_files and not dry:
        commit(cfg, state, gone=gone_files)
    gone_files = []
    records = records or {}
    threads = forum_threads(api, cfg)

    def take_down(tid, why):
        if state.queued.pop(tid, None):
            gone_files.append(queue_path(cfg, tid))
        if tid in state.gone:
            state.gone.remove(tid)
        state.listed.pop(tid, None)
        if tid not in state.down:
            state.down.append(tid)
            changes.append("down %s: %s" % (tid, why))

    def listed_deleted(tid):
        """The listed message is gone: wait for a queued version, else take it down."""
        if tid in state.queued:
            if tid not in state.gone:
                state.gone.append(tid)
                changes.append("listed message of %s deleted, the queued version replaces it or it goes" % tid)
        else:
            take_down(tid, "message deleted")

    todo = []
    ids = (set(threads) | set(state.queued) | set(state.listed)) - set(state.removed)
    for tid in sorted(ids, key=int):
        created = thread_created(threads[tid]) if tid in threads else snowflake_time(tid)
        listed, queued = state.listed.get(tid), state.queued.get(tid)
        if not listed and not queued and now - created < wait:
            continue
        try:
            msgs, more = thread_messages(api, tid)
        except NotFound:
            state.skipped.pop(tid, None)
            if listed or queued:
                take_down(tid, "thread deleted")
            continue

        owner = (threads.get(tid) or {}).get("owner_id") or state.owners.get(tid)
        if not owner:
            starter = [m for m in msgs if m["id"] == tid]
            owner = (starter[0].get("author") or {}).get("id") if starter else None
        mine = [m for m in msgs if owner and (m.get("author") or {}).get("id") == owner and has_content(m)]
        best = max(mine, key=lambda m: int(m["id"])) if mine else None

        def exists(mid):
            if any(m["id"] == mid for m in msgs):
                return True
            if more and msgs and int(mid) < min(int(m["id"]) for m in msgs):
                try:
                    api.get("/channels/%s/messages/%s" % (tid, mid))
                    return True
                except NotFound:
                    pass
            return False

        if queued and not exists(queued["msg"]):
            del state.queued[tid]
            gone_files.append(queue_path(cfg, tid))
            changes.append("drop %s: queued message deleted" % tid)
            queued = None
        deleted = bool(listed) and not exists(listed["msg"])

        want = False
        if best is not None and now - counted_time(best) >= wait:
            key = version_key(best["id"], best.get("edited_timestamp"))
            rec = records.get(tid) or {}
            rejected = rec.get("outcome") == "rejected" and entry_key(rec) == key \
                and (game is None or rec.get("game") == game)
            skipped = entry_key(state.skipped.get(tid)) == key
            want = key not in (entry_key(listed), entry_key(queued)) and not rejected and not skipped
        if want:
            todo.append((counted_time(best), int(tid), tid, best, owner, deleted))
        elif deleted:
            listed_deleted(tid)

    if not dry:
        commit(cfg, state, gone=gone_files)
    gone_files = []

    todo.sort(key=lambda t: t[:2])
    count, used = 0, 0
    for n, (_, _, tid, best, owner, deleted) in enumerate(todo):
        size = sum(int(a.get("size", 0)) for a, limit in wanted_files(best) if limit)
        if count >= MAX_RUN_VERSIONS or (count and used + size > MAX_RUN_BYTES):
            changes.append("%d posts wait for the next run" % (len(todo) - n))
            for t in todo[n:]:
                if t[5]:
                    listed_deleted(t[2])
            if not dry:
                commit(cfg, state, gone=gone_files)
            break
        count += 1
        edited = best.get("edited_timestamp") or ""
        sources, why, got = build_sources(api, best)
        used += got
        path, data = None, None
        if sources is None:
            state.skipped[tid] = {"msg": best["id"], "edited": edited, "why": why}
            changes.append("skip %s: %s" % (tid, why))
        else:
            author = best.get("author") or {}
            qid = os.urandom(8).hex()
            path = queue_path(cfg, tid)
            data = json.dumps({
                "id": tid, "qid": qid, "msg": best["id"], "edited": edited,
                "title": str((threads.get(tid) or {}).get("name", ""))[:120],
                "by": author.get("global_name") or author.get("username") or "",
                "posted": iso(message_time(best)), "sources": sources,
            }).encode()
            sources = None
            state.queued[tid] = {"qid": qid, "msg": best["id"], "edited": edited}
            if owner:
                state.owners[tid] = owner
            state.skipped.pop(tid, None)
            if tid in state.down:
                state.down.remove(tid)
            changes.append("queue %s%s" % (tid, " (replaces the listed version)" if tid in state.listed else ""))
        if deleted:
            listed_deleted(tid)
        if not dry:
            commit(cfg, state, path, data, gone_files)
        gone_files = []
        data = None
    return changes


def update_flags(cfg, api, state, now=None, dry=False):
    """Puts our reaction on the starter message of each listed post, and takes
    it off posts that aren't listed. A failed call is logged and tried again a
    day later."""
    now = time.time() if now is None else now
    listed = read_listed(cfg)
    if listed is None:
        return []
    lines = []
    changed = False
    todo = [("PUT", t) for t in sorted(listed - set(state.flagged), key=int)]
    todo += [("DELETE", t) for t in sorted(set(state.flagged) - listed, key=int)]
    for tid in list(state.flag_failed):
        if tid not in set(t for _, t in todo):
            del state.flag_failed[tid]
            changed = True
    for method, tid in todo:
        if now - state.flag_failed.get(tid, -FLAG_RETRY) < FLAG_RETRY:
            continue
        lines.append("%s %s" % ("flag" if method == "PUT" else "unflag", tid))
        if dry:
            continue
        try:
            api.send(method, "/channels/%s/messages/%s/reactions/%s/@me" % (tid, tid, FLAG))
        except NotFound:
            pass
        except DiscordError as e:
            if e.code == 50083:
                log("reaction on %s: thread is archived, trying again in a day" % tid)
            elif e.code == 50013:
                log("reaction on %s: missing permission, trying again in a day" % tid)
            else:
                log("reaction on %s failed, trying again in a day: %s" % (tid, e))
            state.flag_failed[tid] = now
            changed = True
            continue
        state.flag_failed.pop(tid, None)
        if method == "PUT":
            if tid not in state.flagged:
                state.flagged.append(tid)
        elif tid in state.flagged:
            state.flagged.remove(tid)
        changed = True
    if changed and not dry:
        state.save()
    return lines


def remove(cfg, state, tid):
    """Takes an item off for good."""
    state.queued.pop(tid, None)
    state.skipped.pop(tid, None)
    state.listed.pop(tid, None)
    if tid in state.gone:
        state.gone.remove(tid)
    if tid not in state.removed:
        state.removed.append(tid)
    state.take_down(tid)
    commit(cfg, state, gone=[queue_path(cfg, tid)])


# Publish: the checking side. No network and no token.

class CheckState:
    """items: thread id -> listed post plus its version key.
    decided: thread id -> {qid, msg, edited, outcome, why, game}, the last
    queued version publish listed or rejected.
    checked: thread id -> {qid, key, game, tries} for versions the checker
    crashed on fewer than MAX_TRIES times."""

    def __init__(self, path):
        self.path = path
        self.data = {"items": {}, "decided": {}, "checked": {}}
        self.data.update(load_json(path, {}))

    items = property(lambda s: s.data["items"])
    decided = property(lambda s: s.data["decided"])
    checked = property(lambda s: s.data["checked"])

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


class TooSlow(Exception):
    pass


class OutOfTime(Exception):
    pass


def index_bytes(state):
    posts = sorted(state.items.values(), key=lambda p: p["posted"], reverse=True)
    posts = [{k: p[k] for k in POST_KEYS if k in p} for p in posts]
    return json.dumps({"version": 2, "posts": posts}, indent=1).encode()


def done_path(cfg, tid):
    return os.path.join(cfg["done_dir"], "%s.json" % tid)


def done_record(state, tid):
    """What fetch reads: the listed version and the last decision."""
    rec = {"id": tid, "listed": None}
    post = state.items.get(tid)
    if post:
        msg, edited = post["key"].split("|", 1)
        rec["listed"] = {"msg": msg, "edited": edited}
    rec.update(state.decided.get(tid, {}))
    return rec


def read_takedown(cfg):
    """(ids to take off, ids to take off unless their queued version passes)."""
    try:
        data = load_json(os.path.join(cfg["queue_dir"], "takedown.json"), {})
    except (OSError, ValueError) as e:
        log("bad takedown.json: %s" % e)
        return set(), set()
    if isinstance(data, list):
        return set(str(i) for i in data), set()
    return set(str(i) for i in data.get("down", [])), set(str(i) for i in data.get("gone", []))


def queue_ids(cfg):
    """Ids with a queue file, oldest file first."""
    idir = os.path.join(cfg["queue_dir"], "items")
    found = []
    try:
        with os.scandir(idir) as it:
            for e in it:
                if DONE_FILE_RE.match(e.name):
                    found.append((e.stat().st_mtime_ns, int(e.name[:-5]), e.name[:-5]))
    except OSError:
        return []
    return [tid for _, _, tid in sorted(found)]


def read_entry(cfg, tid):
    """One queued post with its sources decoded, or None if it can't be read."""
    try:
        with open(queue_path(cfg, tid)) as f:
            entry = json.load(f)
        if str(entry["id"]) != tid:
            raise ValueError("id doesn't match the file name")
        for s in entry["sources"]:
            s["data"] = base64.b64decode(s["data"])
        return entry
    except (OSError, ValueError, KeyError, TypeError) as e:
        log("bad queue file %s: %s" % (tid, e))
        return None


def zip_members(data, name=""):
    """The .json files in a zip, read in memory with sizes counted as they're
    read. Nothing is written to disk and member names are never used as paths."""
    try:
        zf = zipfile.ZipFile(io.BytesIO(data))
        infos = zf.infolist()
    except (zipfile.BadZipFile, OSError, ValueError, NotImplementedError) as e:
        log("bad zip %s: %s" % (name, e))
        return
    total, seen = 0, 0
    with zf:
        for info in infos:
            mode = info.external_attr >> 16
            if info.is_dir() or not info.filename.lower().endswith(".json") \
                    or stat.S_IFMT(mode) not in (0, stat.S_IFREG):
                continue
            seen += 1
            if seen > MAX_ZIP_MEMBERS:
                log("zip %s: more than %d files, the rest are left out" % (name, MAX_ZIP_MEMBERS))
                return
            try:
                with zf.open(info) as f:
                    body = f.read(MAX_FILE + 1)
            except (zipfile.BadZipFile, OSError, ValueError, NotImplementedError, RuntimeError, EOFError) as e:
                log("zip %s: member unreadable: %s" % (name, e))
                continue
            if len(body) > MAX_FILE:
                log("zip %s: a file is over %d MB, left out" % (name, MAX_FILE >> 20))
                continue
            total += len(body)
            if total > MAX_ZIP_TOTAL:
                log("zip %s: over %d MB unpacked, the rest are left out" % (name, MAX_ZIP_TOTAL >> 20))
                return
            yield body


def candidates(q):
    """Each thing to check in a queued post: a code, a .json file or a zip member."""
    for s in q["sources"]:
        if s["type"] == "text":
            for m in CODE_RE.finditer(s["data"].decode("utf-8", "replace")):
                yield m.group().encode()
        elif s["type"] == "json":
            yield s["data"]
        elif s["type"] == "zip":
            yield from zip_members(s["data"], s.get("name", ""))


def check_post(q, checker, deadline, run_end, clock):
    """(items, files) for the good things in a post. Raises CheckerError,
    TooSlow past deadline, or OutOfTime past run_end."""
    items, files = [], {}
    seen_src, seen_clean = set(), set()
    tried = 0
    for src in candidates(q):
        if src in seen_src:
            continue
        seen_src.add(src)
        tried += 1
        if tried > MAX_ITEMS:
            break
        if clock() >= deadline:
            raise TooSlow()
        if clock() >= run_end:
            raise OutOfTime()
        res, clean = checker.run(src)
        if clean is None or clean in seen_clean:
            continue
        seen_clean.add(clean)
        digest = hashlib.sha256(clean).hexdigest()[:16]
        rel = "items/%s-%d-%s.json" % (q["id"], len(items) + 1, digest)
        items.append({"kind": res["kind"], "name": res["name"], "about": res.get("about", ""),
                      "game": res["game"], "file": rel, "size": len(clean)})
        if res.get("signature"):
            items[-1]["signature"] = res["signature"]
        files[rel] = clean
    return items, files


def fill_signatures(out, items, checker, deadline, clock):
    """Check older files once so players can see what they already have."""
    for item in items:
        if item.get("signature"):
            continue
        if clock() >= deadline:
            break
        try:
            with open(os.path.join(out, item["file"]), "rb") as f:
                result, clean = checker.run(f.read())
        except (OSError, CheckerError):
            continue
        if clean and result.get("signature"):
            item["signature"] = result["signature"]


def keep_versions(previous, items):
    """Match unchanged designs first, then unique names within a kind."""
    old = [i for i in previous if i.get("signature")]
    new = [i for i in items if i.get("signature")]
    for field in ("signature", "name", "kind"):
        def key(i):
            return i["kind"], i[field].casefold()
        for item in new.copy():
            matches = [i for i in old if key(i) == key(item)]
            if len(matches) != 1 or sum(key(i) == key(item) for i in new) != 1:
                continue
            before = matches[0]
            history = [before["signature"]] + before.get("previous", [])
            history = [v for v in dict.fromkeys(history) if v != item["signature"]]
            if history:
                item["previous"] = history[:8]
            old.remove(before)
            new.remove(item)


def same_items(out, previous, items, files):
    if len(previous) != len(items):
        return False
    for old, new in zip(previous, items):
        if old["file"] == new["file"]:
            continue
        # Older gallery URLs have no content hash.
        if old["file"].count("-") == 2:
            return False
        try:
            with open(os.path.join(out, old["file"]), "rb") as f:
                if f.read() != files[new["file"]]:
                    return False
        except FileNotFoundError:
            return False
    return True


def post_dates(out, previous, post, q, files):
    if not previous:
        return {"uploaded": post["posted"]}
    dates = {}
    if "uploaded" in previous:
        dates["uploaded"] = previous["uploaded"]
    else:
        # Older entries only tell us when the listed message was posted.
        dates["first_posted"] = min(previous.get("first_posted", previous["posted"]), post["posted"])
    if not same_items(out, previous["items"], post["items"], files):
        message = {"timestamp": post["posted"], "edited_timestamp": q.get("edited")}
        dates["updated"] = iso(counted_time(message))
    elif "updated" in previous:
        dates["updated"] = previous["updated"]
    return dates


def publish(cfg, checker, state, now=None, dry=False, clock=time.monotonic):
    """Applies takedowns and checks what's new in the queue, oldest first, saving
    after each post. Stops when RUN_BUDGET is spent. Returns lines saying what changed."""
    now = time.time() if now is None else now
    run_end = clock() + RUN_BUDGET
    changes = []
    game = probe_game(checker)
    down, gone = read_takedown(cfg)
    order = queue_ids(cfg)

    def save(tids, files=None):
        if not dry:
            write_publish(cfg, state, files or {}, tids)

    if not dry and game is not None:
        path = os.path.join(cfg["done_dir"], "game.json")
        try:
            old = load_json(path, {}).get("game")
        except (OSError, ValueError, AttributeError):
            old = None
        if old != game:
            write_atomic(path, json.dumps({"game": game}).encode(), 0o640)

    # A listed post with no done record gets one, so fetch knows it's listed.
    missing = [tid for tid in state.items if not os.path.exists(done_path(cfg, tid))]
    for tid in missing:
        if tid not in state.decided:
            msg, edited = state.items[tid]["key"].split("|", 1)
            state.decided[tid] = {"qid": None, "msg": msg, "edited": edited,
                                  "outcome": "listed", "why": "", "game": game}

    def take_off(tid, why):
        post = state.items.pop(tid)
        changes.append("remove %s: %s (%s)" % (tid, post["title"], why))

    off = sorted(down & set(state.items), key=int)
    for tid in off:
        take_off(tid, "taken down")
    lost = sorted((gone - down) & set(state.items) - set(order), key=int)
    for tid in lost:
        take_off(tid, "listed message deleted")
    for tid in list(state.checked):
        if tid not in order:
            del state.checked[tid]
    save(missing + off + lost)

    def decide(tid, q, outcome, why):
        state.decided[tid] = {"qid": q.get("qid"), "msg": str(q.get("msg")), "edited": q.get("edited") or "",
                              "outcome": outcome, "why": why, "game": game}
        state.checked.pop(tid, None)

    def reject(tid, q, why):
        decide(tid, q, "rejected", why)
        changes.append("reject %s: %s" % (tid, why))
        if tid in gone and tid in state.items:
            take_off(tid, "listed message deleted and the new version was rejected")
        save([tid])

    for n, tid in enumerate(order):
        if tid in down:
            continue
        if clock() >= run_end:
            changes.append("out of time, %d posts wait for the next run" % (len(order) - n))
            break
        q = read_entry(cfg, tid)
        if q is None:
            continue
        key, qid = entry_key(q), q.get("qid")
        dec = state.decided.get(tid)
        if dec and dec.get("qid") == qid and entry_key(dec) == key \
                and (dec.get("outcome") == "listed" or dec.get("game") == game):
            continue
        if tid in state.items and state.items[tid].get("key") == key:
            decide(tid, q, "listed", "")
            save([tid])
            continue
        old = state.checked.get(tid)
        try:
            items, files = check_post(q, checker, clock() + POST_BUDGET, run_end, clock)
        except OutOfTime:
            changes.append("out of time, %d posts wait for the next run" % (len(order) - n))
            break
        except TooSlow:
            reject(tid, q, "too slow to check")
            continue
        except CheckerError as e:
            same = old and old.get("qid") == qid and old.get("key") == key and old.get("game") == game
            tries = old.get("tries", 0) + 1 if same else 1
            changes.append("checker failed on %s (try %d): %s" % (tid, tries, e))
            if tries >= MAX_TRIES:
                reject(tid, q, "checker failed %d times: %s" % (tries, e))
            else:
                state.checked[tid] = {"qid": qid, "key": key, "game": game, "tries": tries}
                save([])
            continue
        if not items:
            reject(tid, q, "nothing good in it")
            continue
        post = {
            "id": tid, "title": str(q.get("title", ""))[:120], "by": q.get("by", ""),
            "posted": q.get("posted", iso(now)), "added": iso(now), "items": items, "key": key,
        }
        if tid in state.items:
            old_items = state.items[tid]["items"]
            fill_signatures(cfg["output_dir"], old_items, checker, run_end, clock)
            keep_versions(old_items, items)
        post.update(post_dates(cfg["output_dir"], state.items.get(tid), post, q, files))
        state.items[tid] = post
        decide(tid, q, "listed", "")
        changes.append("add %s: %d items" % (tid, len(items)))
        save([tid], files)
        q = files = None

    for post in state.items.values():
        fill_signatures(cfg["output_dir"], post["items"], checker, run_end, clock)
    save([])
    return changes


def write_publish(cfg, state, new_files, tids):
    """Item files first, then the state, then the index, then done records,
    then unused files go."""
    out = cfg["output_dir"]
    for rel, data in new_files.items():
        write_atomic(os.path.join(out, rel), data)
    state.save()
    write_atomic(os.path.join(out, "index.json"), index_bytes(state))
    for tid in tids:
        write_atomic(done_path(cfg, tid), json.dumps(done_record(state, tid)).encode(), 0o640)
    used = set(i["file"] for p in state.items.values() for i in p["items"])
    idir = os.path.join(out, "items")
    if os.path.isdir(idir):
        for name in os.listdir(idir):
            if "items/" + name not in used and ITEM_FILE_RE.match(name):
                unlink(os.path.join(idir, name))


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
            for tid, q in sorted(state.listed.items()):
                print("%s  listed  %s" % (tid, q.get("edited") or "not edited"))
            for tid, q in sorted(state.queued.items()):
                print("%s  queued  %s" % (tid, q.get("edited") or "not edited"))
            for tid in state.gone:
                print("%s  listed message deleted, waiting on the queued version" % tid)
            for tid, s in sorted(state.skipped.items()):
                print("%s  skipped: %s" % (tid, s.get("why", "")))
            for tid in state.down:
                print("%s  taken down" % tid)
            for tid in state.removed:
                print("%s  removed" % tid)
            for tid in state.flagged:
                print("%s  flagged" % tid)
            return 0
        if args.remove:
            if not args.dry_run:
                remove(cfg, state, args.remove)
            log("%sremove %s; publish takes it off on its next run" % (say, args.remove))
            return 0
        try:
            api = Api(read_token(cfg))
            changes = fetch(cfg, api, state, dry=args.dry_run)
        except DiscordError as e:
            log("Discord problem, stopped; posts already queued are kept: %s" % e)
            return 1
        for c in changes:
            log(say + c)
        for c in update_flags(cfg, api, state, dry=args.dry_run):
            log(say + c)
        log("%d posts listed, %d waiting in the queue" % (len(state.listed), len(state.queued)))
        return 0

    state = CheckState(cfg["check_state"])
    if args.list:
        for p in sorted(state.items.values(), key=lambda p: p["posted"], reverse=True):
            print("%s  %d items  %s  by %s  %s" % (p["id"], len(p["items"]), p["title"], p["by"], p["posted"][:10]))
        for tid, r in sorted(state.decided.items()):
            if r.get("outcome") == "rejected":
                print("%s  rejected (%s): %s" % (tid, r.get("game", ""), r.get("why", "")))
        for tid, r in sorted(state.checked.items()):
            print("%s  checker failed %d times (%s)" % (tid, r.get("tries", 0), r.get("game", "")))
        return 0
    changes = publish(cfg, Checker(cfg["checker"]), state, dry=args.dry_run)
    for c in changes:
        log(say + c)
    log("%d posts listed" % len(state.items))
    return 0


if __name__ == "__main__":
    sys.exit(main())
