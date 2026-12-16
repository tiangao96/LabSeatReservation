#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""LabSeatReservation 5-round benchmark (reproducibility revision).

Relative to bench.py this adds:
  * N independent rounds per (concurrency, endpoint) cell;
  * per-round P50/P95/P99/mean/rps computed separately on that round's samples;
  * the summary reports the MEDIAN of the per-round P95 (and of P50 and rps)
    together with its min-max range — never a single percentile pooled across rounds;
  * a short warm-up before each endpoint is timed (first requests are discarded).

Usage:
  python3 bench5.py latency --base http://127.0.0.1:8091 --rounds 5 --out /root/lab-bench/out_latency5.json
  python3 bench5.py scale   --base http://127.0.0.1:8091 --rounds 5 --out /root/lab-bench/out_scale5.json

Manuscript mapping:
  latency -> Table 6 (read-path latency and throughput) and Figure 9 (P95
             latency). Raw output: eval/out_latency5.json.
  scale   -> Figure 10 (median latency of the workstation room query at three
             database sizes). Raw output: eval/scale5_s1.json, scale5_s10.json,
             scale5_s50.json.
"""
import argparse, json, statistics, sys, threading, time, urllib.request, urllib.error
from concurrent.futures import ThreadPoolExecutor

ADMIN = ('bench00001', 'Demo@2026')
WARMUP = 3


def http(base, method, path, body=None, token=None, timeout=30):
    url = base.rstrip('/') + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header('Content-Type', 'application/json')
    if token:
        req.add_header('Authorization', 'Bearer ' + token)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            payload = r.read().decode('utf-8', 'replace')
        return (time.perf_counter() - t0) * 1000.0, json.loads(payload) if payload else {}
    except urllib.error.HTTPError as e:
        return (time.perf_counter() - t0) * 1000.0, {'httpError': e.code, 'body': e.read().decode('utf-8', 'replace')[:200]}
    except Exception as e:
        return (time.perf_counter() - t0) * 1000.0, {'error': type(e).__name__ + ': ' + str(e)[:150]}


def login(base, user, pw='Demo@2026'):
    _, j = http(base, 'POST', '/api/auth/login', {'username': user, 'password': pw})
    return (j.get('data') or {}).get('accessToken')


def pct(vals, p):
    if not vals:
        return None
    s = sorted(vals)
    k = max(0, min(len(s) - 1, int(round((p / 100.0) * (len(s) - 1)))))
    return round(s[k], 1)


def med_range(vals):
    """median + min-max range of per-round values (not pooled)."""
    m = round(statistics.median(vals), 1)
    return {'median': m, 'min': min(vals), 'max': max(vals)}


def run_cell(base, token, conc, method, path, per_worker):
    """One round: `conc` workers, `per_worker` requests each. Returns per-round stats."""
    lat, errs = [], 0
    lock = threading.Lock()
    barrier = threading.Barrier(conc)

    def worker():
        nonlocal errs
        barrier.wait()
        loc = []
        for _ in range(per_worker):
            ms, j = http(base, method, path, token=token)
            loc.append(ms)
            if j.get('code') != 0:
                errs += 1
        with lock:
            lat.extend(loc)

    t0 = time.perf_counter()
    with ThreadPoolExecutor(max_workers=conc) as ex:
        list(ex.map(lambda _: worker(), range(conc)))
    dur = time.perf_counter() - t0
    n = conc * per_worker
    return {'n': n, 'rps': round(n / dur, 1),
            'p50': pct(lat, 50), 'p95': pct(lat, 95), 'p99': pct(lat, 99),
            'mean': round(statistics.mean(lat), 1), 'errors': errs}


def warmup(base, token, method, path):
    for _ in range(WARMUP):
        http(base, method, path, token=token)


def summarize(round_rows):
    """Median + range of each per-round statistic, across the rounds."""
    return {
        'p50': med_range([r['p50'] for r in round_rows]),
        'p95': med_range([r['p95'] for r in round_rows]),
        'p99': med_range([r['p99'] for r in round_rows]),
        'mean': med_range([r['mean'] for r in round_rows]),
        'rps': med_range([r['rps'] for r in round_rows]),
        'errors_total': sum(r['errors'] for r in round_rows),
    }


# ---------------------------------------------------------------- latency
def exp_latency(base, out, rounds):
    tok = login(base, *ADMIN)
    labs = http(base, 'GET', '/api/labs', token=tok)
    lab = labs[1][0] if isinstance(labs[1], list) else labs[1]['data'][0] \
        if isinstance(labs[1], dict) and 'data' in labs[1] else None
    if lab is None:
        lab = labs[1]['data'][0]
    groups = http(base, 'GET', '/api/mentor-groups', token=tok)
    gdata = groups[1].get('data') if isinstance(groups[1], dict) else groups[1]
    glist = gdata if isinstance(gdata, list) else gdata.get('records', [])
    g = glist[1] if len(glist) > 1 else glist[0]

    cands = [
        ('GET /api/labs', 'GET', '/api/labs'),
        ('GET /api/workstations (200 rows)', 'GET', f"/api/workstations?labNanoId={lab['nanoId']}&page=0&size=200"),
        ('GET /api/labs/{id}/layout', 'GET', f"/api/labs/{lab['nanoId']}/layout"),
        ('GET /api/workstation-rental-requests', 'GET', '/api/workstation-rental-requests?page=0&size=50'),
        ('GET student usage (group)', 'GET',
         f"/api/workstations/mentor-group-student-usage?mentorGroupNanoId={g['nanoId']}&startMonth=2026-01&endMonth=2026-12"),
    ]
    endpoints = []
    for name, m, p in cands:
        _, j = http(base, m, p, token=tok)
        ok = j.get('code') == 0
        print(f'  probe {name}: code={j.get("code")}', flush=True)
        if ok:
            endpoints.append((name, m, p))

    result = {'endpoints': [e[0] for e in endpoints], 'rounds_per_cell': rounds,
              'warmup_requests': WARMUP, 'cells': []}
    for conc in (1, 4, 8, 16):
        per_worker = max(20, 400 // conc)
        for name, m, p in endpoints:
            warmup(base, tok, m, p)
            rows = []
            for rnd in range(rounds):
                r = run_cell(base, tok, conc, m, p, per_worker)
                r['round'] = rnd
                rows.append(r)
                print(f'  {name} conc={conc} round={rnd} rps={r["rps"]} p50={r["p50"]} p95={r["p95"]}', flush=True)
            s = summarize(rows)
            s['conc'] = conc
            s['endpoint'] = name
            s['rounds'] = rows
            result['cells'].append(s)
    json.dump(result, open(out, 'w'), indent=1)
    return result


# ---------------------------------------------------------------- scale
def exp_scale(base, out, rounds):
    tok = login(base, *ADMIN)
    labs = http(base, 'GET', '/api/labs', token=tok)
    labs_data = labs[1].get('data') if isinstance(labs[1], dict) else labs[1]
    if isinstance(labs_data, dict) and 'records' in labs_data:
        labs_data = labs_data['records']
    n_lab = len(labs_data)
    lab = labs_data[n_lab // 2]
    groups = http(base, 'GET', '/api/mentor-groups', token=tok)
    gdata = groups[1].get('data') if isinstance(groups[1], dict) else groups[1]
    glist = gdata if isinstance(gdata, list) else gdata.get('records', [])
    g = glist[1]['nanoId'] if len(glist) > 1 else glist[0]['nanoId']

    eps = [
        ('probe', '/api/labs'),
        ('ws100', f"/api/workstations?labNanoId={lab['nanoId']}&page=0&size=100"),
        ('usage', f"/api/workstations/mentor-group-student-usage?mentorGroupNanoId={g}&startMonth=2026-01&endMonth=2026-12"),
    ]
    result = {'rounds_per_cell': rounds, 'cells': []}
    for name, path in eps:
        for conc in (1, 8):
            per_worker = 40
            warmup(base, tok, 'GET', path)
            rows = []
            for rnd in range(rounds):
                r = run_cell(base, tok, conc, 'GET', path, per_worker)
                r['round'] = rnd
                rows.append(r)
            s = summarize(rows)
            s['endpoint'] = name
            s['conc'] = conc
            s['rounds'] = rows
            result['cells'].append(s)
            print(f'  {name} conc={conc}: p95 median={s["p95"]["median"]} range=[{s["p95"]["min"]},{s["p95"]["max"]}]', flush=True)
    json.dump(result, open(out, 'w'), indent=1)
    return result


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('exp')
    ap.add_argument('--base', default='http://127.0.0.1:8091')
    ap.add_argument('--rounds', type=int, default=5)
    ap.add_argument('--out', default='/root/lab-bench/out.json')
    a = ap.parse_args()
    if a.exp == 'latency':
        exp_latency(a.base, a.out, a.rounds)
    elif a.exp == 'scale':
        exp_scale(a.base, a.out, a.rounds)
    else:
        raise SystemExit('unknown exp')
    print('SAVED', a.out)
