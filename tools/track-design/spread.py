#!/usr/bin/env python3
"""Pushes apart stretches of a real line that come too close for the tracer.

Usage: spread.py <id> [want_m] [steps]

Reads <id>_aligned.json and pushes apart any two stretches closer than
want_m (38 m by default) that aren't neighbours along the lap, a little at a
time for up to `steps` steps (300), spreading each push along the lap so the
road bends smoothly out of the way. The start point and heading stay put.
The first run keeps the line as it was in <id>_aligned.orig.json, and every
run starts from that, then writes <id>_aligned.json again a point a metre.
"""
import json, os, shutil, sys
import numpy as np

key = sys.argv[1]
want = float(sys.argv[2]) if len(sys.argv) > 2 else 38.0
steps = int(sys.argv[3]) if len(sys.argv) > 3 else 300
src = key + "_aligned.orig.json"
if not os.path.exists(src):
    shutil.copy(key + "_aligned.json", src)
p = np.array(json.load(open(src)))

# Every 4 m round the lap.
seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
s = np.concatenate([[0], np.cumsum(seg)])
step = 4.0
ss = np.arange(0, s[-1], step)
q = np.stack([np.interp(ss, s, p[:, 0]), np.interp(ss, s, p[:, 1])], 1)
n = len(q)
idx = np.arange(n)
apart = np.abs(idx[:, None] - idx[None])
apart = np.minimum(apart, n - apart) * step
# Only points more than 110 m apart along the lap push each other.
far = apart > 110

kernel = np.exp(-0.5 * (np.arange(-10, 11) / 4.0) ** 2)
kernel /= kernel.sum()
for it in range(steps):
    d = q[:, None] - q[None]
    dist = np.linalg.norm(d, axis=2) + 1e-9
    close = far & (dist < want)
    if not close.any():
        break
    push = (((want - dist) / dist * close)[:, :, None] * d).sum(1)
    # Spread each push along the lap so the road bends smoothly out of the way.
    wrap = np.vstack([push[-10:], push, push[:10]])
    push = np.stack([np.convolve(wrap[:, 0], kernel, "valid"), np.convolve(wrap[:, 1], kernel, "valid")], 1)
    # The first 80 m and last 30 m are held, so the start stays straight.
    hold = np.clip((np.arange(n) * step - 80) / 40, 0, 1)
    hold = np.minimum(hold, np.clip((n - np.arange(n)) * step / 30, 0, 1))
    q = q + 0.08 * push * hold[:, None]
    # Evenly spaced again.
    c = np.vstack([q, q[:1]])
    cs = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
    t = np.linspace(0, cs[-1], n, endpoint=False)
    q = np.stack([np.interp(t, cs, c[:, 0]), np.interp(t, cs, c[:, 1])], 1)
    step = cs[-1] / n
    q[:6] = np.stack([np.zeros(6), np.arange(6) * step], 1)

q = q - q[0]
h = np.arctan2(q[4, 0], q[4, 1])
c, sn = np.cos(h), np.sin(h)
q = q @ np.array([[c, -sn], [sn, c]]).T
dist = np.linalg.norm(q[:, None] - q[None], axis=2)
dist[~far] = 1e9
length = np.linalg.norm(np.diff(np.vstack([q, q[:1]]), axis=0), axis=1).sum()
print("%s: closest %.0f m after %d steps, lap %.0f m" % (key, dist.min(), it + 1, length))
c = np.vstack([q, q[:1]])
cs = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
t = np.arange(0, cs[-1], 1.0)
q = np.stack([np.interp(t, cs, c[:, 0]), np.interp(t, cs, c[:, 1])], 1)
json.dump(q.tolist(), open(key + "_aligned.json", "w"))
