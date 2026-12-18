package com.lab.common.audit.repository;

import com.lab.common.audit.entity.AuditLog;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

/**
 * Spring Data JPA repository for {@link AuditLog}.
 */
public interface AuditLogRepository
extends JpaRepository<AuditLog, Long>,
JpaSpecificationExecutor<AuditLog> {
    public Optional<AuditLog> findByNanoId(String var1);
}

