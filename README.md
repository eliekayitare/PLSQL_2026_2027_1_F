# Rwanda Land Parcel Registration and Dispute Tracker

**INSY 8311 – Database Development with PL/SQL, AUCA Kigali – Final project**
Mbabazi Keza Fidelis · 20251SEN178 · Group F · Instructor: Elie Kayitare

---

## What this project is about

In Rwanda, land disputes slow down registration, and nobody can quickly see which parcels or sectors are
in trouble. I built an Oracle database that keeps track of land parcels and the disputes on them. It stops
officers from transferring land that is still in dispute, warns them when a parcel sits in a high-risk
sector, and remembers who changed what.

Three kinds of people use it:

- **Land officers** register and transfer parcels, and open and close disputes.
- **Landowners** can see their own parcels and ask for one of them to be transferred.
- **Administrators** manage the user accounts and can read the history.

## Where the data comes from

The data is real: the World Bank's *Rwanda Land Tenure Regularization Pilot Impact Evaluation 2010*.
I used the parcel file (S2), which has 10,012 rows. A second file (S3, 10,038 rows) is loaded into
staging but not used yet.

The survey is a single snapshot from 2010. It has no dates for disputes and no owner names, so I treat
one survey household as one owner, and my prediction estimates disputes per sector instead of
forecasting over time.

## How to run it

You need Oracle 21c XE (pluggable database XEPDB1) and the schema `land_db`. Open each script in
SQL Developer and run it with F5, in this order:

1. `00_drop_land.sql` – clears everything so the project can be rebuilt from scratch
2. `01_tables.sql` – creates the tables
3. `02_staging.sql` – creates the staging tables; the survey CSVs are then imported with SQL Developer's Import wizard
4. `03_pkg_load.sql` – cleans the survey and loads it
5. `04_access_rules.sql` – roles, permissions, business rules and test users
6. `05_pkg_land.sql` – the procedures people use
7. `06_triggers.sql` – the triggers
8. `07_test_rules.sql` – tests that break each rule on purpose
9. `08_views.sql` – views for the charts and for the AI
10. `09_pkg_predict.sql` – the prediction
11. `10_ai_user.sql` – read access for the AI user (the user itself is created once by the DBA)
12. `11_login.sql` – passwords for the website login (asks for a demo password once)
After that, open `notebook/analysis.ipynb`To open the website, run this from the land_final folder, then go to http://localhost:8501:

    py -m pip install streamlit
    py -m streamlit run web/app.py

Type the land_db password in the sidebar and choose a user under "Log in as". in VS Code and click **Run All**. It asks for the passwords
when it needs them. No password is saved in any file, and the survey files are kept out of Git.
To open the website, run this from the land_final folder, then go to http://localhost:8501:

    py -m pip install streamlit
    export LAND_DB_PASSWORD='the land_db password'
    py -m streamlit run web/app.py

Log in with a user from APP_USER (for example officer1). The database password is only given to
the server through LAND_DB_PASSWORD; users never see it.

## How the database is designed

![ER diagram](screenshots/er_diagram.png)

There are 19 tables. The backbone is simple: a **location** has **households**, a household owns
**parcels**, and a parcel can have **disputes**. Around that chain:

- **Registration** and **transfer** record what happens to a parcel over time.
- Small lookup tables hold the fixed lists: land uses, ways of acquiring land, dispute types and units.
- **App user**, **role** and **role permission** decide who may do what.
- **Load run** and **load reject** keep the report of every data load.
- **Alert**, **parcel risk** and **prediction eval** hold warnings and prediction results.
- **Audit log** keeps the history.

Every key and rule has a readable name (`pk_…`, `fk_…`, `ck_…`), so when something is refused, the error
tells you exactly which rule stopped it. A parcel can only ever have one active registration; a special
unique index guarantees that.

![Tables](screenshots/tables_created.png)
![Constraints](screenshots/constraints_1.png)
![Constraints](screenshots/constraints_2.png)

## Loading and cleaning the data

The raw survey goes first into staging tables, exactly as it came. The `pkg_load` package then cleans it
and loads it in batches of 1,000 rows (`BULK COLLECT` and `FORALL`, which is much faster than row by row).

Out of 10,012 rows, **8,481 parcels were loaded and 1,531 were rejected**. Nothing is lost silently:
every rejected row is saved with the reason. The biggest problem was units that can't be converted
safely ("square steps"), followed by missing areas:

| Why a row was rejected | Rows |
|---|---|
| Unit can't be converted safely | 663 |
| Area missing | 509 |
| Unit missing | 136 |
| Land use missing | 71 |
| Area above 100 hectares (treated as an error) | 62 |
| Parcel number missing | 34 |
| Same parcel twice (first copy kept) | 31 |
| Area zero or negative | 23 |
| Location or household missing | 2 |

All areas are converted to square metres, and the original value and unit are kept. The final database
has 311 locations, 3,187 households, 8,481 parcels and 133 disputes from the survey (102 open, 31 closed).
The test script later adds one more parcel, so today there are 8,482.

![Staging counts](screenshots/staging_counts.png)
![Load report](screenshots/load_report.png)
![Rejects](screenshots/rejects.png)

## Business rules and who can do what

Every action goes through the same steps: *who is this, is their account active, does their role allow
this, do the rules allow it?* Only then is the work done. If anything fails, the whole action is undone
and the user sees a clear message.

The main rules:

