-- ============================================================================
-- area-month 快照迁移（v1.2.0 新增）
--
-- 背景：论文 Eq.(5) S_g(T) = Σ_{r:g_r=g} |M_r ∩ T| · a_{j_r,r} 声明"面积快照在
-- 创建占用记录时存储、统计时读取快照而非重算"。此前实现是统计时实时解析
-- lab.area/lab.capacity（WorkstationRentalRequestService#mentorGroupStudentUsage
-- 经 WorkstationRepository#findWithLabRaw），与论文不符。本迁移把该快照真正落地。
--
-- 写入点：WorkstationOccupancyHistoryService#startSegment / #transitionTo
--   （创建/转段时写 workstation_area_snapshot = RentalCalculator.workstationArea(lab.area, lab.capacity)）
-- 读取点：WorkstationRentalRequestService#mentorGroupStudentUsage
--   （读 h.workstationAreaSnapshot，替换原 resolveRawArea(r[6], r[7])）
--
-- 回填：生产库 4 个有效 lab 的面积从未发生值→值变更（仅 null→值 一次性初始化，
-- 08-28~08-31，见 audit_log module=lab），因此全部历史占用记录的快照值等于
-- 当前 lab.area/lab.capacity 的 CEILING 解析值，一条 UPDATE 即可回填。
-- ============================================================================
ALTER TABLE `workstation_occupancy_history`
  ADD COLUMN `workstation_area_snapshot` decimal(10,2) DEFAULT NULL COMMENT '工位面积快照(m2)=lab.area/lab.capacity,创建记录时写入';
