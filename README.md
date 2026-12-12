# Academic Records Management System (ARMS)

---

## Team Members

| **Name**      | **ID** |
|---------------|--------|
| **UWASE CATHY** | 29078  |


---

## Project Overview

The **Academic Records Management System (ARMS)** is designed to modernize and simplify the management of academic data within educational institutions. ARMS enhances **efficiency**, **accessibility**, and **data accuracy**, ensuring secure and reliable handling of academic records for all stakeholders, including students, instructors, and administrators.

**Final project at a glance:** real data (OULAD, 239,326 rows), 25 tables, a bulk loader with a reject table, roles and business rules with ORA-20xxx messages, triggers and an audit history, analysis views with 3 findings, a prediction comparing two methods, a read-only AI user and a website with an AI assistant.

- **Demo script (14 points):** [`DEMO.md`](DEMO.md)
- **Findings and prediction:** [`FINDINGS.md`](FINDINGS.md)
- **Dataset:** [`dataset/README.md`](dataset/README.md)
- **How to run everything:** section "Run everything, in this order" below

---

## Problem Statement

### Challenges in Current Systems
- **Manual Management**: Labor-intensive processes prone to delays.
- **Error-Prone Systems**: High risk of data inaccuracies.
- **Limited Scalability**: Inability to meet modern academic needs.

### Proposed Solution
The **Academic Records Management System (ARMS)** offers:
- **Automation**: Streamlined processes for data handling.
- **Centralization**: Unified platform for all academic data.
- **Improved Accessibility**: Role-based access for students, instructors, and administrators.

---

## Project Objectives

1. **Centralized Data Storage**: A unified database to manage student information, courses, grades, and instructor data.
2. **Role-Based Accessibility**: Secure and transparent access for all stakeholders.
3. **Data Integrity**: Automated processes to maintain accurate and consistent records.
4. **Enhanced Analytics**: Tools for academic planning and performance tracking.

---

## Project Phases Summary

### **Phase 2: Business Process Modeling**
- **Focus**: Identify and map workflows like enrollment, grading, and instructor assignments.
- **Techniques**: 
  - **Swimlane Diagrams**: Define task responsibilities.
  - **BPMN Diagrams**: Visualize workflows.

**Deliverables**:
- `PHASE 2.docx`: Detailed business processes.
- `swimlanes.png`: Role-based task distribution.
- `bpmn.png`: Workflow visualization.

### **Phase 3: Logical Model Design**
- **Focus**: Design a logical database model with entities, relationships, and constraints.

**Deliverables**:
- `PHASE 3.docx`: Comprehensive database models.
- `FLOW_DIAGRAM.PNG`: Visualization of data structure.

---

## Repository Contents

### Documents
- `PHASE 2.docx`: Business process documentation.
- `PHASE 3.docx`: Logical database design.
- `DEMO.md`: the demo script, point by point.
- `FINDINGS.md`: the three findings, charts and the prediction results.

### Diagrams
1. **Flow Diagram**  
   ![Flow Diagram](FLOW_DIAGRAM.PNG)  

2. **Swimlane Diagram**  
   ![Swimlanes Diagram](swimlanes.png)  

3. **BPMN Diagram**  
   ![BPMN Diagram](bpmn.png)  
## PHASE 4
### Database Setup
1. **Pluggable Database**  
    ![Pluggable Database](plugable.jpg)

2. **Oracle Enterprise Manager**  
   ![OEM](OEM.jpg)  

---
## PHASE 5 & 6
## SQL Queries

### Creating Tables

```sql
-- Create Students table
CREATE TABLE Students (
    student_id INT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    contact_info VARCHAR(255),
    enrollment_status VARCHAR(20) CHECK (enrollment_status IN ('Active', 'Inactive', 'Graduated')),
    enrollment_date DATE
);

-- Create Courses table
CREATE TABLE Courses (
    course_id INT PRIMARY KEY,
    title VARCHAR(100) NOT NULL,
    credit_hours INT CHECK (credit_hours > 0),
    prerequisites VARCHAR(255)
);

-- Create Instructors table
CREATE TABLE Instructors (
    instructor_id INT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    department VARCHAR(100)
);

-- Create Enrollments table
CREATE TABLE Enrollments (
    enrollment_id INT PRIMARY KEY,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    enrollment_date DATE,
    term VARCHAR(20),
    -- No ON DELETE CASCADE: academic history is never erased
    CONSTRAINT fk_enroll_student FOREIGN KEY (student_id) REFERENCES Students(student_id),
    CONSTRAINT fk_enroll_course FOREIGN KEY (course_id) REFERENCES Courses(course_id),
    CONSTRAINT uq_enroll_student_course_term UNIQUE (student_id, course_id, term)  -- retakes allowed
);

-- Create Grades table
CREATE TABLE Grades (
    grade_id INT PRIMARY KEY,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    grade CHAR(2) CONSTRAINT ck_grade_value CHECK (grade IN ('A', 'B', 'C', 'D', 'F', 'P', 'W')),
    term VARCHAR(20),
    comments VARCHAR2(500),
    -- No ON DELETE CASCADE: grades are permanent academic records
    CONSTRAINT fk_grade_student FOREIGN KEY (student_id) REFERENCES Students(student_id),
    CONSTRAINT fk_grade_course FOREIGN KEY (course_id) REFERENCES Courses(course_id),
    UNIQUE (student_id, course_id, term)
);
```
### Inserting data into tables

