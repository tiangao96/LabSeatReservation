package com.lab.module.workstation.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.lab.common.exception.BizException;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

/**
 * Concurrency regression test for the seat-month uniqueness guard.
 *
 * <p>Reproduces the experiment in section 3.3 of the manuscript: the same workstation and the same month, two PENDING requests approved by two threads concurrently.
 * Expected: in every trial exactly one succeeds and one receives the "already occupied" business exception, and the claim table holds exactly one row.
 *
 * <p>Does not depend on the Spring context; it uses H2 plus two independent connections to create real concurrency (DriverManagerDataSource
 * creates a new connection on every getConnection, so there is no fake concurrency from connection reuse).
 */
class SeatMonthClaimRaceTest {

    private static final int TRIALS = 20;
    private static final String MONTH = "2026-11";

    private JdbcTemplate jdbcTemplate;
    private SeatMonthClaimService service;

    @BeforeEach
    void setUp() {
        DriverManagerDataSource ds = new DriverManagerDataSource();
        ds.setDriverClassName("org.h2.Driver");
        ds.setUrl("jdbc:h2:mem:seatmonth;MODE=MySQL;NON_KEYWORDS=MONTH;DB_CLOSE_DELAY=-1;LOCK_TIMEOUT=10000");
        this.jdbcTemplate = new JdbcTemplate(ds);
        this.jdbcTemplate.execute("CREATE TABLE IF NOT EXISTS workstation_month_claim ("
                + "workstation_id BIGINT NOT NULL,"
                + "month CHAR(7) NOT NULL,"
                + "rental_request_id BIGINT NOT NULL,"
                + "PRIMARY KEY (workstation_id, month))");
        this.jdbcTemplate.update("DELETE FROM workstation_month_claim");
        this.service = new SeatMonthClaimService(this.jdbcTemplate);
    }

    @Test
    @DisplayName("two threads approve the same workstation-month: exactly one winner in all 20 trials")
    void exactlyOneWinnerPerTrial() throws Exception {
        int leaked = 0;

        for (int trial = 1; trial <= TRIALS; trial++) {
            long workstationId = 10_000L + trial;
            long requestA = trial * 2L;
            long requestB = trial * 2L + 1L;

            AtomicInteger approved = new AtomicInteger();
            AtomicInteger rejected = new AtomicInteger();
            CyclicBarrier barrier = new CyclicBarrier(2);
            ExecutorService pool = Executors.newFixedThreadPool(2);
            List<Future<?>> futures = new ArrayList<>();

            for (long requestId : new long[] {requestA, requestB}) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    try {
                        service.claim(workstationId, MONTH, MONTH, requestId);
                        approved.incrementAndGet();
                    } catch (BizException e) {
                        rejected.incrementAndGet();
                    }
                    return null;
                }));
            }
            for (Future<?> f : futures) {
                f.get(30, TimeUnit.SECONDS);
            }
            pool.shutdown();

            if (approved.get() != 1 || rejected.get() != 1) {
                leaked++;
            }
            assertEquals(1, approved.get(), "trial " + trial + " unexpected success count");
            assertEquals(1, rejected.get(), "trial " + trial + " unexpected conflict count");
            assertEquals(1, service.countClaims(workstationId, MONTH),
                    "trial " + trial + " claim row count should be exactly 1");
        }

        assertEquals(0, leaked, "number of trials with a double-write leak");
    }

    @Test
    @DisplayName("cancelling releases the claim so the workstation-month becomes rentable again")
    void releaseFreesTheMonth() {
        long workstationId = 42L;
        long firstRequest = 1L;
        long secondRequest = 2L;

        service.claim(workstationId, MONTH, MONTH, firstRequest);
        assertEquals(1, service.countClaims(workstationId, MONTH));
        assertThrows(BizException.class,
                () -> service.claim(workstationId, MONTH, MONTH, secondRequest));

        int deleted = service.release(firstRequest);
        assertEquals(1, deleted);
        assertEquals(0, service.countClaims(workstationId, MONTH));

        service.claim(workstationId, MONTH, MONTH, secondRequest);
        assertEquals("2", service.claimedBy(workstationId, MONTH));
    }

    @Test
    @DisplayName("a multi-month range claims each month; a conflict in any month throws")
    void multiMonthRange() {
        long workstationId = 7L;
        service.claim(workstationId, "2026-11", "2027-01", 1L);
        assertEquals(1, service.countClaims(workstationId, "2026-11"));
        assertEquals(1, service.countClaims(workstationId, "2026-12"));
        assertEquals(1, service.countClaims(workstationId, "2027-01"));
        assertEquals(3, service.release(1L));

        // overlapping only the last month must still be blocked
        service.claim(workstationId, "2026-12", "2027-02", 2L);
        assertThrows(BizException.class,
                () -> service.claim(workstationId, "2027-01", "2027-03", 3L));
    }

    @Test
    @DisplayName("month interval expansion is inclusive of both ends and rejects an inverted interval")
    void expandMonths() {
        assertEquals(List.of("2026-11", "2026-12", "2027-01"),
                SeatMonthClaimService.expandMonths("2026-11", "2027-01"));
        assertEquals(List.of("2026-11"), SeatMonthClaimService.expandMonths("2026-11", null));
        assertTrue(assertThrows(BizException.class,
                () -> SeatMonthClaimService.expandMonths("2027-01", "2026-11")) != null);
    }
}
