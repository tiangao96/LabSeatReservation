# Reproducing the evaluation

This document covers two things:

1. **Concurrency result (Section 3.3)** — how to make two approvals race for the same
   seat-month and observe that exactly one of them wins.
2. **Functional checks (Section 3.2)** — how to bring the system up and drive the main
   flows against a seeded database.

Everything below runs on Linux/macOS/Windows with Docker only; no local JDK is required
for the Docker path.

---

## 0. Environment

| Component | Version |
|---|---|
| JDK | 17 (Temurin / Microsoft OpenJDK) |
| Spring Boot | 3.5.0 |
| Database | MariaDB 11.4 (MySQL 8 compatible) |
| Cache / session | Redis 7.4 |
| Connection pool | HikariCP, `maximum-pool-size: 20` |
| HTTP port | 8080 |

---

## 1. Bring the stack up

```bash
git clone https://github.com/tiangao96/LabSeatReservation.git
cd LabSeatReservation
docker compose up -d          # db (MariaDB) + redis + app
docker compose logs -f app    # wait for "Started LabApplication"
```

`sql/schema.sql` and `sql/data.sql` are mounted into
`/docker-entrypoint-initdb.d/`, so a fresh volume is seeded automatically.
Seeded administrator: `admin / admin123` (BCrypt, see the header of `sql/data.sql`).

Health check: `curl -sf http://127.0.0.1:8080/v3/api-docs > /dev/null && echo ok`.

To start over with an empty database:

```bash
docker compose down -v && docker compose up -d
```

---

## 2. The seat-month guard (Section 3.3)

### 2.1 What the guard is

A monthly rental occupies a **rectangle** of `workstation x month` cells. MySQL/MariaDB
cannot express a unique key over a month *range*, so the range is expanded into cells and
stored in `workstation_month_claim`:

```sql
CREATE TABLE `workstation_month_claim` (
  `workstation_id`   bigint  NOT NULL,
  `month`            char(7) NOT NULL,   -- YYYY-MM
  `rental_request_id` bigint NOT NULL,
  PRIMARY KEY (`workstation_id`, `month`),
  KEY `idx_wmc_request` (`rental_request_id`)
);
```

`SeatMonthClaimService#claim` inserts one row per month inside the approval transaction.
If another request already holds one of those cells, the insert violates the primary key,
Spring translates it to `DuplicateKeyException`, the service rethrows it as a business
error, and the whole approval transaction rolls back — the request stays `PENDING`.
`cancel()` on an `APPROVED` request deletes the claim rows so the month becomes rentable
again.

### 2.2 Automated check (no Docker needed)

```bash
./mvnw -Dtest=SeatMonthClaimRaceTest test
```

The test runs 20 trials. In each trial two threads are released from a `CyclicBarrier`
and both try to claim the same `(workstation, month)` for two different requests:

* exactly one call succeeds,
* exactly one call raises the "already occupied" business exception,
* `workstation_month_claim` holds exactly one row for that cell.

Expected output:

```
Tests run: 4, Failures: 0, Errors: 0, Skipped: 0
```

### 2.3 Manual check against the running stack

```bash
BASE=http://127.0.0.1:8080
TOKEN=$(curl -s -X POST $BASE/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"admin123"}' | jq -r '.data.accessToken')

# 1) create two PENDING requests for the same workstation and the same month
#    (see POST /api/workstation-rental-requests; body in RentalRequestCreateRequest)
# 2) approve both at the same instant
REQ_A=<nanoId-A>; REQ_B=<nanoId-B>
( curl -s -o /tmp/a.json -w '%{http_code}\n' -X PUT "$BASE/api/workstation-rental-requests/$REQ_A/approve" -H "Authorization: Bearer $TOKEN" & \
  curl -s -o /tmp/b.json -w '%{http_code}\n' -X PUT "$BASE/api/workstation-rental-requests/$REQ_B/approve" -H "Authorization: Bearer $TOKEN" & \
  wait )
```

Expected: one `200` and one `400` whose message is
`The workstation is already occupied in that month by another approved request: workstation=..., month=YYYY-MM`
(`Result.code = 400`).

Verify in the database:

```sql
SELECT workstation_id, month, COUNT(*) AS holders
FROM workstation_month_claim
GROUP BY workstation_id, month
HAVING holders > 1;          -- must return an empty set

SELECT nano_id, status FROM workstation_rental_request
WHERE nano_id IN ('<nanoId-A>', '<nanoId-B>');   -- exactly one APPROVED
```

### 2.4 Removing the guard to reproduce the failure mode

```sql
ALTER TABLE workstation_month_claim DROP PRIMARY KEY;
```

Re-run 2.3 twenty times: both approvals now succeed and both requests end up `APPROVED`
(the `countApprovedConflicts*` pre-check is a check-then-act and cannot see the other
uncommitted transaction). Restore with:

```sql
ALTER TABLE workstation_month_claim ADD PRIMARY KEY (workstation_id, month);
```

---

## 3. Functional checks (Section 3.2)

The main flows can be driven through the OpenAPI UI at
<http://127.0.0.1:8080/swagger-ui.html> or with `curl`. Suggested smoke sequence:

| # | Flow | Endpoint |
|---|---|---|
| 1 | Login | `POST /api/auth/login` |
| 2 | List labs / floor plan | `GET /api/labs` |
| 3 | Create a rental request | `POST /api/workstation-rental-requests` |
| 4 | Approve / reject | `PUT /api/workstation-rental-requests/{id}/approve`・`/reject` |
| 5 | Student claims a seat | `PUT /api/workstations/{id}/seat` |
| 6 | Release / cancel | `PUT /api/workstations/{id}/release`、`PUT .../cancel` |
| 7 | Usage statistics | `GET /api/usage/...` |
| 8 | Expiry job | runs at `00:05` daily (`app.workstation.expiry-cron`) |

The automated harnesses for Section 3 (conformance, race, latency, scale, and the
deployment aggregates) live under `artefact/`; see `artefact/REPRODUCING.md` for the full
reproduction guide and the raw results in `artefact/eval/*.json`.

---

## 4. Upgrading an existing deployment

Fresh installs get the claim table from `sql/schema.sql`. For an instance created before
the guard existed:

```bash
mysql -u lab_reservation -p lab_reservation < sql/migration_2026_10_seat_month_claim.sql
```

The script creates the table and back-fills it from existing `APPROVED` requests
(recursive CTE, MariaDB 10.2+ / MySQL 8.0+). If the back-fill hits a duplicate key, the
old data already contained an overlap — find it with:

```sql
SELECT workstation_id, month, COUNT(*)
FROM workstation_month_claim
GROUP BY workstation_id, month HAVING COUNT(*) > 1;
```

and decide which request to keep before re-running.
