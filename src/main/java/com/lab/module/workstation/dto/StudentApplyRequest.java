package com.lab.module.workstation.dto;

import jakarta.validation.constraints.NotBlank;

/**
 * Public (unauthenticated) student workstation application payload.
 */
public class StudentApplyRequest {
    @NotBlank(message = "Laboratory must not be empty")
    private String labNanoId;
    @NotBlank(message = "Please select a workstation")
    private String workstationNanoId;
    @NotBlank(message = "Name must not be empty")
    private String studentName;
    @NotBlank(message = "Student ID must not be empty")
    private String studentNo;
    @NotBlank(message = "Grade must not be empty")
    private String gradeName;
    @NotBlank(message = "Mentor must not be empty")
    private String mentorName;
    /** Optional: when omitted the mentor group is resolved from the mentor name */
    private String mentorGroupNanoId;
    /** Optional: intended end month as YYYY-MM; defaults to June of the following year */
    private String endMonth;

    public StudentApplyRequest() {
    }

    public String getLabNanoId() {
        return this.labNanoId;
    }

    public String getWorkstationNanoId() {
        return this.workstationNanoId;
    }

    public String getStudentName() {
        return this.studentName;
    }

    public String getStudentNo() {
        return this.studentNo;
    }

    public String getGradeName() {
        return this.gradeName;
    }

    public String getMentorName() {
        return this.mentorName;
    }

    public String getMentorGroupNanoId() {
        return this.mentorGroupNanoId;
    }

    public String getEndMonth() {
        return this.endMonth;
    }

    public void setLabNanoId(String labNanoId) {
        this.labNanoId = labNanoId;
    }

    public void setWorkstationNanoId(String workstationNanoId) {
        this.workstationNanoId = workstationNanoId;
    }

    public void setStudentName(String studentName) {
        this.studentName = studentName;
    }

    public void setStudentNo(String studentNo) {
        this.studentNo = studentNo;
    }

    public void setGradeName(String gradeName) {
        this.gradeName = gradeName;
    }

    public void setMentorName(String mentorName) {
        this.mentorName = mentorName;
    }

    public void setMentorGroupNanoId(String mentorGroupNanoId) {
        this.mentorGroupNanoId = mentorGroupNanoId;
    }

    public void setEndMonth(String endMonth) {
        this.endMonth = endMonth;
    }
}
