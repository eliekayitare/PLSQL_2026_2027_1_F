# AUCA Registrar Module — PL/SQL Packages (Assignment 5)

**Author:** Mico Shingiro Abou Nasaire  
**Student ID:** 20251SEN235  
**Course:** Database Programming (Oracle PL/SQL)  
**Branch:** `20251SEN235_mico_shingiro_abou_nasaire_assignment5`  

---

## 1. Project Structure & Execution Order


##Assignment5/
─ 01_setup_and_baseline.sql            
    # Phase 0: Conditional REGISTRAR_LOG setup & SQL baselines
─ 02_reg_constants_pkg.sql              
    # Phase 1: Central constants package specification
─ 03_reg_util_pkg.sql                    
    # Phase 2: Pure helper functions & overloaded utilities
─ 04_registrar_pkg.sql                 
    # Phase 3: Core DML procedures, private helpers & session state
─ 05_report_pkg.sql                      
    # Phase 4: Tuition functions, student transcripts & course reports
─ 06_integration_test.sql                
    # Phase 5: End-to-end integration test suite (P1–P15)
─ 07_package_management.sql             
    # Phase 5: DBA inspection, dependencies, recompile & cleanup
─ 20251SEN235_mico_shingiro_abou_nasaire_assignment5.pdf 
    # Code, screenshots, and P1–P15 test table
─ README.md                             
    # Architecture, visibility design, reflections & Q&A

# 2.Answers to Required README Questions
##Qn 1 (Phase 1): Why reg_constants_pkg has no body, and what recompiles if tuition changes next year
Why no body: reg_constants_pkg declares only scalar CONSTANT items and contains no subprograms or cursors requiring implementation code, so a package body would be empty and unnecessary.

Impact of changing c_tuition_per_credit: Because PL/SQL inlines package constant values into dependent package bodies at compile time, updating c_tuition_per_credit requires recompiling reg_constants_pkg specification and  any package body that references that constant—specifically report_pkg (body), which calls c_tuition_per_credit inside tuition_for_credits. reg_util_pkg and registrar_pkg do not reference the tuition constant and remain valid without needing changes.

##Qn 2 (Phase 3): When the initialization section runs, and behavior across calls and sessions
When it runs: The BEGIN ... END initialization section at the bottom of registrar_pkg executes once per database session on the very first reference to any element in registrar_pkg.

Second call in the same session: During my Phase 3 verification, the first call printed registrar_pkg loaded for Fall 2024 and recorded Started: 2026-11-21 11:42:52 +02:00. Calling registrar_pkg.print_session_summary a second time in the same block reused the initialized PGA state—the loaded for Fall 2024 banner did not print again, and the Started timestamp remained 11:42:52 +02:00.

##Qn 3 (Phase 5): Why print_session_summary counters do not reset after ROLLBACK
Running print_session_summary immediately after ROLLBACK (before reset_session) still displays the accumulated session counters (Enrolled: 1, Rejected: 5, Scores saved: 1, Scores rejected: 1, GPA updates: 1). ROLLBACK undoes uncommitted database table DML (ENROLLMENTS, STUDENTS, REGISTRAR_LOG), returning ENROLLMENTS to 75 rows and REGISTRAR_LOG to 0 rows. 

##Qn 4 (Phase 5): Why recompiling a package body does not invalidate callers, while changing a specification can
a package specification defines the public interface (routine names, parameter counts, modes, and data types) that dependent objects compile against. Altering a specification changes that contract, so Oracle marks **dependent objects INVALID and forces recompilation to verify signature compatibility.


## 3.Challenges Faced & Lessons Learned
Comparing Baseline SQL with Package Outputs: Matching Phase 0's plain SQL tuition query (students 1001–1010) and Computer Science grade distribution (CASE over score) against report_pkg.tuition_for_student and report_pkg.course_report confirmed that centralizing constants (c_tuition_per_credit and c_grade_*_min) eliminates drift between ad-hoc queries and application logic.

Compile-Time Overloading Rules: Implementing two versions of student_name and seats_left demonstrated how Oracle disambiguates subprograms strictly by parameter count and data-type family (NUMBER vs. VARCHAR2), and why two single-NUMBER overloads cannot coexist safely without named notation.

Retiring Standalone Objects Safely: Querying USER_DEPENDENCIES in 07_package_management.sql before executing 
DROP FUNCTION / DROP PROCEDURE verified that all four packages were completely self-contained and no longer relied on the standalone Assignment 4 routines.