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
 * 座位-月份占位（seat-month claim）唯一性护栏。
 *
 * <p>月租的冲突域是「工位 x 月份」的一个矩形，而不是单行。MySQL/MariaDB 无法对
 * 「月份区间」直接建唯一键，因此这里把区间展开成 (workstation_id, month) 单元格，
 * 由 {@code workstation_month_claim} 表的主键来保证唯一性。
 *
 * <p>写入路径只发生在审批（APPROVED）时：先占位、再改状态。两个并发审批事务中，
 * 必然有一个在主键上撞车，Spring 会把它翻译成 {@link DuplicateKeyException}，
 * 本类转换成业务异常并回滚，申请保持 PENDING。释放路径（取消/驳回后回滚）按
 * rental_request_id 删除占位。
 *
 * <p>该类刻意使用 {@link JdbcTemplate} 而不是 JPA：主键是复合键，且必须在事务内
 * 立即落库（不能等到 flush），否则「先查后插」的窗口依然存在。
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
     * 为一段月份区间占位。任一月份已被占用则整段回滚并抛出业务异常。
     *
     * @param workstationId    工位主键
     * @param startMonth       起始月，YYYY-MM
     * @param endMonth         结束月，YYYY-MM；为空表示与起始月相同
     * @param rentalRequestId  月租申请主键
     */
    @Transactional(propagation = Propagation.REQUIRED)
    public void claim(Long workstationId, String startMonth, String endMonth, Long rentalRequestId) {
        List<String> months = expandMonths(startMonth, endMonth);
        for (String month : months) {
            try {
                this.jdbcTemplate.update(INSERT_SQL, workstationId, month, rentalRequestId);
            } catch (DuplicateKeyException e) {
                String holder = this.claimedBy(workstationId, month);
                log.warn("seat-month 冲突: ws={} month={} 已由 request={} 占用, 本次 request={}",
                        workstationId, month, holder, rentalRequestId);
                throw new BizException(ResultCode.BAD_REQUEST,
                        "工位在该月已被其他审批通过的申请占用: 工位=" + workstationId + ", 月份=" + month);
            }
        }
        log.debug("seat-month 占位成功: ws={} {}~{} request={}", workstationId, startMonth, endMonth, rentalRequestId);
    }

    /** 释放某个申请持有的全部月份占位，返回删除行数。 */
    @Transactional(propagation = Propagation.REQUIRED)
    public int release(Long rentalRequestId) {
        if (rentalRequestId == null) {
            return 0;
        }
        return this.jdbcTemplate.update(DELETE_BY_REQUEST_SQL, rentalRequestId);
    }

    /** 诊断用：某工位某月是否已被占位。 */
    public int countClaims(Long workstationId, String month) {
        Integer n = this.jdbcTemplate.queryForObject(COUNT_SQL, Integer.class, workstationId, month);
        return n == null ? 0 : n;
    }

    /** 诊断用：返回占位者（rental_request_id），无则 null。 */
    public String claimedBy(Long workstationId, String month) {
        List<Long> ids = this.jdbcTemplate.queryForList(
                "SELECT rental_request_id FROM workstation_month_claim WHERE workstation_id = ? AND month = ?",
                Long.class, workstationId, month);
        return ids.isEmpty() ? null : String.valueOf(ids.get(0));
    }

    /** 把月份区间展开成 YYYY-MM 列表（含首尾）。 */
    static List<String> expandMonths(String startMonth, String endMonth) {
        YearMonth start = parse(startMonth);
        YearMonth end = (endMonth == null || endMonth.isBlank()) ? start : parse(endMonth);
        if (end.isBefore(start)) {
            throw new BizException(ResultCode.BAD_REQUEST,
                    "结束月不能早于起始月: " + startMonth + " ~ " + endMonth);
        }
        List<String> months = new ArrayList<>();
        for (YearMonth m = start; !m.isAfter(end); m = m.plusMonths(1L)) {
            months.add(m.toString());
        }
        return months;
    }

    private static YearMonth parse(String month) {
        if (month == null || month.isBlank()) {
            throw new BizException(ResultCode.BAD_REQUEST, "月份不能为空");
        }
        try {
            return YearMonth.parse(month);
        } catch (RuntimeException e) {
            throw new BizException(ResultCode.BAD_REQUEST, "月份格式非法（应为 YYYY-MM）: " + month);
        }
    }
}
