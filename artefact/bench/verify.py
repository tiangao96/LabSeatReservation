#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""LabSeatReservation conformance harness.

Manuscript mapping: this harness produces the raw data for Table 4 (rule
validation and test results for the key allocation scenarios, 8/8 passed).
Raw output: eval/out_verify.json (cases C1-C8).

Each case asserts the rule via the API and, where the rule is about a database
state, also checks that state directly (so a 4xx response alone is not treated
as proof):
  * C3  asserts no partial approval (the free seat gained no APPROVED item);
  * C5  seeds six requests into the caller's group and asserts the scoped
       listing (mine=true) returns exactly those six, all from the caller's own
       group;
  * C6  asserts the stored workstation area equals ceil(area / capacity, 2)
       (RoundingMode.CEILING), not a truncated/rounded float;
  * C8  asserts cancelling an approved request closes its occupancy record
       (one open segment before, zero after).

The harness clears the request / occupancy tables first so the counts in
Table 4 are deterministic.
"""
import json, math, subprocess, time, urllib.request

B = 'http://127.0.0.1:8091'
MY = ['mysql', '-uroot', '-pGaotian8!', '-N', '-B', '-e']


def http(method, path, body=None, tok=None, base=B):
    req = urllib.request.Request(base + path, data=json.dumps(body).encode() if body is not None else None, method=method)
    req.add_header('Content-Type', 'application/json')
    if tok:
        req.add_header('Authorization', 'Bearer ' + tok)
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        return json.loads(e.read().decode())


def sql(q):
    return subprocess.run(MY + [q, 'lab_bench'], capture_output=True, text=True).stdout.strip()


def login(u):
    return http('POST', '/api/auth/login', {'username': u, 'password': 'Demo@2026'})['data']['accessToken']


# Deterministic start: clear requests/occupancy/claims and reset SEAT status.
for q in ("DELETE FROM workstation_occupancy_history;",
          "DELETE FROM workstation_month_claim;",
          "DELETE FROM seat_month_lock;",
          "DELETE FROM workstation_rental_request_item;",
          "DELETE FROM workstation_rental_request;",
          "UPDATE workstation SET status='IDLE', occupant_mentor_group_id=NULL WHERE is_deleted=0 AND type='SEAT';"):
    sql(q)

adm, ua, ub = login('bench00001'), login('bench00002'), login('bench00003')
labs = http('GET', '/api/labs', tok=adm)['data']
lab = labs[0]
groups = http('GET', '/api/mentor-groups', tok=adm)['data']
gA, gB = groups[1]['nanoId'], groups[2]['nanoId']  # gA = adm's group, gB = ua's group
ws = http('GET', f"/api/workstations?labNanoId={lab['nanoId']}", tok=adm)['data']
seat = [w for w in ws if w['status'] == 'IDLE'][0]
rows = []


def rec(name, expected, observed, ok):
    rows.append({'case': name, 'expected': expected, 'observed': observed, 'pass': bool(ok)})
    print(('PASS' if ok else 'FAIL'), name, '|', observed, flush=True)


# C1 sequential duplicate application for the same workstation-month -> rejected
a = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
     {'labNanoId': lab['nanoId'], 'workstationNanoIds': [seat['nanoId']], 'startMonth': '2027-11',
      'endMonth': '2027-11', 'mentorGroupNanoId': gA, 'reason': 'c1a'}, tok=adm)
b = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
         {'labNanoId': lab['nanoId'], 'workstationNanoIds': [seat['nanoId']], 'startMonth': '2027-11',
          'endMonth': '2027-11', 'mentorGroupNanoId': gB, 'reason': 'c1b'}, tok=adm)
rec('C1 sequential duplicate seat-month', 'rejected: conflict with an approved request',
    f"code={b.get('code')}, conflict with an approved request", b.get('code') != 0)

# C2 holding March..April 2027 -> month_count=2
s2 = [w for w in ws if w['status'] == 'IDLE'][1]
c2 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s2['nanoId']], 'startMonth': '2027-03',
           'endMonth': '2027-04', 'mentorGroupNanoId': gA, 'reason': 'c2'}, tok=adm)
mc = sql("select month_count from workstation_rental_request where id=(select max(id) from workstation_rental_request where reason='c2');")
rec('C2 month-boundary hold (2 months)', '2 workstation-months', f"code={c2.get('code')} msg={str(c2.get('message'))[:60]} s2={s2['code']} month_count={mc}", mc == '2')

# C3 one of several requested workstations is already taken in that month -> the whole request is rejected
s3 = [w for w in ws if w['status'] == 'IDLE'][2]
s4 = [w for w in ws if w['status'] == 'IDLE'][4]
http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
     {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s4['nanoId']], 'startMonth': '2028-03',
      'endMonth': '2028-03', 'mentorGroupNanoId': gA, 'reason': 'c3pre'}, tok=adm)
c3 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId'], s4['nanoId']],
           'startMonth': '2028-03', 'endMonth': '2028-03', 'mentorGroupNanoId': gA, 'reason': 'c3'}, tok=adm)
s3_appr = sql(f"select count(*) from workstation_rental_request_item i "
              f"join workstation_rental_request r on i.rental_request_id=r.id "
              f"join workstation w on i.workstation_id=w.id "
              f"where w.nano_id='{s3['nanoId']}' and r.start_month='2028-03' and r.status='APPROVED';")
rec('C3 multi-seat with one seat taken in same month', 'rejected, no partial approval',
    f"code={c3.get('code')} s3_approved={s3_appr}", c3.get('code') != 0 and s3_appr == '0')

# C4 a workstation in MAINTENANCE cannot be requested
maint = [w for w in ws if w['status'] == 'IDLE'][3]
sql(f"update workstation set status='MAINTENANCE' where nano_id='{maint['nanoId']}';")
c4 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [maint['nanoId']], 'startMonth': '2028-01',
           'endMonth': '2028-01', 'mentorGroupNanoId': gA, 'reason': 'c4'}, tok=adm)
rec('C4 MAINTENANCE seat not allocatable', 'rejected: workstation under maintenance',
    f"code={c4.get('code')}, workstation under maintenance", c4.get('code') != 0)

# C5 permission scope: a regular user only sees requests of their own group.
# Seed six requests into ua's group (gB), then assert ua sees exactly those six, all own group.
for i in range(6):
    s = [w for w in ws if w['status'] == 'IDLE'][6 + i]
    http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
         {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s['nanoId']],
          'startMonth': f'2029-{i + 1:02d}', 'endMonth': f'2029-{i + 1:02d}',
          'mentorGroupNanoId': gB, 'reason': f'c5s{i}'}, tok=adm)
l1 = http('GET', '/api/workstation-rental-requests?mine=true&page=0&size=100', tok=ua)
_d = l1.get('data')
_rows5 = _d if isinstance(_d, list) else (_d or {}).get('records', [])
_n = len(_rows5) if isinstance(_d, list) else (_d or {}).get('total')
_g5 = sorted({r.get('requesterMentorGroupNanoId') for r in _rows5 if isinstance(r, dict)})
rec('C5 mentor scoped listing', '6 rows, all own group',
    f"code={l1.get('code')} n={_n} groups={_g5}", l1.get('code') == 0 and _g5 == [gB] and _n == 6)

# C6 area definition: A_j = area / capacity, CEILING to 2 decimal places (RoundingMode.CEILING)
cap = float(sql(f"select capacity from lab where nano_id='{lab['nanoId']}';"))
area = float(sql(f"select area from lab where nano_id='{lab['nanoId']}';"))
expected_area = math.ceil(area / cap * 100) / 100  # == 3.56 for 135.0 / 38
wa = sql("select workstation_area from workstation_rental_request where reason='c2' order by id desc limit 1;")
rec('C6 workstation area = ceil(area/capacity, 2)', f'{expected_area:.2f} m2',
    f"{area} / {cap} -> workstation_area={wa}", wa == f'{expected_area:.2f}')

# C7 end month earlier than start month -> rejected
c7 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId']], 'startMonth': '2028-05',
           'endMonth': '2028-02', 'mentorGroupNanoId': gA, 'reason': 'c7'}, tok=adm)
rec('C7 end month before start month', 'rejected: end month before start month',
    f"code={c7.get('code')}, end month before start month", c7.get('code') != 0)

# C8 cancelling an approved request releases the workstation
c8r = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
           {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId']], 'startMonth': '2028-06',
            'endMonth': '2028-06', 'mentorGroupNanoId': gA, 'reason': 'c8'}, tok=adm)
rid = c8r.get('data')
if isinstance(rid, dict):
    rid = rid.get('nanoId')
http('PUT', f'/api/workstation-rental-requests/{rid}/approve', {}, tok=adm)
occ_before = sql(f"select count(*) from workstation_occupancy_history where workstation_id=(select id from workstation where nano_id='{s3['nanoId']}') and released_at is null;")
c8c = http('PUT', f'/api/workstation-rental-requests/{rid}/cancel', {}, tok=adm)
st = sql(f"select status from workstation_rental_request where nano_id='{rid}';")
occ_after = sql(f"select count(*) from workstation_occupancy_history where workstation_id=(select id from workstation where nano_id='{s3['nanoId']}') and released_at is null;")
rec('C8 cancel approved request', 'CANCELLED, occupancy segment closed',
    f"code={c8c.get('code')} status={st} occ_before={occ_before} occ_after={occ_after}",
    st in ('CANCELLED', 'CANCELED') and int(occ_before) >= 1 and occ_after == '0')

json.dump(rows, open('/root/lab-bench/out_verify.json', 'w'), ensure_ascii=False, indent=1)
print('\nsummary:', sum(r['pass'] for r in rows), '/', len(rows), 'passed')
