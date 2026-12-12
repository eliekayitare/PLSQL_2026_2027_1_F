# ARMS: three findings from the real data

**Data:** Open University Learning Analytics Dataset (OULAD), loaded into ARMS by `pkg_load`: **28,785 students**, **32,593 enrollments** in 22 course offerings (7 modules, terms 2013B to 2014J), **173,912 assessment scores**. Licence CC BY 4.0 ([dataset/README.md](../dataset/README.md)).

**Where the numbers come from:** the `v_ai_*` views in [`11_analysis_views.sql`](../sql/11_analysis_views.sql). The text of each finding is also a view, `v_ai_findings`, computed from the data every time it is read. The charts are drawn from the same views by [`docs/charts/make_charts.ps1`](charts/make_charts.ps1).

Overall (`v_ai_summary`): **47.2%** passed (9.3% with distinction), **21.6%** failed, **31.2%** withdrew.

---

## Finding 1: missing the first assessment is the strongest early warning

![Final result by score on the first assessment](charts/finding1_first_assessment.svg)

7,239 enrollments (22.2%) never submitted the first assessment of their course. **Only 1.8% of them passed and 77.8% withdrew**, while 73.2% of students who scored 80 or more passed.

| First assessment | Students | Share | Passed | Failed | Withdrew |
|---|---:|---:|---:|---:|---:|
| Not submitted | 7,239 | 22.2% | 1.8% | 20.4% | 77.8% |
| Under 40 | 1,575 | 4.8% | 34.5% | 27.4% | 38.1% |
| 40-59 | 2,993 | 9.2% | 34.2% | 38.4% | 27.4% |
| 60-79 | 9,515 | 29.2% | 57.1% | 24.4% | 18.5% |
| 80-100 | 11,271 | 34.6% | 73.2% | 14.8% | 12.0% |

**What to do:** contact every student who misses the first assessment within a week of its due date. The first assessment is due in the first weeks of the term, so this signal comes early enough to act on. Step 9 (prediction) uses it.

View: `v_ai_first_assessment`.

---

## Finding 2: students who take too many credits withdraw

![Final result by credits taken in the term](charts/finding2_workload.svg)

Students taking **more than 120 credits** in a term withdrew **51.3%** of the time, against **25.4%** for 60 credits or fewer. Their pass rate was 30.4% against 51.8%. The rate gets worse at every step up.

| Credits in the term | Students | Passed | Withdrew |
|---|---:|---:|---:|
| Up to 60 | 20,568 | 51.8% | 25.4% |
| 61-90 | 3,379 | 43.7% | 35.8% |
| 91-120 | 6,390 | 40.2% | 40.3% |
| Over 120 | 2,256 | 30.4% | 51.3% |

**What to do:** keep a credit limit per term and advise students above it. ARMS already enforces this as business rule **R3** (`pkg_rules.c_max_credits_per_term`, refused with `ORA-20403`). The limit can be changed live by recompiling `pkg_rules`.

View: `v_ai_workload`.

---

## Finding 3: pass rates follow deprivation

![Pass rate by deprivation band](charts/finding3_deprivation.svg)

The pass rate rises almost step by step from **35.2%** for students from the most deprived areas (IMD 0-10%) to **57.5%** for the least deprived (90-100%): a gap of **22.3 points**.

| IMD band | Students | Passed | Withdrew |
|---|---:|---:|---:|
| 0-10% (most deprived) | 3,311 | 35.2% | 37.2% |
| 10-20% | 3,516 | 38.6% | 35.4% |
| 20-30% | 3,654 | 40.7% | 36.2% |
| 30-40% | 3,539 | 46.9% | 30.9% |
| 40-50% | 3,256 | 46.6% | 32.0% |
| 50-60% | 3,124 | 48.8% | 28.8% |
| 60-70% | 2,905 | 51.9% | 29.6% |
| 70-80% | 2,879 | 51.5% | 27.7% |
| 80-90% | 2,762 | 54.1% | 28.0% |
| 90-100% (least deprived) | 2,536 | 57.5% | 25.9% |

1,111 students with an unknown band are left out of the chart.

**What to do:** offer extra study support and early contact to students from the most deprived areas. The same pattern shows for prior education (29.7% pass with no formal qualifications, 65.5% with a postgraduate one) and for students on a repeat attempt (49.3% first attempt, 27.5% third or later).

View: `v_ai_outcome_by_group` (also gives education, age, gender, disability and previous attempts).

---

## Prediction: two methods compared

Can ARMS tell, just after the first assessment is due, which students will fail or withdraw? [`12_prediction.sql`](../sql/12_prediction.sql) compares two methods, both written in PL/SQL (`pkg_predict`).

- **Rule:** at risk if the first assessment was not submitted or scored under 40 (finding 1).
- **Naive Bayes:** a probability from six facts known at that moment: first-assessment band, credits that term, previous attempts, deprivation band, education, age band. Gender and disability are left out on purpose.

Both learn from **2013** (12,015 enrollments) and are tested on **2014** (15,889 enrollments they never saw); 44.5% of the test students failed or withdrew. Students who had already withdrawn before the first assessment was due are left out, and the term's average score is not used, because neither would be known at prediction time.

| Method | Accuracy | Precision | Recall | F1 | Caught | Missed | False alarms |
|---|---:|---:|---:|---:|---:|---:|---:|
| Rule | 65.6% | **78.8%** | 31.2% | 44.7% | 2,208 | 4,866 | 593 |
| Naive Bayes | **69.3%** | 70.2% | **54.1%** | **61.1%** | 3,824 | 3,250 | 1,626 |

- **Naive Bayes is better overall** (F1 61.1% against 44.7%): it finds **1,616 more** at-risk students, at the cost of 1,033 more false alarms.
- **The rule is more precise:** when it flags a student, it is right 78.8% of the time. It is simple to explain and needs no training.
- **Use:** the rule for an automatic alert to the instructor; Naive Bayes to rank students for advisers who can contact more people.

Views: `v_ai_prediction_comparison` (the table above), `v_ai_risk_by_course` (predicted against actual per course), `v_ai_risk_factors` (what the model learned). `pkg_predict.risk_probability(...)` gives the probability for any set of facts, e.g. 97.9% when the first assessment is missed against 57.9% for the same student scoring 60-79.

## Other views
| View | What it shows |
|---|---|
| `v_ai_course_outcomes` | Results per course and term (e.g. module CCC loses 43-46% of its students to withdrawal; GGG under 17%) |
| `v_ai_withdrawal_timing` | When withdrawn students left: 26.6% before the term started, 23.7% in the first 30 days |
| `v_ai_assessment_types` | Average score and late submissions per assessment type |

## Limits
- These are associations, not causes: for example, students with more credits may also have less free time for other reasons.
- The data is from one university (2013-2014). The ARMS sample records (courses 1-5) have no final result and are not in these views.
- Groups with fewer than 10 students are hidden in every `v_ai_*` view, so no single student can be picked out.

## Redraw the charts
```powershell
.\docs\charts\make_charts.ps1 -User <your_user>
```
Needs `sqlplus` on the PATH and `11_analysis_views.sql` run first.
