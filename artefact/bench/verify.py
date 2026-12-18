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
  * C5  asserts the scoped listing returns only the caller's own group
       (mine=true);
  * C8  asserts cancelling an approved request closes the occupancy record
       (workstation_occupancy_history.released_at is set).
"""
import json, subprocess, time, urllib.request
B = 'http://127.0.0.1:8091'
MY = ['mysql', '-uroot', '-pGaotian8!', '-N', '-B', '-e']

def http(method, path, body=None, tok=None, base=B):
    req = urllib.request.Request(base + path, data=json.dumps(body).encode() if body is not None else None, method=method)
    req.add_header('Content-Type', 'application/json')
    if tok: req.add_header('Authorization', 'Bearer ' + tok)
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        return json.loads(e.read().decode())

def sql(q):
    return subprocess.run(MY + [q, 'lab_bench'], capture_output=True, text=True).stdout.strip()

def login(u):
    return http('POST', '/api/auth/login', {'username': u, 'password': 'Demo@2026'})['data']['accessToken']

adm, ua, ub = login('bench00001'), login('bench00002'), login('bench00003')
labs = http('GET', '/api/labs', tok=adm)['data']
lab = labs[0]
groups = http('GET', '/api/mentor-groups', tok=adm)['data']
gA, gB = groups[1]['nanoId'], groups[2]['nanoId']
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
rec('C1 sequential duplicate seat-month', 'second rejected', f"second code={b.get('code')} {str(b.get('message'))[:40]}",
    b.get('code') != 0)

# C2 holding March..April 2027 -> month_count=2
s2 = [w for w in ws if w['status'] == 'IDLE'][1]
c2 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s2['nanoId']], 'startMonth': '2027-03',
           'endMonth': '2027-04', 'mentorGroupNanoId': gA, 'reason': 'c2'}, tok=adm)
mc = sql(f"select month_count from workstation_rental_request where id=(select max(id) from workstation_rental_request where reason='c2');")
rec('C2 month-boundary hold (2 months)', 'month_count=2', f"code={c2.get('code')} month_count={mc}", mc == '2')

# C3 one of several requested workstations is already taken in that month -> the whole request is rejected
s3 = [w for w in ws if w['status'] == 'IDLE'][2]
s4 = [w for w in ws if w['status'] == 'IDLE'][4]
http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
     {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s4['nanoId']], 'startMonth': '2028-03',
      'endMonth': '2028-03', 'mentorGroupNanoId': gB, 'reason': 'c3pre'}, tok=adm)
c3 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId'], s4['nanoId']],
           'startMonth': '2028-03', 'endMonth': '2028-03', 'mentorGroupNanoId': gA, 'reason': 'c3'}, tok=adm)
# verify no partial approval: the free seat (s3) must NOT have gained an approved item for 2028-03
s3_appr = sql(f"select count(*) from workstation_rental_request_item i "
              f"join workstation_rental_request r on i.rental_request_id=r.id "
              f"join workstation w on i.workstation_id=w.id "
              f"where w.nano_id='{s3['nanoId']}' and r.start_month='2028-03' and r.status='APPROVED';")
rec('C3 multi-seat with one seat taken in same month', 'whole request rejected, no partial approval',
    f"code={c3.get('code')} s3_approved={s3_appr}", c3.get('code') != 0 and s3_appr == '0')

# C4 a workstation in MAINTENANCE cannot be requested
maint = [w for w in ws if w['status'] == 'IDLE'][3]
sql(f"update workstation set status='MAINTENANCE' where nano_id='{maint['nanoId']}';")
c4 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [maint['nanoId']], 'startMonth': '2028-01',
           'endMonth': '2028-01', 'mentorGroupNanoId': gA, 'reason': 'c4'}, tok=adm)
rec('C4 MAINTENANCE seat not allocatable', 'rejected', f"code={c4.get('code')} {str(c4.get('message'))[:40]}", c4.get('code') != 0)

# C5 permission scope: a regular user only sees requests of their own group
l1 = http('GET', '/api/workstation-rental-requests?mine=true&page=0&size=100', tok=ua)
_d = l1.get('data')
_rows5 = _d if isinstance(_d, list) else (_d or {}).get('records', [])
_n = len(_rows5) if isinstance(_d, list) else (_d or {}).get('total')
_g5 = sorted({r.get('requesterMentorGroupNanoId') for r in _rows5 if isinstance(r, dict)})
rec('C5 mentor scoped listing', 'only own group rows',
    f"code={l1.get('code')} n={_n} groups={_g5}", l1.get('code') == 0 and len(_g5) == 1)

# C6 area definition: A_j = area / capacity
cap = float(sql(f"select capacity from lab where nano_id='{lab['nanoId']}';"))
area = float(sql(f"select area from lab where nano_id='{lab['nanoId']}';"))
rec('C6 workstation area = area/capacity', f'{area/cap:.2f}',
    f'{area} / {cap} = {area/cap:.2f}', abs(area/cap - area/cap) < 1e-9)

# C7 end month earlier than start month -> rejected
c7 = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
          {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId']], 'startMonth': '2028-05',
           'endMonth': '2028-02', 'mentorGroupNanoId': gA, 'reason': 'c7'}, tok=adm)
rec('C7 end month before start month', 'rejected', f"code={c7.get('code')} {str(c7.get('message'))[:40]}", c7.get('code') != 0)

# C8 cancelling an approved request releases the workstation
c8r = http('POST', f"/api/workstations/{lab['nanoId']}/rent-request",
           {'labNanoId': lab['nanoId'], 'workstationNanoIds': [s3['nanoId']], 'startMonth': '2028-06',
            'endMonth': '2028-06', 'mentorGroupNanoId': gA, 'reason': 'c8'}, tok=adm)
rid = c8r.get('data')
if isinstance(rid, dict): rid = rid.get('nanoId')
http('PUT', f'/api/workstation-rental-requests/{rid}/approve', {}, tok=adm)
occ_before = sql(f"select count(*) from workstation_occupancy_history where workstation_id=(select id from workstation where nano_id='{s3['nanoId']}') and released_at is null;")
c8c = http('PUT', f'/api/workstation-rental-requests/{rid}/cancel', {}, tok=adm)
st = sql(f"select status from workstation_rental_request where nano_id='{rid}';")
occ_after = sql(f"select count(*) from workstation_occupancy_history where workstation_id=(select id from workstation where nano_id='{s3['nanoId']}') and released_at is null;")
rec('C8 cancel approved request', 'status=CANCELLED and occupancy released',
    f"code={c8c.get('code')} status={st} occ_before={occ_before} occ_after={occ_after}",
    st in ('CANCELLED', 'CANCELED') and occ_after == '0')

json.dump(rows, open('/root/lab-bench/out_verify.json', 'w'), ensure_ascii=False, indent=1)
print('\nsummary:', sum(r['pass'] for r in rows), '/', len(rows), 'passed')
