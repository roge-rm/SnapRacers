#!/usr/bin/env python3
"""Difficulty score for every course in data/tracks, and for every cup in
data/grand_prix.json (the mean of its four courses). Higher is harder.

  python3 tools/track-design/difficulty.py          table of cups then courses
  python3 tools/track-design/difficulty.py --write  also reorder the cups on
                                                    each page, easiest first

Each course is scored from its pieces the same way. Points per course:
  turning   heading change in degrees per km / 60
  tight     1 for each bend of radius 16 m (size 1) turning 45 degrees or more
  hills     metres climbed and dropped per km / 12 (a rise step is 3 m, a crest
            counts its height twice)
  jump 3, loop 4, corkscrew 4, wall ride (bank 80) 3, other banking 0.5
  split 1, uneven split 1.5, jump split 2
  open edges 0.75 for each piece with no walls, 0.4 for one side
  width     2 points for each metre under 13
  slippery  ice, mud, ash, water: 8 times their share of the road (piece
            surfaces and painted runs); gravel, dirt and shallows count a third
  gravity   3 if the theme has less than full gravity
Counts (jumps, tight bends, etc.) are per lap, so laps don't change a score.
"""
import glob, json, math, os, re, sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
TILE = 32.0
SLIP = {"ice": 1.0, "mud": 1.0, "ash": 1.0, "water": 1.0, "gravel": 1 / 3, "dirt": 1 / 3, "shallows": 1 / 3, "sand": 1 / 3}


def low_gravity_themes():
    text = open(os.path.join(ROOT, "scripts/track/scenery.gd")).read()
    out = set()
    for m in re.finditer(r'^\t"(\w+)": \{(.*?)^\t\},', text, re.S | re.M):
        g = re.search(r'"gravity": ([\d.]+)', m.group(2))
        if g and float(g.group(1)) < 1.0:
            out.add(m.group(1))
    return out


LOW_G = low_gravity_themes()


def piece_length(p):
    t = p["type"]
    r = (int(p.get("size", 2)) - 0.5) * TILE
    if t == "arc":
        return r * math.radians(p.get("angle", 90))
    if t in ("curve", "split_bend"):
        return r * math.pi / 2
    if t in ("straight", "ramp", "split", "adjustable_split"):
        return p.get("length", 1) * TILE
    if t in ("crest", "rough_split", "jump_split", "jump", "slant"):
        return p.get("length", 4) * TILE
    if t == "half_straight":
        return TILE / 2
    if t == "quarter_straight":
        return TILE / 4
    if t in ("adjustable_straight", "adjustable_offset"):
        return float(p.get("metres", TILE))
    if t == "loop":
        return 3 * TILE
    if t == "corkscrew":
        return 4 * TILE
    return TILE


def score(d):
    pieces = d["pieces"]
    total = sum(piece_length(p) for p in pieces) or 1.0
    km = total / 1000.0
    turn = tight = hills = special = edges = slip = 0.0
    for p in pieces:
        t = p["type"]
        size = int(p.get("size", 2))
        if t in ("arc", "curve", "split_bend"):
            ang = p.get("angle", 90) if t == "arc" else 90
            turn += ang
            if size <= 1 and ang >= 45:
                tight += 1.0
        if "rise" in p and t != "slant":
            hills += abs(p["rise"]) * 3.0
        elif t == "slant":
            hills += abs(p.get("rise", 0)) * 3.0
        if t == "crest":
            hills += 2 * p.get("height", 3.0)
        special += {"jump": 3, "loop": 4, "corkscrew": 4, "split": 1, "adjustable_split": 1,
                    "split_bend": 1.5, "rough_split": 1.5, "jump_split": 2}.get(t, 0)
        b = p.get("bank", 0)
        if b >= 80:
            special += 3
        elif b:
            special += 0.5
        e = p.get("edges", "walls")
        edges += 0.75 if e == "open" else (0.4 if e in ("left_open", "right_open") else 0)
        slip += piece_length(p) * SLIP.get(p.get("surface"), 0)
    paint = d.get("paint")
    if paint:
        cell = paint.get("cell", 8.0)
        for run in paint.get("runs", []):
            slip += run[2] * cell * SLIP.get(run[3], 0) * 0.5
    pts = {
        "turning": turn / km / 60.0,
        "tight": tight,
        "hills": hills / km / 12.0,
        "special": special,
        "edges": edges,
        "narrow": max(0.0, 13.0 - float(d["width"])) * 2.0,
        "slippery": 8.0 * min(1.0, slip / total),
        "gravity": 3.0 if d["theme"] in LOW_G else 0.0,
    }
    return sum(pts.values()), pts


def main():
    tracks = {}
    for f in sorted(glob.glob(os.path.join(ROOT, "data/tracks/*.json"))):
        tracks[os.path.basename(f)[:-5]] = score(json.load(open(f)))
    gp_path = os.path.join(ROOT, "data/grand_prix.json")
    text = open(gp_path).read()
    gp = json.loads(text)
    cups = gp["cups"]
    for c in cups:
        c["score"] = sum(tracks[t][0] for t in c["tracks"]) / len(c["tracks"])
        c["old"] = [x for x in cups if x["page"] == c["page"]].index(c) + 1
    for page in ("classic", "world"):
        print(page)
        for i, c in enumerate(sorted((c for c in cups if c["page"] == page), key=lambda c: c["score"]), 1):
            print("  %2d  %-12s %6.2f  (was %d)" % (i, c["id"], c["score"], c["old"]))
    if "--courses" in sys.argv:
        for k, (s, pts) in sorted(tracks.items(), key=lambda kv: kv[1][0]):
            print("%-24s %6.2f  %s" % (k, s, " ".join("%s=%.1f" % (a[:3], b) for a, b in pts.items())))
    if "--write" in sys.argv:
        lines = text.split("\n")
        idx = {}
        for n, line in enumerate(lines):
            m = re.match(r'\t\t\{ "id": "(\w+)"', line)
            if m:
                idx[m.group(1)] = n
        for page in ("classic", "world"):
            ids = [c["id"] for c in cups if c["page"] == page]
            slots = sorted(idx[i] for i in ids)
            order = [c["id"] for c in sorted((c for c in cups if c["page"] == page), key=lambda c: c["score"])]
            # Baseplate starts the Classic page, whatever its score.
            if "baseplate" in order:
                order.remove("baseplate")
                order.insert(0, "baseplate")
            # The Moon is the World page's finale, whatever its score.
            if "moon" in order:
                order.remove("moon")
                order.append("moon")
            block = {i: lines[idx[i]] for i in order}
            # keep the trailing comma of the slot, not of the cup
            for slot, i in zip(slots, order):
                lines[slot] = block[i].rstrip(",") + ("," if lines[slot].rstrip().endswith(",") else "")
        open(gp_path, "w").write("\n".join(lines))


main()
