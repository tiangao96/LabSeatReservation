#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Original single-shot scale probe (kept for reference).

Manuscript mapping: Figure 10 in the article uses the five-round harness
(bench5.py scale -> eval/scale5_*.json). This probe produced the earlier
single-shot eval/scale_s1.json / scale_s10.json / scale_s50.json kept for
reference only.
"""
import json, statistics, threading, time, urllib.request, subprocess
from concurrent.futures import ThreadPoolExecutor
B = 'http://127.0.0.1:8091'

def http(method, path, body=None, tok=None):
    req = urllib.request.Request(B + path, data=json.dumps(body).encode() if body else None, method=method)
    req.add_header('Content-Type', 'application/json')
    if tok: req.add_header('Authorization', 'Bearer ' + tok)
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=60) as r:
        return (time.perf_counter() - t0) * 1000, json.loads(r.read().decode())

def pct(v, p):
    s = sorted(v); return round(s[min(len(s)-1, int(round(p/100*(len(s)-1))))], 1)

t = http('POST', '/api/auth/login', {'username':'bench00001','password':'Demo@2026'})[1]['data']['accessToken']
labs = http('GET','/api/labs',tok=t)[1]['data']
g = http('GET','/api/mentor-groups',tok=t)[1]['data'][1]['nanoId']
n_lab = len(labs)
lab = labs[n_lab // 2]
ep = [
 ('probe', f"/api/labs"),
 ('ws100', f"/api/workstations?labNanoId={lab['nanoId']}&page=0&size=100"),
 ('usage', f"/api/workstations/mentor-group-student-usage?mentorGroupNanoId={g}&startMonth=2026-01&endMonth=2026-12"),
]
res = []
for name, path in ep:
    for conc in (1, 8):
        lat = []; per = 40
        barrier = threading.Barrier(conc)
        def w():
            barrier.wait()
            for _ in range(per):
                ms, j = http('GET', path, tok=t); lat.append(ms)
        t0 = time.perf_counter()
        with ThreadPoolExecutor(conc) as ex: list(ex.map(lambda _: w(), range(conc)))
        dur = time.perf_counter() - t0
        row = {'endpoint': name, 'conc': conc, 'rps': round(conc*per/dur, 1),
               'p50': pct(lat,50), 'p95': pct(lat,95), 'p99': pct(lat,99)}
        print(row, flush=True); res.append(row)
json.dump(res, open('/root/lab-bench/scale_last.json','w'), indent=1)
