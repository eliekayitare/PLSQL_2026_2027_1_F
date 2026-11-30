# Raw data profile

Generated 2026-11-29 19:32 by `python -m etl.profile_sources` from the files listed in `data/raw/manifest.csv`. Raw files are not modified.

## 1. football-data.co.uk - main leagues (22 divisions, 2000/01 - 2026/27)

- Files read: **589**; rows: **200,821**
- Files not in UTF-8 (need encoding handling): **15**
- Real matches with extra empty trailing commas (kept, commas trimmed): **21,278**
- Malformed lines (extra non-empty fields, dropped): **7**
- Empty spreadsheet rows (dropped): **266**
- Blank or repeated column names in headers (renamed `<name>__dup<n>`): **2**
- Early Greek files (2000/01-2004/05) name the team columns `HT`/`AT`: renamed to `HomeTeam`/`AwayTeam`
- Date range: **2000-07-28** to **2026-11-25**; unparseable dates: **1**
- Rows missing a key field (division/date/teams): **1**
- Duplicate matches (same division, date, home, away): **0**
- Rows without a final score: **4**
- Negative goal/stat/card values: **0** (none)

### Column coverage (share of rows where the value is present)

| column | rows_with_value | share |
|---|---|---|
| Referee | 76149 | 37.9% |
| HS | 131489 | 65.5% |
| HST | 130571 | 65.0% |
| HF | 129393 | 64.4% |
| HC | 131117 | 65.3% |
| HY | 136982 | 68.2% |
| HR | 136983 | 68.2% |
| B365H | 185175 | 92.2% |
| HxG | 2226 | 1.1% |


### Rows per division

| Div | matches | first_season | last_season | teams | with_referee |
|---|---|---|---|---|---|
| B1 | 7283 | 0001 | 2627 | 40 | 0 |
| D1 | 8046 | 0001 | 2627 | 40 | 611 |
| D2 | 8064 | 0001 | 2627 | 68 | 608 |
| E0 | 9990 | 0001 | 2627 | 46 | 9990 |
| E1 | 14556 | 0001 | 2627 | 66 | 14003 |
| E2 | 14379 | 0001 | 2627 | 84 | 13827 |
| E3 | 14427 | 0001 | 2627 | 76 | 13875 |
| EC | 11458 | 0506 | 2627 | 99 | 10884 |
| F1 | 9508 | 0001 | 2627 | 42 | 0 |
| F2 | 9748 | 0001 | 2627 | 65 | 0 |
| G1 | 6379 | 0001 | 2627 | 47 | 0 |
| I1 | 9704 | 0001 | 2627 | 50 | 760 |
| I2 | 11288 | 0001 | 2627 | 79 | 0 |
| N1 | 7999 | 0001 | 2627 | 42 | 0 |
| P1 | 7525 | 0001 | 2627 | 44 | 0 |
| SC0 | 5962 | 0001 | 2627 | 19 | 5734 |
| SC1 | 4669 | 0001 | 2627 | 33 | 1969 |
| SC2 | 4648 | 0001 | 2627 | 37 | 1947 |
| SC3 | 4641 | 0001 | 2627 | 30 | 1941 |
| SP1 | 10009 | 0001 | 2627 | 42 | 0 |
| SP2 | 12174 | 0001 | 2627 | 88 | 0 |
| T1 | 8363 | 0001 | 2627 | 57 | 0 |
|  | 1 | 1314 | 1314 | 0 | 0 |


## 2. football-data.co.uk - extra leagues (one file per country)

- Files: **16**; rows: **64,180**
- Columns: results and betting odds only. **No shots, fouls, cards or referees.**

