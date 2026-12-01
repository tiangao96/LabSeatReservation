-- Aggregate queries behind Table 7 of the manuscript.
-- Run against a live LabSeatReservation schema; no personal data is selected.

-- Labs in service, with nominal capacity and floor area
SELECT l.code, l.name, l.capacity, l.area, COUNT(w.id) AS seat_records,
       SUM(w.status = 'OCCUPIED')     AS occupied,
       SUM(w.status = 'PRE_RESERVED') AS pre_reserved
FROM lab l
LEFT JOIN workstation w ON w.lab_id = l.id AND w.is_deleted = 0
WHERE l.is_deleted = 0
GROUP BY l.id
ORDER BY l.id;

-- Totals quoted in the article
SELECT (SELECT COUNT(*) FROM lab WHERE is_deleted = 0)                             AS labs,
       (SELECT COUNT(*) FROM workstation WHERE is_deleted = 0)                     AS workstations,
       (SELECT SUM(capacity) FROM lab WHERE is_deleted = 0)                        AS nominal_capacity,
       (SELECT COUNT(*) FROM core_mentor_group WHERE is_deleted = 0)               AS mentor_groups,
       (SELECT COUNT(*) FROM core_user WHERE is_deleted = 0)                       AS accounts,
       (SELECT SUM(area) FROM lab WHERE is_deleted = 0)                            AS total_area_m2,
       (SELECT COUNT(*) FROM workstation_rental_request)                           AS requests,
       (SELECT COUNT(*) FROM workstation_occupancy_history)                        AS occupancy_rows,
       (SELECT COUNT(*) FROM audit_log)                                            AS audit_rows;

-- Request funnel
SELECT status, COUNT(*) FROM workstation_rental_request GROUP BY status;

-- Seat-months per month, computed with Eq. (4) of the manuscript:
-- one seat-month per (group, workstation, calendar month) touched by a hold.
SELECT ym, COUNT(*) AS seat_months
FROM (
  SELECT DISTINCT h.occupant_mentor_group_id AS g,
                  h.workstation_id           AS j,
                  DATE_FORMAT(h.occupied_at, '%Y-%m') AS ym
  FROM workstation_occupancy_history h
  WHERE h.occupant_mentor_group_id IS NOT NULL
    AND h.occupied_at >= '2026-01-01'
) t
GROUP BY ym
ORDER BY ym;
