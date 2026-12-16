# LabSeatReservation

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-1.0.0-blue.svg)](https://github.com/tiangao96/LabSeatReservation/releases)
[![Java](https://img.shields.io/badge/Java-17-orange.svg)](https://openjdk.org/)
[![Spring Boot](https://img.shields.io/badge/Spring%20Boot-3.5-brightgreen.svg)](https://spring.io/projects/spring-boot)
[![Vue](https://img.shields.io/badge/Vue-3-42b883.svg)](https://vuejs.org/)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25195350.svg)](https://doi.org/10.5281/zenodo.25195350)

**LabSeatReservation** is an open-source, browser-based platform that turns the management of shared
university laboratories into a single accountable workflow. It **visualizes seat allocation on
editable floor plans**, runs a **reviewed reservation workflow**, and **derives monthly
occupancy-based space charges automatically** from the same occupancy records.

> Companion paper: *Concurrency-safe seat-month accounting for shared university
> laboratories: the LabSeatReservation platform* (submitted to **PeerJ Computer Science**).

![Laboratory floor plan showing the current state of every seat](docs/images/figure7-floorplan.png)

---

## Overview

> Abstract of the companion paper.

Managing shared research laboratories involves complex challenges in safety accountability,
multi-facility seat allocation, and occupancy-based space-charge calculation. Traditional
spreadsheet-based tracking fragments group allocation views across rooms and hinders historical
billing traceability. To address these issues, we present **LabSeatReservation**, an open-source web
application that unifies seat lifecycle management with a real-time floor-plan interface and an
automated historical accounting engine. A five-state machine (`IDLE`, `PRE_RESERVED`, `OCCUPIED`,
`MAINTENANCE`, `DISABLED`) governs availability, and the released build checks conflicts in the
application layer. Because such a check does not serialise competing approvals, the release package
also ships an optional **database guard** (`db/seat_month_guard.sql`: a `seat_month_lock` table whose
primary key, maintained by triggers, admits at most one approved request per workstation-month). The
same occupancy rows drive a floor plan, a month-by-month grid, and workstation-month and area-month
totals per group. The software is implemented in Java (Spring Boot 3.5) and TypeScript (Vue 3), uses
MariaDB and Redis, and is released under the MIT License. It has been deployed in four shared
laboratories (182 workstation records, 155 nominal seats, 30 mentor groups, 132 accounts).

## Screenshots

**Usage statistics** — seat-months and the corresponding floor area for each mentor group over a
selected period.

![Usage statistics page](docs/images/figure6-usage-statistics.png)

**Floor plan** — the seats of a laboratory shown in their current states (figure taken from the
companion paper; laboratory and group names anonymized).

![Laboratory floor plan](docs/images/figure7-floorplan.png)

---

## Why LabSeatReservation?

In shared laboratories, workstations are treated as common resources that move between research
groups, go to maintenance, and are charged back by occupied floor area. These events — the group
responsible, the occupancy interval and the floor area — are usually kept in spreadsheets. Entries
change often, the same seat ends up counted twice, and the monthly charge is recomputed by hand
every time.

LabSeatReservation keeps one source of truth instead: a **floor plan**, an **occupancy history** and a
**monthly accounting view** are all derived from the same records, so no figure has to be
re-entered.

## Key features

- **Laboratory and workstation modelling** — rooms are composed from three reusable primitives:
  `SEAT`, `DOOR` and `WINDOW`; room area and aisle share are attached to each seat.
- **Visual floor-plan editor and viewer** — an HTML5 Canvas editor for placing and moving seats,
  doors and windows per room.
- **Reviewed reservation workflow** — a mentor group proposes seats and a month range; the
  administrator reviews, approves or rejects the request.
- **Conflict detection with an optional database guard** — availability and overlap are checked before
  a seat can be held; the shipped guard enforces seat-month uniqueness in the database, which the
  application-level check alone does not (see `REPRODUCING.md` and `db/seat_month_guard.sql`).
- **Workstation status state machine** — `IDLE` → `PRE_RESERVED` → `OCCUPIED`, plus `MAINTENANCE`
  and `DISABLED`; only valid transitions are accepted, and occupied states cannot be set by hand.
- **Monthly usage accounting** — seat-months and shared floor area per mentor group, derived from
  occupancy history rather than manual entry.
- **Role-based access control** — roles, menus and permissions enforced per endpoint.
- **Audit log and scheduled jobs** — operation history plus automatic release of workstations when a
  student cohort graduates.
- **Runtime Chinese / English switching** — one front-end build, switchable at runtime.

## Architecture

![System architecture](docs/images/figure1-architecture.png)

| Tier | Technology | Responsibility |
|------|------------|----------------|
| Presentation | Vue 3 + TypeScript, Vben Admin, Pinia, HTML5 Canvas | floor-plan editor/viewer, admin console, mentor and student views |
| API | REST over HTTP/JSON (`/api`), JWT | authentication (RSA-encrypted credential exchange), request validation |
| Application | Spring Boot 3.5 (Java 17) | labs, workstations, reservation workflow, occupancy history, accounting |
| Persistence | MariaDB 10.x, Redis 7 | relational schema via JPA/Hibernate; session/lookup cache |
| Deployment | Nginx, Docker, Maven | static assets + reverse proxy, packaged as a single executable JAR |

## Seat allocation workflow

![Seat allocation workflow](docs/images/figure2-allocation-path.png)

![Workstation status state machine](docs/images/figure3-state-machine.png)

## Tech stack

- **Backend:** Java 17, Spring Boot 3.5, Spring Security, Spring Data JPA, Maven
- **Frontend:** Vue 3, TypeScript, Vben Admin, Pinia, Vite build output served as static files
- **Data:** MariaDB 10.5+ (MySQL 8 compatible), Redis 7
- **Runtime:** Nginx, Docker / docker-compose, JDK 17

## Repository layout

```
src/                     Backend source (Spring Boot 3.5, Java 17, Maven)
pom.xml mvnw mvnw.cmd    Maven build (wrapper included)
frontend/                Built frontend assets (Vue 3 + Vben Admin), served as static files
sql/                     schema.sql (DDL), data.sql (demo seed), mentor_menu.sql
deploy/                  nginx config, dev/deploy scripts, app.env.example
docs/images/             Diagrams used in this README
Dockerfile docker-compose.yml
LICENSE CITATION.cff .zenodo.json
```

## Getting started

### Prerequisites

- JDK 17, Maven (or the bundled `./mvnw`)
- MariaDB 10.5+ / MySQL 8, Redis 7
- Node.js ≥ 18 (only if you rebuild the front-end)
- Nginx (to serve the static front-end)

### Option A — Docker Compose

```bash
docker compose up --build
```

### Option B — Manual build

```bash
./mvnw -DskipTests package          # produces target/lab-server-0.1.0.jar
```

1. Create the database with `sql/schema.sql`.
2. Load `sql/data.sql` (minimal demo dataset) and `sql/mentor_menu.sql`.
3. Configure the database/Redis connection (see `deploy/app.env.example`), then run:

```bash
java -jar target/lab-server-0.1.0.jar --spring.profiles.active=prod
```

The `frontend/` folder can be served directly by Nginx (see `deploy/lab-reservation.conf`).

### Configuration

Database, Redis and server settings are read from environment variables / the active Spring profile
(`application-dev.yml`, `application-prod.yml`). Copy `deploy/app.env.example` and fill in your own
values; no credentials are committed to this repository.

### Demo data

`sql/data.sql` seeds a **minimal demo** dataset (RBAC roles/menus, one lab, a couple of
workstations, and the demo accounts `admin / admin123` and `user / user123`). It contains **no real
personal data**.

## Data model (high level)

- `Lab` — a room, with area, status and a layout of primitives.
- `Workstation` — a chargeable seat (`SEAT`), or a `DOOR` / `WINDOW` primitive, positioned on the
  floor plan.
- `WorkstationRentalRequest` / `...Item` — a mentor group's request and the seats it asks for.
- `WorkstationOccupancyHistory` — the occupancy intervals used by both the floor plan and the
  monthly accounting.
- `CoreUser`, `CoreMentorGroup`, `CoreRole`, `CoreMenu`, `CorePermission` — RBAC and group
  ownership.

## Validation and limitations

The platform has been deployed and validated in a single faculty, with typical allocation scenarios
exercised end-to-end (request → review → occupancy → accounting → release). Known limitations
include single-faculty validation so far, and behaviour at larger, multi-faculty scale (including
concurrent editing of the same floor plan) is not yet characterized.

## Citation

If you use LabSeatReservation in academic work, please cite it. Machine-readable metadata is provided in
[`CITATION.cff`](CITATION.cff). The software is archived on Zenodo under DOI [10.5281/zenodo.25195350](https://doi.org/10.5281/zenodo.25195350).

```bibtex
@software{labseatreservation,
  title        = {Concurrency-safe seat-month accounting for shared university laboratories: the LabSeatReservation platform},
  author       = {Gao, Tian and Ye, AiPeng and Huang, GuiJian and Gao, ZhiJian and Ouyang, Yang},
  year         = {2026},
  version      = {1.0.0},
  license      = {MIT},
  doi          = {10.5281/zenodo.25195350},
  url          = {https://github.com/tiangao96/LabSeatReservation}
}
```

## License

Released under the [MIT License](LICENSE).

## Acknowledgements

This work was supported by the Research Fund for Laboratory and Equipment Management of Shenzhen
University (Grant No. 309-000002031251).

---

> The architecture, workflow and state-machine figures are **schematic diagrams**. The screenshots
> are taken from the companion paper and use anonymized laboratory and group names; the repository
> ships only synthetic demo data.
