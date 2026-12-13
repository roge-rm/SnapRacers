#!/usr/bin/env python3
"""Fills the SnapRacers gallery from a Discord forum channel, in two parts.

fetch reads the forum with the bot's token. In each post only the poster's
newest message with a .json, a .zip or a SNAPRACERS: code counts. A week after
that message (or its last edit) fetch puts it in the queue folder. A version
that's listed stays until a newer one has waited its own week. Posts that were
deleted, or whose listed message was deleted, go in the queue's takedown.json.
Fetch also puts a flag reaction on the starter message of each listed post.

publish runs the game's checker (--check-gallery) over the queue with no network
and no token, opens the zips, and keeps the output folder: index.json and items/.

  gallery_bot.py fetch [--config FILE] [--dry-run | --list | --remove ID]
  gallery_bot.py publish [--config FILE] [--dry-run | --list]

Python 3 standard library only.
"""
import argparse
import base64
import datetime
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
MAX_FILE = 1024 * 1024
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
DISCORD_EPOCH = 1420070400000
CODE_RE = re.compile(r"SNAPRACERS:[A-Za-z0-9+/=_-]+\.")
POST_KEYS = ("id", "title", "by", "posted", "added", "items")
ITEM_FILE_RE = re.compile(r"^\d+(-\d+)?\.json$")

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
    """queued: thread id -> {msg, edited, owner} of the version in the queue.
    skipped: thread id -> {msg, edited, why}. down: ids for publish to take off.
    removed: ids Dan took off for good. flagged: ids carrying our reaction."""

    def __init__(self, path):
        self.path = path
        self.data = {"queued": {}, "skipped": {}, "down": [], "removed": [], "flagged": []}
        self.data.update(load_json(path, {}))

    queued = property(lambda s: s.data["queued"])
    skipped = property(lambda s: s.data["skipped"])
    down = property(lambda s: s.data["down"])
    removed = property(lambda s: s.data["removed"])
    flagged = property(lambda s: s.data["flagged"])

    def take_down(self, tid):
        if tid not in self.down:
            self.down.append(tid)

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


def queue_path(cfg, tid):
    return os.path.join(cfg["queue_dir"], "items", "%s.json" % tid)


def version_key(msg_id, edited):
    return "%s|%s" % (msg_id, edited or "")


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


def build_sources(api, m):
    """(list of sources for the queue, None) or (None, why it was skipped)."""
    sources, total, big = [], 0, False
    content = m.get("content") or ""
    if CODE_RE.search(content):
        sources.append({"type": "text", "data": base64.b64encode(content.encode()).decode()})
    for a in m.get("attachments", []):
        kind = attachment_kind(a)
        if not kind:
            continue
        limit = MAX_FILE if kind == "json" else MAX_ZIP
        if int(a.get("size", 0)) > limit or total + int(a.get("size", 0)) > MAX_DOWNLOADS:
            big = True
            continue
        try:
            data = api.download(a["url"], limit)
        except DiscordError as e:
            return None, "download failed: %s" % e
        if data is None:
            big = True
            continue
        total += len(data)
        sources.append({"type": kind, "name": str(a.get("filename", ""))[:100],
                        "data": base64.b64encode(data).decode()})
    if not sources:
        return None, "file too big" if big else "no file or code"
    return sources, None


def read_listed(cfg):
    """Ids in the published index.json, or None if it can't be read."""
    path = os.path.join(cfg["output_dir"], "index.json")
    try:
        with open(path) as f:
            return set(str(p["id"]) for p in json.load(f)["posts"])
    except (OSError, ValueError, KeyError, TypeError):
        return None


