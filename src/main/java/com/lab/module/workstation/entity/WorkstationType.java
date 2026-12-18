package com.lab.module.workstation.entity;

/**
 * Enumeration of workstation types.
 */
public enum WorkstationType {
    SEAT,
    DOOR,
    WINDOW;


    public boolean isOccupiable() {
        return this == SEAT;
    }
}

