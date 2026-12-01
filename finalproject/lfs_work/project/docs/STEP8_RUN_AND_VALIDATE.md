# Step 8 – Ask the system in plain words (AI): run and validate

## How it works

```
Question (plain words)
  1. UNDERSTAND  clear key words (district, education, sector, forecast, method...) decide at once;
                 free-form questions without them go to Ollama (qwen2.5:1.5b, local, offline),
                 which picks one of 12 question types. Years and women/men are read from the text.
                 If Ollama is off, the key words are used (backup).
  2. FETCH       a fixed SELECT on the answer views, as LFS_AI (read-only account)
  3. ANSWER      one plain-text sentence built from the rows Oracle returned
```

Why this is safe:
- the AI **never writes SQL**, so it cannot run anything unsafe
- **every number comes from Oracle**, so it cannot invent numbers
- LFS_AI can only **SELECT 9 views**, so it cannot change data or see tables/passwords
- unknown questions get "I can only answer questions about youth unemployment in Rwanda…"

Question types: youth_rate, trend, by_sex, by_area, districts_high, districts_low, education,
groups, sectors, forecast (2026-2030), compare (two years), method (backtest).

## Files

| File | What it does |
|---|---|
| `sql/21_ai_views.sql` | `V_AI_FORECAST`, `V_AI_BACKTEST` + SELECT grants on 9 views to LFS_AI |
| `ai/ask.py` | the question → answer module (also used by the website in Step 9) |
| `ai/test_ask.py` | read-only tests + 14 questions in keyword mode and with Ollama |
| `requirements.txt` | Python libraries for the whole project |

## Run

1. SQL Developer, **XE_LFS_OWNER**, F5 on `sql/21_ai_views.sql`
   → 9 rows, all `SELECT`; `LFS_AI_GRANTS 9, SELECT_ONLY 9`; both views VALID.
2. PowerShell, in `project`:
   ```
   pip install ollama
   cd ai
   python test_ask.py
   ```
3. Ask your own question:
   ```
   python ask.py "Which district had the highest youth unemployment in 2025?"
   python ask.py                (interactive: type questions, empty line to stop)
   python ask.py --no-llm "..." (keyword mode, without Ollama)
   ```

## Expected (test_ask.py)

Part 1, read-only: 7 lines `OK` — reading V_Q1_TREND allowed; RESPONDENT, APP_USER, DELETE, UPDATE,
DROP all refused (ORA-00942 / ORA-01031).

Part 2, keyword mode: `Result: 14 of 14 answered correctly`, for example
- 2025 youth rate → 14.7% (all ages 12.4%, adults 10.8%)
- women vs men 2025 → 17.4% vs 12.3%
- highest district 2025 → Gicumbi (23.8%), Nyaruguru (22.9%), Nyamasheke (21.7%)
- 2030 forecast → 12.0% (+/- 8.2 points, Holt)
- compare 2021 and 2025 → down 11.8 points

Part 3, with Ollama: the 14 questions + 3 free-form ones ("How many young people were jobless in 2024?",
"Do young graduates struggle to get work?", "Tell me a joke"); each line shows who understood it
(keywords or ollama) and the time (about 1-2 s with Ollama). Expected: 17 of 17.

Why key words first: in the first run the 1.5b model alone got 11 of 14 (it mixed up districts,
education and method). Clear key words are 100% reliable, so the model is used where it adds
value: questions phrased freely, without those words.
