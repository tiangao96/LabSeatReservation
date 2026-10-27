-- ---------------------------------------------------------------------------
-- dev profile 专用：H2 内存库的补充建表脚本。
--
-- 为什么需要它：dev 走 ddl-auto=create-drop，表由 Hibernate 依据实体生成，而
-- workstation_month_claim 是纯 SQL 护栏表（没有对应实体，因为主键是复合键且必须
-- 在事务内立即落库）。这里补一条等价的 DDL，使 `mvn spring-boot:run`（零外部依赖
-- 路径）也能覆盖到护栏分支。
--
-- 生产不走这里：prod 由 sql/schema.sql 建表。
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS workstation_month_claim (
  workstation_id BIGINT NOT NULL,
  month VARCHAR(7) NOT NULL,
  rental_request_id BIGINT NOT NULL,
  sys_create_datetime TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (workstation_id, month)
);
CREATE INDEX IF NOT EXISTS idx_wmc_request ON workstation_month_claim (rental_request_id);
