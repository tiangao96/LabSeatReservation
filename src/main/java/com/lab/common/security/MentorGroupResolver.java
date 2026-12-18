package com.lab.common.security;

/**
 * Strategy for resolving mentor group id/name/nano-id.
 */
public interface MentorGroupResolver {
    public String resolveNanoId(Long var1);

    public String resolveName(Long var1);

    public Long resolveMentorGroupId(String var1);
}

