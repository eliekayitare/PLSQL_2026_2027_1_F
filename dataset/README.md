# ARMS dataset: Open University Learning Analytics Dataset (OULAD)

## Source
- **Name:** Open University Learning Analytics Dataset (OULAD)
- **Owner:** The Open University, United Kingdom. Real, anonymised student records.
- **Download:** UCI Machine Learning Repository, dataset 349
  (https://archive.ics.uci.edu/dataset/349/open+university+learning+analytics+dataset)
- **Licence:** CC BY 4.0 (free to use with attribution)
- **Citation:** Kuzilek, J., Hlosta, M. & Zdrahal, Z. *Open University Learning Analytics dataset.*
  Scientific Data 4, 170171 (2017). https://doi.org/10.1038/sdata.2017.171

## Files used (in `oulad/`)
| File | Rows | What it holds |
|---|---:|---|
| `courses.csv` | 22 | 7 modules (AAA-GGG) x terms they ran (2013B, 2013J, 2014B, 2014J) |
| `assessments.csv` | 206 | Assessments of each offering: type (TMA, CMA, Exam), due day, weight |
| `studentInfo.csv` | 32,593 | One row per student per offering: background and final result |
| `studentRegistration.csv` | 32,593 | Registration and withdrawal day of each enrollment |
| `studentAssessment.csv` | 173,912 | Every score a student got on an assessment |
| **Total** | **239,326** | |

`studentVle.csv` (10.6 million click-log rows, 450 MB) and `vle.csv` are not used: ARMS does not track online activity.

## How the data maps to ARMS
| Dataset | ARMS table | Rule |
|---|---|---|
| module code AAA ... GGG | `COURSES` 101 ... 107 | title "OU Module AAA"; 4 credit hours each (the dataset has no credit value) |
| presentation 2013B / 2013J | `TERMS` | B starts 1 February, J starts 1 October; length from `courses.csv` |
| id_student | `STUDENTS` + `STUDENT_PROFILES` | anonymised, so name = "Student 11391", e-mail = student11391@example.org; status Inactive (the data ends in 2015) |
| studentInfo + studentRegistration | `ENROLLMENTS` | registration day is counted from the term start; "?" becomes an empty date |
| assessments | `ASSESSMENTS` | |
| studentAssessment | `ASSESSMENT_RESULTS` | rows with score "?" are rejected as MISSING_SCORE |
| final_result + weighted average score | `GRADES` | Distinction = A; Pass with average >= 70 = B; other Pass = C; Fail = F; Withdrawn = W |
| (none in the dataset) | `INSTRUCTORS` 101-110, `TEACHING_ASSIGNMENTS` | fictional instructors; BBB, DDD and FFF change instructor in 2014 |

## Result of the load (tested on Oracle XE 21c)
```
Rows read from staging ........... 206,711
Rows loaded ...................... 296,734
Rows rejected .................... 173   (MISSING_SCORE)
Load finished in 5 s (BULK COLLECT LIMIT 1000, FORALL SAVE EXCEPTIONS)
```
