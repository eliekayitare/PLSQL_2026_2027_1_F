/* =====================================================================
   File    : 18_check_step6.sql          Run as: LFS_OWNER
   Purpose : One check panel for everything Step 6 needs. Each line compares
             a real result with the expected value: PASS or FAIL.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v NUMBER;
  v_fail PLS_INTEGER := 0;

  PROCEDURE chk (p_label VARCHAR2, p_actual NUMBER, p_expected NUMBER) IS
  BEGIN
    IF p_actual = p_expected THEN
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_label, 50) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_label, 50) || p_actual || '   (expected ' || p_expected || ')');
    END IF;
  END chk;
BEGIN
  DBMS_OUTPUT.PUT_LINE('===== STEP 6 CHECK PANEL =====');

  -- data still exactly as validated in Steps 2-3
  SELECT COUNT(*) INTO v FROM stg_lfs_raw;                     chk('Rows staged', v, 724015);
  SELECT COUNT(*) INTO v FROM respondent;                      chk('Rows loaded (respondents)', v, 433443);
  SELECT COUNT(*) INTO v FROM rejected_record WHERE reject_category <> 'OUT_OF_SCOPE';
                                                               chk('Rows rejected', v, 166);
  SELECT COUNT(*) INTO v FROM rejected_record WHERE reject_category = 'OUT_OF_SCOPE';
                                                               chk('Rows excluded (under 16)', v, 290406);
  SELECT ROUND(SUM(CASE WHEN status_id = 2 THEN survey_weight END)) INTO v
  FROM   respondent WHERE survey_year = 2021;                  chk('2021 unemployed = NISR official', v, 878929);

  -- the new sector data
  SELECT COUNT(*) INTO v FROM sector;                          chk('Sectors (ISIC sections)', v, 21);
  SELECT COUNT(*) INTO v FROM respondent WHERE status_id = 1 AND sector_id IS NOT NULL;
                                                               chk('Employed people with a sector', v, 214850);
  SELECT COUNT(*) INTO v FROM respondent WHERE status_id <> 1 AND sector_id IS NOT NULL;
                                                               chk('Non-employed with a sector (must be 0)', v, 0);

  -- the objects of this step
  SELECT COUNT(*) INTO v FROM user_objects
  WHERE  status = 'VALID' AND (object_name LIKE 'V\_Q_\_%' ESCAPE '\' OR object_name = 'V_LF_BASE');
                                                               chk('Answer views VALID', v, 10);
  SELECT COUNT(*) INTO v FROM user_objects WHERE status = 'INVALID';
                                                               chk('INVALID objects (must be 0)', v, 0);

  -- the answers (latest year 2025)
  SELECT youth_rate INTO v FROM v_q1_trend WHERE survey_year = 2025;        chk('Q1 youth unemployment 2025', v, 14.7);
  SELECT youth_participation INTO v FROM v_q1_trend WHERE survey_year = 2025; chk('Q1 youth participation 2025', v, 61.1);
  SELECT youth_rate INTO v FROM v_q2_by_sex WHERE survey_year = 2025 AND sex = 'Female';
                                                               chk('Q2 young women 2025', v, 17.44);
  SELECT youth_rate INTO v FROM v_q2_by_sex WHERE survey_year = 2025 AND sex = 'Male';
                                                               chk('Q2 young men 2025', v, 12.26);
  SELECT youth_rate INTO v FROM v_q3_by_education WHERE survey_year = 2025 AND edu_level_id = 4;
                                                               chk('Q3 upper secondary 2025', v, 22.55);
  SELECT youth_rate INTO v FROM v_q4_high_risk_groups WHERE survey_year = 2025 AND rank_in_year = 1;
                                                               chk('Q4 highest group 2025', v, 24.98);
  SELECT jobs INTO v FROM v_q5_jobs_by_sector
  WHERE  survey_year = 2025 AND sector_name LIKE 'Transport%'; chk('Q5 transport jobs 2025', v, 332013);
  SELECT COUNT(*) INTO v FROM v_q5_sector_evidence WHERE evidence_score = 3;
                                                               chk('Q5 sectors meeting all 3 criteria', v, 4);
  SELECT DISTINCT national_growth_pct INTO v FROM v_q5_sector_evidence;
                                                               chk('Q5 national job growth 2021-2025 (%)', v, 45.2);

  DBMS_OUTPUT.PUT_LINE('==============================');
  DBMS_OUTPUT.PUT_LINE(CASE WHEN v_fail = 0 THEN 'ALL CHECKS PASSED'
                            ELSE v_fail || ' CHECK(S) FAILED - send this panel' END);
END;
/

-- the evidence table itself (for the screenshot)
SELECT sector_name, jobs, growth_pct, youth_share, median_income, evidence_score, evidence
FROM   v_q5_sector_evidence
WHERE  evidence_score IS NOT NULL
ORDER  BY evidence_score DESC, growth_pct DESC;
