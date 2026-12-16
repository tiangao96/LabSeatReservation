#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""LabWorkstation: end-to-end commit latency = create request + approve it.

Manuscript mapping: produces the raw data for the "commit one allocation" row
of Table 8. Raw output: pk/out_commit.json.
"""
import json, statistics, threading, time, urllib.request, urllib.error

B = 'http://127.0.0.1:8091'
PW = 'Demo@2026'


def req(url, method='GET', body=None, headers=None, timeout=60):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method)
    r.add_header('Content-Type', 'application/json')
    for k, v in (headers or {}).items():
        r.add_header(k, v)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(r, timeout=timeout) as resp:
            return (time.perf_counter() - t0) * 1000.0, resp.status, resp.read().decode('utf-8', 'replace')
    except urllib.error.HTTPError as e:
        return (time.perf_counter() - t0) * 1000.0, e.code, e.read().decode('utf-8', 'replace')
    except Exception as e:
        return (time.perf_counter() - t0) * 1000.0, 0, type(e).__name__


def auth(u):
    _m, _c, p = req(B + '/api/auth/login', 'POST', {'username': u, 'password': PW})
    return {'Authorization': 'Bearer ' + json.loads(p)['data']['accessToken']}


def pct(v, p):
    s = sorted(v)
    return round(s[max(0, min(len(s) - 1, int(round(p / 100.0 * (len(s) - 1)))))], 1)


def main():
    adm, ment = auth('bench00001'), auth('bench00002')
    labs = json.loads(req(B + '/api/labs', headers=adm)[2])['data']
    lab = labs[-1]
    d = json.loads(req(B + '/api/workstations?labNanoId=%s&page=0&size=200' % lab['nanoId'], headers=adm)[2])['data']
    recs = d['records'] if isinstance(d, dict) else d
    groups = json.loads(req(B + '/api/mentor-groups', headers=adm)[2])['data']
    gid = groups[1]['nanoId']

    ctr = {'i': 0}
    lock = threading.Lock()

    def one():
        with lock:
            i = ctr['i']; ctr['i'] += 1
        w = recs[i % len(recs)]
        y, m = 2029 + (i // len(recs)) // 12, (i // len(recs)) % 12 + 1
        ym = '%04d-%02d' % (y, m)
        body = {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                'startMonth': ym, 'endMonth': ym, 'mentorGroupNanoId': gid, 'reason': 'pk-commit'}
        t0 = time.perf_counter()
        ms1, c1, p1 = req(B + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST', body, ment)
        ok = c1 == 200
        try:
            nano = json.loads(p1)['data']
            nano = nano if isinstance(nano, str) else nano.get('nanoId')
        except Exception:
            nano = None
        ms2 = 0.0
        if nano:
            ms2, c2, _p = req(B + '/api/workstation-rental-requests/%s/approve' % nano, 'PUT', {}, adm)
            ok = ok and c2 == 200
        return (time.perf_counter() - t0) * 1000.0, ok

    out = []
    for conc in (1, 4, 8, 16):
        per = max(1, 400 // conc)
        lat, err = [], 0
        bar = threading.Barrier(conc)

        def worker():
            nonlocal err
            bar.wait()
            loc, e = [], 0
            for _ in range(per):
                ms, ok = one()
                loc.append(ms)
                e += 0 if ok else 1
            with lock:
                lat.extend(loc); err += e
        t0 = time.perf_counter()
        ths = [threading.Thread(target=worker) for _ in range(conc)]
        [t.start() for t in ths]
        [t.join() for t in ths]
        dur = time.perf_counter() - t0
        n = conc * per
        row = {'conc': conc, 'n': n, 'rps': round(n / dur, 1), 'p50': pct(lat, 50),
               'p95': pct(lat, 95), 'p99': pct(lat, 99),
               'mean': round(statistics.mean(lat), 1), 'errors': err}
        out.append(row)
        print('COMMIT', row, flush=True)
    json.dump(out, open('/root/pk/out_commit.json', 'w'), indent=1)


if __name__ == '__main__':
    main()
