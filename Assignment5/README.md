# INSY 8311 – Assignment 5: Registrar Module 2.0 (Packages)

- **Student Name:** IRIBAGIZA Benitha Laura
- **Student ID:** 29594
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Database Environment:** Oracle Database 21c XE (`XEPDB1`)

---

## 1. Package Architecture & Dependencies
*(To be completed after Phase 4 & 5)*

## 2. Public vs. Private Elements Design Decisions
*(To be completed after Phase 4)*

## 3. Verification & Phase-by-Phase Execution Notes
- **Phase 0 (`01_setup_and_baseline.sql`):** I verified that `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` objects were preserved without error. Recorded baseline tuition figures for students `1001`–`1010` (e.g., student `1001` = 14 credits / RWF 2,100,000; student `1010` = 7 credits / RWF 1,050,000), Computer Science grade distributions across 10 courses, and existing standalone `PR_*` / `FN_*` objects in `USER_OBJECTS`.

## 4. Answers to Assignment README Questions

### README Question 1 (Phase 1 – `reg_constants_pkg`)
reg_cnstants_pkg has no body because it declares only public constants with their initialized values and it does not contain any procedures, functions or initialization that require implementation in it's body.    

If the tuition rate changes the next year then modifying c_tuition_per_credit changes the specification of the reg_constants_pkg and all the objects related to it. And this means all those objects would also need to be recompiled. 

### README Question 2 (Phase 3 – `registrar_pkg` Initialization)
*(To be completed right after running Phase 3)*

### README Question 3 (Phase 5 – Package State After `ROLLBACK`)
*(To be completed right after running Phase 5)*

### README Question 4 (Phase 5 – Recompiling Specification vs. Body)
*(To be completed right after running Phase 5)*

## 5. Challenges Faced & Lessons Learned
*(To be completed after Phase 5)*