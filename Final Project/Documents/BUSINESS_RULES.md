# NCD-CARE: the 8 business rules and where each one lives

| # | Rule | Where it is enforced | Error code | Test (script) |
|---|------|----------------------|------------|---------------|
| 1 | Every action checks the role; an inactive account cannot act | `ncd_security_pkg` (`login`, `has_permission`, `require_permission`) called first by every package | -20102 account inactive, -20104 permission denied | 11 (rule 1), 09 |
| 2 | Only a Nurse or Doctor records a screening; only a Doctor diagnoses, makes a care plan or a referral | triggers `trg_screenings_role_bi`, `trg_diagnoses_doctor_bi`, `trg_careplans_doctor_bi`, `trg_referrals_doctor_biu` | -20209, -20203, -20210, -20211 | 11 (rule 2) |
| 3 | BMI 12-70, systolic 70-250, diastolic 40-150, systolic above diastolic; the screening date is not in the future | check constraints `ck_scr_bmi`, `ck_scr_systolic`, `ck_scr_diastolic`, `ck_scr_bp_order`; trigger `trg_screenings_date_bi` | ORA-02290, -20202 | 11 (rule 3) |
| 4 | A patient is at least 18 (setting `min_patient_age`); one screening per patient per day | trigger `trg_patients_age_bi`; unique constraint `uq_scr_patient_day` | -20201, ORA-00001 | 11 (rule 4), 27 |
| 5 | A High risk assessment creates a follow-up within 30 days (setting `followup_window_days`) | triggers `trg_risk_high_followup_aiu`, `trg_followups_window_biu` | -20212 | 11 (rule 5) |
| 6 | A referral needs a High risk assessment or a Confirmed diagnosis; the nurse requests, the doctor refers | trigger `trg_referrals_basis_biu`; package `ncd_referral_request_pkg` (nurse request), `ncd_clinical_pkg.create_referral` (doctor) | -20207, -20331, -20332 | 11 (rule 6), 25 |
| 7 | A follow-up cannot be scheduled in the past; one missed by more than 7 days becomes Defaulted | trigger `trg_followups_date_bi`; job `NCD_DEFAULTED_FOLLOWUP_JOB` (`ncd_followup_job_pkg.mark_defaulted`) | -20206 | 11 (rule 7), 15 |
| 8 | A confirmed diagnosis cannot be deleted; every change needs a reason and is kept in the history | triggers `trg_diagnoses_delete_bd`, `trg_diagnoses_change_bu`, `trg_diagnoses_audit_aiu`, `trg_audit_log_immutable_bud` | -20204, -20205, -20208 | 11 (rule 8) |

## Rules that can be changed without touching code (table `system_config`)
| Setting | Default | Rule |
|---------|---------|------|
| `min_patient_age` | 18 | 4 |
| `followup_window_days` | 30 | 5 |
| defaulted days (follow-up overdue) | 7 | 7 |
| `risk_medium_threshold`, `risk_high_threshold` | 0.135, 0.26 | risk levels |

Changed through `ncd_reference_pkg.set_config` by the admin; every change is written to `audit_log`.

## Live change (defence): script `27_live_rule_change_demo.sql`
1. Register a 19 year old: accepted (minimum 18).
2. Admin changes `min_patient_age` to 21.
3. Register a 19 year old again: refused with -20201.
4. Admin puts the setting back to 18.

Say: "The rule lives in the setting `min_patient_age`; the trigger `trg_patients_age_bi` reads it on every insert."
