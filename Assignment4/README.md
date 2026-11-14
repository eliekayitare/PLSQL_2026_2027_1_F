\# AUCA Registrar Module — PL/SQL Database Application



\*\*Author:\*\* Mico Shingiro Abou Nasaire  

\*\*Student ID:\*\* 20251SEN235  

\*\*Course:\*\* Database Programming (Oracle PL/SQL)  

\*\*Branch:\*\* `20251SEN235\_mico\_nasaire\_assignment4`  



\---



\## 1. Module Overview \& File Organisation



The Registrar Module replaces manual `INSERT` and `UPDATE` operations by Registrar's Office staff with a controlled set of standalone stored functions and procedures. Every enrollment, score update, and GPA recalculation enforces the university's business rules (`R1`–`R9`) and writes an audit trail to `REGISTRAR\_LOG`.



\*\*Guide

Assignment4.sql steps

── 01\_setup\_and\_baseline.sql               

&#x20;  # Phase 0: REGISTRAR\_LOG table, sequence, and baseline queries

── 02\_functions.sql                        

&#x20;  # Phase 1: 5 deterministic helper functions + SQL verification

── 03\_procedures.sql                        

&#x20;  # Phase 2: 5 core DML/logging procedures + rounding test

── 04\_batch\_and\_reports.sql                

&#x20;  # Phase 3: Cursor-based batch GPA update and course reports

── 05\_registration\_day\_test.sql             

&#x20;  # Phase 4: End-to-end integration test suite (with ROLLBACK)

── 20251SEN235\_mico\_nasaire\_assignment4.pdf 

&#x20;  # Code, verification screenshots, and T1–T15 test table

── README.md                                

&#x20;  # Architecture, design decisions, and testing reflections

