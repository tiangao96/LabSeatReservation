#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""SeatSurfing 1.138.1 head-to-head harness: list & commit latency.

Manuscript mapping: backs the SeatSurfing rows of **Table 8** (response latency
comparison). This is the exact script that was run against the reference
instance on 2026-10-28; its stdout is summarised in `seatsurfing_experiment.md`
and structured in `out_pk_seatsurfing.json` (`list` / `create` sections).

Same 400-request harness and same four concurrency levels (1/4/8/16) as the
LibreBooking harness in `bench_pk.py`, against 190 spaces (the sample floor of
17 was extended to 190 to match the deployed shape). Cells report median /
95th-percentile milliseconds. A per-minute rate limit (default 250) was raised
via `RATE_LIMIT` before measuring, and the bookings table was cleared between
commit cells so that no cell measured conflict handling.

SeatSurfing API (verified during setup):
  * `POST /auth/login`                 `{email, password, organizationId}` -> `{accessToken}`
  * `GET  /location/{locId}/space/`    list spaces of a location
  * `POST /booking/`                   `{spaceId, enter, leave}` (RFC 3339)
"""
import urllib.request, urllib.error, json, threading, time, statistics, datetime, subprocess
from collections import Counter

BASE = "http://localhost:8090"
ORG = "5e4a489a-37b7-40c5-95b7-5298f9ccba26"   # "Sample Company"
LOC = "366da4fc-8e6f-4ec0-8bc6-98295f78f261"   # "Sample Floor"


def http(url, method="GET", tok=None, body=None):
    h = {"Content-Type": "application/json"}
    if tok:
        h["Authorization"] = "Bearer " + tok
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(BASE + url, data=data, headers=h, method=method)
    try:
        resp = urllib.request.urlopen(r, timeout=30)
        return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def clear_bookings():
    subprocess.run(["docker", "exec", "seatsurfing-db-1", "psql", "-U", "seatsurfing",
                    "-d", "seatsurfing", "-c", "DELETE FROM bookings;"], capture_output=True)


st, b = http("/auth/login", "POST", None, {"email": "admin@seatsurfing.local",
                                           "password": "Sea!surf1ng", "organizationId": ORG})
tok = json.loads(b)["accessToken"]

st, b = http("/location/%s/space/" % LOC, "GET", tok)
spaces = [s["id"] for s in json.loads(b)]
print("spaces:", len(spaces))

N = 400


def bench(fn, n_clients):
    per = N // n_clients
    lats = []
    codes = []
    lock = threading.Lock()
    barrier = threading.Barrier(n_clients)
    def worker(wid):
        barrier.wait()
        for i in range(per):
            t0 = time.time()
            code = fn(wid, i)
            with lock:
                lats.append((time.time() - t0) * 1000.0)
                codes.append(code)
    start = time.time()
    ts = [threading.Thread(target=worker, args=(w,)) for w in range(n_clients)]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    total = time.time() - start
    lats.sort()
    med = statistics.median(lats)
    p95 = lats[min(int(len(lats) * 0.95), len(lats) - 1)]
    return med, p95, N / total, Counter(codes)


def list_fn(wid, i):
    st, _ = http("/location/%s/space/" % LOC, "GET", tok)
    return st


def commit_bench(n_clients, day_offset):
    base = datetime.datetime(2026, 11, 5, 8, 0, 0, tzinfo=datetime.timezone.utc) + datetime.timedelta(days=day_offset)
    def slot(i):
        hour = i // len(spaces)
        s = spaces[i % len(spaces)]
        d = base + datetime.timedelta(hours=hour)
        e = d + datetime.timedelta(hours=1)
        return s, d.strftime("%Y-%m-%dT%H:%M:%SZ"), e.strftime("%Y-%m-%dT%H:%M:%SZ")
    per = N // n_clients
    def cfn(wid, i):
        s, enter, leave = slot(wid * per + i)
        st, _ = http("/booking/", "POST", tok, {"spaceId": s, "enter": enter, "leave": leave})
        return st
    clear_bookings()
    return bench(cfn, n_clients)


print("=== SeatSurfing list (190 spaces) ===")
for nc in [1, 4, 8, 16]:
    med, p95, rps, codes = bench(list_fn, nc)
    print(f"  {nc:2d} clients: median={med:.1f}ms p95={p95:.1f}ms reqs/s={rps:.1f}  codes={dict(codes)}")

print("=== SeatSurfing commit (POST /booking/, unique slot, cleared per cell) ===")
for idx, nc in enumerate([1, 4, 8, 16]):
    med, p95, rps, codes = commit_bench(nc, idx)
    print(f"  {nc:2d} clients: median={med:.1f}ms p95={p95:.1f}ms reqs/s={rps:.1f}  codes={dict(codes)}")
