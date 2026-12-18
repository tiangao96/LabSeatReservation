package com.lab.module.workstation.entity;

/**
 * Enumeration of rental request lifecycle states.
 */
public enum RentalRequestStatus {
    PENDING,
    APPROVED,
    REJECTED,
    CANCELLED;


    public boolean isPending() {
        return this == PENDING;
    }

    public boolean isTerminal() {
        return this != PENDING;
    }
}