def fetch(cfg, api, state, now=None, dry=False):
    """One pass over the forum. Returns lines saying what changed.
    Nothing is written if a Discord call fails."""
    now = time.time() if now is None else now
    wait = float(cfg["wait_days"]) * 86400
    threads = forum_threads(api, cfg)
    changes = []
    new_files, gone = {}, []

    def take_down(tid, why):
        del state.queued[tid]
        state.take_down(tid)
        gone.append(queue_path(cfg, tid))
        changes.append("down %s: %s" % (tid, why))

    ids = (set(threads) | set(state.queued)) - set(state.removed)
    for tid in sorted(ids, key=int):
        created = thread_created(threads[tid]) if tid in threads else snowflake_time(tid)
        queued = state.queued.get(tid)
        if not queued and now - created < wait:
            continue
        try:
            msgs, more = thread_messages(api, tid)
        except NotFound:
            state.skipped.pop(tid, None)
            if queued:
                take_down(tid, "thread deleted")
            continue

        owner = (threads.get(tid) or {}).get("owner_id") or (queued or {}).get("owner")
        if not owner:
            starter = [m for m in msgs if m["id"] == tid]
            owner = (starter[0].get("author") or {}).get("id") if starter else None
        mine = [m for m in msgs if owner and (m.get("author") or {}).get("id") == owner and has_content(m)]
        best = max(mine, key=lambda m: int(m["id"])) if mine else None

        deleted = False
        if queued:
            have = [m for m in msgs if m["id"] == queued["msg"]]
            if not have and more and int(queued["msg"]) < min(int(m["id"]) for m in msgs):
                try:
                    api.get("/channels/%s/messages/%s" % (tid, queued["msg"]))
                    have = [True]
                except NotFound:
                    pass
            deleted = not have
        ready = best is not None and now - counted_time(best) >= wait
        newer = ready and (not queued or version_key(best["id"], best.get("edited_timestamp")) !=
                           version_key(queued["msg"], queued.get("edited")))
        if deleted and not newer:
            take_down(tid, "message deleted")
            continue
        if not newer:
            continue

        edited = best.get("edited_timestamp") or ""
        key = version_key(best["id"], edited)
        skip = state.skipped.get(tid)
        if skip and version_key(skip.get("msg"), skip.get("edited")) == key:
            continue
        sources, why = build_sources(api, best)
        if sources is None:
            state.skipped[tid] = {"msg": best["id"], "edited": edited, "why": why}
            changes.append("skip %s: %s" % (tid, why))
            continue
        author = best.get("author") or {}
        entry = {
            "id": tid, "msg": best["id"], "edited": edited,
            "title": str((threads.get(tid) or {}).get("name", ""))[:120],
            "by": author.get("global_name") or author.get("username") or "",
            "posted": iso(message_time(best)), "sources": sources,
        }
        new_files[queue_path(cfg, tid)] = json.dumps(entry).encode()
        state.queued[tid] = {"msg": best["id"], "edited": edited, "owner": owner}
        state.skipped.pop(tid, None)
        if tid in state.down:
            state.down.remove(tid)
        changes.append("queue %s%s" % (tid, " (replaces the listed version)" if queued else ""))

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


def update_flags(cfg, api, state, dry=False):
    """Puts our reaction on the starter message of each listed post, and takes
    it off posts that aren't listed. A failed call is logged and tried next run."""
    listed = read_listed(cfg)
    if listed is None:
        return []
    lines = []
    changed = False
    todo = [("PUT", t) for t in sorted(listed - set(state.flagged), key=int)]
    todo += [("DELETE", t) for t in sorted(set(state.flagged) - listed, key=int)]
    for method, tid in todo:
        lines.append("%s %s" % ("flag" if method == "PUT" else "unflag", tid))
        if dry:
            continue
        try:
            api.send(method, "/channels/%s/messages/%s/reactions/%s/@me" % (tid, tid, FLAG))
        except NotFound:
            pass
        except DiscordError as e:
            if e.code == 50083:
                log("reaction on %s: thread is archived, next run" % tid)
            elif e.code == 50013:
                log("reaction on %s: missing permission, next run" % tid)
            else:
                log("reaction on %s failed, next run: %s" % (tid, e))
            continue
        if method == "PUT":
            if tid not in state.flagged:
                state.flagged.append(tid)
        elif tid in state.flagged:
            state.flagged.remove(tid)
        changed = True
    if changed:
        state.save()
    return lines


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
    """items: thread id -> listed post plus its version key.
    checked: thread id -> {key, game, why, tries} for posts that failed."""

    def __init__(self, path):
        self.path = path
        self.data = {"items": {}, "checked": {}}
        self.data.update(load_json(path, {}))

    items = property(lambda s: s.data["items"])
    checked = property(lambda s: s.data["checked"])

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=1, sort_keys=True).encode(), 0o600)


def index_bytes(state):
    posts = sorted(state.items.values(), key=lambda p: p["posted"], reverse=True)
    posts = [{k: p[k] for k in POST_KEYS} for p in posts]
    return json.dumps({"version": 2, "posts": posts}, indent=1).encode()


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
            for s in entry["sources"]:
                s["data"] = base64.b64decode(s["data"])
            queue[str(entry["id"])] = entry
        except (OSError, ValueError, KeyError, TypeError) as e:
            log("bad queue file %s: %s" % (name, e))
    return down, queue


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
                log("zip %s: a file is over 1 MB, left out" % name)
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