```sql

-- Insert students using subqueries from another table 
INSERT INTO Students (student_id, name, contact_info, enrollment_status, enrollment_date)
SELECT 
    1, 'Alice Johnson', 'alice@example.com', 'Active', '2022-08-15'
UNION ALL
SELECT 
    2, 'Bob Smith', 'bob@example.com', 'Active', '2021-09-12'
UNION ALL
SELECT 
    3, 'Charlie Davis', 'charlie@example.com', 'Graduated', '2020-05-20'
UNION ALL
SELECT 
    4, 'Diana Clark', 'diana@example.com', 'Active', '2023-01-10'
UNION ALL
SELECT 
    5, 'Ethan Wright', 'ethan@example.com', 'Inactive', '2022-03-01';

-- Insert courses using UNION to add multiple rows
INSERT INTO Courses (course_id, title, credit_hours, prerequisites)
SELECT 
    1, 'Database Management Systems', 3, 'Introduction to Programming'
UNION ALL
SELECT 
    2, 'Data Structures and Algorithms', 4, 'Programming Fundamentals'
UNION ALL
SELECT 
    3, 'Artificial Intelligence', 3, 'Data Structures and Algorithms'
UNION ALL
SELECT 
    4, 'Operating Systems', 3, 'Introduction to Programming'
UNION ALL
SELECT 
    5, 'Computer Networks', 3, 'Operating Systems';

-- Inserting multiple records separately for better readability
INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
VALUES (1, 1, 1, '2022-08-15', 'Fall 2022');

INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
VALUES (2, 2, 2, '2021-09-12', 'Spring 2021');

INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
VALUES (3, 3, 3, '2020-05-20', 'Fall 2019');

INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
VALUES (4, 4, 4, '2023-01-10', 'Spring 2023');

INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
VALUES (5, 5, 5, '2022-03-01', 'Summer 2022');
-- Omitting the `comments` field if it allows NULL (assuming the column allows it to be null)

-- Inserting records into Grades table

INSERT INTO Grades (grade_id, student_id, course_id, grade, term)
VALUES 
    (1, 1, 1, 'A', 'Fall 2022'),
    (2, 2, 2, 'B', 'Spring 2021'),
    (3, 3, 3, 'A', 'Fall 2019'),
    (4, 4, 4, 'C', 'Spring 2023'),
    (5, 5, 5, 'B', 'Summer 2022');

-- Inserting records into Courses_Instructors table

INSERT INTO Courses_Instructors (course_instructor_id, course_id, instructor_id)
VALUES (1, 1, 1);

INSERT INTO Courses_Instructors (course_instructor_id, course_id, instructor_id)
VALUES (2, 2, 2);

INSERT INTO Courses_Instructors (course_instructor_id, course_id, instructor_id)
VALUES (3, 3, 3);

INSERT INTO Courses_Instructors (course_instructor_id, course_id, instructor_id)
VALUES (4, 4, 4);

INSERT INTO Courses_Instructors (course_instructor_id, course_id, instructor_id)
VALUES (5, 5, 5);

-- Inserting records into Department table

-- Insert record for Computer Science Department
INSERT INTO Department (department_id, department_name)
VALUES (1, 'Computer Science');

-- Insert record for Mathematics Department
INSERT INTO Department (department_id, department_name)
VALUES (2, 'Mathematics');

-- Insert record for History Department
INSERT INTO Department (department_id, department_name)
VALUES (3, 'History');

-- Insert record for Physics Department
INSERT INTO Department (department_id, department_name)
VALUES (4, 'Physics');

-- Insert record for Literature Department
INSERT INTO Department (department_id, department_name)
VALUES (5, 'Literature');
```
### Deleting data from tables

```sql

-- Students with academic records are archived, never deleted
-- (trigger trg_students_keep_records blocks DELETE with ORA-20101)
UPDATE Students
SET enrollment_status = 'Inactive'
WHERE student_id = 5;

-- Remove a course record only if no student ever took it
DELETE FROM Courses c
WHERE c.course_id = 5
AND NOT EXISTS (SELECT 1 FROM Enrollments e WHERE e.course_id = c.course_id)
AND NOT EXISTS (SELECT 1 FROM Grades g WHERE g.course_id = c.course_id);

-- Delete an enrollment record
DELETE FROM Enrollments
WHERE enrollment_id = 3;

-- Delete a grade record
DELETE FROM Grades
WHERE grade_id = 4;

-- Remove a course-instructor relationship
DELETE FROM Courses_Instructors
WHERE course_instructor_id = 2;

-- Remove a department
DELETE FROM Department
WHERE department_id = 5;
```

### Updating records into tables

```sql

-- Update contact information for a student
UPDATE Students
SET contact_info = 'alice.johnson@example.com'
WHERE student_id = 1;

-- Change enrollment status of a student
UPDATE Students
SET enrollment_status = 'Inactive'
WHERE student_id = 5;

-- Update credit hours for a course
UPDATE Courses
SET credit_hours = 4
WHERE course_id = 4;

-- Change the title of a course
UPDATE Courses
SET title = 'Advanced Operating Systems'
WHERE course_id = 4;

-- Update the term for a specific enrollment
UPDATE Enrollments
SET term = 'Winter 2023'
WHERE enrollment_id = 4;

-- Change the course for an enrollment
UPDATE Enrollments
SET course_id = 3
WHERE enrollment_id = 5;

-- Update a student's grade
UPDATE Grades
SET grade = 'A'  -- allowed grades: A, B, C, D, F, P, W
WHERE grade_id = 2;

-- Add a comment for a grade
UPDATE Grades
SET comments = 'Excellent'
WHERE grade_id = 1;

-- Change the instructor for a course
UPDATE Courses_Instructors
SET instructor_id = 5
WHERE course_instructor_id = 3;

-- Update course assignment for an instructor
UPDATE Courses_Instructors
SET course_id = 2
WHERE course_instructor_id = 4;

-- Update the department name
UPDATE Department
SET department_name = 'Modern Literature'
WHERE department_id = 5;

-- Correct a typo in the department name
UPDATE Department
SET department_name = 'Computer and Information Science'
WHERE department_id = 1;
```

### Displaying records from different tables

