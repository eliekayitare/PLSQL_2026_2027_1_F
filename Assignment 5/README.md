PHASE 0:
I checked USER_TABLES and USER_SEQUENCES to keep my existing REGISTRAR_LOG and REGISTRAR_LOG_SEQ intact, then ran baseline SQL
 queries for tuition (1001–1010), CS course grades via CASE, and existing functions/procedures in USER_OBJECTS

 Phase 1:
 I have designed a specification package called reg_constants_pkg which contains all the c_ constants, statuses and logging 
 actions. As it is purely a specification package it does not contain an implementation. Should the value of 
 c_tuition_per_cr alter in future I will need to re-compile reg_constants_pkg together with any code which references it so 
 that new value can be recognised.

 Phase 2:
 I produced reg_constants_pkg which acts as a spec for reg_util_pkg. Within it are SQL compliant functions: letter_grade, 
 round_score, student_name, seats_left and format_rwf. Student_name and seats_left have been overloaded. Oracle distinguishes
  between overloaded functions according to the NUMBER and type of arguments. Therefore, where there are two functions with 
  just one NUMBER argument, there will be a conflict (PLS-00307).

  Phase 3:
  I created a registrar_pkg which includes private procedures: can_enroll and log_action. There are also variables to 
  track sessions. Within the initialisation part of the package I have code to store SYSTIMESTAMP and to retrieve the 
  current semester from COURSES. This initialises itself when the package is first accessed in a session. Further accesses to
   the package within the same session retain the previous session information. In a new session however, initialisation 
    again and so the session variables are reset.

    Phase 4:

    I used tuition_for_credits and tuition_for_student (using reg_constants_pkg.c_tuition_per_cr and c_status_active) to
     produce report_pkg and student_transcript, using a FOR cursor loop. I then generated course_report by manually OPENing, 
     FETCHing and CLOSEing cursors and utilised reg_util_pkg.letter_grade. Students’ 1001-1010 tuition costs were identical
      to my Phase 0 data.

      Phase 5.1
      I executed all 15 tests (P1-P15) in a single transaction. I then performed a ROLLBACK to reverse the tests and maintain a tidy database.

Tests (P1-P11)

I updated student 1049 to be 'Suspended’ and reduced course 115 capacity to 3. I then enrolled, and confirmed that students 
were correctly rejected. I also confirmed the remaining available spaces. Next I entered both an integer and rounded decimal
 mark (87.3 was converted to 87.5 (B)) and confirmed that invalid marks (such as 105) were rejected. Finally I updated 
 student 1010’s GPA (to 3.05 from 2.82) and confirmed tuition details.

Session variables and private subprogram (P12-P14)

The summary displayed my totals (1 enrolment, 5 rejections, 1 mark entry, 1 rejection and 1 GPA update). Reset_session was
 used to return these values to zero. An attempt to execute can_enroll from outside resulted in error PLS-00302. Thus confirming
  that can_enroll is indeed private. A screen shot was captured and the line was commented out.

Post-Rollback (P15, Q3)

ENROLLMENTS returned to having 75 rows. Test data had also not been added to REGISTRAR_LOG. However, the print_session_summary
 function still indicated 0 as post-Rollback. This is because ROLLBACK only reverses updates made to tables, and does not 
 affect variables held within session memory for packages.

 phase 5.2

 I looked at the status and number of objects in my packages (USER_OBJECTS); examined what my packages depend on 
 (USER_DEPENDENCIES) including reg_constants_pkg and reg_util_pkg; re-compiled the body of registrar_pkg (VALID); and 
 then removed my previous Assignment 4 objects having ascertained that no objects were dependent upon them.
 