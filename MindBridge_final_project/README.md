# MindBridge

**An online mental health booking and management system, built in Oracle PL/SQL.**

Uwamariya Henriette · 29585 · INSY 8311 Database Development with PL/SQL · Lecturer: Elie Kayitare

---

## Why I built it

Depression is common among students, but very few of them ever see a therapist. Booking is slow, nobody notices who is struggling most, and clinics lose track of who keeps missing sessions.

MindBridge is my answer to that. It is a booking and management system for therapy clinics in Rwanda, and everything important happens inside the database: the rules, the checks, the alerts and the predictions. It also learns from real survey data, so when a new patient fills in their intake questionnaire, the clinic can see how likely they are to be depressed and reach out to the people most at risk first.

## Who uses it

- **Patients** create an account, fill in a short intake questionnaire, find a free session and book it.
- **Therapists** open their available times, see their schedule, record who came and who didn't, and write a note after each session.
- **Receptionists** record payments and keep an eye on alerts.
- **Admins** manage accounts and clinics, load the data and see the dashboard and history.

Everyone logs in, and every action checks their role first. An account that has been turned off can't do anything at all.

The interface is **Option B**: a PL/SQL package called `mb_app` that you run from SQL Developer. Each action is one procedure, such as `mb_app.book(slot_id)` or `mb_app.intake(...)`, and the results are printed with `DBMS_OUTPUT`.

## The data

I used the **Student Depression Dataset** (from Kaggle, also published on [OpenML as dataset 46753](https://www.openml.org/d/46753)): 27,901 students answering questions about academic pressure, money, sleep, diet, suicidal thoughts and family history, and whether they have depression. I chose it because it asks the same things a therapist would ask in an intake.

The raw file is read through an **external table** into a staging table, then cleaned in PL/SQL. The loader reads in batches with `BULK COLLECT`, saves the good rows with `FORALL ... SAVE EXCEPTIONS`, and keeps every rejected row with the reason it was rejected.

> **27,901 read · 27,846 loaded · 55 rejected · 49 fixed**
>
> Rejected rows were people who weren't students, and "cities" that were really names or numbers. Fixed rows had misspelled cities or impossible answers, which I kept as "not answered" instead of guessing.

## How it works

The database has 23 tables (plus 2 for staging), 5 packages, 10 triggers and 17 views.

| Package | What it does |
|---|---|
| `mb_core` | Logging in, checking roles, custom errors, and the history log |
| `mb_loader` | Reading, cleaning and loading the survey file |
| `mb_booking` | All 13 business rules |
| `mb_predict` | The two prediction methods and the comparison between them |
| `mb_app` | The interface that people actually use |

**The rules keep the clinic fair and safe.** A slot can't be booked twice. A patient can have only one session a day. Cancelling needs at least 24 hours' notice. You must fill in the intake before booking. Three missed sessions in 90 days pauses booking until an admin reviews it. Clinics are closed on Sundays, and patients registering themselves must be at least 16. When a rule is broken, the action is refused with a clear message and nothing is saved.

**The triggers do the work nobody should have to remember.** When an intake is saved, the risk is predicted on the spot. Suicidal thoughts raise a critical alert straight away. When a patient attends, a payment is created. A third no-show blocks booking and alerts the admin. Paid payments and past appointments can't be changed or deleted, even by typing SQL directly. And every change is written to a history log that says who did what, and when.

## What the data showed

1. **Academic pressure matters most.** 86% of students under the highest pressure have depression, compared with 19% under the lowest.
2. **Money worries come close behind.** 81% of students with the most financial stress have depression, against 32% with the least. That's why I think a system like this should offer low-cost first sessions, or the people who need it most may never book.
3. **Suicidal thoughts are the clearest warning sign.** 79% of students who have had them are depressed, against 23% of those who haven't. This is why MindBridge raises an alert the moment an intake reports them.

The charts behind these findings are in `docs/charts/`.

## Predicting risk

I compared two ways of predicting whether a new patient is likely to be depressed, testing both on the same 5,492 students they had never seen.

| Method | Accuracy | Recall | Used by the system |
|---|---|---|---|
| Rate table, built in PL/SQL | 82.14% | 85.69% | no |
| Logistic regression, trained in Python and applied in PL/SQL | **83.69%** | **88.69%** | **yes** |

Logistic regression won on both measures, so the system now uses it automatically for every new intake. I care most about recall here, because missing someone who is depressed is a much worse mistake than a false alarm. This is a screening aid, not a diagnosis.

## The AI assistant

MindBridge also has an assistant that people can talk to, the way they would with a chatbot. It runs on a free local model (Ollama, `llama3.2:3b`), so nothing leaves the computer.

- **It supports patients.** If someone is stressed, anxious or can't sleep, it listens, gives practical things to try, asks a gentle follow-up question and remembers the conversation.
- **It answers questions about MindBridge**, such as which therapists treat anxiety or which city has the highest depression rate, using only the data Oracle returns. The data is shown under each answer, and if the answer isn't in the data, it says so instead of guessing.
- **It answers anything else too**, from geography to maths to recipes.
- **It keeps people safe.** A message about self-harm always gets the Rwandan helplines (912, 112, 114) straight away. It never diagnoses or names medicines, and it can only *read* 8 safe views. It can't see private patient records and can't change anything.

You can use it in `notebook/ask_mindbridge.ipynb`, or as a chat page in `ai_chat/` with voice input and read-aloud.

## How to run it

1. Connect as **SYSTEM** and run `sql/00_setup_users.sql`. Put the data file at `C:\mindbridge_data\student_depression.arff`.
2. Connect as **MINDBRIDGE** and run `sql/01` to `sql/11` in order. This builds everything, loads and cleans the data, and adds clinics, staff and patients.
3. Install the Python packages: `pip install oracledb pandas matplotlib scikit-learn requests jupyter flask`. Then run `notebook/analysis.ipynb` to make the charts and train the prediction.
4. Run the demo: `sql/12_demo.sql`. To start the demo fresh, run `sql/98_reset_demo_data.sql` and then `sql/11_load_and_setup.sql` again.
5. For the AI, install [Ollama](https://ollama.com) and run `ollama pull llama3.2:3b`. Then go into `ai_chat`, run `python app.py`, and the chat opens in your browser.

Try it with `admin / Admin#2026`, `grace.u / Therapist#2026`, `diane.r / Reception#2026` or `amani / Patient#2026`.

## What I'd do next

The survey comes from students in India, because there is no public Rwandan dataset like it yet. Before real use, I would retrain the prediction on local data. The people in the demo are example accounts, and the AI is slow on a laptop without a graphics card. It would answer in about a second on a proper server.

The full report is in [`29585_Henriette_Uwamariya_finalproject.pdf`](29585_Henriette_Uwamariya_finalproject.pdf).

## Files

```
29585_Henriette_Uwamariya_finalproject.pdf   the full report
sql/        everything in the database: tables, loading, rules, triggers, views, interface, demo
notebook/   analysis.ipynb (charts, findings, prediction) and ask_mindbridge.ipynb (the AI)
ai_chat/    the AI as a chat page
docs/       the charts
```
