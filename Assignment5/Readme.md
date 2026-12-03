# Assignment 5
Name: Uwase Cynthia

ID:29582

Branch:29582_cynthia_uwae_assignment5

# Package Dependencies
reg_constants_pkg stands alone first, reg_util_pkg builds on it, and registrar_pkg plus report_pkg rely on both requiring numbered execution from 01 to 07.

# Public and Private Scope
reg_util_pkg and report_pkg expose their routines for external callers and tuition reporting, while registrar_pkg keeps helpers, counters, start time, and semester hidden inside its body so callers cannot bypass rules or tamper with session state.

# Questions

Question1: Pure constant declarations need no body; altering tuition means updating the constant, recompiling the spec, and recompiling dependent packages.

Question2: Initialization fires once per session on first use, preserving the timestamp and skipping the load line on repeat calls in that session, while a fresh session triggers it anew.

Question3: ROLLBACK reverts table rows only, leaving in-memory session counters intact until reset_session runs or the session closes.

Question4: Specs define the contract callers rely on, so body edits leave callers valid whereas spec edits can invalidate dependents.

# Challenges

Committing file edits incrementally across phases.

Capturing screenshots in sequence across separate connections.

# Key Takeaway

centralized constants prevent drift, encapsulation protects invariants, and package state persists in session memory beyond transactions.


