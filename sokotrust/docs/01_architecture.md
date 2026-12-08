# 1. System architecture

## 1.1 Three-tier design

```
 Streamlit web app (app/)  ── connects as SOKO_APP ──▶  PL/SQL API packages  ──▶  tables
   six role dashboards                                  (role + status check)      │
   AI assistant page  ────── connects as SOKO_AI  ──▶  AI_* views (SELECT only)    │
                                                                                   ▼
 SQL*Plus / SQL Developer as SOKOTRUST (plain SQL)  ───────────────────────▶  triggers + constraints
                                                                              still enforce every rule
 DBMS_SCHEDULER jobs ──▶ licence expiry · 72 h / 15 day deadlines · Rule 8 · forecast
```

| Account | Purpose | Privileges |
|---|---|---|
| SOKOTRUST | Owns all objects; runs imports and tests | Full rights on its own schema |
| SOKO_APP | Used by the web application | Can EXECUTE 8 API packages and SELECT the `V_*` views. It has **no** INSERT/UPDATE/DELETE on any table |
| SOKO_AI | Used by the AI assistant | Can SELECT the `AI_*` views only |

**Application context.** `SOKOTRUST_CTX` can only be written by `CTX_PKG`. It holds the application user
who is acting (used by triggers and the audit trail) and the mode: `NORMAL`, `IMPORT` (bulk load),
or `MAINTENANCE` (time simulation in the test suite only). The modes cannot be set through the web app,
because `CTX_PKG` and `IMPORT_PKG` are not granted to SOKO_APP.

## 1.2 Tables (27 core + 10 import/staging)

| Group | Table | Purpose and key relationships |
|---|---|---|
| Access | ROLES | The six roles. Check constraint on `role_code` |
| | USERS | Accounts with a salted SHA-256 hash and `account_status` ACTIVE/INACTIVE. Never deleted |
| | USER_ROLES | Many-to-many USERS↔ROLES. PK is (user_id, role_id). `assigned_by` → USERS |
| Reference | DISTRICTS | The 30 districts of Rwanda and their province |
| | REGION_MAP | Olist Brazilian state → district (1:1, unique district) |
| | SYSTEM_CONFIG | Every threshold and weight, with min/max range checks |
| | VIOLATION_TYPES | Violation catalogue with severity and legal basis |
| Sellers | SELLERS | One per business. Unique 9-digit `rdb_reg_number`; `seller_status` PENDING/ACTIVE/BLOCKED/SUSPENDED; `current_trust_score`. → USERS (owner, 0..1), DISTRICTS |
| | SELLER_LICENCES | Licence applications and RDB decisions; `is_simulated` flag. → SELLERS, USERS (officer). A unique function-based index allows one open licence per seller |
| Commerce | PRODUCTS | Listing owned by one seller; `is_visible` + `hidden_reason`. → SELLERS |
| | CUSTOMERS | Consumer profile (0..1 per user). → USERS, DISTRICTS |
| | ORDERS | Status CREATED→APPROVED→SHIPPED→DELIVERED (+CANCELLED), timestamps, `is_late`, `late_days`, total in RWF. → CUSTOMERS |
| | ORDER_ITEMS | PK (order_id, item_seq). → ORDERS, PRODUCTS, SELLERS |
| | PAYMENTS | MTN_MOMO / AIRTEL_MONEY, unique (order_id, payment_seq). → ORDERS |
| | REFUNDS | One per order, late deliveries only. → ORDERS, CUSTOMERS, USERS |
| Complaints | COMPLAINTS | Filing time, 72 h and 15-day deadlines computed by trigger, acknowledgement and response, alert/violation flags. → ORDERS, CUSTOMERS, SELLERS |
| | REVIEWS | Unique per order, score 1–5, `is_suspicious`. → ORDERS, CUSTOMERS, SELLERS |
| | SUSPICIOUS_REVIEW_FLAGS | One row per seller per day over the Rule 5 threshold. → SELLERS |
| Compliance | VIOLATIONS | OPEN/CONFIRMED/DISMISSED; unique per (seller, type, source record). → SELLERS, VIOLATION_TYPES, USERS |
| | COMPLIANCE_ALERTS | System-raised alerts with an officer workflow. → SELLERS, USERS |
| | COMPLIANCE_DECISIONS | Every suspension, reactivation, licence decision and violation decision (append-only). → SELLERS, ALERTS, VIOLATIONS, USERS |
| | TRUST_SCORES | Score history with each component (append-only). → SELLERS |
| Evidence | AUDIT_LOGS | Who, what, table, record, old value, new value, time, decision, outcome (append-only) |
| | EVIDENCE_RECORDS | Evidence with a snapshot of seller status and score at the time (append-only). → SELLERS, USERS |
| Prediction | PREDICTION_RUNS, PREDICTIONS | Back-tests and forecasts, MAE, best method |
| Testing | TEST_RESULTS | Recorded outcome of every test |
| Import | STG_* (8), IMPORT_RUNS, IMPORT_REJECTS | Raw text staging, run statistics, rejected rows with reason codes |

