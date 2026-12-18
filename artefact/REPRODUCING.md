# Reproducing the evaluation in "Concurrency-safe seat-month accounting for shared university laboratories: the LabSeatReservation platform"

Everything reported in Section 3 can be regenerated with the files in this folder.
The numbers in `eval/*.json` are the raw output of the runs quoted in the article.
Latency and scale results (Table 6, Figure 9, Figure 10) are five-round runs: each
(endpoint, concurrency) cell is measured five times, and the reported figure is the
**median of the per-round percentiles** (never a single percentile pooled across rounds),
with the per-round min–max range recorded alongside it. This is what the paper means by
"each cell is the median of five rounds".

## 0. Prerequisites

* JDK 17, MariaDB 10.5, Redis 7
* the application jar of the tagged release (`lab-server-*.jar`)
* Python 3.8+ (standard library only) for the harnesses

## 1. Bring up an isolated clone (do **not** point the harnesses at production)

```bash
mysql -uroot -p -e "CREATE DATABASE lab_bench DEFAULT CHARSET utf8mb4;"
mysql -uroot -p lab_bench < sql/schema.sql             # DDL of the release package (repository: sql/schema.sql)
mysql -uroot -p lab_bench < db/seat_month_guard.sql     # the guard described in Section 2.8
```

Start the jar against that schema on a separate port:

```bash
export DB_HOST=127.0.0.1 DB_PORT=3306 DB_NAME=lab_bench DB_USER=... DB_PASS=...
export JWT_SECRET=... REDIS_DB=3 SERVER_PORT=8091
java -jar lab-server-*.jar --spring.profiles.active=prod --app.crypto.rsa.enabled=false
```

`--app.crypto.rsa.enabled=false` lets the harnesses post plaintext credentials to the test
instance. Never disable it on the instance that serves users, and never run this on a host that
holds real records.

## 2. Seed a dataset

```bash
python3 bench/seed_generator.py           # writes seed_s1.sql, seed_s10.sql, seed_s50.sql
mysql -uroot -p lab_bench < seed_s1.sql   # 5 labs / 190 seats / 34 groups / 130 users
```
`seed_s10.sql` and `seed_s50.sql` are the 10x and 50x datasets used in Figure 10.
The generator writes workstation types as `SEAT` / `DOOR` (`id % 57 = 0`) / `WINDOW`
(`id % 41 = 0`) directly — the `WorkstationType` enum has no `DESK` value, so no
post-seeding `UPDATE` is needed. After seeding, grant the apply permission used by the harnesses:

```sql
INSERT IGNORE INTO core_role_permission (role_id, permission_id) VALUES (2, 37);
INSERT INTO core_user_role (user_id, role_id, sort, is_deleted, sys_create_datetime, sys_update_datetime)
SELECT id, IF(id = 1, 1, 2), 0, 0, NOW(), NOW() FROM core_user;
```

## 3. Reproduce each table and figure

| Output | Command |
|---|---|
| Table 4 (conformance) | `python3 bench/verify.py` → `eval/out_verify.json` |
| Table 5, Figure 8 (races, guarded) | `python3 bench/bench.py race --rounds 20 --out eval/out_race_guard.json` |
| Table 5 (races, unguarded baseline) | drop the two triggers and the `seat_month_lock` table first, then rerun the same command → `eval/out_race_base.json` |
| Table 6, Figure 9 (latency) | `python3 bench/bench5.py latency --rounds 5 --out eval/out_latency5.json` |
| Figure 10 (scale) | reload each seed, then `python3 bench/bench5.py scale --rounds 5 --out eval/scale5_s1.json` (and `scale5_s10.json`, `scale5_s50.json` after loading the 10×/50× seeds) |
| Table 7 (deployment) | `mysql ... < eval/prod_stats.sql` → `eval/out_prod_stats.json` (anonymised aggregate output) |

The remaining tables and figures are either literature/symbol definitions or
static diagrams. Their sources:

| Output | Source |
|---|---|
| Table 1 (related systems) | literature review; citations only |
| Table 2 (GitHub snapshot) | `eval/table2_github_snapshot.md` (stars via GitHub REST API, 26 Oct 2026) |
| Table 3 (symbols) | symbol definitions, no data |
| Table 8 (three-system latency) | LibreBooking + LabWorkstation: `pk/bench_pk.py` → `pk/out_pk.json`; commit row via `pk/bench_pk_commit.py` → `pk/out_commit.json`. SeatSurfing: `pk/seatsurfing_perf.py` → `pk/out_pk_seatsurfing.json` (list/create cells) |
| Table 9 (duplicate allocation) | SeatSurfing: `pk/seatsurfing_race.py` → `pk/out_pk_seatsurfing.json` (`conflict` section) + `pk/seatsurfing_experiment.md` + `pk/out_seatsurfing_bookings.json` (raw DB rows). LibreBooking: `pk/librebooking_setup.md` |
| Figure 1 (architecture) | `docs/images/figure1-architecture.png` (manuscript original) |
| Figure 2 (allocation path) | `docs/images/figure2-allocation-path.png` (manuscript original) |
| Figure 3 (state machine) | `docs/images/figure3-state-machine.png` (manuscript original) |
| Figure 4 (database schema) | `docs/images/figure4-schema.png` (manuscript original; `bench/plot_schema.py` regenerates a schema diagram from `sql/schema.sql`) |
| Figure 5 (accounting example) | `docs/images/figure5-accounting-example.png` (manuscript original; `eval/fig5_mentor_group_a_example.sql` + `bench/plot_fig5.py` reproduce the numbers) |
| Figure 6 (usage statistics) | `docs/images/figure6-usage-statistics.png` (UI screenshot) |
| Figure 7 (floor plan) | `docs/images/figure7-floorplan.png` (UI screenshot) |
| Figure 8 / 9 / 10 (data figures) | `docs/images/figure8-duplicate-rate.png`, `figure9-p95-latency.png`, `figure10-scale-latency.png` (manuscript originals; `bench/plot_figures.py` regenerates them from the eval JSON) |

`bench/bench5.py` is the five-round harness used for the reproducibility revision; `bench/bench.py`
remains the single-round harness for the race and conformance experiments (which count discrete
violations, not latencies). `bench/scale_probe.py` is the original single-shot scale probe and is
kept for reference; Figure 10 in the article uses `bench5.py scale`.

Between race runs, reseed the database (the harness consumes one IDLE seat per trial) and empty
`seat_month_lock`.

## 4. What is deliberately not reproducible

The operational figures of Section 3.5 come from the live instance and contain personal data.
`eval/prod_stats.sql` reproduces the aggregates without selecting any individual record, and
`eval/out_prod_stats.json` is the anonymised aggregate output of that SQL — every value is a
COUNT/SUM, so no personal identifiers are exposed. What is deliberately *not* published is the
row-level (per-person) data behind those aggregates; only the aggregates are released, as stated
in the article's Data Availability section.
