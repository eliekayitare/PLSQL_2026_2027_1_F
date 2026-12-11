# FootRef: UEFA Champions League Referee & Discipline Analytics

**INSY 8311: Database Development with PL/SQL, final project**
Sharangabo Marvin Joseph, 29729

---

## The problem

In the Champions League, one referee decides every card in a match. Yellow and red cards
lead to suspensions, so they can change who plays the next game. Clubs, referee managers
and fans all ask the same questions:

- Is a referee stricter than the others?
- Is a club treated differently by one particular referee?
- How many cards should we expect in the next match?
- Which players are one yellow card away from a ban?

Today these answers are scattered across websites and spreadsheets. FootRef puts them in one
Oracle database, with clear rules and a role for each type of user.

## What the system does

- **Loads and cleans real match data** with one command:
  `EXEC pkg_load.run_load(p_user_id => 1);`
  Bad rows are never deleted: each one is kept in `DATA_QUALITY_LOG` with the reason.
- **Enforces the competition's rules** with triggers and custom errors (ORA-20001 to -20012):
  - a referee must be neutral and rested (3+ days) and can only be appointed before kick-off;
  - a red card or a 3rd/5th/7th yellow card creates a suspension automatically;
  - a suspended player cannot be put in a squad;
  - a confirmed result can only be changed by a league admin;
  - a saved prediction can never be changed.
- **Serves four kinds of users**, and checks the role and the account's active status in
  PL/SQL on every action:

  | Role | What they can do |
  |---|---|
  | League admin | load data, schedule matches, record results and cards, see the history |
  | Referee manager | add and appoint referees, bias review, predictions |
  | Club analyst | see their own club only: discipline, suspensions, alerts |
  | Viewer (fan, journalist) | read results and statistics |

- **Keeps an audit log** of who changed what and when, including refused attempts.
- **Three ways in:** the `pkg_app` package in SQL Developer, a small website (Streamlit),
  and a local AI that answers questions in plain English. The AI connects as `AI_READER`,
  which can only read the `v_ai_*` views, and it says so when the data can't answer.

## Where the data comes from

| Data | Source |
|---|---|
| Seasons 2022/23 to 2025/26: matches, line-ups, goals, cards (player, minute, reason) | Transfermarkt dataset on Kaggle (public), filtered to the Champions League |
| Referee nationalities | Public referee profiles, entered and checked by hand (CSV) |
| Season 2026/27, Matchdays 1 to 6 (108 matches): scores and every card | Live sports-data feed (Sportradar) |
| Official referee of each 2026/27 match | UEFA.com, "Who is the referee?" |
| Matchday 7 fixtures (19–20 January 2027) | Official UEFA schedule |

The Kaggle dataset stopped updating in July 2026. The current season therefore comes in
through a second loader (`pkg_uefa`) and through the system's own procedures, the way a
league office would enter it.

The data is **mixed**: structured columns (dates, scores, ids) and free text such as
"Second yellow , Foul", which a trigger turns into a card type and a reason.

## What we predict

**The number of cards in a match**, before it is played.

- **Our model** combines how many cards each club usually receives with how strict the
  appointed referee is. Clubs or referees with few matches are pulled towards the league
  average, so one wild game does not decide the forecast. It only ever uses matches played
  before kick-off.
- **The simple guess** to beat: the league average.

We tested it two ways:

1. **Matchday 6 (8–9 Dec 2026), a test on 18 real games**, using only data from before the
   matchday. The model was off by 1.96 cards per match on average and the league average
   by 1.94, with the model closer in 8 of the 18 games: a tie. Eighteen games are too few to
   separate the two methods (one match had 9 cards).
2. **Matchday 7 (19–20 Jan 2027), real forecasts.** All 18 were saved and locked on
   10 December 2026, five weeks before kick-off. The trigger refuses any change (ORA-20012),
   so they can be checked against the real games in January.

## What we found

1. **The referee matters.** Felix Zwayer shows 5.27 cards per match. Alejandro Hernández
   Hernández shows 1.80, almost 3 times fewer, in the same competition. Zwayer then
   refereed Napoli v Club Brugge on Matchday 6: the system raised a "heated match" alert
   when he was appointed, and he showed 6 cards.
2. **Away teams get more cards.** Over five seasons, away teams received 1,525 cards against
   1,268 for home teams, about 20% more.
3. **Cards come late.** 66% of all cards are shown in the second half, and the busiest
   period is minutes 76 to 90.
4. **Discipline is tracked live.** Matchday 6 created 12 real suspensions for Matchday 7,
   for example Lazaros Rota (AEK, sent off) and John McGinn (Aston Villa, yellow cards).

A referee's high card count is a signal worth reviewing, not proof of bias. The bias review
only flags a referee–club pair after 4+ matches and a strong statistical difference, and
checks that the flag does not come from a single match.

## How to run it

1. **Database:** Oracle XE, service `XEPDB1`. Run `00_setup_user_roles.sql` as SYSTEM, then
   scripts `01` to `29` in order as `FOOTREF`.
2. **Data:** import the CSV files into the staging tables, then run
   `EXEC pkg_load.run_load(p_user_id => 1);`.
3. **Try it:** `EXEC pkg_app.help;` lists what your role can do.
4. **Python** (`pip install -r requirements.txt`):
   - `python charts.py`: the 3 charts
   - `streamlit run ai_app.py`: ask the data (needs Ollama with `qwen2.5-coder:3b`)
   - `streamlit run web_app.py --server.port 8502`: the website

**Built with:** Oracle XE, PL/SQL (packages, compound triggers, views), Python (oracledb,
Streamlit, matplotlib), Ollama.