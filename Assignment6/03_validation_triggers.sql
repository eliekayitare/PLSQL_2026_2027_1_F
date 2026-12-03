----==========================================================
----FILE   : 03_validation_triggers.sql
----Phase  : 2 (Row-level validation triggers, BEFORE)
----Author : Nurssah Ufitinema | ID: 29584
----Run    : after 01_setup_and_baseline.sql and 02_trg_support_pkg.sql
----==========================================================

SET SERVEROUTPUT ON;

-----Small check before we start. These are the status values that
----already exist in STUDENTS. Rule R1 only allows Active, Inactive,
----Suspended and Graduated. If you see another value here, tell me.
SELECT students.status, COUNT(*) AS number_of_students
FROM   students
GROUP BY students.status
ORDER BY students.status;

---===========================================
----TRIGGER : trg_students_validate
----Table : STUDENTS
----Timing : BEFORE | Level: ROW
----Events : INSERT OR UPDATE
----Rules : R1
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
----Clean the names and the e-mail.
----TRIM removes spaces, INITCAP makes "jane" become "Jane",
----LOWER makes the e-mail small letters.
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

----When no status is given, the student becomes Active.
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_active_status;
    END IF;

----The status must be one of the four allowed values.
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Status ' || :NEW.status || ' is not allowed');
    END IF;

----Check the e-mail only when there is one.
    IF :NEW.email IS NOT NULL THEN
----INSTR gives 0 when the letter is not found.
IF INSTR(:NEW.email, '@') = 0 THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_student, 'E-mail ' || :NEW.email || ' has no @');
----we look for the dot only after the @ sign.
ELSIF INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0 THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_student, 'E-mail ' || :NEW.email || ' has no dot after the @');
END IF;
END IF;
END trg_students_validate;
/

----===========================================
----TRIGGER : trg_enrollments_before_insert
----Table : ENROLLMENTS
----Timing : BEFORE | Level: ROW
----Events : INSERT
----Rules : R2, R3, R11
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
----these variables keep the values we look up.
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
----R2, fill the date and the status when they are missing.
IF :NEW.enrollment_date IS NULL THEN
 :NEW.enrollment_date := SYSDATE;
END IF;
IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_active_status;
 END IF;

----look up the student and the course.
----If one is not found, we stop here and the foreign key
----gives its own error (we do not repeat that check).
BEGIN
SELECT students.status, students.gpa INTO   v_student_status, v_student_gpa FROM  students 
WHERE  students.student_id = :NEW.student_id;

SELECT courses.course_code INTO   v_course_code FROM   courses WHERE  courses.course_id = :NEW.course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
 RETURN;
END;

----R3, only an Active student can be enrolled.
IF NVL(v_student_status, 'None') <> reg_constants_pkg.c_active_status THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_student_not_active,
'Student ' || :NEW.student_id || ' is ' || NVL(v_student_status, 'unknown'));
END IF;

----R11, a 500-level course needs a GPA of at least 3.0.
----The last three letters of the course code give the level.
IF TO_NUMBER(SUBSTR(v_course_code, -3)) >= reg_constants_pkg.c_500_level
AND NVL(v_student_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_gpa_too_low,
 'Student ' || :NEW.student_id || ' has GPA ' || TO_CHAR(NVL(v_student_gpa, 0), 'FM0.00')
 || ' but ' || v_course_code || ' needs ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.00'));
END IF;
END;
/

----===========================================
----TRIGGER : trg_enrollments_score
----Table : ENROLLMENTS
----Timing : BEFORE | Level: ROW
----Events : INSERT OR UPDATE OF score, grade
----Rules : R5, R6
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
----R6, a grade cannot be set alone on a new row.
IF INSERTING AND :NEW.score IS NULL AND :NEW.grade IS NOT NULL THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_grade_change, 'A grade needs a score');
END IF;
---R6, an UPDATE that changes the grade but not the score is rejected.
IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_grade_change, 'Change the score, the grade is calculated');
END IF;

-----R5, the score must be between 0 and 100.
IF :NEW.score IS NOT NULL
AND (:NEW.score < reg_constants_pkg.c_min_score OR :NEW.score > reg_constants_pkg.c_max_score) THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_score, 'Score ' || :NEW.score || ' is not between '
|| reg_constants_pkg.c_min_score || ' and ' || reg_constants_pkg.c_max_score);
END IF;

---- R5, round the score to the nearest 0.5.
----Then the grade is always calculated from the score.
----(both functions return NULL when the score is NULL)
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END;
/

----===========================================
----TRIGGER : trg_courses_protect
----Table : COURSES
----Timing : BEFORE | Level: ROW
----Events : DELETE OR UPDATE OF max_students
----Rules : R9
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
-----keeps the number of enrollments we count.
    v_count NUMBER;
BEGIN
IF DELETING THEN
--count all enrollments of this course (any status).
SELECT COUNT(*)INTO   v_count FROM   enrollments WHERE  enrollments.course_id = :OLD.course_id;

