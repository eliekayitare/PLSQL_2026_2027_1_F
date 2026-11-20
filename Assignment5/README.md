# README Report

**Name:** Sharangabo Marvin Joseph
**Student ID:** 29729
**Branch:** 29729_marvin_sharangabo_assignment5

---

## 1. Package dependencies

`reg_constants_pkg` holds every fixed value and depends on nothing. `reg_util_pkg` uses it, and `registrar_pkg` and `report_pkg` use both. That is why the scripts must run in order, from 01 to 07.

## 2. Public and private elements

All functions in `reg_util_pkg` and all routines in `report_pkg` are public, because other packages, SQL queries and the Finance Office need them.

In `registrar_pkg`, `can_enroll` and `log_action` are private, so nobody can skip the rules or write fake log rows. The session counters, start time and semester are also private, so they can only change through the package procedures.

## 3. README questions

**Q1.** `reg_constants_pkg` has no body because it only declares constants, and there is nothing to implement. If the tuition rate changed, I would edit the constant and recompile the specification, and every package that uses it would then need to be recompiled.

**Q2.** The initialization section runs once per session, on the first call. The second call in the same session did not print the "loaded" message and kept the same start time. A new session printed it again with a new start time.

**Q3.** After the ROLLBACK, the counters did not go back. ROLLBACK only undoes table data, and the counters live in session memory. Only `reset_session` or a new session clears them.

**Q4.** Callers depend only on the specification. Changing the body does not change what they see, so they stay valid. Changing the specification can change the interface, so the objects that depend on it become invalid.

## 4. Challenges

- Keeping track of the changes I made to each file and committing them step by step.
- Getting all the screenshots in the right order, especially the session tests that needed a new connection.
- A PLS-00201 error in the test, because `report_pkg` had not been compiled yet.

## 5. Lessons learned

Packages separate the interface from the code, so the body can change without breaking callers. Constants keep every rule value in one place. Private elements protect the module, and package variables live in session memory, outside the transaction.