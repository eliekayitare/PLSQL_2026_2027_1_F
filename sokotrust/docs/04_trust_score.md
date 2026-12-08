# 4. Trust Score

## 4.1 Formula

```
Trust Score = max(0, 100 − P_late − P_complaints − P_reviews − P_violations)

P_late       = W_LATE × (late + k·g) / (delivered + k)
P_complaints = (W_ACK × ack_missed + W_RESP × resp_missed) / (complaints + k)
P_reviews    = min(CAP_SUSP, PEN_SUSP_DAY × suspicious_days)
P_violations = min(CAP_VIOL, PEN_VIOL × active_violations)
```

| Symbol | Config key | Default | Meaning |
|---|---|---|---|
| W_LATE | TS_W_LATE | 40 | Points lost when every delivery is late |
| k | TS_SMOOTH_K | 5 | Smoothing pseudo-observations |
| g | (calculated) | platform late rate | Prior used for smoothing |
| W_ACK | TS_W_ACK | 10 | Points lost when every complaint is acknowledged late |
| W_RESP | TS_W_RESP | 20 | Points lost when every complaint is answered late |
| PEN_SUSP_DAY / CAP_SUSP | TS_PEN_SUSP_DAY / TS_CAP_SUSP | 5 / 15 | Per flagged suspicious-review day, capped |
| PEN_VIOL / CAP_VIOL | TS_PEN_VIOL / TS_CAP_VIOL | 8 / 40 | Per OPEN or CONFIRMED violation, capped |

## 4.2 Why this formula

* **Rates, not counts, for behaviour.** A seller with 2,000 orders should not lose more points than a seller
  with 20 orders at the same late rate. Late deliveries and complaint handling are therefore rates.
* **Smoothing for small sellers.** With one order, one late delivery would mean a 100% late rate. Adding k = 5
  pseudo-orders at the platform average `g` pulls small samples towards the average. This is standard
  Bayesian (additive) smoothing. Complaint rates are smoothed towards 0, so a single slip does not dominate.
* **Weights follow the law's emphasis.** Missing the 15-day formal response (a violation under Rule 3) weighs
  twice as much as a late 72-hour acknowledgement (an alert under Rule 2). Late delivery has the largest single
  weight because it directly costs consumers money (Rule 7).
* **Counts for proven misconduct.** Violations and flagged review days are discrete events, so each costs a
  fixed number of points. Caps stop one category from wiping out the score alone.
* **The suspension line is meaningful.** The maximum behavioural penalty (late deliveries plus complaint
  handling) is 70. A score below 40 (Rule 8) therefore needs poor behaviour **and** proven misconduct, or
  very poor behaviour on everything.
* **Reversible by compliance.** Dismissing a violation, answering complaints on time and delivering on time
  all raise the score. This is the "successful compliance action" the brief asks to demonstrate.

## 4.3 When it is recalculated

After: registration, delivery (on time or late), complaint filed / acknowledged / responded / deadline missed,
suspicious-review flag, and violation recorded / confirmed / dismissed. The recalculation is triggered by
triggers or packages. It also runs for every seller after the import. Every calculation is stored in
TRUST_SCORES with each component and the triggering event; the seller dashboard plots this history.

## 4.4 Demonstration

Tests R501–R505 (suspicious reviews lower the score), R304–R305 (a missed response lowers it),
R702–R704 (a late delivery lowers it), R808–R809 (a dismissal raises it), and R812–R814 (a score below 40 →
suspension → reactivation refused). `OFFICER_PKG.EXPLAIN_SCORE` / `TRUST_PKG.EXPLAIN_SCORE` prints the
breakdown in plain language, for example:
`Score 81.6 = 100 - late deliveries 2.4 (...) - complaint handling 4.29 (...) - suspicious reviews 5 (...) - violations 8 (...)`.
The numbers above only illustrate the format; real values come from your database.
