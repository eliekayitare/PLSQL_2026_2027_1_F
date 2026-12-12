-- =====================================================================
-- ARMS - support for the website (step 11)
-- ---------------------------------------------------------------------
-- The website (website/app.py) needs rows, not DBMS_OUTPUT text.
-- pkg_web returns each list as a cursor, and every function starts with
-- the same pkg_security.check_access call as the rest of ARMS, so the
-- website cannot show anything the user's role is not allowed to see.
--
-- Run as the ARMS owner after predictionModels.sql.
-- Errors: ORA-20801 unknown student, ORA-20802 search too short,
--         ORA-20803 unknown list type.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_web AS
    -- STUDENT: my own courses, results and grades (VIEW_OWN_RECORD)
    FUNCTION my_record      (p_user_id IN NUMBER) RETURN SYS_REFCURSOR;

    -- REGISTRAR: find any student, open any record (VIEW_ANY_RECORD)
    FUNCTION find_students  (p_user_id IN NUMBER, p_search IN VARCHAR2) RETURN SYS_REFCURSOR;
    FUNCTION student_record (p_user_id IN NUMBER, p_student_id IN NUMBER) RETURN SYS_REFCURSOR;

    -- INSTRUCTOR: students I teach now or taught before (VIEW_MY_STUDENTS)
    -- p_which = 'CURRENT', 'FORMER' or 'ALL'
    FUNCTION my_students    (p_user_id IN NUMBER, p_which IN VARCHAR2 DEFAULT 'ALL',
                             p_search  IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR;

    -- REGISTRAR: grade changes waiting for a decision (APPROVE_GRADE_CHANGE)
    FUNCTION pending_changes (p_user_id IN NUMBER) RETURN SYS_REFCURSOR;

    -- ADMIN / REGISTRAR: latest audit rows (VIEW_AUDIT)
    FUNCTION audit_history  (p_user_id IN NUMBER, p_table IN VARCHAR2 DEFAULT NULL,
                             p_rows    IN NUMBER DEFAULT 50) RETURN SYS_REFCURSOR;

    -- ADMIN: all users, without password data (MANAGE_USERS)
    FUNCTION users          (p_user_id IN NUMBER) RETURN SYS_REFCURSOR;
END pkg_web;
/

CREATE OR REPLACE PACKAGE BODY pkg_web AS

    -- One student's courses, as the student or the registrar sees them
    FUNCTION record_of (p_student_id NUMBER) RETURN SYS_REFCURSOR IS
        v_cur SYS_REFCURSOR;
    BEGIN
        OPEN v_cur FOR
            SELECT e.term,
                   c.title                                    AS course,
                   c.credit_hours                             AS credits,
                   NVL(e.final_result, 'In progress')         AS final_result,
                   TRIM(g.grade)                              AS grade,
                   g.comments,
                   e.enrollment_date,
                   e.unregistration_date                      AS withdrew_on
            FROM   Enrollments e
            JOIN   Courses     c ON c.course_id = e.course_id
            LEFT JOIN Terms    t ON t.term_name = e.term
            LEFT JOIN Grades   g ON g.student_id = e.student_id
                                AND g.course_id  = e.course_id
                                AND g.term       = e.term
            WHERE  e.student_id = p_student_id
            ORDER  BY t.start_date NULLS LAST, e.term, c.title;
        RETURN v_cur;
    END record_of;

    PROCEDURE check_student (p_student_id NUMBER) IS
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_count FROM Students WHERE student_id = p_student_id;
        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20801, 'There is no student ' || p_student_id || '.');
        END IF;
    END check_student;

    FUNCTION my_record (p_user_id IN NUMBER) RETURN SYS_REFCURSOR IS
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_OWN_RECORD');
        RETURN record_of(pkg_security.student_id_of(p_user_id));
    END my_record;

    FUNCTION find_students (p_user_id IN NUMBER, p_search IN VARCHAR2) RETURN SYS_REFCURSOR IS
        v_search VARCHAR2(100) := UPPER(TRIM(p_search));
        v_cur    SYS_REFCURSOR;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_ANY_RECORD');
        IF v_search IS NULL OR LENGTH(v_search) < 2 THEN
            RAISE_APPLICATION_ERROR(-20802, 'Type at least 2 characters of a name or an ID.');
        END IF;
        OPEN v_cur FOR
            SELECT s.student_id, s.name, s.enrollment_status,
                   (SELECT COUNT(*) FROM Enrollments e WHERE e.student_id = s.student_id) AS courses
            FROM   Students s
            WHERE  UPPER(s.name) LIKE '%' || v_search || '%'
            OR     TO_CHAR(s.student_id) = v_search
            ORDER  BY s.student_id
            FETCH FIRST 50 ROWS ONLY;
        RETURN v_cur;
    END find_students;

    FUNCTION student_record (p_user_id IN NUMBER, p_student_id IN NUMBER) RETURN SYS_REFCURSOR IS
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_ANY_RECORD');
        check_student(p_student_id);
        RETURN record_of(p_student_id);
    END student_record;

    FUNCTION my_students (p_user_id IN NUMBER, p_which IN VARCHAR2 DEFAULT 'ALL',
                          p_search  IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR IS
        v_iid    NUMBER;
        v_which  VARCHAR2(10)  := UPPER(NVL(p_which, 'ALL'));
        v_search VARCHAR2(100) := UPPER(TRIM(p_search));
        v_cur    SYS_REFCURSOR;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_MY_STUDENTS');
        IF v_which NOT IN ('CURRENT', 'FORMER', 'ALL') THEN
            RAISE_APPLICATION_ERROR(-20803, 'List must be CURRENT, FORMER or ALL.');
        END IF;
        v_iid := pkg_security.instructor_id_of(p_user_id);
        OPEN v_cur FOR
            SELECT student_id, name, enrollment_status, courses, last_term, relationship
            FROM  (SELECT student_id,
                          student_name                                           AS name,
                          enrollment_status,
                          COUNT(*)                                               AS courses,
                          MAX(term) KEEP (DENSE_RANK LAST ORDER BY term_end)     AS last_term,
                          MAX(term_end)                                          AS last_end,
                          CASE WHEN MAX(term_end) < TRUNC(SYSDATE)
                               THEN 'FORMER' ELSE 'CURRENT' END                  AS relationship
                   FROM   v_instructor_student_history
                   WHERE  instructor_id = v_iid
                   AND   (v_search IS NULL
                          OR UPPER(student_name) LIKE '%' || v_search || '%'
                          OR TO_CHAR(student_id) = v_search)
                   GROUP  BY student_id, student_name, enrollment_status)
            WHERE  v_which = 'ALL' OR relationship = v_which
            ORDER  BY last_end DESC, name
            FETCH FIRST 500 ROWS ONLY;
        RETURN v_cur;
    END my_students;

    FUNCTION pending_changes (p_user_id IN NUMBER) RETURN SYS_REFCURSOR IS
        v_cur SYS_REFCURSOR;
    BEGIN
        pkg_security.check_access(p_user_id, 'APPROVE_GRADE_CHANGE');
        OPEN v_cur FOR
            SELECT r.request_id, s.name AS student, c.title AS course, g.term,
                   r.old_grade, r.new_grade, r.reason,
                   u.full_name AS requested_by, r.requested_at
            FROM   Grade_Change_Requests r
            JOIN   Grades    g ON g.grade_id   = r.grade_id
            JOIN   Students  s ON s.student_id = g.student_id
            JOIN   Courses   c ON c.course_id  = g.course_id
            LEFT JOIN App_Users u ON u.user_id = r.requested_by
            WHERE  r.status = 'PENDING'
            ORDER  BY r.requested_at;
        RETURN v_cur;
    END pending_changes;

    FUNCTION audit_history (p_user_id IN NUMBER, p_table IN VARCHAR2 DEFAULT NULL,
                            p_rows    IN NUMBER DEFAULT 50) RETURN SYS_REFCURSOR IS
        v_cur SYS_REFCURSOR;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_AUDIT');
        OPEN v_cur FOR
            SELECT audit_id, changed_at, table_name, action, record_key,
                   old_values, new_values, app_username, program
            FROM   Audit_Log
            WHERE  p_table IS NULL OR table_name = UPPER(p_table)
            ORDER  BY audit_id DESC
            FETCH FIRST LEAST(NVL(p_rows, 50), 500) ROWS ONLY;
        RETURN v_cur;
    END audit_history;

    FUNCTION users (p_user_id IN NUMBER) RETURN SYS_REFCURSOR IS
        v_cur SYS_REFCURSOR;
    BEGIN
        pkg_security.check_access(p_user_id, 'MANAGE_USERS');
        OPEN v_cur FOR
            SELECT user_id, username, full_name, role_code AS role, status,
                   CASE WHEN student_id    IS NOT NULL THEN 'student '    || student_id
                        WHEN instructor_id IS NOT NULL THEN 'instructor ' || instructor_id
                   END                                               AS linked_to,
                   CASE WHEN password_hash IS NULL THEN 'not set'
                        WHEN failed_logins >= 5    THEN 'LOCKED'
                        ELSE 'set' END                               AS password,
                   last_login_at
            FROM   App_Users
            ORDER  BY user_id;
        RETURN v_cur;
    END users;

END pkg_web;
/

SHOW ERRORS PACKAGE BODY pkg_web

-- Forget the logged-in user, so later direct SQL is recorded as such
EXEC pkg_security.log_out;