----a course with enrollments cannot be deleted.
IF v_count > 0 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:OLD.course_code || ' still has ' || v_count || ' enrollments');
END IF;

ELSIF UPDATING THEN
----count only the Active enrollments of this course.
SELECT COUNT(*)INTO   v_count FROM   enrollments  WHERE enrollments.course_id = :OLD.course_id
 AND enrollments.status = reg_constants_pkg.c_active_status;

----the new max_students cannot be lower than that number.
IF :NEW.max_students < v_count THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low, :OLD.course_code || ' has ' || v_count
|| ' Active enrollments, new limit is ' || :NEW.max_students);
 END IF;
 END IF;
END;
/

----check that the four triggers are created and ENABLED.
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER BY trigger_name;

----if a trigger shows an error, run this to see the reason.
SELECT name, line, text
FROM   user_errors
WHERE  type = 'TRIGGER'
ORDER BY name, sequence;

----==========================================================
----TESTS for Phase 2 (all changes are undone with ROLLBACK at the end)
----==========================================================

----Test 2.1a: a good student, spaces and big letters are cleaned
DECLARE
    v_id         NUMBER;
    v_first_name students.first_name%TYPE;
    v_last_name  students.last_name%TYPE;
    v_email      students.email%TYPE;
    v_status     students.status%TYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 2.1a: clean student ---');
SELECT MAX(students.student_id) + 1 INTO v_id FROM students;

INSERT INTO students (student_id, first_name, last_name, email)
VALUES (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

SELECT students.first_name, students.last_name, students.email, students.status
INTO   v_first_name, v_last_name, v_email, v_status
FROM   students
WHERE  students.student_id = v_id;

DBMS_OUTPUT.PUT_LINE('Stored: ' || v_first_name || ' / ' || v_last_name|| ' / ' || v_email || ' / ' || v_status);
DBMS_OUTPUT.PUT_LINE('Expected: Jane / Doe / jane.doe@email.com / Active');
END;
/

----Test 2.1b: bad e-mail, expect -20101
DECLARE
    v_id NUMBER;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 2.1b: bad e-mail ---');
SELECT MAX(students.student_id) + 1 INTO v_id FROM students;
INSERT INTO students (student_id, first_name, last_name, email)
VALUES (v_id, 'Bad', 'Email', 'jane.doe-at-email');
DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
END IF;
END;
/

----Test 2.1c: bad status, expect -20101
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 2.1c: bad status ---');
UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
 WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
END IF;
END;
/

----Test 2.2a: enrollment without date and status

DECLARE
    v_id     NUMBER;
    v_date   enrollments.enrollment_date%TYPE;
    v_status enrollments.status%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.2a: default date and status ---');
    v_id := enrollment_seq.NEXTVAL;

    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1002, 103);

    SELECT enrollment_date, status
    INTO v_date, v_status
    FROM enrollments
    WHERE enrollment_id = v_id;

    DBMS_OUTPUT.PUT_LINE('Stored date: ' || TO_CHAR(v_date, 'DD-MON-YYYY') || ' | status: ' || v_status);
END;
/


----Test 2.2b: GPA too low, expect -20109
DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.2b: GPA too low ---');
    v_id := enrollment_seq.NEXTVAL;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1016, 110);
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

----Test 2.2c: student not Active, expect -20102
DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.2c: student not active ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    v_id := enrollment_seq.NEXTVAL;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1049, 105);
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

----Test 2.3a: score 87.3 becomes 87.5 and grade B
DECLARE
    v_id    NUMBER;
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.3a: rounding ---');
----find the enrollment made in test 2.2a with SQL.
SELECT MAX(enrollments.enrollment_id) INTO   v_id FROM   enrollments WHERE  enrollments.student_id = 1010
AND enrollments.course_id = 103;

UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;

SELECT enrollments.score, enrollments.grade INTO   v_score, v_grade FROM   enrollments WHERE  enrollments.enrollment_id = v_id;

DBMS_OUTPUT.PUT_LINE('Stored score: ' || v_score || ' | grade: ' || v_grade);
DBMS_OUTPUT.PUT_LINE('Expected: 87.5 | B');
END;
/

----Test 2.3b: score 105, expect -20104
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.3b: invalid score ---');
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

----Test 2.3c: change the grade alone, expect -20105
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.3c: grade change ---');
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

----Test 2.4a: delete a course that has enrollments, expect -20106
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.4a: delete course in use ---');
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

----Test 2.4b: max_students = 3 is allowed (course 115 has 3 Active enrollments)
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.4b: capacity 3 allowed ---');
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('PASS: update allowed');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
END;
/

----Test 2.4c: max_students = 2 is too low, expect -20107
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2.4c: capacity 2 too low ---');
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
            DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
        END IF;
END;
/

-----undo every test change, so the data stays as it was.
ROLLBACK;

