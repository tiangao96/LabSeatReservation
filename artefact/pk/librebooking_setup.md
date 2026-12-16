# Head-to-head artefact (artefact/pk)

Manuscript mapping: this folder backs **Table 8** (response latency comparison
across the three systems) and **Table 9** (duplicate-allocation behaviour under
concurrency), via bench_pk.py / bench_pk_commit.py and their raw outputs.

Compares LabWorkstation with LibreBooking 7.1.0 on the two paths the two systems share.
Only those two paths are measured; the unit of allocation differs (calendar month vs one-hour slot),
so what is comparable is the cost of listing the allocatable units and of committing one allocation
record under concurrent load.

## Files

| File | Purpose |
|---|---|
| `bench_pk.py` | list + create benchmark; 400 requests per cell at 1/4/8/16 clients, plus the conflict experiment |
| `bench_pk_commit.py` | LabWorkstation only: end-to-end commit (create request + approve it) |
| `out_pk.json` | raw output of `bench_pk.py` (Table 8, panels A and B, and the conflict counts) |
| `out_commit.json` | raw output of `bench_pk_commit.py` (the "commit one allocation" row of Table 8) |
| `librebooking_setup.md` | how the reference instance was created, so the comparison can be repeated |

## Reference instance

```
docker run -d --name lbref --user 0:0 -p 8092:8080 --memory=700m \
  -v /root/lbref_config:/config \
  -e LB_DATABASE_HOSTSPEC=172.17.0.1 -e LB_DATABASE_NAME=lbref \
  -e LB_DATABASE_USER=lbref -e LB_DATABASE_PASSWORD=... \
  -e LB_INSTALL_PASSWORD=... -e LB_DEFAULT_TIMEZONE=Asia/Shanghai \
  librebooking/librebooking:7.1.0
```

Notes learned while setting it up:

* Apache inside the image listens on **8080**, not 80; publish `-p 8092:8080`.
* The image runs as a non-root user and cannot write `/config` unless the host directory is writable
  (or the container is started with `--user 0:0`).
* `POST /Web/Services/index.php/Reservations/` requires a complete `ReservationRequest` body; with PHP 8.5
  a missing optional field raises `Undefined property: stdClass::$allowParticipation`.
* Enable the API by setting `'api' => ['enabled' => true]` in `/config/config.php`.
* 190 resources were inserted directly into `resources` (schedule 1), because the API has no bulk endpoint.

## Running the benchmark

Both systems must run on the same host, and the load generator must run on that host too:

```
python3 bench_pk.py --out out_pk.json            # 1/4/8/16 clients, 400 requests per cell
python3 bench_pk.py --dry                        # 400 requests at one client, for a smoke test
python3 bench_pk_commit.py                       # LabWorkstation create+approve
```

Clean the test data before each full run, otherwise the unique (resource, period) pairs are exhausted:

```sql
DELETE FROM lbref.reservation_accessories; DELETE FROM lbref.reservation_users;
DELETE FROM lbref.reservation_resources;  DELETE FROM lbref.reservation_instances;
DELETE FROM lbref.reservation_series;
DELETE FROM lab_bench.seat_month_lock;
DELETE FROM lab_bench.workstation_rental_request_item;
DELETE FROM lab_bench.workstation_rental_request;
```
