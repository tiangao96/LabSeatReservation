#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Head-to-head harness: LibreBooking 7.1.0 (8092) vs LabWorkstation bench (8091).

Compares only the two overlapping paths:
  A. list of the allocatable units
  B. creation of one allocation record with conflict rejection

On the server:
  python3 bench_pk.py --dry
  python3 bench_pk.py --out /root/pk/out_pk.json

Manuscript mapping: this harness produces the raw data for Table 8 (response
latency comparison across the three systems). Raw output: pk/out_pk.json
(list + commit latency cells and the conflict counts).
"""
import argparse, json, statistics, threading, time, urllib.request, urllib.error

LB = 'http://127.0.0.1:8092'
LB_AUTH = '/Web/Services/index.php/Authentication/Authenticate'
LB_LIST = '/Web/Services/index.php/Resources/?pageSize=200'
LB_WRITE = '/Web/Services/index.php/Reservations/'
LB_USER, LB_PW = 'admin', 'password'

OURS = 'http://127.0.0.1:8091'
OURS_PW = 'Demo@2026'


def req(url, method='GET', body=None, headers=None, timeout=60):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method)
    r.add_header('Content-Type', 'application/json')
    for k, v in (headers or {}).items():
        r.add_header(k, v)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(r, timeout=timeout) as resp:
            payload = resp.read().decode('utf-8', 'replace')
            code = resp.status
    except urllib.error.HTTPError as e:
        payload = e.read().decode('utf-8', 'replace')
        code = e.code
    except Exception as e:
        return (time.perf_counter() - t0) * 1000.0, 0, type(e).__name__
    return (time.perf_counter() - t0) * 1000.0, code, payload


def pct(vals, p):
    if not vals:
        return None
    s = sorted(vals)
    k = max(0, min(len(s) - 1, int(round((p / 100.0) * (len(s) - 1)))))
    return round(s[k], 1)


def load(url, method, body, headers, conc, total, ok_codes):
    per = max(1, total // conc)
    lat, errs, codes = [], 0, {}
    lock = threading.Lock()
    barrier = threading.Barrier(conc)

    def worker():
        nonlocal errs
        barrier.wait()
        loc, lerr = [], 0
        for _ in range(per):
            ms, code, _p = req(url, method, body() if callable(body) else body, headers)
            loc.append(ms)
            if code not in ok_codes:
                lerr += 1
            with lock:
                codes[code] = codes.get(code, 0) + 1
        with lock:
            lat.extend(loc)
            errs += lerr

    t0 = time.perf_counter()
    ths = [threading.Thread(target=worker) for _ in range(conc)]
    [t.start() for t in ths]
    [t.join() for t in ths]
    dur = time.perf_counter() - t0
    n = conc * per
    return {'conc': conc, 'n': n, 'rps': round(n / dur, 1), 'p50': pct(lat, 50),
            'p95': pct(lat, 95), 'p99': pct(lat, 99),
            'mean': round(statistics.mean(lat), 1), 'errors': errs,
            'codes': {str(k): v for k, v in sorted(codes.items())}}


def lb_auth():
    _ms, _c, payload = req(LB + LB_AUTH, 'POST', {'username': LB_USER, 'password': LB_PW})
    j = json.loads(payload)
    return {'X-Booked-SessionToken': j['sessionToken'], 'X-Booked-UserId': str(j['userId'])}


def ours_auth(user):
    _ms, _c, payload = req(OURS + '/api/auth/login', 'POST', {'username': user, 'password': OURS_PW})
    return {'Authorization': 'Bearer ' + json.loads(payload)['data']['accessToken']}


def lb_body(resource_id, date):
    return {
        'accessories': [], 'customAttributes': [], 'description': 'pk harness',
        'endDateTime': date + 'T10:00:00', 'invitees': [], 'participants': [],
        'participatingGuests': [], 'invitedGuests': [],
        'recurrenceRule': {'type': 'none', 'interval': 1, 'monthlyType': 'none',
                           'weekdays': None, 'repeatTerminationDate': None},
        'resourceId': str(resource_id), 'resources': [], 'startDateTime': date + 'T09:00:00',
        'title': 'pk harness', 'userId': '2',
        'startReminder': None, 'endReminder': None,
        'allowParticipation': False, 'retryParameters': [], 'termsAccepted': True,
    }


def ym_from_index(idx):
    y = 2027 + idx // 12
    m = idx % 12 + 1
    return '%04d-%02d' % (y, m)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default='/root/pk/out_pk.json')
    ap.add_argument('--dry', action='store_true')
    ap.add_argument('--total', type=int, default=400)
    ap.add_argument('--conflicts', type=int, default=20)
    args = ap.parse_args()

    lh = lb_auth()
    oh = ours_auth('bench00001')
    mh = ours_auth('bench00002')
    print('auth ok: lb=%s ours=%s mentor=%s' % (bool(lh), bool(oh), bool(mh)), flush=True)

    _ms, code, payload = req(LB + LB_LIST, headers=lh)
    lbr = json.loads(payload)['resources']
    lb_ids = [int(r['resourceId']) for r in lbr]
    print('lb resources:', len(lbr), flush=True)

    _ms, code, payload = req(OURS + '/api/labs', headers=oh)
    labs = json.loads(payload)['data']
    lab = labs[-1]
    _ms, code, payload = req(OURS + '/api/workstations?labNanoId=%s&page=0&size=200' % lab['nanoId'],
                             headers=oh)
    d = json.loads(payload)['data']
    recs = d['records'] if isinstance(d, dict) else d
    _ms, code, payload = req(OURS + '/api/mentor-groups', headers=oh)
    groups = json.loads(payload)['data']
    gid = groups[1]['nanoId'] if len(groups) > 1 else groups[0]['nanoId']
    print('ours labs=%d ws_in_lab=%d groups=%d' % (len(labs), len(recs), len(groups)), flush=True)

    ws_url = OURS + '/api/workstations?labNanoId=%s&page=0&size=200' % lab['nanoId']
    levels = (1,) if args.dry else (1, 4, 8, 16)
    total = args.total
    out = {'meta': {'lb_resources': len(lbr), 'ours_labs': len(labs),
                    'ours_workstations_in_lab': len(recs), 'ours_groups': len(groups),
                    'host': 'same machine as production deployment',
                    'lb_image': 'librebooking/librebooking:7.1.0',
                    'note': 'only the overlapping list and create paths are compared'},
           'list': [], 'create': [], 'conflict': []}

    for conc in levels:
        for sysname, url in (('librebooking', LB + LB_LIST), ('labworkstation', ws_url)):
            row = load(url, 'GET', None, lh if sysname == 'librebooking' else oh, conc, total, {200})
            row.update({'system': sysname})
            out['list'].append(row); print('LIST', row, flush=True)
        row = load(OURS + '/api/labs', 'GET', None, oh, conc, total, {200})
        row.update({'system': 'labworkstation', 'path': '/api/labs'})
        out['list'].append(row); print('LIST', row, flush=True)

    ctr = {'lb': 0, 'ours': 0}
    ctr_lock = threading.Lock()

    def next_lb():
        with ctr_lock:
            i = ctr['lb']; ctr['lb'] += 1
        rid = lb_ids[i % len(lb_ids)]
        day = 1 + (i // len(lb_ids))
        return lb_body(rid, '2027-03-%02d' % min(day, 28))

    def next_ours():
        with ctr_lock:
            i = ctr['ours']; ctr['ours'] += 1
        w = recs[i % len(recs)]
        ym = ym_from_index(i // len(recs))
        return {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                'startMonth': ym, 'endMonth': ym, 'mentorGroupNanoId': gid,
                'reason': 'pk-harness'}

    for conc in levels:
        row = load(LB + LB_WRITE, 'POST', next_lb, lh, conc, total, {201})
        row.update({'system': 'librebooking', 'path': 'POST /Reservations/ (1 h slot)'})
        out['create'].append(row); print('CREATE', row, flush=True)
        row = load(OURS + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST',
                   next_ours, mh, conc, total, {200, 201})
        row.update({'system': 'labworkstation', 'path': 'POST rent-request (1 month)'})
        out['create'].append(row); print('CREATE', row, flush=True)

    # ---- conflict rejection: 20 sequential duplicate attempts each
    dup = {'lb_ok': 0, 'lb_rej': 0, 'ours_ok': 0, 'ours_rej': 0}
    lb_lat, ours_lat = [], []
    for k in range(args.conflicts):
        rid = lb_ids[k % len(lb_ids)]
        b = lb_body(rid, '2027-04-%02d' % (k + 1))
        c1 = req(LB + LB_WRITE, 'POST', b, lh)[1]
        ms, c2, _p = req(LB + LB_WRITE, 'POST', b, lh)
        lb_lat.append(ms)
        if c1 == 201 and c2 != 201:
            dup['lb_rej'] += 1
        elif c1 == 201 and c2 == 201:
            dup['lb_ok'] += 1
        w = recs[k % len(recs)]
        body = {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                'startMonth': '2027-05', 'endMonth': '2027-05',
                'mentorGroupNanoId': gid, 'reason': 'pk-conflict'}
        j1 = req(OURS + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST', body, mh)[1]
        ms2, c2o, p2 = req(OURS + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST', body, mh)
        ours_lat.append(ms2)
        try:
            code2 = json.loads(p2).get('code')
        except Exception:
            code2 = None
        if j1 in (200, 201) and code2 not in (0,):
            dup['ours_rej'] += 1
        elif j1 in (200, 201) and code2 == 0:
            dup['ours_ok'] += 1
    out['conflict'] = {'counts': dup, 'lb_reject_ms_p50': pct(lb_lat, 50),
                       'ours_create_ms_p50': pct(ours_lat, 50),
                       'note': 'LibreBooking refuses the duplicate at creation; '
                               'LabWorkstation refuses it at approval (seat-month guard)'}
    print('CONFLICT', out['conflict'], flush=True)

    # ---- ours: duplicate approval must be refused (the point where our guard acts)
    appr = {'trials': 0, 'rejected': 0, 'approved_twice': 0, 'codes': [], 'lat': []}
    gid2 = groups[2]['nanoId'] if len(groups) > 2 else gid
    for k in range(args.conflicts):
        w = recs[(k + 7) % len(recs)]
        body_a = {'labNanoId': lab['nanoId'], 'workstationNanoIds': [w['nanoId']],
                  'startMonth': '2027-09', 'endMonth': '2027-09',
                  'mentorGroupNanoId': gid, 'reason': 'pk-appr-a'}
        body_b = dict(body_a, mentorGroupNanoId=gid2, reason='pk-appr-b')
        _a = req(OURS + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST', body_a, mh)
        _b = req(OURS + '/api/workstations/%s/rent-request' % lab['nanoId'], 'POST', body_b, mh)
        na = json.loads(_a[2])['data']
        nb = json.loads(_b[2])['data']
        na = na if isinstance(na, str) else na.get('nanoId')
        nb = nb if isinstance(nb, str) else nb.get('nanoId')
        if not na or not nb:
            continue
        req(OURS + '/api/workstation-rental-requests/%s/approve' % na, 'PUT', {}, oh)
        ms, _c, p = req(OURS + '/api/workstation-rental-requests/%s/approve' % nb, 'PUT', {}, oh)
        try:
            code = json.loads(p).get('code')
        except Exception:
            code = None
        appr['trials'] += 1
        appr['lat'].append(ms)
        appr['codes'].append(code)
        if code == 0:
            appr['approved_twice'] += 1
        else:
            appr['rejected'] += 1
    appr['reject_ms_p50'] = pct(appr.pop('lat'), 50)
    appr['codes'] = sorted(set(appr['codes']), key=str)
    out['conflict']['ours_approval'] = appr
    print('APPROVAL CONFLICT', appr, flush=True)

    json.dump(out, open(args.out, 'w'), indent=1)
    print('written', args.out, flush=True)


if __name__ == '__main__':
    main()
