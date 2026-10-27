-- ---------------------------------------------------------------------------
-- 迁移脚本：为已部署的实例补 seat-month 唯一性护栏
--
-- 适用：数据库已按旧版 sql/schema.sql 建好、且已有在跑的月租数据（升级场景）。
-- 全新部署不需要本脚本（schema.sql 里已含该表）。
--
--   mysql -u lab_reservation -p lab_reservation < sql/migration_2026_10_seat_month_claim.sql
--
-- 注意：第 2 步（回填）会把现有 APPROVED 申请展开成月份单元格。
--       若历史数据本身存在重叠（旧版无护栏，理论上可能出现），
--       回填会在主键上撞车而中断 —— 这正是需要人工处理的数据问题，
--       请先查出重叠对再决定保留哪一条：
--
--   SELECT workstation_id, month, COUNT(*) c
--   FROM workstation_month_claim GROUP BY workstation_id, month HAVING c > 1;
-- ---------------------------------------------------------------------------

-- 1) 建表
CREATE TABLE IF NOT EXISTS `workstation_month_claim` (
  `workstation_id` bigint(20) NOT NULL COMMENT '工位ID(逻辑外键 workstation)',
  `month` char(7) NOT NULL COMMENT '占用月份 YYYY-MM',
  `rental_request_id` bigint(20) NOT NULL COMMENT '月租申请ID(逻辑外键 workstation_rental_request)',
  `sys_create_datetime` datetime NOT NULL DEFAULT current_timestamp() COMMENT '创建时间',
  PRIMARY KEY (`workstation_id`,`month`),
  KEY `idx_wmc_request` (`rental_request_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='工位-月份占位(月租互斥的唯一性护栏)';

-- 2) 回填：把现有 APPROVED 申请按月份区间展开（递归 CTE，MariaDB 10.2+/MySQL 8.0+）
--    结束月优先取明细行的 end_month，为空则继承申请头的 end_month。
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

-- 3) 自检：应等于 APPROVED 明细的「工位 x 月份」单元格总数
-- SELECT COUNT(*) FROM workstation_month_claim;
