#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""SeatSurfing 1.138.1 head-to-head harness: concurrent double-booking.

Manuscript mapping: backs the SeatSurfing cell of **Table 9** (duplicate
allocation behaviour under concurrency). This is the exact script that was run
against the reference instance on 2026-10-27/28; its stdout is summarised in
`seatsurfing_experiment.md` and structured in `out_pk_seatsurfing.json`
(`conflict` section).

Two accounts (`admin`, `user1`) issue `POST /booking/` for the *same* space
(`Desk 1`) and the *same* one-hour interval simultaneously via a
`threading.Barrier(2)`. 20 rounds, each with a distinct future interval
(2026-11-03 08:00 UTC + i hours). The expected outcome per round is exactly one
201 + one 409 (`X-Error-Code: 1001`, `BookingCodeSlotConflict`).

SeatSurfing API (verified during setup, see `seatsurfing_experiment.md`):
  * `POST /auth/login`          `{email, password, organizationId}` -> `{accessToken}`
  * `POST /booking/`            `{spaceId, enter, leave}` (RFC 3339) -> 201 / 409
"""
import urllib.request, urllib.error, json, threading, datetime
from collections import Counter

BASE = "http://localhost:8090"
ORG = "5e4a489a-37b7-40c5-95b7-5298f9ccba26"   # "Sample Company"
SPACE = "74b93ad0-cae7-49f9-8885-155f014ba574"  # "Desk 1"


def login(email, pw):
    req = urllib.request.Request(BASE + "/auth/login",
        data=json.dumps({"email": email, "password": pw, "organizationId": ORG}).encode(),
        headers={"Content-Type": "application/json"}, method="POST")
    return json.loads(urllib.request.urlopen(req, timeout=15).read())["accessToken"]


admin_tok = login("admin@seatsurfing.local", "Sea!surf1ng")
u1 = login("user1@seatsurfing.local", "Password123!")

base = datetime.datetime(2026, 11, 3, 8, 0, 0, tzinfo=datetime.timezone.utc)
slots = []
for i in range(20):
    s = base + datetime.timedelta(hours=i)
    e = s + datetime.timedelta(hours=1)
    slots.append((s.strftime("%Y-%m-%dT%H:%M:%SZ"), e.strftime("%Y-%m-%dT%H:%M:%SZ")))


def book(tok, enter, leave, out):
    req = urllib.request.Request(BASE + "/booking/",
        data=json.dumps({"spaceId": SPACE, "enter": enter, "leave": leave}).encode(),
        headers={"Content-Type": "application/json", "Authorization": "Bearer " + tok}, method="POST")
    try:
        r = urllib.request.urlopen(req, timeout=15)
        out.append((r.status, r.headers.get("X-Error-Code", "")))
    except urllib.error.HTTPError as e:
        out.append((e.code, e.headers.get("X-Error-Code", "")))


results = []
for enter, leave in slots:
    barrier = threading.Barrier(2)
    outs = {"admin": [], "user1": []}
    def a():
        barrier.wait(); book(admin_tok, enter, leave, outs["admin"])
    def b():
        barrier.wait(); book(u1, enter, leave, outs["user1"])
    ta = threading.Thread(target=a); tb = threading.Thread(target=b)
    ta.start(); tb.start(); ta.join(); tb.join()
    results.append((outs["admin"][0], outs["user1"][0]))

c = Counter(results)
print("20 rounds (admin, user1) outcome distribution:", dict(c))
print("detail:")
for i, r in enumerate(results):
    print(f"  round {i+1}: admin={r[0]} user1={r[1]}")
