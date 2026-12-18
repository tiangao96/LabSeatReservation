package com.lab.module.workstation.service;

import com.lab.common.api.ResultCode;
import com.lab.common.exception.BizException;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Uniqueness guard for the seat-month claim.
 *
 * <p>The conflict domain of a monthly rental is a "workstation x month" rectangle rather than a single row.
 * MySQL/MariaDB cannot build a unique key directly on a month interval, so the interval is expanded into
 * (workstation_id, month) cells and uniqueness is enforced by the primary key of the {@code workstation_month_claim} table.
 *
 * <p>Writes only happen at approval (APPROVED): claim first, then change the status. Between two concurrent
 * approval transactions one necessarily collides on the primary key; Spring translates that into
 * {@link DuplicateKeyException}, which this class converts into a business exception and rolls back, leaving the
 * request PENDING. The release path (rollback after cancel/reject) deletes the claims by rental_request_id.
 *
 * <p>This class deliberately uses {@link JdbcTemplate} rather than JPA: the primary key is composite and must be
 * persisted immediately within the transaction (not deferred to flush), otherwise the check-then-insert window remains.
 */
/**
 * App-level guard that claims workstation-months to prevent conflicts.
 */
@Service
public class SeatMonthClaimService {

    private static final Logger log = LoggerFactory.getLogger(SeatMonthClaimService.class);

    private static final String INSERT_SQL =
            "INSERT INTO workstation_month_claim (workstation_id, month, rental_request_id) VALUES (?, ?, ?)";
    private static final String DELETE_BY_REQUEST_SQL =
            "DELETE FROM workstation_month_claim WHERE rental_request_id = ?";
    private static final String COUNT_SQL =
            "SELECT COUNT(*) FROM workstation_month_claim WHERE workstation_id = ? AND month = ?";

    private final JdbcTemplate jdbcTemplate;

    public SeatMonthClaimService(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Claim a month interval. If any month is already taken the whole interval is rolled back and a business exception is thrown.
     *
     * @param workstationId    workstation primary key
     * @param startMonth       start month, YYYY-MM
     * @param endMonth         end month, YYYY-MM; empty means the same as the start month
     * @param rentalRequestId  monthly rental request primary key
     */
    @Transactional(propagation = Propagation.REQUIRED)
    public void claim(Long workstationId, String startMonth, String endMonth, Long rentalRequestId) {
        List<String> months = expandMonths(startMonth, endMonth);
        for (String month : months) {
            try {
                this.jdbcTemplate.update(INSERT_SQL, workstationId, month, rentalRequestId);
            } catch (DuplicateKeyException e) {
                String holder = this.claimedBy(workstationId, month);
                log.warn("seat-month conflict: ws={} month={} already claimed by request={}, current request={}",
                        workstationId, month, holder, rentalRequestId);
                throw new BizException(ResultCode.BAD_REQUEST,
                        "The workstation is already occupied in that month by another approved request: workstation=" + workstationId + ", month=" + month);
            }
        }
        log.debug("seat-month claim succeeded: ws={} {}~{} request={}", workstationId, startMonth, endMonth, rentalRequestId);
    }

    /** Release all month claims held by a request; returns the number of deleted rows. */
    @Transactional(propagation = Propagation.REQUIRED)
    public int release(Long rentalRequestId) {
        if (rentalRequestId == null) {
            return 0;
        }
        return this.jdbcTemplate.update(DELETE_BY_REQUEST_SQL, rentalRequestId);
    }

    /** Diagnostic: whether a workstation-month is already claimed. */
    public int countClaims(Long workstationId, String month) {
        Integer n = this.jdbcTemplate.queryForObject(COUNT_SQL, Integer.class, workstationId, month);
        return n == null ? 0 : n;
    }

    /** Diagnostic: return the claim holder (rental_request_id), or null if none. */
    public String claimedBy(Long workstationId, String month) {
        List<Long> ids = this.jdbcTemplate.queryForList(
                "SELECT rental_request_id FROM workstation_month_claim WHERE workstation_id = ? AND month = ?",
                Long.class, workstationId, month);
        return ids.isEmpty() ? null : String.valueOf(ids.get(0));
    }

    /** Expand a month interval into a YYYY-MM list (inclusive of both ends). */
    static List<String> expandMonths(String startMonth, String endMonth) {
        YearMonth start = parse(startMonth);
        YearMonth end = (endMonth == null || endMonth.isBlank()) ? start : parse(endMonth);
        if (end.isBefore(start)) {
            throw new BizException(ResultCode.BAD_REQUEST,
                    "End month cannot be earlier than start month: " + startMonth + " ~ " + endMonth);
        }
        List<String> months = new ArrayList<>();
        for (YearMonth m = start; !m.isAfter(end); m = m.plusMonths(1L)) {
            months.add(m.toString());
        }
        return months;
    }

    private static YearMonth parse(String month) {
        if (month == null || month.isBlank()) {
            throw new BizException(ResultCode.BAD_REQUEST, "Month must not be empty");
        }
        try {
            return YearMonth.parse(month);
        } catch (RuntimeException e) {
            throw new BizException(ResultCode.BAD_REQUEST, "Invalid month format (expected YYYY-MM): " + month);
        }
    }
}