def check_post(q, checker, now):
    """(items, files) for the good things in a post. Raises CheckerError."""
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
        res, clean = checker.run(src)
        if clean is None or clean in seen_clean:
            continue
        seen_clean.add(clean)
        rel = "items/%s-%d.json" % (q["id"], len(items) + 1)
        items.append({"kind": res["kind"], "name": res["name"], "about": res.get("about", ""),
                      "game": res["game"], "file": rel, "size": len(clean)})
        files[rel] = clean
    return items, files


def publish(cfg, checker, state, now=None, dry=False):
    """Applies takedowns and checks what's new in the queue. Returns lines saying what changed."""
    now = time.time() if now is None else now
    down, queue = read_queue(cfg)
    changes = []
    new_files = {}
    game = []  # probed once, when first needed

    def current_game():
        if not game:
            game.append(probe_game(checker))
        return game[0]

    def take_off(tid, why):
        post = state.items.pop(tid)
        changes.append("remove %s: %s (%s)" % (tid, post["title"], why))

    for tid in sorted(down & set(state.items), key=int):
        take_off(tid, "taken down")
    for tid in list(state.checked):
        if tid not in queue:
            del state.checked[tid]

    for tid in sorted(queue, key=int):
        q = queue[tid]
        if tid in down:
            continue
        key = version_key(q.get("msg"), q.get("edited"))
        if tid in state.items and state.items[tid].get("key") == key:
            continue
        old = state.checked.get(tid)
        if old and old.get("key") == key:
            if not old.get("crash") or old.get("tries", 0) >= MAX_TRIES:
                if old.get("game") == current_game():
                    continue
        try:
            items, files = check_post(q, checker, now)
        except CheckerError as e:
            same = old and old.get("crash") and old.get("key") == key \
                and old.get("game") == current_game()
            tries = old["tries"] + 1 if same else 1
            state.checked[tid] = {"key": key, "game": current_game(), "why": str(e),
                                  "crash": True, "tries": tries}
            changes.append("checker failed on %s (try %d): %s" % (tid, tries, e))
            continue
        if not items:
            state.checked[tid] = {"key": key, "game": current_game(), "why": "nothing good in it"}
            changes.append("reject %s: nothing good in it" % tid)
            if tid in state.items:
                take_off(tid, "new version rejected")
            continue
        state.items[tid] = {
            "id": tid, "title": str(q.get("title", ""))[:120], "by": q.get("by", ""),
            "posted": q.get("posted", iso(now)), "added": iso(now), "items": items, "key": key,
        }
        state.checked.pop(tid, None)
        new_files.update(files)
        changes.append("add %s: %d items" % (tid, len(items)))

    if not dry:
        write_publish(cfg, state, new_files)
    return changes


def write_publish(cfg, state, new_files):
    """Item files first, then the state, then the index, then unused files go."""
    out = cfg["output_dir"]
    for rel, data in new_files.items():
        write_atomic(os.path.join(out, rel), data)
    state.save()
    write_atomic(os.path.join(out, "index.json"), index_bytes(state))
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
            for tid, q in sorted(state.queued.items()):
                print("%s  queued  %s" % (tid, q.get("edited") or "not edited"))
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
            log("Discord problem, nothing changed: %s" % e)
            return 1
        for c in changes:
            log(say + c)
        for c in update_flags(cfg, api, state, dry=args.dry_run):
            log(say + c)
        log("%d posts queued" % len(state.queued))
        return 0

    state = CheckState(cfg["check_state"])
    if args.list:
        for p in sorted(state.items.values(), key=lambda p: p["posted"], reverse=True):
            print("%s  %d items  %s  by %s  %s" % (p["id"], len(p["items"]), p["title"], p["by"], p["posted"][:10]))
        for tid, r in sorted(state.checked.items()):
            what = "checker failed %d times" % r.get("tries", 0) if r.get("crash") else "rejected"
            print("%s  %s (%s): %s" % (tid, what, r.get("game", ""), r.get("why", "")))
        return 0
    changes = publish(cfg, Checker(cfg["checker"]), state, dry=args.dry_run)
    for c in changes:
        log(say + c)
    log("%d posts listed" % len(state.items))
    return 0


if __name__ == "__main__":
    sys.exit(main())
