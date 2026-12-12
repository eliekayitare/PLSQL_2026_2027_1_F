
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

-- Create Enrollments table to represent many-to-many relationship between Students and Courses
CREATE TABLE Enrollments (
    enrollment_id INT PRIMARY KEY,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    enrollment_date DATE,
    term VARCHAR(20),
    -- No ON DELETE CASCADE: deleting a student or course must never erase
    -- academic history (instructors need former students' records years later).
    CONSTRAINT fk_enroll_student FOREIGN KEY (student_id) REFERENCES Students(student_id),
    CONSTRAINT fk_enroll_course FOREIGN KEY (course_id) REFERENCES Courses(course_id),
    -- One enrollment per course per term: a student may retake a course later
    CONSTRAINT uq_enroll_student_course_term UNIQUE (student_id, course_id, term)
);

-- Create Grades table to store student grades for each course
CREATE TABLE Grades (
    grade_id INT PRIMARY KEY,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    -- P = pass (no GPA), W = withdrawn (no GPA, no credits)
    grade CHAR(2) CONSTRAINT ck_grade_value CHECK (grade IN ('A', 'B', 'C', 'D', 'F', 'P', 'W')),
    term VARCHAR(20),
    comments VARCHAR2(500),  -- Oracle has no TEXT type
    -- No ON DELETE CASCADE: grades are permanent academic records.
    CONSTRAINT fk_grade_student FOREIGN KEY (student_id) REFERENCES Students(student_id),
    CONSTRAINT fk_grade_course FOREIGN KEY (course_id) REFERENCES Courses(course_id),
    UNIQUE (student_id, course_id, term) -- Ensures unique grade per student, course, and term
);

-- Create Courses_Instructors table to represent many-to-many relationship between Instructors and Courses
CREATE TABLE Courses_Instructors (
    course_instructor_id INT PRIMARY KEY,
    course_id INT NOT NULL,
    instructor_id INT NOT NULL,
    FOREIGN KEY (course_id) REFERENCES Courses(course_id) ON DELETE CASCADE,
    FOREIGN KEY (instructor_id) REFERENCES Instructors(instructor_id) ON DELETE CASCADE,
    UNIQUE (course_id, instructor_id) 
);

-- Create Department table (used by InsertTable.sql, update.sql and delete.sql)
CREATE TABLE Department (
    department_id INT PRIMARY KEY,
    department_name VARCHAR(100) NOT NULL
);
