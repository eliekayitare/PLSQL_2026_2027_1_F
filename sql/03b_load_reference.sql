-- =====================================================================
-- 03b_load_reference.sql : clean and load courses, presentations, assessments
-- Run on EMPTY target tables (to redo it, rerun 02_tables.sql first).
-- =====================================================================



create or replace procedure pr_load_courses is
    v_read number := 0; 
    v_loaded number := 0;
    v_rejected number := 0;
    v_module varchar2(50);
    v_pres varchar2(50);
    v_len number;
    v_reason varchar2(200);
begin
    for r in (select * from stg_courses order by code_module, code_presentation) loop
        v_read := v_read + 1;
        v_reason := NULL;
        v_module := fn_clean_text(r.code_module);
        v_pres := fn_clean_text(r.code_presentation);
        v_len := fn_to_number(r.module_presentation_length);

        if v_module is null or v_pres is null then
            v_reason := 'Missing course code or presentation code';
        elsif v_len is null or v_len <= 0 then 
            v_reason := 'missing or invalid presentation lenght';
        end if;

        if v_reason is null then 
            begin 
                -- add the course the first time we see it 
                insert into courses (course_code)
                select v_module from dual
                where not exists (select 1 from courses where course_code = v_module);

                insert into course_presentations (course_code, presentation_code, length_days)
                values(v_module, v_pres, v_len);
                v_loaded := v_loaded + 1;

            exception
                when dup_val_on_index then
                    v_reason := 'duplicate presentation';
                end;
        end if;

        if v_reason is not null then
            v_rejected := v_rejected + 1;
            pr_reject('STG_COURSES', r.stg_row_id, v_reason, r.code_module || '|' || r.code_presentation || '|' || r.module_presentation_length);
        end if;
    end loop;

    pr_log_load('COURSE PRESENTATIONS', v_read, v_loaded, v_rejected);
end pr_load_courses;
/




begin 
    PR_LOAD_COURSES;
    PR_LOAD_ASSESSMENTS;
end;
/


SELECT 'courses' AS tbl, COUNT(*) AS n, 7 AS expected FROM courses
UNION ALL SELECT 'course_presentations', COUNT(*), 22 FROM course_presentations
UNION ALL SELECT 'assessments', COUNT(*), 206 FROM assessments
UNION ALL SELECT 'rejected_rows', COUNT(*), 0 FROM rejected_rows;

SELECT table_name, rows_read, rows_loaded, rows_rejected, rows_flagged FROM load_report;

commit;











CREATE OR REPLACE PROCEDURE pr_load_assessments IS
  v_read NUMBER := 0;  v_loaded NUMBER := 0;  v_rejected NUMBER := 0;  v_flagged NUMBER := 0;
  v_cp_id  course_presentations.course_pres_id%TYPE;
  v_id     NUMBER;
  v_type   VARCHAR2(50);
  v_due    NUMBER;
  v_weight NUMBER;
  v_reason VARCHAR2(200);
BEGIN
  FOR r IN (SELECT * FROM stg_assessments ORDER BY stg_row_id) LOOP
    v_read   := v_read + 1;
    v_reason := NULL;
    v_id     := fn_to_number(r.id_assessment);
    v_type   := fn_clean_text(r.assessment_type);
    v_due    := fn_to_number(r.assessment_date);   -- NULL is allowed (deadline unknown)
    v_weight := fn_to_number(r.weight);

    -- find the presentation this assessment belongs to
    BEGIN
      SELECT course_pres_id INTO v_cp_id
      FROM   course_presentations
      WHERE  course_code       = fn_clean_text(r.code_module)
        AND  presentation_code = fn_clean_text(r.code_presentation);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_cp_id := NULL;
    END;

    IF v_id IS NULL THEN
      v_reason := 'missing or invalid assessment id';
    ELSIF v_cp_id IS NULL THEN
      v_reason := 'presentation not found';
    ELSIF v_type IS NULL OR v_type NOT IN ('TMA', 'CMA', 'Exam') THEN
      v_reason := 'invalid assessment type';
    ELSIF v_weight IS NULL OR v_weight NOT BETWEEN 0 AND 100 THEN
      v_reason := 'missing or invalid weight';
    END IF;

    IF v_reason IS NULL THEN
      BEGIN
        INSERT INTO assessments (assessment_id, course_pres_id, assessment_type, due_day, weight)
        VALUES (v_id, v_cp_id, v_type, v_due, v_weight);
        v_loaded := v_loaded + 1;
        IF v_due IS NULL THEN
          v_flagged := v_flagged + 1;               -- loaded, but flagged: no deadline
        END IF;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          v_reason := 'duplicate assessment id';
      END;
    END IF;

    IF v_reason IS NOT NULL THEN
      v_rejected := v_rejected + 1;
      pr_reject('STG_ASSESSMENTS', r.stg_row_id, v_reason,
                r.code_module || '|' || r.code_presentation || '|' || r.id_assessment || '|' ||
                r.assessment_type || '|' || r.assessment_date || '|' || r.weight);
    END IF;
  END LOOP;

  pr_log_load('ASSESSMENTS', v_read, v_loaded, v_rejected, v_flagged);
END pr_load_assessments;
/