```sql
-- Cross Join
SELECT 
    Students.name AS student_name,
    Courses.title AS course_title
FROM 
    Students
CROSS JOIN Courses;

-- Inner Join
SELECT 
    Students.name AS student_name,
    Courses.title AS course_title
FROM 
    Enrollments
INNER JOIN Students ON Enrollments.student_id = Students.student_id
INNER JOIN Courses ON Enrollments.course_id = Courses.course_id;

-- Left Join
SELECT 
    Students.name AS student_name,
    Enrollments.course_id AS enrolled_course_id
FROM 
    Students
LEFT OUTER JOIN Enrollments ON Students.student_id = Enrollments.student_id;

-- Right Join
SELECT 
    Courses.title AS course_title,
    Enrollments.student_id AS student_enrolled
FROM 
    Courses
RIGHT OUTER JOIN Enrollments ON Courses.course_id = Enrollments.course_id;
```
# PHASE 7 
The **Academic Records Management System (ARMS)** is a database solution designed to manage academic data efficiently and securely. It incorporates advanced database programming techniques like triggers, cursors, functions, packages, and auditing mechanisms to automate workflows, enforce institutional rules, and ensure data security.

## Features

1. **Triggers**: Enforce business rules and automate tasks.
2. **Cursors**: Process data row-by-row for detailed operations.
3. **Functions**: Encapsulate logic for modular, reusable calculations.
4. **Packages**: Organize related database operations for maintainability.
5. **Auditing**: Track database changes for accountability.
   
    ### Triggers
   **Purpose:** Automate data validation and enforce business rules.

#### Example: Validate Enrollment Status

```sql
CREATE OR REPLACE TRIGGER check_enrollment_status
BEFORE INSERT ON Students
FOR EACH ROW
BEGIN
    IF :NEW.enrollment_status NOT IN ('Active', 'Inactive', 'Graduated') THEN
        RAISE_APPLICATION_ERROR(-20001, 'Invalid enrollment status!');
    END IF;
END;
/
```
### CursorS

**Purpose:** Process data row-by-row for detailed operations.

#### Example: Generate Student Enrollment Report

```sql
DECLARE
    CURSOR student_cursor IS
        SELECT student_id, name 
        FROM Students s
        JOIN Enrollments e 
        ON s.student_id = e.student_id
        WHERE e.term = 'Fall 2022';
    student_record student_cursor%ROWTYPE;
BEGIN
    OPEN student_cursor;
    LOOP
        FETCH student_cursor INTO student_record;
        EXIT WHEN student_cursor%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE('Student: ' || student_record.name || ' (ID: ' || student_record.student_id || ')');
    END LOOP;
    CLOSE student_cursor;
END;
/
```
### Packages

**Purpose:** Group related procedures and functions for modularity and maintainability.

#### Example: Package Specification

```sql
CREATE OR REPLACE PACKAGE academic_utils IS
    PROCEDURE log_student_activity(student_id_in INT);
    FUNCTION calculate_gpa(student_id_in INT) RETURN NUMBER;
END academic_utils;
/
```
### Functions

**Purpose:** Provide modular, reusable logic for tasks that require specific calculations or operations.

#### Example: Function to Calculate Average Grade for a Course

```sql
CREATE OR REPLACE FUNCTION calculate_average_grade (course_id_in INT)
RETURN NUMBER IS
    avg_grade NUMBER;
BEGIN
    SELECT AVG(CASE grade 
               WHEN 'A' THEN 4 
               WHEN 'B' THEN 3 
               WHEN 'C' THEN 2 
               WHEN 'D' THEN 1 
               ELSE 0 END)
    INTO avg_grade
    FROM Grades
    WHERE course_id = course_id_in;
    RETURN avg_grade;
END;
/
```
### Auditing

**Purpose:** Track and restrict changes to sensitive data for accountability.

#### Example: Audit Student Table Changes

```sql
CREATE OR REPLACE TRIGGER audit_students_changes
AFTER UPDATE OR DELETE ON Students
FOR EACH ROW
BEGIN
    INSERT INTO AuditLog (action, student_id, change_date)
    VALUES (CASE 
               WHEN DELETING THEN 'DELETE'
               ELSE 'UPDATE' 
            END, :OLD.student_id, SYSDATE);
END;
/
```

### Scope and Limitations
Scope:

Triggers enforce business rules and maintain consistency.
Cursors process complex operations row by row.
Functions and packages improve reusability and modularity.
Auditing enhances security by tracking changes.

## Limitations:

Triggers can introduce performance overhead during bulk operations.
Cursors are less efficient compared to set-based operations.
Complex auditing may require additional storage and processing.

Documentation and Demonstration for Academic Records Management System (ARMS)
Report

### Problem Statement and Rationale
The Academic Records Management System (ARMS) handles sensitive student data, requiring advanced database programming techniques to ensure accurate, secure, and efficient operations. To meet these requirements:

Triggers: Enforce business rules, such as ensuring valid enrollment statuses and data consistency.
Cursors: Allow row-by-row operations, such as processing audit logs for database changes.
Functions: Encapsulate logic for tasks like GPA calculation, enhancing code modularity.
Packages: Organize related procedures and functions for better maintainability and reusability.
Auditing: Track and restrict changes to sensitive data, ensuring transparency and accountability.

### Implementation Details
a) Triggers
Purpose: Automatically enforce business rules and maintain data integrity when specific database actions occur.
Use Cases:
Validating enrollment status during data insertion or updates.
Ensuring grades entered are within a valid range.
Logging actions in the audit table after data changes.
b) Cursors
Purpose: Handle row-by-row processing for tasks requiring detailed attention to individual database records.
Use Cases:
Iterating through grade records to generate audit entries.
Processing student course enrollments for custom reporting.
c) Functions
Purpose: Provide modular, reusable logic for tasks that require specific calculations or operations.
Use Cases:
Calculating a student’s GPA based on grades and credit hours.
Determining the number of credit hours a student has completed.
d) Packages
Purpose: Group related procedures, functions, and variables into a single unit for better code organization and security.
Use Cases:
Managing student-related operations such as adding a student or retrieving their status.
Creating a central package for all auditing operations to ensure consistency.
e) Auditing
Purpose: Monitor and log database activities, ensuring accountability and compliance with security standards.
Use Cases:
Tracking changes to sensitive fields like grades or enrollment status.
Logging user actions for later review and accountability.
Restricting data access based on user roles.

