-- =============================================================================
-- Area-month reconciliation query (Eq. 4-5 of the manuscript).
--
-- Manuscript mapping: this query implements the seat-month / area-month
-- accounting of Section 2.4 -- Eq. (4) seat-months S_g(T) and Eq. (5)
-- area-months. It is the per-group equivalent of eval/prod_stats.sql, whose
-- aggregates feed Table 7.
-- =============================================================================
WITH RECURSIVE ms AS (
  SELECT 0 AS n UNION ALL SELECT n + 1 FROM ms WHERE n < 60
),
ex AS (
  SELECT h.occupant_mentor_group_id AS g,
         h.occupant_user_id AS u,
         h.workstation_id AS ws,
         h.workstation_area_snapshot AS area,
         DATE_FORMAT(DATE_ADD(h.occupied_at, INTERVAL ms.n MONTH), '%Y-%m') AS ym
  FROM lab_reservation.workstation_occupancy_history h
  LEFT JOIN lab_reservation.workstation_rental_request r ON r.id = h.source_id
  JOIN ms
  WHERE h.occupant_mentor_group_id IS NOT NULL
    AND h.occupancy_type = 'OCCUPIED'
    AND h.occupant_user_id IS NOT NULL
    AND h.is_deleted = 0
    AND DATE_FORMAT(h.occupied_at, '%Y-%m') <= '2026-09'
    AND (h.released_at IS NULL OR DATE_FORMAT(h.released_at, '%Y-%m') >= '2026-07')
    AND DATE_FORMAT(DATE_ADD(h.occupied_at, INTERVAL ms.n MONTH), '%Y-%m') <=
        COALESCE(
          DATE_FORMAT(h.released_at, '%Y-%m'),
          CASE WHEN h.source_type = 'RENTAL' AND r.end_month IS NOT NULL THEN
            LEAST(r.end_month, DATE_FORMAT(NOW(), '%Y-%m'))
          ELSE DATE_FORMAT(NOW(), '%Y-%m') END
        )
),
dd AS (
  SELECT DISTINCT g, u, ws, area, ym FROM ex
)
SELECT g AS mentor_group_id, COUNT(*) AS seat_months, ROUND(SUM(area), 2) AS area_months
FROM dd GROUP BY g ORDER BY g;
