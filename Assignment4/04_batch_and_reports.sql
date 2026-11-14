-- ============================================================
-- 04_batch_and_reports.sql   (Phase 3: Batch processing and reports)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- ============================================================
SET SERVEROUTPUT ON;

--=============================================================
--Phase 3: Batch Processing and Reports with Cursors 
--PROCEDURE: pr_recalculate_all_gpas
--Purpose : recalculates GPAs of all Active students with enough graded courses
--Params  : p_min_graded IN NUMBER DEFAULT 1,p_changed OUT NUMBER, p_unchanged OUT NUMBER
--Rules   : R7, R8, R9
--Author :Nadia Niyompano | ID:29124
--===============================================================
--3.1:pr_recalculate_all_gpas
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
p_min_graded IN NUMBER DEFAULT 1,
p_changed OUT NUMBER,
p_unchanged  OUT NUMBER)IS
    
v_graded NUMBER;
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN
p_changed   := 0;
p_unchanged := 0;

FOR s IN (SELECT student_id FROM students WHERE status = 'Active') LOOP
SELECT COUNT(score) INTO v_graded FROM   enrollments
WHERE  student_id = s.student_id;

IF v_graded >= p_min_graded THEN
pr_recalculate_gpa(s.student_id, v_old, v_new);
 IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
  p_changed := p_changed + 1;
 ELSE
 p_unchanged := p_unchanged + 1;
 END IF;
END IF;
END LOOP;
END pr_recalculate_all_gpas;
/

--================================================================
-- PROCEDURE: pr_course_report
-- Purpose : prints enrollment and grade statistics per course
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
-- Rules   : R6 (grades), uses fn_seats_left
-- Author  : Nadia Niyompano | ID:29124
--
--3.2: pr_course_report
--============================================================
CREATE OR REPLACE PROCEDURE pr_course_report(
p_department IN VARCHAR2 DEFAULT NULL)IS
  CURSOR course_cur IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL
       OR  department = p_department
    ORDER  BY course_code;

  CURSOR enr_cur (p_course_id NUMBER) IS
    SELECT score, grade
    FROM   enrollments
    WHERE  course_id = p_course_id;

  course_rec   course_cur%ROWTYPE;
  enr_rec      enr_cur%ROWTYPE;

  v_graded     NUMBER;
  v_score_sum  NUMBER;
  v_a          NUMBER;
  v_b          NUMBER;
  v_c          NUMBER;
  v_d          NUMBER;
  v_f          NUMBER;
  v_avg        NUMBER;

  v_courses    NUMBER := 0;
  v_tot_enr    NUMBER := 0;
  v_tot_graded NUMBER := 0;
  v_tot_score  NUMBER := 0;
  v_tot_avg    NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('==================================================');
  DBMS_OUTPUT.PUT_LINE('COURSE REPORT - Department: ' || NVL(p_department, 'ALL'));
  DBMS_OUTPUT.PUT_LINE('==================================================');

  OPEN course_cur;
  LOOP
    FETCH course_cur INTO course_rec;
    EXIT WHEN course_cur%NOTFOUND;

    v_courses   := v_courses + 1;
    v_graded    := 0;
    v_score_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;


    OPEN enr_cur(course_rec.course_id);
    LOOP
      FETCH enr_cur INTO enr_rec;
      EXIT WHEN enr_cur%NOTFOUND;

      v_tot_enr := v_tot_enr + 1;

      IF enr_rec.score IS NOT NULL THEN
        v_graded    := v_graded + 1;
        v_score_sum := v_score_sum + enr_rec.score;
      END IF;

      CASE enr_rec.grade
        WHEN 'A' THEN v_a := v_a + 1;
        WHEN 'B' THEN v_b := v_b + 1;
        WHEN 'C' THEN v_c := v_c + 1;
        WHEN 'D' THEN v_d := v_d + 1;
        WHEN 'F' THEN v_f := v_f + 1;
        ELSE NULL;                      
      END CASE;
    END LOOP;
    CLOSE enr_cur;


    IF v_graded > 0 THEN
      v_avg := ROUND(v_score_sum / v_graded, 2);
    ELSE
      v_avg := NULL;
    END IF;

    v_tot_graded := v_tot_graded + v_graded;
    v_tot_score  := v_tot_score + v_score_sum;

    DBMS_OUTPUT.PUT_LINE(course_rec.course_code || ' - ' || course_rec.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor : ' || course_rec.instructor);
    DBMS_OUTPUT.PUT_LINE('  Seats left : ' || fn_seats_left(course_rec.course_id));
    DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded);
    DBMS_OUTPUT.PUT_LINE('  Average    : ' || NVL(TO_CHAR(v_avg), 'No scores yet'));
    DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                         ' D=' || v_d || ' F=' || v_f);
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
  END LOOP;
  CLOSE course_cur;


IF v_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for ' || NVL(p_department, 'ALL'));
ELSE
IF v_tot_graded > 0 THEN
v_tot_avg := ROUND(v_tot_score / v_tot_graded, 2);
END IF;
DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'ALL') || '): ' ||
                         v_courses || ' courses | ' || v_tot_enr || ' enrollments | ' ||
                         v_tot_graded || ' graded | average ' ||
                         NVL(TO_CHAR(v_tot_avg), 'n/a'));
END IF;
DBMS_OUTPUT.PUT_LINE('==================================================');

EXCEPTION
WHEN OTHERS THEN
IF enr_cur%ISOPEN    THEN CLOSE enr_cur;    END IF;
IF course_cur%ISOPEN THEN CLOSE course_cur; END IF;
DBMS_OUTPUT.PUT_LINE('Error in pr_course_report: ' || SQLERRM);
RAISE;
END pr_course_report;
/

SET SERVEROUTPUT ON;
BEGIN
  pr_course_report('Computer Science');            
  pr_course_report(p_department => 'English');      
  pr_course_report;                                
END;
/