### Demonstration
1. Triggers in Action
Demonstrate how inserting or updating a student with invalid enrollment status is prevented.
Show triggers that log changes to grades or student details into the audit table.
2. Row-by-Row Cursor Processing
Illustrate how cursors are used to process audit entries for each grade change, generating detailed logs.
3. Modular Functions
Demonstrate a function that calculates GPA for a selected student, showcasing accuracy and modularity.
4. Package Usage
Highlight the use of packages to streamline operations, such as adding new students or managing course enrollments.
5. Audit Logs
Show audit logs capturing actions like grade changes or sensitive data updates.
Demonstrate how role-based restrictions ensure only authorized users can modify specific records.

---

# ENHANCEMENT: Instructor access to current and former students

**Script:** `instructorStudentRecords.sql` (run after `createTable.sql` and `InsertTable.sql`)

### The need
A former student can come back to an instructor, for example two years later, and ask for their record (a grade, a reference letter, a transcript check). The instructor must be able to find that student in the system, as easily as one of the students in their class this term.

### Why the old design could not do it
| Problem | Effect |
|---|---|
| `Courses_Instructors` only stores who teaches a course **now** | When a course changes instructor, the link to past students is lost |
| Terms were plain text with no dates | The system could not tell a current student from a former one |
| `ON DELETE CASCADE` from Students/Courses to Enrollments/Grades | Deleting a student or a course erased their grades for good |

### What was added
| Object | Type | Purpose |
|---|---|---|
| `TERMS` | Table | Each term with start and end dates |
| `TEACHING_ASSIGNMENTS` | Table | Who taught which course in which term (kept permanently) |
| `RECORD_ACCESS_LOG` | Table | Every lookup of a student record, including refused ones |
| `trg_enroll_record_teacher` | Trigger | On enrollment, records which instructor teaches that course that term |
| `trg_students_keep_records` | Trigger | Blocks deleting a student who has records (ORA-20101); archive instead |
| `v_instructor_student_history` | View | All students of each instructor, with grade and `CURRENT` / `FORMER` / `UPCOMING` |
| `pkg_instructor_records` | Package | The instructor's operations (below) |

`createTable.sql` no longer cascades deletes from Students and Courses to Enrollments and Grades.

### Package `pkg_instructor_records`
| Procedure / function | What the instructor gets |
|---|---|
| `list_current_students(user)` | Students in their courses in the term running today |
| `list_former_students(user, years_back)` | Students whose courses with them have ended (optionally only the last N years) |
| `find_student(user, text)` | Search their own students by name, e-mail or ID |
| `get_student_record(user, student)` | Courses, terms, grades, comments, credits, GPA in their courses, and how long ago |
| `student_record_cur(user, student)` | The same record as a cursor, for a website |
| `has_taught(instructor, student)` | TRUE if they ever taught that student |

