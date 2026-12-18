package com.lab.common.security;

/**
 * Lightweight record holding a user's id, nano-id and name.
 */
public record UserBrief(Long userId, String nanoId, String name) {
}
