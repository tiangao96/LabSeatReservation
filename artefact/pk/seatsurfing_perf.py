#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""SeatSurfing 1.138.1 head-to-head harness: list & commit latency.

Manuscript mapping: backs the SeatSurfing rows of **Table 8** (response latency
comparison). Produces the `list` and `create` cells of `out_pk_seatsurfing.json`
directly (the `conflict` cell is produced by `seatsurfing_race.py`).

The timing function (`time.perf_counter()`) and the percentile function
(`pct()`, nearest-rank over the sorted samples) are the same as those used by
`bench_pk.py` for the LibreBooking reference, so the two reference systems are
reported on the same statistical footing. Cells report median / 95th-percentile
(and 99th-percentile / mean) milliseconds against 190 spaces (the sample floor
of 17 was extended to 190 to match the deployed shape). A per-minute rate limit
(default 250) was raised via `RATE_LIMIT` before measuring, and the bookings
table was cleared between commit cells so that no cell measured conflict
handling.

Usage (run on the host that also runs the reference instance):
  python3 seatsurfing_perf.py --out out_pk_seatsurfing.json

SeatSurfing API (verified during setup):
  * `POST /auth/login`                 `{email, password, organizationId}` -> `{accessToken}`
  * `GET  /location/{locId}/space/`    list spaces of a location
  * `POST /booking/`                   `{spaceId, enter, leave}` (RFC 3339)
"""
import argparse, json, threading, time, statistics, datetime, subprocess, urllib.request, urllib.error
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


def pct(vals, p):
    """Nearest-rank percentile over the sorted samples — same as bench_pk.py."""
    if not vals:
        return None
    s = sorted(vals)
    k = max(0, min(len(s) - 1, int(round((p / 100.0) * (len(s) - 1)))))
    return round(s[k], 1)


def clear_bookings():
    subprocess.run(["docker", "exec", "seatsurfing-db-1", "psql", "-U", "seatsurfing",
                    "-d", "seatsurfing", "-c", "DELETE FROM bookings;"], capture_output=True)


st, b = http("/auth/login", "POST", None, {"email": "admin@seatsurfing.local",
                                           "password": "Sea!surf1ng", "organizationId": ORG})
tok = json.loads(b)["accessToken"]

st, b = http("/location/%s/space/" % LOC, "GET", tok)
spaces = [s["id"] for s in json.loads(b)]
print("spaces:", len(spaces), flush=True)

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
            t0 = time.perf_counter()
            code = fn(wid, i)
            with lock:
                lats.append((time.perf_counter() - t0) * 1000.0)
                codes.append(code)

    start = time.perf_counter()
    ts = [threading.Thread(target=worker, args=(w,)) for w in range(n_clients)]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    total = time.perf_counter() - start
    return {
        'conc': n_clients, 'n': N, 'rps': round(N / total, 1),
        'p50': pct(lats, 50), 'p95': pct(lats, 95), 'p99': pct(lats, 99),
        'mean': round(statistics.mean(lats), 1),
        'errors': sum(1 for c in codes if c not in (200, 201)),
        'codes': {str(k): v for k, v in sorted(Counter(codes).items())},
    }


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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default='out_pk_seatsurfing.json')
    ap.add_argument('--total', type=int, default=400)
    args = ap.parse_args()
    global N
    N = args.total

    out = {
        'meta': {
            'system': 'SeatSurfing 1.138.1',
            'image': 'ghcr.io/seatsurfing/backend',
            'host': 'same machine as the LabWorkstation production deployment',
            'organization': 'Sample Company',
            'location': 'Sample Floor',
            'spaces': len(spaces),
            'clients': [1, 4, 8, 16],
            'requests_per_cell': N,
            'provenance': 'list/create cells produced directly by seatsurfing_perf.py '
                          '(timing via time.perf_counter, percentiles via the same pct() '
                          'nearest-rank function as bench_pk.py); the conflict cell is '
                          'produced by seatsurfing_race.py.',
            'note': 'only the overlapping list and create paths are compared; cells report '
                    'median / 95th-percentile milliseconds',
        },
        'list': [],
        'create': [],
    }

    print("=== SeatSurfing list (190 spaces) ===", flush=True)
    for nc in [1, 4, 8, 16]:
        row = bench(list_fn, nc)
        row['path'] = 'GET /location/{loc}/space/ (190 desks)'
        out['list'].append(row)
        print(f"  {nc:2d} clients: p50={row['p50']} p95={row['p95']} "
              f"reqs/s={row['rps']} codes={row['codes']}", flush=True)

    print("=== SeatSurfing commit (POST /booking/, unique slot, cleared per cell) ===", flush=True)
    for idx, nc in enumerate([1, 4, 8, 16]):
        row = commit_bench(nc, idx)
        row['path'] = 'POST /booking/ (1 h slot)'
        out['create'].append(row)
        print(f"  {nc:2d} clients: p50={row['p50']} p95={row['p95']} "
              f"reqs/s={row['rps']} codes={row['codes']}", flush=True)

    json.dump(out, open(args.out, 'w'), indent=1)
    print('written', args.out, flush=True)


if __name__ == '__main__':
    main()
