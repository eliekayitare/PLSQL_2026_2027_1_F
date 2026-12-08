# 2. The eight business rules: where each is enforced

Each rule is enforced in **three places**: the package (friendly message and role check), the trigger or
constraint (protection against plain SQL), and the test suite (success and failure cases).

| Rule | Requirement | Package layer | Database layer (works with plain SQL) | Tests |
|---|---|---|---|---|
| 1 Licence | Sell only after an RDB officer verifies the licence, registration number and expiry. Rejected, suspended or expired → products hidden and sales blocked | `SELLER_PKG` (submit/verify/reject/suspend/reinstate, `can_sell`), `ORDER_PKG.ADD_PRODUCT` | `TRG_SELLERS_BI` (new sellers are PENDING) · `TRG_SELLERS_BU` (ACTIVE needs a valid licence) · `TRG_LICENCES_BIU` (RDB number must match; only an active RDB officer decides; an expired licence cannot be verified; valid transitions only) · `TRG_LICENCES_CMP` → `sync_seller` · `TRG_SELLERS_STATUS_CMP` (hide or restore products) · `TRG_PRODUCTS_BIU` (no visible product without a licence) · `TRG_ORDER_ITEMS_BI` (sale blocked) · `TRG_ORDERS_BU` (approval blocked) · `UQ_LICENCES_ONE_OPEN` · job `SOKO_LICENCE_EXPIRY_JOB` | R101–R116 |
| 2 Acknowledge in 72 h | Alert when the deadline passes | `COMPLAINT_PKG.ACKNOWLEDGE`, `CHECK_ACK_DEADLINES` | `TRG_COMPLAINTS_CMP` computes the deadline (it is never accepted from the caller), blocks deadline edits, raises the alert on late acknowledgement or a passed deadline, and refuses a fake flag before the deadline · job every 15 minutes | R201–R208 |
| 3 Respond in 15 days | Violation when the deadline passes | `COMPLAINT_PKG.RESPOND`, `CHECK_RESPONSE_DEADLINES` | Same trigger: response only after acknowledgement, a text is required, a RESPONSE_DEADLINE_MISSED violation is recorded at the deadline, flags cannot be undone · hourly job | R301–R307 |
| 4 Review eligibility | Only the order's customer, after delivery, once per order, score 1–5 | `REVIEW_PKG.SUBMIT_REVIEW`, `ELIGIBILITY` | `TRG_REVIEWS_INS_CMP` (status DELIVERED, same customer, date after delivery) · `UQ_REVIEWS_ORDER` · `CK_REVIEWS_SCORE` · `TRG_REVIEWS_BUD` (no edits or deletes) | R401–R409 |
| 5 Suspicious 5-star | More than 10 five-star reviews for one seller in one day → flag | `COMPLIANCE_PKG.CHECK_SUSPICIOUS_REVIEWS` | After-statement section of `TRG_REVIEWS_INS_CMP` checks each seller/day touched → flag, alert, evidence, Trust Score. The threshold is `SUSPICIOUS_5STAR_THRESHOLD` | R501–R506 |
| 6 Order and payment | CREATED→APPROVED→SHIPPED→DELIVERED; payment = order total | `ORDER_PKG`, `PAYMENT_PKG.MAKE_PAYMENT` | `TRG_ORDERS_BI` (new orders start CREATED) · `TRG_ORDERS_BU` (transition map, approval needs paid = total, total frozen after payment) · `TRG_PAYMENTS_CMP` (sum of payments = total, checked after the statement) · `CK_PAYMENTS_METHOD` · `CK_ORDERS_TS_*` | R601–R615 |
| 7 Late delivery | Counts against the Trust Score; eligible consumers can request refunds | `PAYMENT_PKG.REQUEST_REFUND`, `DECIDE_REFUND`, `PAY_REFUND` | `TRG_ORDERS_BU` computes `is_late` and `late_days` · `TRG_ORDERS_DELIVERY_CMP` (LATE_DELIVERY alert + Trust Score) · `TRG_REFUNDS_BIU` (late, owner, within the window, amount = total) · `TRG_REFUNDS_CMP` (paid → payment REFUNDED; seller rejects an eligible refund → violation) | R701–R709 |
| 8 Auto suspension | 3+ violations in 90 days or Trust Score < 40 → suspended | `SUSPENSION_RULES_PKG.SHOULD_SUSPEND`, `COMPLIANCE_PKG.EVALUATE_SUSPENSION` (after every recalculation) | `TRG_SELLERS_BU`: SUSPENDED needs a decision row, lifting a suspension needs a REACTIVATE decision, the score cannot be typed in · `TRG_VIOLATIONS_CMP` recalculates · daily job · reactivation refused while the score is below 40 | R801–R815 |

**Interpretation choices** (documented so they can be discussed):

* "3 violations within 90 days" is a sliding window. Only violations recorded after the seller's last
  reactivation count, otherwise a reactivated seller would be suspended again immediately for old history.
  Dismissed violations never count.
* Rule 5 flags a pattern. It does not prove fraud, so it raises an alert and a Trust Score penalty. A
  FAKE_REVIEWS violation is recorded only when a compliance officer confirms it.
* A late delivery counts against the Trust Score (Rule 7). It is not a violation by itself, because the
  proposal names it as a score factor and a violation would quickly suspend every seller with many orders.
* Refund amount = the order total; the refund window is 30 days after delivery (configurable).
* A paid order cannot be cancelled. The consumer uses the refund route instead.
