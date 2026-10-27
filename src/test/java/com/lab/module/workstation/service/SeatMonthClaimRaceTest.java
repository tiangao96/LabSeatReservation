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
 * seat-month 唯一性护栏的并发回归测试。
 *
 * <p>复现稿件 3.3 的实验：同一工位、同一月份，两条 PENDING 申请被两个线程同时审批。
 * 期望：每次试验恰好一条成功、一条收到「已被占用」的业务异常，占位表恰好一行。
 *
 * <p>不依赖 Spring 上下文，直接用 H2 + 两条独立连接制造真实并发（DriverManagerDataSource
 * 每次 getConnection 新建连接，不存在连接复用导致的假并发）。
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
    @DisplayName("2 线程同时审批同一工位同一月：20 次试验每次都只有 1 条成功")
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
            assertEquals(1, approved.get(), "trial " + trial + " 成功数异常");
            assertEquals(1, rejected.get(), "trial " + trial + " 冲突数异常");
            assertEquals(1, service.countClaims(workstationId, MONTH),
                    "trial " + trial + " 占位行数应恰好为 1");
        }

        assertEquals(0, leaked, "存在双写泄漏的试验数");
    }

    @Test
    @DisplayName("取消后释放占位，工位该月重新可租")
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
    @DisplayName("跨月区间逐月占位，任一月冲突则抛异常")
    void multiMonthRange() {
        long workstationId = 7L;
        service.claim(workstationId, "2026-11", "2027-01", 1L);
        assertEquals(1, service.countClaims(workstationId, "2026-11"));
        assertEquals(1, service.countClaims(workstationId, "2026-12"));
        assertEquals(1, service.countClaims(workstationId, "2027-01"));
        assertEquals(3, service.release(1L));

        // 只重叠最后一个月，也必须被拦住
        service.claim(workstationId, "2026-12", "2027-02", 2L);
        assertThrows(BizException.class,
                () -> service.claim(workstationId, "2027-01", "2027-03", 3L));
    }

    @Test
    @DisplayName("月份区间展开含首尾，且拒绝倒置区间")
    void expandMonths() {
        assertEquals(List.of("2026-11", "2026-12", "2027-01"),
                SeatMonthClaimService.expandMonths("2026-11", "2027-01"));
        assertEquals(List.of("2026-11"), SeatMonthClaimService.expandMonths("2026-11", null));
        assertTrue(assertThrows(BizException.class,
                () -> SeatMonthClaimService.expandMonths("2027-01", "2026-11")) != null);
    }
}
