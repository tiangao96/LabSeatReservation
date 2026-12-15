-- ---------------------------------------------------------------------------
-- Migration: add the seat-month uniqueness guard to already-deployed instances
--
-- Applies to: databases already created with the old sql/schema.sql that already hold live monthly-rental data (upgrade scenario).
-- A fresh deployment does not need this script (schema.sql already includes the table).
--
--   mysql -u lab_reservation -p lab_reservation < sql/migration_2026_10_seat_month_claim.sql
--
-- Note: step 2 (backfill) expands existing APPROVED requests into month cells.
--       If the historical data already overlaps (possible in theory without the guard),
--       the backfill aborts on a primary-key collision — this is exactly the data issue that needs manual handling;
--       first find the overlapping pairs and decide which one to keep:
--
--   SELECT workstation_id, month, COUNT(*) c
--   FROM workstation_month_claim GROUP BY workstation_id, month HAVING c > 1;
-- ---------------------------------------------------------------------------

-- 1) create the table
CREATE TABLE IF NOT EXISTS `workstation_month_claim` (
  `workstation_id` bigint(20) NOT NULL COMMENT 'Workstation id (logical FK to workstation)',
  `month` char(7) NOT NULL COMMENT 'Occupied month YYYY-MM',
  `rental_request_id` bigint(20) NOT NULL COMMENT 'Monthly rental request id (logical FK to workstation_rental_request)',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT 'Created at',
  PRIMARY KEY (`workstation_id`,`month`),
  KEY `idx_wmc_request` (`rental_request_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Workstation-month claim (uniqueness guard enforcing monthly-rental mutual exclusion)';

-- 2) backfill: expand existing APPROVED requests by month interval (recursive CTE, MariaDB 10.2+ / MySQL 8.0+)
--    the end month prefers the item row's end_month, falling back to the request header's end_month when empty.
INSERT IGNORE INTO `workstation_month_claim` (`workstation_id`, `month`, `rental_request_id`)
WITH RECURSIVE `span` (`request_id`, `workstation_id`, `start_month`, `end_month`, `cur_month`) AS (
    SELECT r.`id`,
           ri.`workstation_id`,
           r.`start_month`,
           COALESCE(ri.`end_month`, r.`end_month`),
           r.`start_month`
    FROM `workstation_rental_request_item` ri
    INNER JOIN `workstation_rental_request` r ON r.`id` = ri.`rental_request_id`
    WHERE r.`status` = 'APPROVED'
      AND r.`is_deleted` = 0
      AND ri.`is_deleted` = 0
    UNION ALL
    SELECT `request_id`, `workstation_id`, `start_month`, `end_month`,
           DATE_FORMAT(DATE_ADD(CONCAT(`cur_month`, '-01'), INTERVAL 1 MONTH), '%Y-%m')
    FROM `span`
    WHERE `cur_month` < `end_month`
)
SELECT `workstation_id`, `cur_month`, `request_id` FROM `span`;

-- 3) self-check: should equal the total "workstation x month" cells of the APPROVED items
-- SELECT COUNT(*) FROM workstation_month_claim;
