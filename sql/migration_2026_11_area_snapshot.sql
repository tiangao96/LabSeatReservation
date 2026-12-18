-- ============================================================================
-- area-month snapshot migration (added in v1.2.0)
--
-- Background: paper Eq.(5) S_g(T) = Σ_{r:g_r=g} |M_r ∩ T| · a_{j_r,r} states that "the area snapshot is
-- stored when the occupancy record is created and read (not recomputed) at statistics time". The previous
-- lab.area/lab.capacity (WorkstationRentalRequestService#mentorGroupStudentUsage
-- implementation resolved it live at statistics time (via WorkstationRepository#findWithLabRaw), which does not match the paper. This migration materialises the snapshot.
--
-- Written at: WorkstationOccupancyHistoryService#startSegment / #transitionTo
--   (on create/transition, write workstation_area_snapshot = RentalCalculator.workstationArea(lab.area, lab.capacity))
-- Read at: WorkstationRentalRequestService#mentorGroupStudentUsage
--   (read h.workstationAreaSnapshot, replacing the old resolveRawArea(r[6], r[7]))
--
-- Backfill: the areas of the 4 active production labs never changed from one value to another (only a one-time
-- null -> value initialisation on 08-28~08-31, see audit_log module=lab), so every historical occupancy record's
-- snapshot equals the current CEILING-resolved lab.area/lab.capacity and a single UPDATE suffices.
-- ============================================================================
ALTER TABLE `workstation_occupancy_history`
  ADD COLUMN `workstation_area_snapshot` decimal(10,2) DEFAULT NULL COMMENT 'Workstation area snapshot (m2) = lab.area / lab.capacity, written when the record is created';