| file | matches | first_season | last_season | duplicates | malformed | utf8 |
|---|---|---|---|---|---|---|
| ARG.csv | 6483 | 2012/2013 | 2026 | 0 | 0 | yes |
| AUT.csv | 2716 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| BRA.csv | 5682 | 2012 | 2026 | 0 | 0 | yes |
| CHN.csv | 3048 | 2014 | 2026 | 0 | 0 | yes |
| DNK.csv | 3042 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| FIN.csv | 2723 | 2012 | 2026 | 0 | 0 | yes |
| IRL.csv | 2744 | 2012 | 2026 | 0 | 0 | yes |
| JPN.csv | 4680 | 2012 | 2026/2027 | 0 | 0 | yes |
| MEX.csv | 4812 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| NOR.csv | 3598 | 2012 | 2026 | 0 | 0 | yes |
| POL.csv | 4215 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| ROU.csv | 4310 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| RUS.csv | 3416 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| SWE.csv | 3616 | 2012 | 2026 | 0 | 0 | yes |
| SWZ.csv | 2759 | 2012/2013 | 2026/2027 | 0 | 0 | yes |
| USA.csv | 6336 | 2012 | 2026 | 0 | 0 | yes |


## Total match records from football-data.co.uk

**200,821 + 64,180 = 265,001** raw rows (before removing duplicates/invalid rows).

## 3. Transfermarkt datasets (player level, CC0)

| table | rows |
|---|---|
| competitions | 65 |
| clubs | 796 |
| players | 50,149 |
| games | 88,958 |
| club_games | 177,916 |
| appearances | 1,894,350 |
| game_lineups | 3,179,016 |
| game_events | 1,274,469 |


### Players

- Players: **50,149**; missing date of birth: **49** (0.1%)
- Missing position: **0**; duplicate player_id: **0**
- Positions: Defender 15,961, Midfield 14,272, Attack 13,502, Goalkeeper 5,828, Missing 586

### Appearances (one row = one player in one match)

- Date range: **2012-07-03** to **2026-06-28**
- Duplicate appearance_id: **0**; same player twice in one game: **0**
- Appearances whose player is unknown in players: **2**
- Age at match outside 15-45 (business rule 3): **2**
- `yellow_cards`: min 0, max 2, missing 0, negative 0
- `red_cards`: min 0, max 1, missing 0, negative 0
- `goals`: min 0, max 6, missing 0, negative 0
- `assists`: min 0, max 6, missing 0, negative 0
- `minutes_played`: min 0, max 148, missing 0, negative 0
- minutes_played above 120 (impossible in one match): **3**

### Premier League (GB1) coverage - basis for the squad features

| season | games | with_referee | with_formation | appearances | players |
|---|---|---|---|---|---|
| 2012 | 380 | 380 | 0 | 10385 | 522 |
| 2013 | 380 | 380 | 380 | 10451 | 542 |
| 2014 | 380 | 380 | 380 | 9981 | 509 |
| 2015 | 380 | 380 | 380 | 10468 | 549 |
| 2016 | 380 | 380 | 380 | 10474 | 524 |
| 2017 | 380 | 380 | 380 | 10447 | 514 |
| 2018 | 380 | 380 | 380 | 10454 | 497 |
| 2019 | 380 | 380 | 380 | 10578 | 512 |
| 2020 | 380 | 380 | 380 | 10356 | 522 |
| 2021 | 380 | 380 | 380 | 10369 | 508 |
| 2022 | 380 | 380 | 380 | 11345 | 554 |
| 2023 | 380 | 380 | 380 | 11384 | 570 |
| 2024 | 380 | 380 | 380 | 11567 | 562 |
| 2025 | 380 | 380 | 380 | 11492 | 537 |


## 4. Team names differ between sources (needs a mapping table)

Premier League 2025/26 names in football-data.co.uk vs clubs Transfermarkt lists under GB1 (first 10 each):

| football-data.co.uk | Transfermarkt |
|---|---|
| Arsenal | AFC Bournemouth |
| Aston Villa | Arsenal FC |
| Bournemouth | Aston Villa |
| Brentford | Brentford FC |
| Brighton | Brighton & Hove Albion |
| Burnley | Burnley FC |
| Chelsea | Cardiff City |
| Crystal Palace | Chelsea FC |
| Everton | Crystal Palace |
| Fulham | Everton FC |

- Exact matches: **2 of 20**: the rest need an explicit mapping.