1. A parcel's area must be above zero, in a known unit.
2. A parcel must have a land use.
3. A parcel can only have one active registration.
4. **A parcel with an open dispute cannot be transferred.**
5. A dispute must belong to a real parcel, and a closed dispute needs a resolution date that is not in the future.

An inactive account is turned away before anything else, and so is anyone whose role doesn't allow the action.

![Rules stopped](screenshots/rules_stopped.png)
![Roles and access](screenshots/roles_access.png)
![Role permissions](screenshots/role_permissions.png)

If I'm asked to change a rule, I know where each one lives. For example, the alert limit of 10 open
disputes per sector is one line in `pkg_rules`, and the 3% risk warning is one line in `pkg_predict`.

## Triggers: what happens on its own

There are 12 triggers. Seven do work automatically:

- the area in square metres is calculated whenever a parcel is saved;
- a parcel is marked as registered when it gets a registration;
- a transfer is refused while the parcel has an open dispute;
- a transfer moves the parcel to the new owner;
- a parcel is locked (DISPUTED) when a dispute opens and unlocked when the last one closes;
- an alert is raised when a sector reaches 10 open disputes;
- the officer sees the parcel's predicted dispute risk on every transfer.

The other five write every change to the **audit log**: who did it, what changed (old and new value),
on which record, and when.

![Triggers](screenshots/triggers.png)
![Allowed actions](screenshots/rules_allowed.png)
![Alerts](screenshots/alerts.png)
![History](screenshots/history.png)

## What the data says

I asked five questions. Each one has its own view in the database, and the notebook turns each view into a chart.

1. Which sectors have the most open disputes?
2. Which land use is disputed most often?
3. Does the way the land was acquired change how often it is disputed?
4. How much land is registered in each district, and how often is it disputed?
5. Are bigger parcels disputed more often?

![Q1](screenshots/chart_q1_sector_disputes.png)
![Q2](screenshots/chart_q2_land_use.png)
![Q3](screenshots/chart_q3_acquisition.png)
![Q4](screenshots/chart_q4_districts.png)
![Q5](screenshots/chart_q5_area_bands.png)

**Three findings**

1. **Disputes cluster in one place.** Sector 4-3-14 alone has 39 open disputes, 38% of all open disputes in the 16 sectors.
2. **Land listed as "Other" use is disputed most.** 3.52% of these parcels have a dispute, about two and a half times the overall rate of 1.43%.
3. **Small plots cause more disputes than big ones.** 1.75% of parcels under 500 m² are disputed, against 1.13% of parcels of one hectare or more, probably because small, crowded plots have more boundary conflicts.

![Findings](screenshots/findings.png)

## Predicting where disputes will be

I compared two simple ways of estimating how many disputed parcels to expect in a sector:

- **Sector rate:** look at how often parcels in the same sector are disputed.
- **District rate:** look at the whole district instead.

To test them fairly, I hid every fifth household, let both methods learn from the rest (6,707 parcels),
and checked how close each one came on the hidden 1,775 parcels. I split by household, so no owner's
parcels end up on both sides.

| Method | Average error (disputed parcels per sector) |
|---|---|
| Sector rate | **1.855** |
| District rate | 1.866 |

The sector rate wins, but only just. It does better because disputes bunch up in a few sectors, and a
district average smooths that out. One caution: sector 4-5-14 shows the highest risk (21%), but it only
has 19 parcels, so that number rests on very few cases.

**How the system uses the prediction:** every parcel gets a risk score. When an officer transfers a parcel,
the system shows its risk first, and prints a clear WARNING if it is 3% or more.

![Prediction](screenshots/prediction_1.png)
![Prediction](screenshots/prediction_2.png)
![Prediction chart](screenshots/chart_prediction.png)
![Risk warning](screenshots/risk_warning.png)

## Ask your system

You can ask the data questions in plain English in the notebook. The assistant logs in as a separate
user, `land_ai`, which can only *read* seven summary views. It can't see the raw tables and can't change
anything. It works by recognising the kind of question, running one query on the right view, and saying
which view the answer came from. If the data can't answer, it says so instead of guessing.

- *"Tell me about sector 4-3-14."* → 1,986 parcels, 1,511 registered, 42 with a dispute and 39 still open.
- *"Who will win the dispute on parcel 3 next year?"* → "I don't have that data…"

![AI privileges](screenshots/ai_1_privs.png)
![AI reads views](screenshots/ai_2_views.png)
![AI refused tables](screenshots/ai_3_refused.png)
![Ask your system](screenshots/ai_ask.png)


## Using the system (Option A: website)

The system is used through a small Streamlit website (`web/app.py`). It opens on a login page. The
login is checked in PL/SQL by `pkg_auth.login`: it compares a SHA-256 hash of the password with the
hash stored in APP_USER, so no password is ever stored as text. A wrong username or password gets the
same message (ORA-20015), so nobody can guess usernames, and an inactive account is refused (ORA-20002).

After logging in, the user sees tabs for parcels, land officers, landowners, administrators and reports.
The website has no business rules of its own. Every button calls a PL/SQL procedure in `pkg_land`
(register, transfer, open and close disputes, request a transfer, create users, switch accounts on or off)
or `pkg_auth.set_password`, and the viewing pages first ask `pkg_access` whether the role allows it.
Whatever Oracle answers appears on the page: a green message when the action worked, a yellow warning
for a high-risk transfer, or the red ORA-200xx error when a rule stopped it.

![Login page](screenshots/web_login.png)
![Website](screenshots/web_ok.png)
![Website refusing an action](screenshots/web_refused.png)