### Rules
- An instructor sees **only students they taught**, and only **the courses they taught them** (other instructors' grades stay private). Otherwise: `ORA-20202`.
- The user must pass `pkg_security.check_access` (`VIEW_MY_STUDENTS`): inactive accounts `ORA-20001`, other roles `ORA-20002`, unknown users `ORA-20003`. A user not linked to an instructor: `ORA-20201`.
- A search needs at least 2 characters: `ORA-20203`.
- Records are kept when a student becomes `Inactive` or `Graduated`.
- Every lookup is written to `RECORD_ACCESS_LOG` (autonomous transaction, so refused attempts are kept too).

### Demo
```sql
SET SERVEROUTPUT ON
-- user 3 = grace.mukamana (instructor 1)
EXEC pkg_instructor_records.list_current_students(3);
EXEC pkg_instructor_records.list_former_students(3);
EXEC pkg_instructor_records.find_student(3, 'bob');
-- former student, ~2 years ago
EXEC pkg_instructor_records.get_student_record(3, 2);
-- refused: ORA-20202
EXEC pkg_instructor_records.get_student_record(3, 3);
-- refused: ORA-20101
DELETE FROM Students WHERE student_id = 2;
SELECT * FROM Record_Access_Log ORDER BY log_id;
```

> CURRENT / FORMER is computed from today's date. The sample term `Fall 2026` runs until 15-Jan-2027; after that date, add a newer term to the sample data to have current students in the demo.

> Each procedure takes the logged-in user (APP_USERS) and calls `pkg_security.check_access` first; see USERS, ROLES AND ACCESS CHECK below.

---

# REAL DATASET AND BULK LOAD

ARMS is loaded with the **Open University Learning Analytics Dataset (OULAD)**: real, anonymised records of **28,785 students**, **32,593 enrollments** in 22 course offerings (2013-2014) and **173,912 assessment scores**. Licence CC BY 4.0. Source, citation and mapping: [`dataset/README.md`](dataset/README.md).

### Run everything, in this order
| # | Where | What |
|---|---|---|
| 1 | SQL Developer (F5) | `createTable.sql` |
| 2 | SQL Developer | `InsertTable.sql` |
| 3 | SQL Developer | `security.sql` (roles, users, `pkg_security`) |
| 4 | SQL Developer | `instructorStudentRecords.sql` |
| 5 | SQL Developer | `businessRules.sql` (`pkg_rules`, `pkg_academic`) |
| 6 | SQL Developer | `auditTriggers.sql` (`AUDIT_LOG`, `pkg_audit`, 4 audit triggers) |
| 7 | SQL Developer | `oulad_tables.sql` (staging tables, new tables, instructors and logins 101-110) |
| 8 | PowerShell | `.\dataset\load_staging.ps1 -User <your_user>` (CSV -> STG_ tables with SQL*Loader) |
| 9 | SQL Developer | `pkg_load.sql`, then `SET SERVEROUTPUT ON` and `EXEC pkg_load.run_load(p_user_id => 1);` (admin) |
| 10 | SQL Developer | `verify_load.sql` (row counts, constraints, rejects, first answers) |
| 11 | SQL Developer | `analyticsViews.sql` (`v_ai_*` views and the 3 findings) |
| 12 | SQL Developer | `predictionModels.sql` (trains and compares the two prediction methods) |
| 13 | SQL Developer | `webSupport.sql` (`pkg_web`: the lists the website shows, each behind the access check) |
| 14 | SQL Developer, **as SYSTEM** on XEPDB1 | `aiReader_user.sql` (creates the read-only `AI_READER` user; asks for its password) |
| 15 | SQL Developer | `aiReader_grants.sql` (AI_READER may read the `v_ai_*` views only) |
| 16 | PowerShell | `.\charts\make_charts.ps1 -User <your_user>` (redraws the 3 charts, optional) |
| 17 | SQL Developer | `demo_businessRules.sql` (breaks each business rule once) |
| 18 | SQL Developer | `demo_auditTriggers.sql` (the audit triggers in action) |
| 19 | SQL Developer, **as AI_READER** | `demo_aiReader.sql` (what the AI user can and cannot do) |
| 20 | SQL Developer | `demo_liveRuleChange.sql` (credit limit 18 -> 12 -> 18, live) |
| 21 | PowerShell | `.\website\setup_website.ps1` once, then `.\website\run_website.ps1 -User <your_user>` (the website, see WEBSITE below) |

Your user needs: `CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE` and quota on its tablespace.

### What `pkg_load.run_load` does
1. Terms, courses and teaching history with `MERGE`.
2. Assessments row by row with a cursor, each row checked.
3. Students and profiles, set-based.
4. Enrollments and assessment scores with **BULK COLLECT LIMIT 1000 + FORALL SAVE EXCEPTIONS**; bad rows go to `LOAD_REJECTS` with a reason (MISSING_SCORE, BAD_SCORE, UNKNOWN_COURSE, DUPLICATE_ROW, ...).
5. Final grades from the dataset's result and the weighted average score.
6. Prints the load report and saves it in `LOAD_RUNS`.

Running it twice is refused (`ORA-20302`); `EXEC pkg_load.reset_data(p_user_id => 1);` removes the dataset so it can be loaded again.

### Tables now in ARMS (25)
STUDENTS, STUDENT_PROFILES, COURSES, INSTRUCTORS, DEPARTMENT, TERMS, TEACHING_ASSIGNMENTS, COURSES_INSTRUCTORS, ENROLLMENTS, GRADES, ASSESSMENTS, ASSESSMENT_RESULTS, ROLES, ROLE_PERMISSIONS, APP_USERS, COURSE_PREREQUISITES, GRADE_CHANGE_REQUESTS, RECORD_ACCESS_LOG, AUDIT_LOG, LOAD_RUNS, LOAD_REJECTS, PRED_RUNS, PRED_NB_COUNTS, PRED_RESULTS, PRED_EVALUATION (+ 5 STG_ staging tables).

---

# USERS, ROLES AND ACCESS CHECK

**Script:** `security.sql` (run after `InsertTable.sql`, before `instructorStudentRecords.sql`)

Every action in ARMS starts with `pkg_security.check_access(user_id, action)`, even when it is run straight from SQL Developer.

### Roles
| Role | Can do | Linked to |
|---|---|---|
| STUDENT | `VIEW_OWN_RECORD`, `ENROLL_SELF` | a student |
| INSTRUCTOR | `VIEW_MY_STUDENTS`, `SUBMIT_GRADE` | an instructor |
| REGISTRAR | `VIEW_ANY_RECORD`, `MANAGE_ENROLLMENT`, `APPROVE_GRADE_CHANGE`, `VIEW_AUDIT` | - |
| ADMIN | `MANAGE_USERS`, `RUN_LOAD`, `VIEW_AUDIT`, `RUN_PREDICTION` | - |

Tables: `ROLES`, `ROLE_PERMISSIONS`, `APP_USERS` (status `ACTIVE` / `INACTIVE`; constraint `ck_user_link` makes sure a STUDENT user has a student, an INSTRUCTOR user has an instructor).

### Sample users
| ID | Username | Role | Status |
|---|---|---|---|
| 1 | admin.eric | ADMIN | ACTIVE |
| 2 | registrar.ange | REGISTRAR | ACTIVE |
| 3 | grace.mukamana | INSTRUCTOR (instructor 1) | ACTIVE |
| 4 | paul.habimana | INSTRUCTOR (instructor 2) | **INACTIVE** |
| 5 | linda.uwera | INSTRUCTOR (instructor 3) | ACTIVE |
| 6 | alice.johnson | STUDENT (student 1) | ACTIVE |
| 7 | bob.smith | STUDENT (student 2) | ACTIVE |
| 101-110 | instructor101 ... | INSTRUCTOR (dataset instructors) | ACTIVE |

### Error messages
| Code | When |
|---|---|
| ORA-20001 | Your account is inactive. Contact the admin. |
| ORA-20002 | Your role cannot do this action |
| ORA-20003 | Unknown user |
| ORA-20004 | An admin cannot deactivate or demote their own account |
| ORA-20005 | Status must be ACTIVE or INACTIVE |
| ORA-20006 | Role does not exist |
| ORA-20007 | User is not linked correctly for their role |
| ORA-20008 | Username already taken |
| ORA-20009 | Wrong username or password (the same message for both, so usernames cannot be guessed) |
| ORA-20010 | Account locked after 5 wrong passwords; the admin sets a new password to unlock it |
| ORA-20011 | No password set for this account |
| ORA-20012 | A password needs at least 8 characters |

### Where the check is used
- `pkg_instructor_records`: every procedure takes the user ID, checks `VIEW_MY_STUDENTS`, then finds the instructor linked to that user. Refusals are written to `RECORD_ACCESS_LOG`.
- `pkg_load.run_load` and `reset_data`: need `RUN_LOAD` (ADMIN); `LOAD_RUNS.loaded_by` holds the app username.
- `pkg_security.create_user`, `set_status`, `change_role`, `list_users`: need `MANAGE_USERS` (ADMIN).
- A successful check stores the user (`pkg_security.current_user_id`, `current_username`, `CLIENT_IDENTIFIER`) for the audit history. `pkg_security.log_out` forgets it; a failed check also logs the session out.

### Demo
```sql
SET SERVEROUTPUT ON
-- admin
EXEC pkg_security.list_users(1);
-- ORA-20001 inactive
EXEC pkg_instructor_records.list_current_students(4);
-- ORA-20002 student role
EXEC pkg_instructor_records.get_student_record(6, 2);
-- admin re-activates Paul
EXEC pkg_security.set_status(1, 4, 'ACTIVE');
-- now allowed
EXEC pkg_instructor_records.list_current_students(4);
```

---

# BUSINESS RULES

**Script:** `businessRules.sql` (run after `instructorStudentRecords.sql`). **Demo:** `demo_businessRules.sql` (run last, on a fresh run of the scripts).

Every rule is enforced in PL/SQL and gives its own message, never a raw Oracle error. Every procedure calls `pkg_security.check_access` first.

| Rule | What it says | Where | Error |
|---|---|---|---|
| R1 | Only Active students can enroll | `pkg_academic.enroll` | ORA-20401 |
| R2 | A student must pass a course's prerequisites first (`COURSE_PREREQUISITES`) | `pkg_academic.enroll` | ORA-20402 |
| R3 | At most `pkg_rules.c_max_credits_per_term` (18) credits a term | `pkg_academic.enroll` | ORA-20403 |
| R4 | Enrollment closes `pkg_rules.c_enroll_deadline_days` (14) days after the term starts | `pkg_academic.enroll` | ORA-20404 |
| R5 | No double enrollment; no re-enrolling in a course already passed | `pkg_academic.enroll` | ORA-20405 |
| R6 | Only the instructor teaching that course that term grades it, only enrolled students, once the term has started | `pkg_academic.submit_grade` | ORA-20406, ORA-20407, ORA-20413 |
| R7 | A grade must be A, B, C, D, F, P or W | `pkg_academic.submit_grade` | ORA-20408 |
| R8 | Changing a grade after the term ended creates a request the registrar must approve; rejecting needs a reason | `submit_grade`, `approve_grade_change`, `reject_grade_change` | ORA-20410, ORA-20411 |

Other messages: ORA-20409 (a student can only enroll themselves), ORA-20412 (student, course or term does not exist).

### Where each rule lives
- **Limits** (R3, R4) are constants in **`pkg_rules`**. To change one, edit the value and recompile `pkg_rules`; the next call uses the new limit.
- **Checks** are in **`pkg_academic`**: `enroll`, `submit_grade`, `approve_grade_change`, `reject_grade_change`, `list_pending_changes`, `term_credits`.
- **Tables:** `COURSE_PREREQUISITES` (AI needs Data Structures; Networks needs Operating Systems) and `GRADE_CHANGE_REQUESTS` (status PENDING / APPROVED / REJECTED; a unique index allows only one pending request per grade).

### Live change example
**Script:** `demo_liveRuleChange.sql` (run once, after `demo_businessRules.sql`). "The university lowers the credit limit from 18 to 12":
```sql
CREATE OR REPLACE PACKAGE pkg_rules AS
    c_max_credits_per_term  CONSTANT NUMBER := 12;   -- R3: was 18
    c_enroll_deadline_days  CONSTANT NUMBER := 14;
END pkg_rules;
/
-- Bob has AI (3 credits) in Spring 2027 after the demo
EXEC pkg_academic.enroll(2, 2, 104, 'Spring 2027');
EXEC pkg_academic.enroll(2, 2, 105, 'Spring 2027');
-- 11 + 4 > 12: refused with ORA-20403 (it was allowed under 18)
EXEC pkg_academic.enroll(2, 2, 106, 'Spring 2027');
```
The script then sets the limit back to 18, and the same enrollment goes through. The website reads the limit from `pkg_rules`, so its enrollment pages show the new value at once; it retries a call once if Oracle reports that the package was just recompiled (ORA-04068).

---

# AUDIT HISTORY AND TRIGGERS

**Script:** `auditTriggers.sql` (run after `businessRules.sql`). **Demo:** `demo_auditTriggers.sql`.

Every change to the main records is written to **`AUDIT_LOG`** automatically by a trigger. Nobody has to remember to log it, and a change made straight in SQL Developer is caught too.

### The triggers
| # | Trigger | Fires on | What it records |
|---|---|---|---|
| 1 | `trg_audit_grades` | INSERT / UPDATE / DELETE on `GRADES` | grade and comments, before and after |
| 2 | `trg_audit_students` | INSERT / UPDATE / DELETE on `STUDENTS` | name, contact, status, enrollment date |
| 3 | `trg_audit_enrollments` | INSERT / UPDATE / DELETE on `ENROLLMENTS` | student, course, term |
| 4 | `trg_audit_app_users` | INSERT / UPDATE / DELETE on `APP_USERS` | role, status, links (who can do what) |
| + | `trg_audit_log_read_only` | UPDATE / DELETE on `AUDIT_LOG` | refuses: `ORA-20501` (the history cannot be rewritten) |

Other triggers in ARMS: `trg_enroll_record_teacher` (records who teaches each new enrollment) and `trg_students_keep_records` (a student with records cannot be deleted, `ORA-20101`).

### What one audit row holds
| Column | Example |
|---|---|
| `table_name`, `action`, `record_key` | `GRADES`, `UPDATE`, `grade 7 (student 4, course 1, Fall 2026)` |
| `old_values` → `new_values` | only the columns that changed: `grade=A; comments=Re-marked final exam` → `grade=B; comments=Audit demo` |
| `app_username` | the **app user** who passed `pkg_security.check_access`, e.g. `grace.mukamana`; `(direct SQL)` if nobody logged in |
| `db_user`, `os_user`, `program` | the Oracle user, the Windows user and the program (SQL Developer, SQL*Plus, website) |

### How it works
- The app user is kept in `pkg_security` when the access check passes (`current_user_id`, `current_username`, `CLIENT_IDENTIFIER`). The trigger reads it from there, so it never queries `APP_USERS` (a row trigger on `APP_USERS` may not, `ORA-04091`).
- The audit row is written in the **same transaction** as the change: a rolled-back change leaves no audit row.
- The bulk load (`pkg_load.run_load`, `reset_data`) pauses the row audit with `pkg_audit.start_bulk` (needs `RUN_LOAD`) and writes **one** `BULK_LOAD` / `BULK_DELETE` row with the totals, instead of ~90,000 rows.
- `pkg_audit.show_history(user, table, rows)` prints the latest changes; needs `VIEW_AUDIT` (ADMIN, REGISTRAR).

### Demo
```sql
SET SERVEROUTPUT ON
-- by grace.mukamana
EXEC pkg_academic.submit_grade(3, 4, 1, 'Fall 2026', 'B', 'Audit demo');
EXEC pkg_security.log_out;
-- (direct SQL)
UPDATE Students SET contact_info = 'alice.johnson@newmail.com' WHERE student_id = 1;
COMMIT;
SELECT audit_id, table_name, action, record_key, old_values, new_values, app_username, db_user, program
FROM   Audit_Log ORDER BY audit_id DESC FETCH FIRST 5 ROWS ONLY;
-- ORA-20501
DELETE FROM Audit_Log WHERE audit_id = 1;
```

---

# ANALYSIS VIEWS AND FINDINGS

**Script:** `analyticsViews.sql` (run after the dataset is loaded). **Write-up with charts:** [`FINDINGS.md`](FINDINGS.md).

| View | What it gives |
|---|---|
| `v_enrollment_facts` | One row per enrollment with its result, profile, first-assessment score and average score. Internal (has student IDs); used by the prediction, never by the AI |
| `v_ai_summary` | Key figures: students, enrollments, pass / withdraw / fail rates |
| `v_ai_course_outcomes` | Results per course and term |
| `v_ai_first_assessment` | Result by score on the first assessment (finding 1) |
| `v_ai_workload` | Result by credits taken that term (finding 2) |
| `v_ai_outcome_by_group` | Result by deprivation, education, age, gender, disability, previous attempts (finding 3) |
| `v_ai_withdrawal_timing` | When withdrawn students left |
| `v_ai_assessment_types` | Scores and late submissions per assessment type |
| `v_ai_findings` | The 3 findings as sentences, computed live from the views above |

All `v_ai_*` views are aggregated, and groups under 10 students are hidden: the website and the read-only AI user read only these views.

### The 3 findings
1. **Missing the first assessment is the strongest early warning:** 22.2% never submitted it; only 1.8% of them passed and 77.8% withdrew (73.2% pass among those who scored 80+).
2. **Students who take too many credits withdraw:** over 120 credits, 51.3% withdrew against 25.4% at 60 or fewer. This supports business rule R3 (credit limit).
3. **Pass rates follow deprivation:** from 35.2% in the most deprived areas to 57.5% in the least deprived, a 22.3-point gap.

```sql
SELECT finding_no, title, evidence, action FROM v_ai_findings ORDER BY finding_no;
```

Charts: `charts/finding1_first_assessment.svg`, `charts/finding2_workload.svg`, `charts/finding3_deprivation.svg` (drawn from the views by `charts/make_charts.ps1`).

---

# PREDICTION: TWO METHODS COMPARED

**Script:** `predictionModels.sql` (run after `analyticsViews.sql`; it trains and prints the comparison at the end). Details: [`FINDINGS.md`](FINDINGS.md#prediction-two-methods-compared).

**Question:** just after the first assessment is due, which students will fail or withdraw?

| | Method 1: Rule | Method 2: Naive Bayes |
|---|---|---|
| How | At risk if the first assessment was not submitted or scored under 40 | Probability from 6 facts: first-assessment band, credits, previous attempts, deprivation, education, age (gender and disability left out) |
| Accuracy | 65.6% | **69.3%** |
| Precision | **78.8%** | 70.2% |
| Recall | 31.2% | **54.1%** |
| F1 | 44.7% | **61.1%** |

Trained on 2013 (12,015 enrollments), tested on 2014 (15,889 enrollments never seen). Naive Bayes finds 1,616 more at-risk students; the rule raises fewer false alarms.

| Object | What it does |
|---|---|
| `v_prediction_input` | The facts known after the first assessment, one row per enrollment |
| `pkg_predict.train_and_compare(user, test_year)` | Trains Naive Bayes on the other years, scores the test year with both methods, stores and prints the comparison (needs `RUN_PREDICTION`, ADMIN) |
| `pkg_predict.risk_probability(...)` | Probability of failing or withdrawing for a set of facts ("what if", for the website) |
| `PRED_RUNS`, `PRED_NB_COUNTS`, `PRED_RESULTS`, `PRED_EVALUATION` | Each run, the trained model, each prediction, each method's scores |
| `v_ai_prediction_comparison`, `v_ai_risk_by_course`, `v_ai_risk_factors` | Aggregated results for the website and the AI |

```sql
SET SERVEROUTPUT ON
EXEC pkg_predict.train_and_compare(p_user_id => 1, p_test_year => '2014');
SELECT * FROM v_ai_prediction_comparison;
```

---

# READ-ONLY AI USER

**Scripts:** `aiReader_user.sql` (as SYSTEM, on XEPDB1), then `aiReader_grants.sql` (as the ARMS owner). **Demo:** `demo_aiReader.sql` (connected as AI_READER).

The AI never uses the ARMS owner's account. It connects as **`AI_READER`**, an Oracle user that the database itself keeps read-only:

| Protection | How |
|---|---|
| Can only log in | The only privilege is `CREATE SESSION`; no roles, `QUOTA 0` |
| Reads only aggregated data | `SELECT` is granted on the `v_ai_*` views and nothing else (`aiReader_grants.sql` takes back any other grant) |
| No personal data | The `v_ai_*` views hold totals and rates only, groups under 10 students hidden; tables and `v_enrollment_facts` are not visible (`ORA-00942`) |
| Cannot change anything | `UPDATE` / `DELETE` on the views: `ORA-01031`; on tables: `ORA-00942`; `CREATE TABLE` / `VIEW`: `ORA-01031` |
| Cannot run ARMS code | No package is granted: `PLS-00201`, even inside a `SELECT` (`ORA-00904`) |
| Cannot overload the system | Profile `ai_reader_limits`: 30 s CPU and 2,000,000 block reads per query, 5 sessions, idle sessions closed after 30 minutes |
| Knows what each view holds | Every `v_ai_*` view has a `COMMENT`; the AI reads them from `ALL_TAB_COMMENTS` |

### The 11 views the AI can read
`v_ai_summary`, `v_ai_course_outcomes`, `v_ai_first_assessment`, `v_ai_workload`, `v_ai_outcome_by_group`, `v_ai_withdrawal_timing`, `v_ai_assessment_types`, `v_ai_findings`, `v_ai_prediction_comparison`, `v_ai_risk_by_course`, `v_ai_risk_factors`.

### Use
```sql
-- connected as AI_READER
ALTER SESSION SET CURRENT_SCHEMA = ARMS;   -- the ARMS owner
SELECT finding_no, title, evidence FROM v_ai_findings;
```

A new `v_ai_*` view becomes readable by the AI by running `aiReader_grants.sql` again.

---

# WEBSITE (Option A) WITH AN AI ASSISTANT

**Folder:** `website/` (Python, Streamlit). **Database side:** `security.sql` (login and passwords), `webSupport.sql` (`pkg_web`).

The website does no access checking of its own. Every page calls an ARMS PL/SQL package, and every package starts with `pkg_security.check_access`, so the database decides what each user may see or do. ARMS refusals (`ORA-20xxx`) are shown on the page as they are.

### Start it
```powershell
cd website
.\setup_website.ps1                      # once: creates .venv and installs requirements.txt
.\run_website.ps1 -User <your_user>      # asks for your password and the AI_READER password
```
Then open http://localhost:8501. For **Ask the AI**, sign in to Claude first with `ant auth login` (or set the `ANTHROPIC_API_KEY` environment variable). Passwords and keys stay in environment variables of that PowerShell window; nothing is written to a file or to git.

Every sample user and dataset instructor starts with the demo password **`Arms@2026`** (set at the end of `security.sql` and `oulad_tables.sql`). Change one with `EXEC pkg_security.set_password(1, <user_id>, '<new password>');`.

### Login
| Rule | How |
|---|---|
| Passwords are never stored | `APP_USERS` keeps a random salt and a SHA-256 hash repeated 1,000 times |
| Wrong username and wrong password look the same | Both give `ORA-20009` |
| Guessing is stopped | 5 wrong passwords lock the account (`ORA-20010`); the admin's `set_password` unlocks it |
| Inactive users cannot log in | `ORA-20001`, told only after a correct password |
| The audit never holds a password | `trg_audit_app_users` writes only `password=(set)` or `password=(changed)` |
| No user stays logged in on a shared connection | The website calls `pkg_security.log_out` after every request |

### Pages
| Who | Page | ARMS code it calls |
|---|---|---|
| Everyone | Outcomes: figures, the 3 findings, charts with tooltips, results per course | `v_ai_summary`, `v_ai_findings`, `v_ai_first_assessment`, `v_ai_workload`, `v_ai_outcome_by_group`, `v_ai_course_outcomes` |
| Everyone | Risk prediction: the two methods compared, and a "what if" risk estimate | `v_ai_prediction_comparison`, `pkg_predict.risk_probability` |
| Everyone | Ask the AI | see below |
| Everyone | My account: change own password | `pkg_security.change_own_password` |
| Student | My record, enroll in a course (shows the rules in force from `pkg_rules`) | `pkg_web.my_record`, `pkg_academic.enroll` |
| Instructor | My students: current and former, open a record | `pkg_web.my_students`, `pkg_instructor_records.student_record_cur` |
| Instructor | Grades: enter or change a grade (after the term: a request, rule R8) | `pkg_academic.submit_grade` |
| Registrar | Student records, enroll a student, approve or reject grade changes | `pkg_web.find_students`, `pkg_web.student_record`, `pkg_academic.*` |
| Registrar, Admin | Audit history | `pkg_web.audit_history` |
| Admin | Users: status, password, role, new user; retrain the prediction | `pkg_web.users`, `pkg_security.*`, `pkg_predict.train_and_compare` |

`pkg_web` errors: `ORA-20801` unknown student, `ORA-20802` search under 2 characters, `ORA-20803` unknown list type.

### Ask the AI
The assistant is Claude (`claude-opus-5-5`, Anthropic API). It answers by writing SQL, but it has a single tool, `run_sql`, and two independent checks stand between it and the data:

1. **The website's check** (`website/ai_assistant.py`, `check_sql`): one statement, `SELECT` or `WITH` only, no comments, no `DBMS_`/`UTL_` or package calls, and every `FROM` / `JOIN` must name a `v_ai_*` view.
2. **The database's check:** the query runs as `AI_READER`, which can only read the `v_ai_*` views (see READ-ONLY AI USER). At most 200 rows come back, and a query is stopped after 15 seconds.

The AI learns what each view holds from the view comments (`ALL_TAB_COMMENTS`). Every query it runs is shown under its answer, with its rows, so each number can be checked.

| File | What it does |
|---|---|
| `website/app.py` | Login, pages per role, forms |
| `website/arms_db.py` | The two connections (app user and `AI_READER`), package calls, error messages |
| `website/ai_assistant.py` | Claude, the `run_sql` tool and the SQL check |
| `website/charts.py` | Altair charts in the colours of `charts/*.svg` |
| `website/setup_website.ps1`, `run_website.ps1` | Install and start |
