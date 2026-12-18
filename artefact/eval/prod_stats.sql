-- Aggregate queries behind Table 7 of the manuscript.
-- Run against a live LabSeatReservation schema; no personal data is selected.
-- Laboratory identifiers are anonymised to Lab A-D so no facility code is exposed.

-- Labs in service, with nominal capacity and floor area (identifiers anonymised)
SELECT CASE l.code WHEN 'S404B' THEN 'Lab A' WHEN 'S724B' THEN 'Lab B'
                   WHEN 'S819B' THEN 'Lab C' WHEN 'S726' THEN 'Lab D' ELSE l.code END AS code,
       l.capacity, l.area, COUNT(w.id) AS seat_records,
       SUM(w.status = 'OCCUPIED')     AS occupied,
       SUM(w.status = 'PRE_RESERVED') AS pre_reserved
FROM lab l
LEFT JOIN workstation w ON w.lab_id = l.id AND w.is_deleted = 0
WHERE l.is_deleted = 0
GROUP BY l.id
ORDER BY l.id;

-- Totals quoted in the article (accounts split into ordinary / administrator)
SELECT (SELECT COUNT(*) FROM lab WHERE is_deleted = 0)                                   AS labs,
       (SELECT COUNT(*) FROM workstation WHERE is_deleted = 0)                           AS workstations,
       (SELECT SUM(capacity) FROM lab WHERE is_deleted = 0)                              AS nominal_capacity,
       (SELECT COUNT(*) FROM core_mentor_group WHERE is_deleted = 0)                     AS mentor_groups,
       (SELECT COUNT(*) FROM core_user_role ur JOIN core_role r ON r.id = ur.role_id
         WHERE r.code = 'user')                                                          AS ordinary_accounts,
       (SELECT COUNT(*) FROM core_user_role ur JOIN core_role r ON r.id = ur.role_id
         WHERE r.code = 'admin')                                                         AS administrator_accounts,
       (SELECT SUM(area) FROM lab WHERE is_deleted = 0)                                  AS total_area_m2,
       (SELECT COUNT(*) FROM workstation_rental_request)                                 AS requests,
       (SELECT COUNT(*) FROM workstation_occupancy_history)                              AS occupancy_rows,
       (SELECT COUNT(*) FROM audit_log)                                                  AS audit_rows;

-- Request funnel
SELECT status, COUNT(*) FROM workstation_rental_request GROUP BY status ORDER BY status;

-- Chargeable seat-months per month (Eq. (4) of the manuscript): one chargeable
-- seat-month per occupancy fragment held by a group, counted in the calendar month
-- that fragment starts. The window covers the July-August deployment period quoted
-- in Table 7.
SELECT ym, COUNT(*) AS seat_months
FROM (
  SELECT DATE_FORMAT(h.occupied_at, '%Y-%m') AS ym
  FROM workstation_occupancy_history h
  WHERE h.occupant_mentor_group_id IS NOT NULL
    AND h.occupied_at >= '2026-07-01' AND h.occupied_at < '2026-09-01'
) t
GROUP BY ym
ORDER BY ym;
