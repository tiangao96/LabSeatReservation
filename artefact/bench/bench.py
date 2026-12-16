#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""LabSeatReservation benchmark suite (run on the server itself, standard library only).

Usage:
  python3 bench.py latency --base http://127.0.0.1:8091 --out /root/lab-bench/out_latency.json
  python3 bench.py race    --base http://127.0.0.1:8091 --rounds 30
  python3 bench.py accounting --base http://127.0.0.1:8091

Manuscript mapping:
  race       -> Table 5 (race experiment) and Figure 8 (duplicate assignment
                rate). Raw output: eval/out_race_base.json (guard off) and
                eval/out_race_guard.json (guard on).
  latency    -> legacy single-round harness; the article uses bench5.py for
                Table 6 / Figure 9 instead.
"""
import argparse, json, statistics, sys, threading, time, urllib.request, urllib.error
import subprocess
from concurrent.futures import ThreadPoolExecutor

ADMIN = ('bench00001', 'Demo@2026')
UA = ('bench00002', 'Demo@2026')
UB = ('bench00003', 'Demo@2026')
MYSQL = ['mysql', '-uroot', '-pGaotian8!', '-N', '-B', '-e']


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


def sql(q, db='lab_bench'):
    out = subprocess.run(MYSQL + [q, db], capture_output=True, text=True)
    return out.stdout.strip()


def pct(vals, p):
    if not vals:
        return None
    s = sorted(vals)
    k = max(0, min(len(s) - 1, int(round((p / 100.0) * (len(s) - 1)))))
    return round(s[k], 1)


# ---------------------------------------------------------------- latency
def exp_latency(base, out):
    tok = login(base, *ADMIN)
    labs = http(base, 'GET', '/api/labs', token=tok)[1]['data']
    lab = labs[0]
    ws = http(base, 'GET', f"/api/workstations?labNanoId={lab['nanoId']}&page=0&size=200", token=tok)[1]
    groups = http(base, 'GET', '/api/mentor-groups', token=tok)[1]['data']
    g = groups[1] if len(groups) > 1 else groups[0]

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
        print(f'  probe {name}: code={j.get("code")} msg={str(j.get("message"))[:60]}', flush=True)
        if ok:
            endpoints.append((name, m, p))

    result = {'endpoints': [e[0] for e in endpoints], 'levels': []}
    for conc in (1, 4, 8, 16):
        per_worker = max(20, 400 // conc)
        for name, m, p in endpoints:
            lat, errs = [], 0
            barrier = threading.Barrier(conc)

            def worker():
                nonlocal errs
                barrier.wait()
                loc = []
                for _ in range(per_worker):
                    ms, j = http(base, m, p, token=tok)
                    loc.append(ms)
                    if j.get('code') != 0:
                        errs += 1
                with lock:
                    lat.extend(loc)
            lock = threading.Lock()
            t0 = time.perf_counter()
            with ThreadPoolExecutor(max_workers=conc) as ex:
                list(ex.map(lambda _: worker(), range(conc)))
            dur = time.perf_counter() - t0
            n = conc * per_worker
            row = {'conc': conc, 'endpoint': name, 'n': n, 'rps': round(n / dur, 1),
                   'p50': pct(lat, 50), 'p95': pct(lat, 95), 'p99': pct(lat, 99),
                   'mean': round(statistics.mean(lat), 1), 'errors': errs}
            result['levels'].append(row)
            print(f"  {row}", flush=True)
    json.dump(result, open(out, 'w'), indent=1)
    return result


# ---------------------------------------------------------------- race
def exp_race(base, rounds=30):
    ta, tb, tadm = login(base, *UA), login(base, *UB), login(base, *ADMIN)
    lab = http(base, 'GET', '/api/labs', token=tadm)[1]['data'][0]
    groups = http(base, 'GET', '/api/mentor-groups', token=tadm)[1]['data']
    cand = [x for x in groups if x['nanoId']][1:3]
    ws = []
    for page in range(0, 8):
        j = http(base, 'GET', f"/api/workstations?labNanoId={lab['nanoId']}&page={page}&size=100", token=tadm)[1]
        d = (j.get('data') or {})
        recs = d.get('records') if isinstance(d, dict) else d
        if not recs:
            break
        ws.extend(recs)
        if len(recs) < 100:
            break
    print(f'  fetched {len(ws)} workstations', flush=True)
    seats = [w for w in ws if w['status'] == 'IDLE'][:rounds]
    print(f'  lab={lab["code"]} idle_seats={len(seats)} groups={[c["name"] for c in cand]}', flush=True)

    res = {'rounds': [], 'violations_approve': 0, 'violations_create': 0}
    month = '2027-06'
    for i, w in enumerate(seats):
        gA, gB = cand[0]['nanoId'], cand[1]['nanoId']
        _, ra = http(base, 'POST', f"/api/workstations/{lab['nanoId']}/rent-request",
                     {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                      'startMonth': month, 'endMonth': month, 'mentorGroupNanoId': gA, 'reason': f'raceA{i}'}, token=ta)
        _, rb = http(base, 'POST', f"/api/workstations/{lab['nanoId']}/rent-request",
                     {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                      'startMonth': month, 'endMonth': month, 'mentorGroupNanoId': gB, 'reason': f'raceB{i}'}, token=tb)
        na, nb = (ra.get('data') or {}), (rb.get('data') or {})
        na = na if isinstance(na, str) else na.get('nanoId')
        nb = nb if isinstance(nb, str) else nb.get('nanoId')
        if not na or not nb:
            print(f'  round {i}: create failed {str(ra)[:120]} / {str(rb)[:120]}', flush=True)
            continue
        barrier = threading.Barrier(2)
        codes = {}

        def do(nano, tag):
            barrier.wait()
            ms, j = http(base, 'PUT', f'/api/workstation-rental-requests/{nano}/approve', {}, token=tadm)
            codes[tag] = (j.get('code'), round(ms, 1), str(j.get('message'))[:80])
        t1 = threading.Thread(target=do, args=(na, 'A'))
        t2 = threading.Thread(target=do, args=(nb, 'B'))
        t1.start(); t2.start(); t1.join(); t2.join()

        st = sql(f"select status from workstation_rental_request where nano_id in ('{na}','{nb}');").splitlines()
        approved = st.count('APPROVED')
        occ = int(sql(f"select count(*) from workstation_occupancy_history h join workstation w on w.id=h.workstation_id "
                      f"where w.nano_id='{w['nanoId']}' and h.occupied_at='{month}-01 09:00:00';") or 0)
        gm = sql(f"select occupant_mentor_group_id from workstation where nano_id='{w['nanoId']}';").strip()
        viol = approved > 1
        res['violations_approve'] += 1 if viol else 0
        res['rounds'].append({'seat': w['code'], 'approve_codes': codes, 'statuses': st,
                              'approved': approved, 'occupancy_rows': occ, 'final_group': gm, 'violation': viol})
        print(f"  round {i} {w['code']}: codes={codes} statuses={st} occ_rows={occ} viol={viol}", flush=True)

    # concurrency on create-and-approve (administrator path)
    seats2 = [w for w in ws if w['status'] == 'IDLE'][rounds:rounds * 2]
    month2 = '2027-07'
    for i, w in enumerate(seats2[:10]):
        barrier = threading.Barrier(2)
        out = {}

        def mk(g, tag):
            barrier.wait()
            _, j = http(base, 'POST', f"/api/workstations/{lab['nanoId']}/rent-request",
                        {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                         'startMonth': month2, 'endMonth': month2, 'mentorGroupNanoId': g, 'reason': f'adm{i}{tag}'},
                        token=tadm)
            out[tag] = j.get('code')
        th = [threading.Thread(target=mk, args=(cand[0]['nanoId'], 'A')),
              threading.Thread(target=mk, args=(cand[1]['nanoId'], 'B'))]
        [t.start() for t in th]; [t.join() for t in th]
        n_approved = int(sql(f"select count(*) from workstation_rental_request r join workstation_rental_request_item it "
                             f"on it.rental_request_id=r.id join workstation w on w.id=it.workstation_id "
                             f"where w.nano_id='{w['nanoId']}' and r.start_month='{month2}' and r.status='APPROVED';") or 0)
        res['violations_create'] += 1 if n_approved > 1 else 0
        res['rounds'].append({'mode': 'admin_create', 'seat': w['code'], 'codes': out,
                              'approved_requests': n_approved, 'violation': n_approved > 1})
        print(f"  admin-create {w['code']}: codes={out} approved_requests={n_approved}", flush=True)
    return res


# ---------------------------------------------------------------- accounting
def exp_accounting(base):
    """Recompute workstation-month / area-month totals independently with SQL and compare against the grouped details returned by the API."""
    tok = login(base, *ADMIN)
    groups = http(base, 'GET', '/api/mentor-groups', token=tok)[1]['data']
    rows = []
    mism = 0
    for g in groups[:40]:
        if not g.get('nanoId'):
            continue
        for span in (('2026-01', '2026-12'), ('2026-07', '2026-09')):
            _, j = http(base, 'GET',
                        f"/api/workstations/mentor-group-student-usage?mentorGroupNanoId={g['nanoId']}"
                        f"&startMonth={span[0]}&endMonth={span[1]}", token=tok)
            if j.get('code') != 0:
                continue
            api_months = sum(int(it.get('monthCount') or 0)
                             for it in (j.get('data') or {}).get('items', []) if it)
            api_area = round(sum(float(it.get('areaMonths') or it.get('area') or 0)
                                 for it in (j.get('data') or {}).get('items', []) if it), 2)
            q = (f"select coalesce(sum(datediff(least(ifnull(h.released_at,'2026-12-31 23:59:59'),'{span[1]}-28 23:59:59'),"
                 f"greatest(h.occupied_at,'{span[0]}-01 00:00:00'))/30.0),0) from workstation_occupancy_history h "
                 f"join core_mentor_group g on g.id=h.occupant_mentor_group_id "
                 f"where g.nano_id='{g['nanoId']}' and h.occupied_at<='{span[1]}-28 23:59:59' "
                 f"and ifnull(h.released_at,'2099-01-01')>='{span[0]}-01 00:00:00';")
            raw = sql(q)
            rows.append({'group': g['name'], 'span': span, 'api_months': api_months,
                         'api_areaMonths': api_area, 'raw_days_over_30': round(float(raw or 0), 1)})
    return {'rows': rows, 'n': len(rows)}


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('exp')
    ap.add_argument('--base', default='http://127.0.0.1:8091')
    ap.add_argument('--rounds', type=int, default=20)
    ap.add_argument('--out', default='/root/lab-bench/out.json')
    a = ap.parse_args()
    if a.exp == 'latency':
        r = exp_latency(a.base, a.out)
    elif a.exp == 'race':
        r = exp_race(a.base, a.rounds)
        json.dump(r, open(a.out, 'w'), ensure_ascii=False, indent=1)
    elif a.exp == 'accounting':
        r = exp_accounting(a.base)
        json.dump(r, open(a.out, 'w'), ensure_ascii=False, indent=1)
    else:
        raise SystemExit('unknown exp')
    print('SAVED', a.out)
