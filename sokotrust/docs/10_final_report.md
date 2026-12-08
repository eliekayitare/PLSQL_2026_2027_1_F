# SokoTrust: E-Commerce Consumer Protection & Compliance Monitoring System
## Final project report: INSY 8311 Database Development with PL/SQL
UGANJE Lorie Altessa, 28820

> **How to complete this draft:** every `[[ … ]]` marker must be replaced with output from **your own**
> database run (`import_run.log`, `report_pkg.print_findings`, `tests/test_report.txt`). Do not type
> numbers that you did not obtain from the database.

### 1. Problem statement
Rwanda already has online marketplaces (e.g. Murukali, Isokko) and delivery companies (e.g. Vuba Vuba),
but consumers still lose money to unreliable sellers. The existing Trust Seal certifies platforms, not
individual sellers. The Competition and Consumer Protection Law (Law n° 011/2026), as stated in the project
proposal, requires sellers to hold a valid licence, acknowledge complaints within 72 hours, answer them
within 15 days, and not use fake reviews. No simple system checks each seller against these duties.

### 2. Objectives
1. Allow selling only after RDB licence verification, and block sales when a licence is rejected, suspended or expired.
2. Monitor complaint deadlines and record alerts and violations automatically.
3. Detect suspicious reviews and late deliveries.
4. Keep immutable evidence and a full audit trail for RICA inspectors.
5. Calculate a transparent Trust Score and suspend sellers automatically (Rule 8).
6. Answer the six analytical questions, forecast complaints, and provide a safe AI assistant.

### 3. Users and roles
Consumer, Seller, RDB Officer, Compliance Officer, RICA Inspector (read-only) and Administrator. Every
operation calls `SECURITY_PKG.REQUIRE`, which checks that the account exists, that it is ACTIVE, and the
user's role. Details: `docs/01_architecture.md`.

### 4. Design
* ER diagram: `docs/diagrams/sokotrust_erd.svg` (27 core tables, 39 foreign keys) plus 10 staging and import tables.
* Packages, triggers, jobs and their execution order: `docs/01_architecture.md`.
* Business-rule enforcement matrix: `docs/02_business_rules.md`.
* Trust Score formula and justification: `docs/04_trust_score.md`.

### 5. Data
The Olist dataset was adapted to Rwanda: RWF at 262.70 per BRL, districts, MTN MoMo and Airtel Money, and
simulated licences and complaint handling, which are clearly flagged (`docs/03_data_import.md`).

Import results (paste the output of `report_pkg.print_import_report`):

| Entity | Processed | Imported | Rejected | Seconds | Status |
|---|---|---|---|---|---|
| [[ from import_run.log ]] | | | | | |

Main rejection reasons: [[ from v_import_reject_reasons ]]

### 6. Analytics and findings
Answer each question with the real numbers from `EXEC report_pkg.print_findings;` and the dashboard:

1. **Rule breakers:** [[ top sellers, dominant violation types ]]. Remember that response violations on
   imported data come from simulated handling, so they show how the rules behave rather than real seller
   conduct.
2. **Complaint speed:** [[ average hours to acknowledge, days to respond, % missed for each deadline ]]
3. **Suspicious reviews:** [[ number of sellers and seller-days flagged, maximum 5-star reviews in a day ]]. This finding comes from real review data.
4. **Late deliveries:** [[ overall late %, worst and best districts ]]. Real delivery dates.
5. **Late vs complaints:** [[ complaint rate and average score for LATE vs ON TIME, correlation ]]. Real data.
6. **Next month:** [[ MA forecast and MAE, LR forecast and MAE, best method ]]

Write at least three findings, for example "late orders had X% complaints against Y% for on-time orders"
**using the numbers you observed**, and state what each one means for consumer protection policy.

### 7. Prediction
Methodology: `docs/05_prediction.md`. Results: [[ v_q6_latest_forecast + back-test table ]]

### 8. AI assistant
Design and security: `docs/06_ai_assistant.md`. Screenshots of the four questions: [[ insert ]]

### 9. Live rule modification
`database/60_live_rule_change.sql`: the Rule 5 threshold changed from 10 to 5 (configuration only), and Rule 8
v2 (a CRITICAL violation suspends immediately) was introduced by recompiling only `SUSPENSION_RULES_PKG` body.
Before/after output: [[ insert ]]

### 10. Testing
Plan: `docs/07_testing.md`. Results: [[ docs/test_results.md: PASS/FAIL per area ]]

### 11. Limitations and honesty statement
* The licences and the seller-side complaint handling times of imported data are simulated test data, not
  RDB or seller records.
* The Olist data is Brazilian (2016–2018). The district mapping and currency conversion are assumptions used
  only to test the system.
* The forecast "next month" for the imported history is the month after the last complete Olist month.

### 12. Conclusion
[[ your conclusion ]]
