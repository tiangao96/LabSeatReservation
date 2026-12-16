-- Database-level concurrency guard: at most one approved monthly rental may hold a given workstation in a given calendar month
-- Relies only on the behaviour of the released jar (approval = status change) and needs no backend rebuild.
--
-- Manuscript mapping: this guard backs Table 5 (race experiment, "guard" rows)
-- and Table 9 (duplicate-allocation behaviour under concurrency). It is the
-- bench-standalone equivalent of the production guard (sql/seat_month_guard.sql
-- table workstation_month_claim + SeatMonthClaimService#claim).

DROP TABLE IF EXISTS seat_month_lock;
CREATE TABLE seat_month_lock (
  workstation_id BIGINT NOT NULL,
  ym CHAR(7) NOT NULL,
  rental_request_id BIGINT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (workstation_id, ym),
  KEY idx_req (rental_request_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Backfill: insert the workstation-months of currently approved requests into the lock table
INSERT IGNORE INTO seat_month_lock (workstation_id, ym, rental_request_id)
WITH RECURSIVE seq AS (
  SELECT 0 AS n UNION ALL SELECT n + 1 FROM seq WHERE n < 240
)
SELECT it.workstation_id,
       CONCAT(FLOOR((CAST(SUBSTRING(r.start_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(r.start_month,6,2) AS UNSIGNED) - 1 + seq.n)/12), '-',
              LPAD(((CAST(SUBSTRING(r.start_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(r.start_month,6,2) AS UNSIGNED) - 1 + seq.n) % 12) + 1, 2, '0')) AS ym,
       r.id
FROM workstation_rental_request r
JOIN workstation_rental_request_item it ON it.rental_request_id = r.id
JOIN seq ON seq.n <= (CAST(SUBSTRING(r.end_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(r.end_month,6,2) AS UNSIGNED))
          - (CAST(SUBSTRING(r.start_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(r.start_month,6,2) AS UNSIGNED))
WHERE r.status = 'APPROVED' AND r.is_deleted = 0;

DROP TRIGGER IF EXISTS trg_rent_lock_ins;
DROP TRIGGER IF EXISTS trg_rent_lock_upd;

DELIMITER //
CREATE TRIGGER trg_rent_lock_ins AFTER INSERT ON workstation_rental_request
FOR EACH ROW
BEGIN
  DECLARE done INT DEFAULT 0;
  DECLARE wid BIGINT;
  DECLARE m0 INT; DECLARE m1 INT; DECLARE k INT;
  DECLARE cur CURSOR FOR SELECT workstation_id FROM workstation_rental_request_item WHERE rental_request_id = NEW.id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  IF NEW.status = 'APPROVED' AND NEW.is_deleted = 0 THEN
    SET m0 = CAST(SUBSTRING(NEW.start_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(NEW.start_month,6,2) AS UNSIGNED);
    SET m1 = CAST(SUBSTRING(NEW.end_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(NEW.end_month,6,2) AS UNSIGNED);
    OPEN cur;
    read_loop: LOOP
      FETCH cur INTO wid;
      IF done THEN LEAVE read_loop; END IF;
      SET k = m0;
      WHILE k <= m1 DO
        INSERT INTO seat_month_lock (workstation_id, ym, rental_request_id)
        VALUES (wid, CONCAT(FLOOR((k-1)/12), '-', LPAD(((k-1) MOD 12)+1, 2, '0')), NEW.id);
        SET k = k + 1;
      END WHILE;
    END LOOP;
    CLOSE cur;
  END IF;
END//

CREATE TRIGGER trg_rent_lock_upd AFTER UPDATE ON workstation_rental_request
FOR EACH ROW
BEGIN
  DECLARE done INT DEFAULT 0;
  DECLARE wid BIGINT;
  DECLARE m0 INT; DECLARE m1 INT; DECLARE k INT;
  DECLARE cur CURSOR FOR SELECT workstation_id FROM workstation_rental_request_item WHERE rental_request_id = NEW.id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  IF NEW.status = 'APPROVED' AND NEW.is_deleted = 0 AND OLD.status <> 'APPROVED' THEN
    SET m0 = CAST(SUBSTRING(NEW.start_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(NEW.start_month,6,2) AS UNSIGNED);
    SET m1 = CAST(SUBSTRING(NEW.end_month,1,4) AS UNSIGNED)*12 + CAST(SUBSTRING(NEW.end_month,6,2) AS UNSIGNED);
    OPEN cur;
    read_loop: LOOP
      FETCH cur INTO wid;
      IF done THEN LEAVE read_loop; END IF;
      SET k = m0;
      WHILE k <= m1 DO
        INSERT INTO seat_month_lock (workstation_id, ym, rental_request_id)
        VALUES (wid, CONCAT(FLOOR((k-1)/12), '-', LPAD(((k-1) MOD 12)+1, 2, '0')), NEW.id);
        SET k = k + 1;
      END WHILE;
    END LOOP;
    CLOSE cur;
  END IF;
END//
DELIMITER ;
