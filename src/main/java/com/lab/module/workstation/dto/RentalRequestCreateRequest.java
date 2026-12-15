package com.lab.module.workstation.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import java.util.List;

/**
 * Workstation rental request payload.
 * Mentor-group monthly rental: mentorGroupNanoId is required, the student fields are optional.
 * Public student application: studentName/studentNo/gradeName/mentorName are required and it uses the public channel.
 */
public class RentalRequestCreateRequest {
    private String labNanoId;
    @NotEmpty(message = "Select at least one workstation")
    private List<String> workstationNanoIds;
    @NotBlank(message = "Start month must not be empty")
    private String startMonth;
    @NotBlank(message = "End month must not be empty")
    private String endMonth;
    @NotBlank(message = "Applicant mentor group must not be empty")
    private String mentorGroupNanoId;
    private String reason;
    /** Student application: full name */
    private String studentName;
    /** Student application: student number */
    private String studentNo;
    /** Student application: cohort year (e.g. the 2023 intake) */
    private String gradeName;
    /** Student application: mentor name */
    private String mentorName;

    public RentalRequestCreateRequest() {
    }

    public String getLabNanoId() {
        return this.labNanoId;
    }

    public List<String> getWorkstationNanoIds() {
        return this.workstationNanoIds;
    }

    public String getStartMonth() {
        return this.startMonth;
    }

    public String getEndMonth() {
        return this.endMonth;
    }

    public String getMentorGroupNanoId() {
        return this.mentorGroupNanoId;
    }

    public String getReason() {
        return this.reason;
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

    public void setLabNanoId(String labNanoId) {
        this.labNanoId = labNanoId;
    }

    public void setWorkstationNanoIds(List<String> workstationNanoIds) {
        this.workstationNanoIds = workstationNanoIds;
    }

    public void setStartMonth(String startMonth) {
        this.startMonth = startMonth;
    }

    public void setEndMonth(String endMonth) {
        this.endMonth = endMonth;
    }

    public void setMentorGroupNanoId(String mentorGroupNanoId) {
        this.mentorGroupNanoId = mentorGroupNanoId;
    }

    public void setReason(String reason) {
        this.reason = reason;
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
}
