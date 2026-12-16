-- =============================================================================
-- Figure 5 — Monthly occupancy accounting example for Mentor Group A
-- =============================================================================
-- This script reproduces the two cases shown in Figure 5 of the manuscript and
-- computes the seat-month total S_A(T) with Eq. (4).
--
--   Case 1 (WS-01): one hold crosses a month boundary.
--       28 Mar 2026 -> 3 Apr 2026  =>  billed March AND April  (2 seat-months)
--   Case 2 (WS-02): two fragments inside a single month.
--       5-19 Jul 2026 and 20-31 Jul 2026  =>  merged, billed July once (1 seat-month)
--
--   Result for Mentor Group A:  S_A(T) = 3 seat-months.
--
-- The equal-share area per workstation is a_j = lab.area / lab.capacity
-- (Eq. 1). With the paper's example laboratory (area = 135.0 m2, capacity = 38):
--   a_j = 135.0 / 38 = 3.55 m2
--   area-months = S_A(T) * a_j = 3 * 3.55 = 10.65 m2-month
--
-- Run against the lab_bench schema (artefact/REPRODUCING.md, step 1-2); the
-- statements below are self-contained and only use inline example rows, so no
-- seed data is required.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Step 1. The raw occupancy intervals of Mentor Group A (group_id = 1).
-- ---------------------------------------------------------------------------
DROP TEMPORARY TABLE IF EXISTS fig5_intervals;
CREATE TEMPORARY TABLE fig5_intervals (
  workstation_code  VARCHAR(64),
  occupied_at       DATETIME,
  released_at       DATETIME
);

INSERT INTO fig5_intervals VALUES
  ('WS-01', '2026-03-28 09:00:00', '2026-04-03 18:00:00'),   -- Case 1: crosses March -> April
  ('WS-02', '2026-07-05 09:00:00', '2026-07-19 18:00:00'),   -- Case 2: fragment 1 in July
  ('WS-02', '2026-07-20 09:00:00', '2026-07-31 18:00:00');   -- Case 2: fragment 2 in July

-- ---------------------------------------------------------------------------
-- Step 2. Month-boundary clipping: expand every interval into the distinct
--         (workstation, calendar-month) cells it touches (Eq. 2-3).
-- ---------------------------------------------------------------------------
DROP TEMPORARY TABLE IF EXISTS fig5_clipped;
CREATE TEMPORARY TABLE fig5_clipped AS
WITH RECURSIVE months AS (
  SELECT 0 AS n
  UNION ALL
  SELECT n + 1 FROM months WHERE n < 24
)
SELECT
  i.workstation_code,
  DATE_FORMAT(DATE_ADD(i.occupied_at, INTERVAL m.n MONTH), '%Y-%m') AS ym
FROM fig5_intervals i
JOIN months m
  ON m.n <= TIMESTAMPDIFF(MONTH, i.occupied_at, i.released_at);

-- ---------------------------------------------------------------------------
-- Step 3. Same-month fragment merging: an occupancy indicator delta(g,j,m)=1
--         counts each (workstation, month) cell exactly once, no matter how
--         many fragments fall inside that month.
-- ---------------------------------------------------------------------------
SELECT
  workstation_code,
  ym,
  COUNT(*)                  AS fragments_merged,
  1                         AS delta_gjm
FROM fig5_clipped
GROUP BY workstation_code, ym
ORDER BY ym, workstation_code;

-- ---------------------------------------------------------------------------
-- Step 4. Seat-month total S_A(T) and the area-month total for Mentor Group A.
-- ---------------------------------------------------------------------------
SELECT
  COUNT(DISTINCT CONCAT(workstation_code, '|', ym)) AS seat_months_S_A,
  ROUND(COUNT(DISTINCT CONCAT(workstation_code, '|', ym)) * (135.0 / 38), 2) AS area_months_m2
FROM fig5_clipped;

-- Expected output:
--   clipped cells:      WS-01|2026-03, WS-01|2026-04, WS-02|2026-07  (WS-02 July merged)
--   seat_months_S_A  = 3
--   area_months_m2   = 10.65