**Normalisation.** The schema is in 3NF. Customer and seller locations reference DISTRICTS instead of
repeating names. Roles are a separate many-to-many relation. Order totals are stored because the law
needs the amount the customer agreed to pay; triggers keep the total consistent with the items, and a
total cannot change after payment. `SELLERS.current_trust_score` is a controlled denormalisation for
fast checks: a trigger only accepts the value last written to TRUST_SCORES.

The full diagram is `docs/diagrams/sokotrust_erd.svg`, generated from `01_tables.sql` by `generate_erd.py`.

## 1.3 Packages

| Package | Responsibility |
|---|---|
| CTX_PKG | The only writer of the application context |
| UTIL_PKG | Configuration lookup, audit (normal and autonomous "DENIED"), evidence, currency conversion |
| SECURITY_PKG | Login, password hashing, the `require()` role and status check, registration, admin operations, configuration |
| SELLER_PKG | Rule 1: registration, licence submit/verify/reject/suspend/reinstate, expiry, `can_sell`, `sync_seller` |
| ORDER_PKG | Products and the order life cycle (Rule 6) |
| PAYMENT_PKG | Payments (Rule 6) and refunds (Rule 7) |
| COMPLAINT_PKG | Complaints, acknowledgement and response, deadline jobs (Rules 2 and 3) |
| REVIEW_PKG | Review eligibility and submission (Rule 4) |
| TRUST_PKG | Trust Score calculation, history and explanation |
| SUSPENSION_RULES_PKG | The Rule 8 decision. It is isolated so it can be changed live |
| COMPLIANCE_PKG | Alerts, violations, suspension and reactivation, Rule 5 detection |
| OFFICER_PKG | The narrow compliance API granted to the app |
| IMPORT_PKG | The Olist pipeline |
| REPORT_PKG | Import report, KPIs, seller history, printed findings |
| PREDICTION_PKG | Moving average and linear regression with walk-forward MAE |

## 1.4 Execution order: how triggers and packages interact

Example: a seller acknowledges a complaint 4 days after it was filed (late).

1. The app calls `COMPLAINT_PKG.ACKNOWLEDGE(actor, id)`.
2. `SECURITY_PKG.REQUIRE` checks that the account exists, is ACTIVE and has the SELLER role, then
   writes the actor into the context. On failure it writes a DENIED audit row (autonomous) and raises -20001 or -20002.
3. The package checks ownership and runs `UPDATE complaints SET complaint_status='ACKNOWLEDGED'`.
4. **BEFORE EACH ROW** (`TRG_COMPLAINTS_CMP`) validates the status transition, stamps `acknowledged_at`,
   detects that it is late, sets `ack_alert_raised='Y'` and queues an event. It only reads other tables.
5. The constraint checks run (`CK_COMPLAINTS_ACK_SEQ` …).
6. **AFTER EACH ROW** (`TRG_AUD_COMPLAINTS`) writes the audit row with the old and new values.
7. **AFTER STATEMENT** (compound trigger) raises the ACK_DEADLINE_MISSED alert. The alert's own
   trigger stores evidence. Then `TRUST_PKG.RECALCULATE` runs. This can safely read COMPLAINTS here,
   because the statement has finished, so there is no ORA-04091 mutating-table error.
8. `TRUST_PKG` inserts a TRUST_SCORES row and updates SELLERS. `TRG_SELLERS_BU` accepts the score only if it
   matches that row. `COMPLIANCE_PKG.EVALUATE_SUSPENSION` asks `SUSPENSION_RULES_PKG` whether Rule 8 applies.
   If it does, a decision row is written first, then the status update, which the trigger allows only because
   the decision exists. The `TRG_SELLERS_STATUS_CMP` after-statement section hides the seller's products.
9. The app commits. If anything raised an error, the whole operation rolls back. The DENIED audit rows survive
   because they were written in an autonomous transaction.

Oracle's general firing order within one statement is BEFORE STATEMENT → (BEFORE ROW → constraint
check → AFTER ROW) for each row → AFTER STATEMENT. When several triggers share a timing point, SokoTrust
avoids depending on their relative order: validation triggers never depend on audit triggers.

## 1.5 Implementation roadmap (as built)

1. Accounts and context → 2. tables and constraints → 3. reference data → 4. package specs →
5. bodies (core, then domain packages) → 6. views → 7. triggers → 8. audit triggers → 9. jobs → 10. grants →
11. demo users → 12. staging load → 13. import and post-processing → 14. forecast → 15. test suite →
16. web app → 17. AI assistant → 18. live rule change → 19. documentation and demonstration.
The web app was built only after the database layer was complete. Its pages call the same packages that the
tests exercise.
