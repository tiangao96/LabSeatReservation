# Head-to-head artefact: SeatSurfing (second reference system)

Repository artefacts in this directory:

* `seatsurfing_race.py` — the exact duplicate-booking harness that produced the
  20/20 rejection result (Table 9, SeatSurfing cell).
* `seatsurfing_perf.py` — the exact list/commit latency harness that produced the
  Table 8 SeatSurfing rows.
* `out_pk_seatsurfing.json` — the experiment results: the `list`/`create` cells are
  written directly by `seatsurfing_perf.py` (time.perf_counter() + the same `pct()`
  nearest-rank percentile as `bench_pk.py`), and the `conflict` cell by
  `seatsurfing_race.py`.
* `out_seatsurfing_bookings.json` — raw `bookings` rows left in the reference
  instance's PostgreSQL by the commit-latency run, corroborating that the
  experiment ran against 190 distinct spaces.

Manuscript mapping: backs **Table 8** (response latency comparison) and
**Table 9** (duplicate-allocation behaviour under concurrency). The 20/20
rejection result in the "duplicate booking" experiment below is the SeatSurfing
cell of Table 9.

Compares LabWorkstation with **SeatSurfing 1.138.1** on the "duplicate booking is
rejected" path that the two systems share. SeatSurfing allocates *desks/rooms by
one-hour time slot* (desk × one-hour slot); LabWorkstation allocates *seats by calendar month*
(group × month). What is comparable is the guarantee that two concurrent attempts
to book the same allocatable unit for the same interval yield exactly one success
and one rejection — i.e. no double allocation.

## Reference instance

Docker Compose on the same host as the LabWorkstation bench instance:

```yaml
services:
  server:
    image: ghcr.io/seatsurfing/backend      # v1.138.1
    ports: ["8090:8080"]
    mem_limit: 700m
    environment:
      POSTGRES_URL: "postgres://seatsurfing:...@db/seatsurfing?sslmode=disable"
      CRYPT_KEY: "0123456789abcdef0123456789abcdef"
      PUBLIC_SCHEME: "http"
      PUBLIC_PORT: "8080"
  db:
    image: postgres:16
```

Notes learned while setting it up (China mainland host):

* The image lives on `ghcr.io`, which is slow/blocked from mainland China; `ghcr.nju.edu.cn`
  (Nanjing mirror) and `ghcr.m.daocloud.io` (allow-list only) both re-source to `ghcr.io` and stall.
  Final route: pull the 22.5 MB image on a machine with a working proxy using
  [`crane`](https://github.com/google/go-containerregistry) (`crane pull --format=legacy
  ghcr.io/seatsurfing/backend seatsurfing.tar`), `scp` the tarball, then `docker load` on the host.
* Default org "Sample Company" ships with one admin (`admin@seatsurfing.local` / `Sea!surf1ng`)
  and a "Sample Floor" location with **17 spaces** (Conference 1, Desk 1–16).
* Login is `POST /auth/login` and requires `email`, `password` **and** `organizationId` (UUID).
* A user created via the API has `password_update_required=true`, which makes login return 401
  until it is cleared (we cleared it directly in PostgreSQL for the bench account).
* Booking create is `POST /booking/` with `{spaceId, enter, leave}` (RFC 3339); the conflict
  check is `GetConflicts(spaceId, enter, leave)` in `server/service/booking-service.go`.
* Rejection surfaces as HTTP 409 with header `X-Error-Code: 1001` (`BookingCodeSlotConflict`).
* The server container was run with a 700 MB memory cap (`mem_limit: 700m`), matching the
  `--memory=700m` cap used for the LibreBooking reference instance, so both reference systems
  are compared under the same memory ceiling.
* `max_bookings_per_user` defaults to 10 and is cached by the backend; we raised it to 1000 and
  restarted the container so the per-user cap did not confound the 20-round experiment.

## Experiment: concurrent double-booking of the same seat

Two users (`admin`, `user1`) issue `POST /booking/` for the **same space** (`Desk 1`,
`74b93ad0-...`) and the **same one-hour interval** simultaneously (a `threading.Barrier(2)`
releases both requests at once). 20 rounds, each with a distinct future interval
(2026-11-03 08:00 UTC + i hours).

| Outcome per round | Rounds |
|---|---|
| exactly one 201 + one 409 (X-Error-Code 1001) | **20 / 20** |
| double allocation (both 201) | **0 / 20** |

Breakdown of who won: admin 8, user1 12 — i.e. the loser is arbitrary, the guarantee is not.

## Experiment: list and commit latency (Table 8)

Same 400-request harness and same four concurrency levels as LibreBooking, against 190
spaces (the sample floor of 17 was extended to 190 to match the deployed shape). Cells are
median / 95th-percentile milliseconds; zero errors. A per-minute rate limit (default 250)
was raised via `RATE_LIMIT` before measuring, and the bookings table was cleared between
commit cells so that no cell measured conflict handling.

| Path | 1 client | 4 clients | 8 clients | 16 clients | Req/s at 16 |
|---|---|---|---|---|---|
| list 190 desks | 4.4 / 5.7 | 25.1 / 44.0 | 51.9 / 86.1 | 127.2 / 257.7 | 111.8 |
| commit one booking | 19.8 / 27.4 | 58.5 / 76.1 | 117.7 / 145.6 | 229.5 / 256.0 | 69.6 |

## Comparison with LabWorkstation

| Path | LibreBooking 7.1.0 | SeatSurfing 1.138.1 | LabWorkstation |
|---|---|---|---|
| Duplicate allocation of the same unit/interval | 20/20 rejected | 20/20 rejected (1 win + 1 conflict) | 0 double allocations under the concurrency guard |
| Allocation unit | 1-hour slot | desk × one-hour slot | seat × calendar month (group) |

Both reference systems reject the duplicate; the article's contribution is the
group-per-month seat model plus the occupancy state machine, which neither reference
system provides.
